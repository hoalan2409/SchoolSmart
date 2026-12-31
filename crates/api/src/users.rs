use axum::Json;
use axum::extract::State;
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};
use sqlx::PgPool;
use uuid::Uuid;

use crate::auth::{self, Admin};
use crate::error::{ApiError, ApiResult, Body, Id};
use crate::{AppState, crypto, db};

pub(crate) const MAX_PASSWORD: usize = 200;

#[derive(Serialize)]
pub(crate) struct User {
    id: Uuid,
    username: String,
    full_name: String,
    role: String,
    is_active: bool,
}

pub(crate) fn validate_password(password: &str) -> ApiResult<()> {
    if password.chars().count() < 10 || password.len() > MAX_PASSWORD {
        return Err(ApiError::invalid(
            "password must have at least 10 characters",
        ));
    }
    Ok(())
}

fn validate_username(username: &str) -> ApiResult<String> {
    let username = username.trim().to_lowercase();
    let allowed = |c: char| c.is_ascii_lowercase() || c.is_ascii_digit() || "._-".contains(c);
    if !(3..=50).contains(&username.len()) || !username.chars().all(allowed) {
        return Err(ApiError::invalid(
            "username must have 3 to 50 letters, digits, dots, dashes or underscores",
        ));
    }
    Ok(username)
}

fn validate_role(role: &str) -> ApiResult<()> {
    if matches!(role, "admin" | "teacher") {
        Ok(())
    } else {
        Err(ApiError::invalid("role must be admin or teacher"))
    }
}

pub async fn create_admin(
    pool: &PgPool,
    username: &str,
    full_name: &str,
    password: &str,
) -> Result<Uuid, ApiError> {
    validate_password(password)?;
    let hash = crypto::hash_password_blocking(password)?;
    Ok(sqlx::query_scalar!(
        "insert into users (username, full_name, password_hash, role)
         values ($1, $2, $3, 'admin') returning id",
        validate_username(username)?,
        db::required(full_name, "full_name", 200)?,
        hash
    )
    .fetch_one(pool)
    .await?)
}

pub(crate) async fn list(State(state): State<AppState>, _: Admin) -> ApiResult<Json<Vec<User>>> {
    Ok(Json(
        sqlx::query_as!(
            User,
            "select id, username, full_name, role, is_active from users order by username"
        )
        .fetch_all(&state.pool)
        .await?,
    ))
}

#[derive(Deserialize)]
pub(crate) struct NewUser {
    username: String,
    full_name: String,
    password: String,
    role: String,
}

pub(crate) async fn create(
    State(state): State<AppState>,
    Admin(admin): Admin,
    Body(input): Body<NewUser>,
) -> ApiResult<(StatusCode, Json<User>)> {
    let username = validate_username(&input.username)?;
    let full_name = db::required(&input.full_name, "full_name", 200)?;
    validate_role(&input.role)?;
    validate_password(&input.password)?;
    let hash = crypto::hash_password(&state.hashing, input.password).await?;
    let mut tx = state.pool.begin().await?;
    let user = sqlx::query_as!(
        User,
        "insert into users (username, full_name, password_hash, role) values ($1, $2, $3, $4)
         returning id, username, full_name, role, is_active",
        username,
        full_name,
        hash,
        input.role
    )
    .fetch_one(&mut *tx)
    .await?;
    db::audit(&mut tx, admin.id, "user.created", user.id).await?;
    tx.commit().await?;
    Ok((StatusCode::CREATED, Json(user)))
}

#[derive(Deserialize)]
pub(crate) struct UserPatch {
    full_name: Option<String>,
    role: Option<String>,
    is_active: Option<bool>,
    password: Option<String>,
}

pub(crate) async fn update(
    State(state): State<AppState>,
    Admin(admin): Admin,
    Id(id): Id<Uuid>,
    Body(input): Body<UserPatch>,
) -> ApiResult<Json<User>> {
    let full_name = input
        .full_name
        .map(|v| db::required(&v, "full_name", 200))
        .transpose()?;
    if let Some(role) = &input.role {
        validate_role(role)?;
    }
    let demoted = input.role.as_deref().is_some_and(|r| r != "admin");
    if id == admin.id && (demoted || input.is_active == Some(false)) {
        return Err(ApiError::Conflict(
            "administrators cannot lock themselves out",
        ));
    }
    let hash = match input.password {
        Some(password) => {
            validate_password(&password)?;
            Some(crypto::hash_password(&state.hashing, password).await?)
        }
        None => None,
    };
    let revoke = hash.is_some() || input.is_active == Some(false);
    let mut tx = state.pool.begin().await?;
    let user = sqlx::query_as!(
        User,
        "update users set
            full_name = coalesce($2, full_name),
            role = coalesce($3, role),
            is_active = coalesce($4, is_active),
            password_hash = coalesce($5, password_hash)
         where id = $1
         returning id, username, full_name, role, is_active",
        id,
        full_name,
        input.role,
        input.is_active,
        hash
    )
    .fetch_one(&mut *tx)
    .await?;
    if revoke {
        auth::revoke_user(&mut tx, id).await?;
    }
    db::audit(&mut tx, admin.id, "user.updated", id).await?;
    tx.commit().await?;
    Ok(Json(user))
}
