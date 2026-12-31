use axum::Json;
use axum::extract::State;
use chrono::{DateTime, Duration, NaiveDate, Utc};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::auth::CurrentUser;
use crate::classes::require_access;
use crate::error::{ApiError, ApiResult, Body, Params};
use crate::{AppState, db};

const MAX_BATCH: usize = 500;
const MAX_AGE_DAYS: i64 = 45;
const MAX_REPORT_DAYS: i64 = 366;

#[derive(Deserialize)]
pub(crate) struct Batch {
    device_id: String,
    records: Vec<Record>,
}

#[derive(Deserialize)]
pub(crate) struct Record {
    student_id: Uuid,
    date: NaiveDate,
    status: String,
    method: String,
    similarity: Option<f32>,
    captured_at: DateTime<Utc>,
}

#[derive(Serialize)]
pub(crate) struct Outcome {
    student_id: Uuid,
    date: NaiveDate,
    outcome: &'static str,
}

impl Record {
    fn is_valid(&self) -> bool {
        let today = Utc::now().date_naive();
        matches!(
            self.status.as_str(),
            "present" | "late" | "absent" | "excused"
        ) && matches!(self.method.as_str(), "face" | "manual")
            && self.similarity.is_none_or(|s| (-1.0..=1.0).contains(&s))
            && self.date <= today + Duration::days(1)
            && self.date >= today - Duration::days(MAX_AGE_DAYS)
    }
}

pub(crate) async fn submit(
    State(state): State<AppState>,
    user: CurrentUser,
    Body(batch): Body<Batch>,
) -> ApiResult<Json<Vec<Outcome>>> {
    let device_id = db::required(&batch.device_id, "device_id", 100)?;
    if batch.records.len() > MAX_BATCH {
        return Err(ApiError::invalid(format!(
            "a batch holds at most {MAX_BATCH} records"
        )));
    }
    let mut tx = db::begin_write(&state.pool).await?;
    let mut outcomes = Vec::with_capacity(batch.records.len());
    for record in batch.records {
        let class_id = sqlx::query_scalar!(
            "select class_id from students s
             where s.id = $1 and s.deleted_at is null and ($2 or s.class_id in (
                select class_id from class_teachers where user_id = $3))",
            record.student_id,
            user.is_admin(),
            user.id
        )
        .fetch_optional(&mut *tx)
        .await?;
        let outcome = match class_id {
            Some(class_id) if record.is_valid() => {
                let changed = sqlx::query!(
                    "insert into attendance as a (student_id, date, class_id, status, method,
                        similarity, captured_at, recorded_by, device_id)
                     values ($1, $2, $3, $4, $5, $6, least($7, now()), $8, $9)
                     on conflict (student_id, date) do update set
                        class_id = excluded.class_id, status = excluded.status,
                        method = excluded.method, similarity = excluded.similarity,
                        captured_at = excluded.captured_at, recorded_by = excluded.recorded_by,
                        device_id = excluded.device_id
                     where excluded.captured_at > a.captured_at",
                    record.student_id,
                    record.date,
                    class_id,
                    record.status,
                    record.method,
                    record.similarity,
                    record.captured_at,
                    user.id,
                    device_id
                )
                .execute(&mut *tx)
                .await?
                .rows_affected();
                if changed == 1 {
                    "applied"
                } else {
                    "superseded"
                }
            }
            _ => "rejected",
        };
        outcomes.push(Outcome {
            student_id: record.student_id,
            date: record.date,
            outcome,
        });
    }
    tx.commit().await?;
    Ok(Json(outcomes))
}

#[derive(Deserialize)]
pub(crate) struct ReportQuery {
    class_id: Uuid,
    from: NaiveDate,
    to: NaiveDate,
}

#[derive(Serialize)]
pub(crate) struct ReportRow {
    student_id: Uuid,
    code: String,
    full_name: String,
    present: i64,
    late: i64,
    absent: i64,
    excused: i64,
}

#[derive(Serialize)]
pub(crate) struct Report {
    days: i64,
    students: Vec<ReportRow>,
}

pub(crate) async fn report(
    State(state): State<AppState>,
    user: CurrentUser,
    Params(query): Params<ReportQuery>,
) -> ApiResult<Json<Report>> {
    let span = (query.to - query.from).num_days();
    if !(0..=MAX_REPORT_DAYS).contains(&span) {
        return Err(ApiError::invalid("report range must be 0 to 366 days"));
    }
    let mut connection = state.pool.acquire().await?;
    require_access(&mut connection, &user, query.class_id).await?;
    let days = sqlx::query_scalar!(
        r#"select count(distinct date) as "days!" from attendance
           where class_id = $1 and date between $2 and $3"#,
        query.class_id,
        query.from,
        query.to
    )
    .fetch_one(&mut *connection)
    .await?;
    let students = sqlx::query_as!(
        ReportRow,
        r#"select s.id as student_id, s.code, s.full_name,
            count(*) filter (where a.status = 'present') as "present!",
            count(*) filter (where a.status = 'late') as "late!",
            count(*) filter (where a.status = 'absent') as "absent!",
            count(*) filter (where a.status = 'excused') as "excused!"
         from students s
         left join attendance a on a.student_id = s.id and a.class_id = $1
            and a.date between $2 and $3
         where s.class_id = $1 and s.deleted_at is null
         group by s.id order by s.code"#,
        query.class_id,
        query.from,
        query.to
    )
    .fetch_all(&mut *connection)
    .await?;
    Ok(Json(Report { days, students }))
}
