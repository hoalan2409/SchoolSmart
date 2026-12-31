use axum::Json;
use axum::extract::State;
use axum::http::StatusCode;
use serde::{Deserialize, Serialize};
use sqlx::PgConnection;
use uuid::Uuid;

use crate::auth::{Admin, CurrentUser};
use crate::error::{ApiError, ApiResult, Body, Id};
use crate::{AppState, db};

#[derive(Serialize)]
pub(crate) struct Class {
    id: Uuid,
    name: String,
    is_active: bool,
    student_count: i64,
}

pub(crate) async fn require_access(
    connection: &mut PgConnection,
    user: &CurrentUser,
    class_id: Uuid,
) -> ApiResult<()> {
    let allowed = sqlx::query_scalar!(
        r#"select exists (
            select 1 from classes c where c.id = $1 and ($2 or exists (
                select 1 from class_teachers t where t.class_id = c.id and t.user_id = $3))
        ) as "allowed!""#,
        class_id,
        user.is_admin(),
        user.id
    )
    .fetch_one(connection)
    .await?;
    if allowed {
        Ok(())
    } else {
        Err(ApiError::NotFound)
    }
}

pub(crate) async fn list(
    State(state): State<AppState>,
    user: CurrentUser,
) -> ApiResult<Json<Vec<Class>>> {
    Ok(Json(
        sqlx::query_as!(
            Class,
            r#"select c.id, c.name, c.is_active,
                (select count(*) from students s
                 where s.class_id = c.id and s.deleted_at is null) as "student_count!"
             from classes c
             where $1 or c.id in (select class_id from class_teachers where user_id = $2)
             order by c.name"#,
            user.is_admin(),
            user.id
        )
        .fetch_all(&state.pool)
        .await?,
    ))
}

#[derive(Deserialize)]
pub(crate) struct NewClass {
    name: String,
}

pub(crate) async fn create(
    State(state): State<AppState>,
    Admin(admin): Admin,
    Body(input): Body<NewClass>,
) -> ApiResult<(StatusCode, Json<Class>)> {
    let name = db::required(&input.name, "name", 50)?;
    let mut tx = db::begin_write(&state.pool).await?;
    let class = sqlx::query_as!(
        Class,
        r#"insert into classes (name) values ($1)
           returning id, name, is_active, 0::bigint as "student_count!""#,
        name
    )
    .fetch_one(&mut *tx)
    .await?;
    db::audit(&mut tx, admin.id, "class.created", class.id).await?;
    tx.commit().await?;
    Ok((StatusCode::CREATED, Json(class)))
}

#[derive(Deserialize)]
pub(crate) struct ClassPatch {
    name: Option<String>,
    is_active: Option<bool>,
}

pub(crate) async fn update(
    State(state): State<AppState>,
    Admin(admin): Admin,
    Id(id): Id<Uuid>,
    Body(input): Body<ClassPatch>,
) -> ApiResult<Json<Class>> {
    let name = input
        .name
        .map(|v| db::required(&v, "name", 50))
        .transpose()?;
    let mut tx = db::begin_write(&state.pool).await?;
    let class = sqlx::query_as!(
        Class,
        r#"update classes c set name = coalesce($2, name), is_active = coalesce($3, is_active)
           where id = $1
           returning id, name, is_active, (select count(*) from students s
                where s.class_id = c.id and s.deleted_at is null) as "student_count!""#,
        id,
        name,
        input.is_active
    )
    .fetch_one(&mut *tx)
    .await?;
    db::audit(&mut tx, admin.id, "class.updated", id).await?;
    tx.commit().await?;
    Ok(Json(class))
}

#[derive(Serialize, Deserialize)]
pub(crate) struct Teachers {
    user_ids: Vec<Uuid>,
}

pub(crate) async fn teachers(
    State(state): State<AppState>,
    _: Admin,
    Id(id): Id<Uuid>,
) -> ApiResult<Json<Teachers>> {
    let user_ids = sqlx::query_scalar!(
        "select user_id from class_teachers where class_id = $1 order by user_id",
        id
    )
    .fetch_all(&state.pool)
    .await?;
    Ok(Json(Teachers { user_ids }))
}

pub(crate) async fn set_teachers(
    State(state): State<AppState>,
    Admin(admin): Admin,
    Id(id): Id<Uuid>,
    Body(input): Body<Teachers>,
) -> ApiResult<StatusCode> {
    let mut tx = db::begin_write(&state.pool).await?;
    require_access(&mut tx, &admin, id).await?;
    let mut wanted = input.user_ids;
    wanted.sort();
    wanted.dedup();
    let known = sqlx::query_scalar!(
        r#"select count(*) as "count!" from users where id = any($1)"#,
        &wanted
    )
    .fetch_one(&mut *tx)
    .await?;
    if usize::try_from(known).ok() != Some(wanted.len()) {
        return Err(ApiError::invalid("unknown user in user_ids"));
    }
    sqlx::query!("delete from class_teachers where class_id = $1", id)
        .execute(&mut *tx)
        .await?;
    sqlx::query!(
        "insert into class_teachers (class_id, user_id) select $1, unnest($2::uuid[])",
        id,
        &wanted
    )
    .execute(&mut *tx)
    .await?;
    db::audit(&mut tx, admin.id, "class.teachers_changed", id).await?;
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}
