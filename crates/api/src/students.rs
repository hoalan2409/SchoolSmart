use axum::Json;
use axum::extract::State;
use axum::http::StatusCode;
use chrono::{DateTime, NaiveDate, Utc};
use serde::{Deserialize, Serialize};
use sqlx::PgConnection;
use uuid::Uuid;

use crate::auth::CurrentUser;
use crate::classes::require_access;
use crate::error::{ApiError, ApiResult, Body, Id, Params};
use crate::{AppState, db, faces};

#[derive(Serialize)]
pub(crate) struct Student {
    id: Uuid,
    code: String,
    full_name: String,
    class_id: Uuid,
    date_of_birth: Option<NaiveDate>,
    email: Option<String>,
    phone: Option<String>,
    address: Option<String>,
    parent_name: Option<String>,
    parent_phone: Option<String>,
    parent_email: Option<String>,
    consent_guardian: Option<String>,
    consent_at: Option<DateTime<Utc>>,
    face_count: i64,
}

#[derive(Deserialize)]
pub(crate) struct StudentInput {
    full_name: String,
    class_id: Uuid,
    date_of_birth: Option<NaiveDate>,
    email: Option<String>,
    phone: Option<String>,
    address: Option<String>,
    parent_name: Option<String>,
    parent_phone: Option<String>,
    parent_email: Option<String>,
}

impl StudentInput {
    fn validated(self) -> ApiResult<Self> {
        let email = |value, field| -> ApiResult<Option<String>> {
            let value = db::optional(value, field, 254)?;
            let valid = |v: &str| {
                v.split_once('@').is_some_and(|(local, domain)| {
                    !local.is_empty()
                        && domain.contains('.')
                        && !domain.contains('@')
                        && !v.contains(char::is_whitespace)
                })
            };
            match value {
                Some(v) if !valid(&v) => {
                    Err(ApiError::invalid(format!("{field} is not a valid email")))
                }
                other => Ok(other),
            }
        };
        if self
            .date_of_birth
            .is_some_and(|d| d > Utc::now().date_naive())
        {
            return Err(ApiError::invalid("date_of_birth is in the future"));
        }
        Ok(Self {
            full_name: db::required(&self.full_name, "full_name", 200)?,
            class_id: self.class_id,
            date_of_birth: self.date_of_birth,
            email: email(self.email, "email")?,
            phone: db::optional(self.phone, "phone", 30)?,
            address: db::optional(self.address, "address", 500)?,
            parent_name: db::optional(self.parent_name, "parent_name", 200)?,
            parent_phone: db::optional(self.parent_phone, "parent_phone", 30)?,
            parent_email: email(self.parent_email, "parent_email")?,
        })
    }
}

pub(crate) async fn load(
    connection: &mut PgConnection,
    user: &CurrentUser,
    id: Uuid,
) -> ApiResult<Student> {
    let student = sqlx::query_as!(
        Student,
        r#"select id, code, full_name, class_id, date_of_birth, email, phone, address,
            parent_name, parent_phone, parent_email, consent_guardian, consent_at,
            (select count(*) from face_templates f
             where f.student_id = s.id and f.sealed_embedding is not null) as "face_count!"
         from students s where id = $1 and deleted_at is null"#,
        id
    )
    .fetch_one(&mut *connection)
    .await?;
    require_access(connection, user, student.class_id).await?;
    Ok(student)
}

#[derive(Deserialize)]
pub(crate) struct Filter {
    class_id: Option<Uuid>,
    q: Option<String>,
    after: Option<Uuid>,
    limit: Option<i64>,
}

