use axum::extract::{FromRequestParts, Request, State};
use axum::http::request::Parts;
use axum::http::{StatusCode, header};
use axum::middleware::Next;
use axum::response::Response;
use axum::{Extension, Json, RequestPartsExt};
use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use chrono::{Duration, Utc};
use jsonwebtoken::{Algorithm, Header, Validation};
use serde::{Deserialize, Serialize};
use sqlx::PgConnection;
use uuid::Uuid;

use crate::error::{ApiError, ApiResult, Body};
use crate::{AppState, crypto, db, users};

const ACCESS_MINUTES: i64 = 15;
const REFRESH_DAYS: i64 = 30;
const REUSE_GRACE_SECONDS: i64 = 30;

#[derive(Debug, Clone, Serialize)]
pub(crate) struct CurrentUser {
    pub(crate) id: Uuid,
    pub(crate) username: String,
    pub(crate) full_name: String,
    pub(crate) role: String,
}

impl CurrentUser {
    pub(crate) fn is_admin(&self) -> bool {
        self.role == "admin"
    }
}

impl<S: Send + Sync> FromRequestParts<S> for CurrentUser {
    type Rejection = ApiError;

    async fn from_request_parts(parts: &mut Parts, _: &S) -> Result<Self, ApiError> {
        parts
            .extract::<Extension<Self>>()
            .await
            .map(|Extension(user)| user)
            .map_err(|_| ApiError::Unauthorized)
    }
}

pub(crate) struct Admin(pub(crate) CurrentUser);

impl<S: Send + Sync> FromRequestParts<S> for Admin {
    type Rejection = ApiError;

    async fn from_request_parts(parts: &mut Parts, state: &S) -> Result<Self, ApiError> {
        let user = CurrentUser::from_request_parts(parts, state).await?;
        if user.is_admin() {
            Ok(Self(user))
        } else {
            Err(ApiError::Forbidden)
        }
    }
}

#[derive(Serialize, Deserialize)]
struct Claims {
    sub: Uuid,
    exp: i64,
}

pub(crate) async fn authenticate(
    State(state): State<AppState>,
    mut request: Request,
    next: Next,
) -> ApiResult<Response> {
    let token = request
        .headers()
        .get(header::AUTHORIZATION)
        .and_then(|v| v.to_str().ok())
        .and_then(|v| v.strip_prefix("Bearer "))
        .ok_or(ApiError::Unauthorized)?;
    let claims = jsonwebtoken::decode::<Claims>(
        token,
        &state.config.decoding,
        &Validation::new(Algorithm::HS256),
    )
    .map_err(|_| ApiError::Unauthorized)?
    .claims;
    let user = sqlx::query_as!(
        CurrentUser,
        "select id, username, full_name, role from users where id = $1 and is_active",
        claims.sub
    )
    .fetch_optional(&state.pool)
    .await?
    .ok_or(ApiError::Unauthorized)?;
    request.extensions_mut().insert(user);
    Ok(next.run(request).await)
}

#[derive(Serialize)]
pub(crate) struct Session {
    access_token: String,
    refresh_token: String,
    expires_in: i64,
}

async fn issue(
    state: &AppState,
    connection: &mut PgConnection,
    user_id: Uuid,
    family_id: Uuid,
) -> ApiResult<Session> {
    let now = Utc::now();
    let access_token = jsonwebtoken::encode(
        &Header::new(Algorithm::HS256),
        &Claims {
            sub: user_id,
            exp: (now + Duration::minutes(ACCESS_MINUTES)).timestamp(),
        },
        &state.config.encoding,
    )
    .map_err(|e| ApiError::Internal(e.into()))?;
    let refresh = crypto::random_token();
    sqlx::query!(
        "insert into refresh_tokens (token_hash, family_id, user_id, expires_at)
         values ($1, $2, $3, $4)",
        crypto::digest(&refresh),
        family_id,
        user_id,
        now + Duration::days(REFRESH_DAYS)
    )
    .execute(connection)
    .await?;
    Ok(Session {
        access_token,
        refresh_token: URL_SAFE_NO_PAD.encode(refresh),
        expires_in: ACCESS_MINUTES * 60,
    })
}

#[derive(Deserialize)]
pub(crate) struct Login {
    username: String,
    password: String,
}

pub(crate) async fn login(
    State(state): State<AppState>,
    Body(input): Body<Login>,
) -> ApiResult<Json<Session>> {
    let username = input.username.trim().to_lowercase();
    if username.len() > 50 || input.password.len() > users::MAX_PASSWORD {
        return Err(ApiError::BadCredentials);
    }
    if !state.limiter.allows(&username) {
        return Err(ApiError::TooManyAttempts);
    }
    let user = sqlx::query!(
        "select id, password_hash from users where username = $1 and is_active",
        username
    )
    .fetch_optional(&state.pool)
    .await?;
    let (id, hash) = user.map_or((None, None), |u| (Some(u.id), Some(u.password_hash)));
    let verified = crypto::verify_password(&state.hashing, input.password, hash).await?;
    let Some(id) = id.filter(|_| verified) else {
        state.limiter.failed(&username);
        return Err(ApiError::BadCredentials);
    };
    state.limiter.succeeded(&username);
    let mut connection = state.pool.acquire().await?;
    sqlx::query!(
        "delete from refresh_tokens where user_id = $1 and expires_at < now()",
        id
    )
    .execute(&mut *connection)
    .await?;
    Ok(Json(
        issue(&state, &mut connection, id, Uuid::now_v7()).await?,
    ))
}

