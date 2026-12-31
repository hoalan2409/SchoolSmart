use axum::Json;
use axum::extract::State;
use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use chrono::{DateTime, NaiveDate, Utc};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::auth::CurrentUser;
use crate::error::{ApiResult, Params};
use crate::{AppState, crypto};

const HISTORY_DAYS: i32 = 45;

#[derive(Deserialize)]
pub(crate) struct Cursor {
    #[serde(default)]
    since: i64,
    #[serde(default)]
    scope: String,
    limit: Option<i64>,
}

#[derive(Serialize)]
struct ClassChange {
    id: Uuid,
    name: String,
    is_active: bool,
    #[serde(skip)]
    version: i64,
}

#[derive(Serialize)]
struct StudentChange {
    id: Uuid,
    code: String,
    full_name: String,
    class_id: Uuid,
    removed: bool,
    #[serde(skip)]
    version: i64,
}

#[derive(Serialize)]
struct TemplateChange {
    id: Uuid,
    student_id: Uuid,
    model: String,
    embedding: Option<String>,
    #[serde(skip)]
    version: i64,
}

#[derive(Serialize)]
struct AttendanceChange {
    student_id: Uuid,
    date: NaiveDate,
    status: String,
    method: String,
    similarity: Option<f32>,
    captured_at: DateTime<Utc>,
    #[serde(skip)]
    version: i64,
}

#[derive(Serialize)]
pub(crate) struct Changes {
    reset: bool,
    scope: String,
    cursor: i64,
    has_more: bool,
    classes: Vec<ClassChange>,
    students: Vec<StudentChange>,
    templates: Vec<TemplateChange>,
    attendance: Vec<AttendanceChange>,
}

trait Versioned {
    fn version(&self) -> i64;
}

macro_rules! versioned {
    ($($kind:ty),*) => {
        $(impl Versioned for $kind {
            fn version(&self) -> i64 {
                self.version
            }
        })*
    };
}

versioned!(ClassChange, StudentChange, TemplateChange, AttendanceChange);

fn page_end<T: Versioned>(rows: &[T], limit: usize) -> Option<i64> {
    rows.last()
        .filter(|_| rows.len() >= limit)
        .map(Versioned::version)
}

fn newest<T: Versioned>(rows: &[T]) -> i64 {
    rows.last().map_or(0, Versioned::version)
}

pub(crate) async fn pull(
    State(state): State<AppState>,
    user: CurrentUser,
    Params(cursor): Params<Cursor>,
) -> ApiResult<Json<Changes>> {
    let limit = cursor.limit.unwrap_or(500).clamp(1, 500);
    let mut tx = state
        .pool
        .begin_with("begin isolation level repeatable read read only")
        .await?;
    let class_ids: Vec<Uuid> = sqlx::query_scalar!(
        "select id from classes
         where $1 or id in (select class_id from class_teachers where user_id = $2) order by id",
        user.is_admin(),
        user.id
    )
    .fetch_all(&mut *tx)
    .await?;
    let scope = if user.is_admin() {
        "all".to_owned()
    } else {
        let bytes: Vec<u8> = class_ids.iter().flat_map(|id| *id.as_bytes()).collect();
        let mut digest = crypto::digest(&bytes);
        digest.truncate(12);
        STANDARD.encode(digest)
    };
    let latest = sqlx::query_scalar!(r#"select last_value as "last!" from change_seq"#)
        .fetch_one(&mut *tx)
        .await?;
    let reset = cursor.since <= 0 || cursor.scope != scope || cursor.since > latest;
    let since = if reset { 0 } else { cursor.since };

    let mut classes = sqlx::query_as!(
        ClassChange,
        "select id, name, is_active, version from classes
         where version > $1 and id = any($2) order by version limit $3",
        since,
        &class_ids,
        limit
    )
    .fetch_all(&mut *tx)
    .await?;
    let mut students = sqlx::query_as!(
        StudentChange,
        r#"select id as "id!", code as "code!", full_name as "full_name!",
            class_id as "class_id!", removed as "removed!", version as "version!"
         from (
            select id, code, full_name, class_id, deleted_at is not null as removed, version
            from students
            where version > $1 and class_id = any($2) and ($1 > 0 or deleted_at is null)
            union all
            select s.id, '', '', d.class_id, true, d.version
            from student_departures d join students s on s.id = d.student_id
            where d.version > $1 and $1 > 0 and d.class_id = any($2)
                and s.class_id <> all($2)
         ) changes order by version limit $3"#,
        since,
        &class_ids,
        limit
    )
    .fetch_all(&mut *tx)
    .await?;
    let sealed = sqlx::query!(
        "select f.id, f.student_id, f.model, f.sealed_embedding, f.version
         from face_templates f join students s on s.id = f.student_id
         where f.version > $1 and s.class_id = any($2)
            and ($1 > 0 or f.sealed_embedding is not null)
         order by f.version limit $3",
        since,
        &class_ids,
        limit
    )
    .fetch_all(&mut *tx)
    .await?;
    let mut attendance = sqlx::query_as!(
        AttendanceChange,
        "select a.student_id, a.date, a.status, a.method, a.similarity, a.captured_at, a.version
         from attendance a join students s on s.id = a.student_id
         where a.version > $1 and s.class_id = any($2) and s.deleted_at is null
            and a.date >= current_date - $4::int
         order by a.version limit $3",
        since,
        &class_ids,
        limit,
        HISTORY_DAYS
    )
    .fetch_all(&mut *tx)
    .await?;
    tx.commit().await?;

    let mut templates = sealed
        .into_iter()
        .map(|row| {
            let embedding = row
                .sealed_embedding
                .map(|sealed| {
                    crypto::open(&state.config.template_key, row.id, row.student_id, &sealed)
                        .map(|plain| STANDARD.encode(plain))
                })
                .transpose()?;
            Ok(TemplateChange {
                id: row.id,
                student_id: row.student_id,
                model: row.model,
                embedding,
                version: row.version,
            })
        })
        .collect::<anyhow::Result<Vec<_>>>()?;

    let page = usize::try_from(limit).unwrap_or(1);
    let cut = [
        page_end(&classes, page),
        page_end(&students, page),
        page_end(&templates, page),
        page_end(&attendance, page),
    ]
    .into_iter()
    .flatten()
    .min();
    if let Some(cut) = cut {
        classes.retain(|r| r.version <= cut);
        students.retain(|r| r.version <= cut);
        templates.retain(|r| r.version <= cut);
        attendance.retain(|r| r.version <= cut);
    }
    let next = cut.unwrap_or_else(|| {
        [
            since,
            newest(&classes),
            newest(&students),
            newest(&templates),
            newest(&attendance),
        ]
        .into_iter()
        .max()
        .unwrap_or(since)
    });
    Ok(Json(Changes {
        reset,
        scope,
        cursor: next,
        has_more: cut.is_some(),
        classes,
        students,
        templates,
        attendance,
    }))
}