pub(crate) async fn list(
    State(state): State<AppState>,
    user: CurrentUser,
    Params(filter): Params<Filter>,
) -> ApiResult<Json<Vec<Student>>> {
    let limit = filter.limit.unwrap_or(100).clamp(1, 500);
    let search = filter.q.map(|q| q.trim().to_lowercase());
    Ok(Json(
        sqlx::query_as!(
            Student,
            r#"select id, code, full_name, class_id, date_of_birth, email, phone, address,
                parent_name, parent_phone, parent_email, consent_guardian, consent_at,
                (select count(*) from face_templates f
                 where f.student_id = s.id and f.sealed_embedding is not null) as "face_count!"
             from students s
             where deleted_at is null
                and ($1 or class_id in (select class_id from class_teachers where user_id = $2))
                and ($3::uuid is null or class_id = $3)
                and ($4::text is null or strpos(lower(full_name), $4) > 0
                     or strpos(lower(code), $4) > 0)
                and ($5::uuid is null or id > $5)
             order by id limit $6"#,
            user.is_admin(),
            user.id,
            filter.class_id,
            search,
            filter.after,
            limit
        )
        .fetch_all(&state.pool)
        .await?,
    ))
}

pub(crate) async fn get(
    State(state): State<AppState>,
    user: CurrentUser,
    Id(id): Id<Uuid>,
) -> ApiResult<Json<Student>> {
    let mut connection = state.pool.acquire().await?;
    Ok(Json(load(&mut connection, &user, id).await?))
}

pub(crate) async fn create(
    State(state): State<AppState>,
    user: CurrentUser,
    Body(input): Body<StudentInput>,
) -> ApiResult<(StatusCode, Json<Student>)> {
    let input = input.validated()?;
    let mut tx = db::begin_write(&state.pool).await?;
    require_access(&mut tx, &user, input.class_id).await?;
    let class = sqlx::query!(
        "update classes set last_student_number = last_student_number + 1
         where id = $1 and is_active returning name, last_student_number",
        input.class_id
    )
    .fetch_optional(&mut *tx)
    .await?
    .ok_or(ApiError::Conflict("class is archived"))?;
    let id = sqlx::query_scalar!(
        "insert into students (code, full_name, class_id, date_of_birth, email, phone, address,
            parent_name, parent_phone, parent_email)
         values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10) returning id",
        format!("{}-{:03}", class.name, class.last_student_number),
        input.full_name,
        input.class_id,
        input.date_of_birth,
        input.email,
        input.phone,
        input.address,
        input.parent_name,
        input.parent_phone,
        input.parent_email
    )
    .fetch_one(&mut *tx)
    .await?;
    db::audit(&mut tx, user.id, "student.created", id).await?;
    let student = load(&mut tx, &user, id).await?;
    tx.commit().await?;
    Ok((StatusCode::CREATED, Json(student)))
}

pub(crate) async fn update(
    State(state): State<AppState>,
    user: CurrentUser,
    Id(id): Id<Uuid>,
    Body(input): Body<StudentInput>,
) -> ApiResult<Json<Student>> {
    let input = input.validated()?;
    let mut tx = db::begin_write(&state.pool).await?;
    load(&mut tx, &user, id).await?;
    require_access(&mut tx, &user, input.class_id).await?;
    sqlx::query!(
        "update students set full_name = $2, class_id = $3, date_of_birth = $4, email = $5,
            phone = $6, address = $7, parent_name = $8, parent_phone = $9, parent_email = $10
         where id = $1",
        id,
        input.full_name,
        input.class_id,
        input.date_of_birth,
        input.email,
        input.phone,
        input.address,
        input.parent_name,
        input.parent_phone,
        input.parent_email
    )
    .execute(&mut *tx)
    .await?;
    sqlx::query!(
        "update face_templates set updated_at = now()
         where student_id = $1 and sealed_embedding is not null",
        id
    )
    .execute(&mut *tx)
    .await?;
    db::audit(&mut tx, user.id, "student.updated", id).await?;
    let student = load(&mut tx, &user, id).await?;
    tx.commit().await?;
    Ok(Json(student))
}

pub(crate) async fn delete(
    State(state): State<AppState>,
    user: CurrentUser,
    Id(id): Id<Uuid>,
) -> ApiResult<StatusCode> {
    let mut tx = db::begin_write(&state.pool).await?;
    load(&mut tx, &user, id).await?;
    faces::erase_templates(&mut tx, id).await?;
    sqlx::query!(
        "update students set deleted_at = now(), consent_guardian = null, consent_at = null
         where id = $1",
        id
    )
    .execute(&mut *tx)
    .await?;
    db::audit(&mut tx, user.id, "student.deleted", id).await?;
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}