#[derive(Deserialize)]
pub(crate) struct RefreshInput {
    refresh_token: String,
}

impl RefreshInput {
    fn hash(&self) -> ApiResult<Vec<u8>> {
        URL_SAFE_NO_PAD
            .decode(&self.refresh_token)
            .map(|raw| crypto::digest(&raw))
            .map_err(|_| ApiError::Unauthorized)
    }
}

pub(crate) async fn refresh(
    State(state): State<AppState>,
    Body(input): Body<RefreshInput>,
) -> ApiResult<Json<Session>> {
    let hash = input.hash()?;
    let mut tx = state.pool.begin().await?;
    let token = sqlx::query!(
        "select t.family_id, t.user_id, t.used_at
         from refresh_tokens t join users u on u.id = t.user_id
         where t.token_hash = $1 and t.revoked_at is null and t.expires_at > now() and u.is_active
         for update of t",
        hash
    )
    .fetch_optional(&mut *tx)
    .await?
    .ok_or(ApiError::Unauthorized)?;
    if token
        .used_at
        .is_some_and(|used| Utc::now() - used > Duration::seconds(REUSE_GRACE_SECONDS))
    {
        revoke_family(&mut tx, token.family_id).await?;
        tx.commit().await?;
        tracing::warn!(user_id = %token.user_id, "refresh token reuse, session revoked");
        return Err(ApiError::Unauthorized);
    }
    sqlx::query!(
        "update refresh_tokens set used_at = coalesce(used_at, now()) where token_hash = $1",
        hash
    )
    .execute(&mut *tx)
    .await?;
    let session = issue(&state, &mut tx, token.user_id, token.family_id).await?;
    tx.commit().await?;
    Ok(Json(session))
}

async fn revoke_family(connection: &mut PgConnection, family_id: Uuid) -> ApiResult<()> {
    sqlx::query!(
        "update refresh_tokens set revoked_at = now() where family_id = $1 and revoked_at is null",
        family_id
    )
    .execute(connection)
    .await?;
    Ok(())
}

pub(crate) async fn revoke_user(connection: &mut PgConnection, user_id: Uuid) -> ApiResult<()> {
    sqlx::query!(
        "update refresh_tokens set revoked_at = now() where user_id = $1 and revoked_at is null",
        user_id
    )
    .execute(connection)
    .await?;
    Ok(())
}

pub(crate) async fn logout(
    State(state): State<AppState>,
    Body(input): Body<RefreshInput>,
) -> ApiResult<StatusCode> {
    let hash = input.hash()?;
    let mut connection = state.pool.acquire().await?;
    let family = sqlx::query_scalar!(
        "select family_id from refresh_tokens where token_hash = $1",
        hash
    )
    .fetch_optional(&mut *connection)
    .await?;
    if let Some(family) = family {
        revoke_family(&mut connection, family).await?;
    }
    Ok(StatusCode::NO_CONTENT)
}

pub(crate) async fn me(user: CurrentUser) -> Json<CurrentUser> {
    Json(user)
}

#[derive(Deserialize)]
pub(crate) struct PasswordChange {
    current_password: String,
    new_password: String,
}

pub(crate) async fn change_password(
    State(state): State<AppState>,
    user: CurrentUser,
    Body(input): Body<PasswordChange>,
) -> ApiResult<Json<Session>> {
    users::validate_password(&input.new_password)?;
    if !state.limiter.allows(&user.username) {
        return Err(ApiError::TooManyAttempts);
    }
    let hash = sqlx::query_scalar!("select password_hash from users where id = $1", user.id)
        .fetch_one(&state.pool)
        .await?;
    if !crypto::verify_password(&state.hashing, input.current_password, Some(hash)).await? {
        state.limiter.failed(&user.username);
        return Err(ApiError::invalid("current password is incorrect"));
    }
    let hash = crypto::hash_password(&state.hashing, input.new_password).await?;
    let mut tx = state.pool.begin().await?;
    sqlx::query!(
        "update users set password_hash = $2 where id = $1",
        user.id,
        hash
    )
    .execute(&mut *tx)
    .await?;
    revoke_user(&mut tx, user.id).await?;
    db::audit(&mut tx, user.id, "user.password_changed", user.id).await?;
    let session = issue(&state, &mut tx, user.id, Uuid::now_v7()).await?;
    tx.commit().await?;
    Ok(Json(session))
}
