use sqlx::{PgConnection, PgPool, Postgres, Transaction};
use uuid::Uuid;

use crate::error::{ApiError, ApiResult};

pub(crate) async fn begin_write(pool: &PgPool) -> ApiResult<Transaction<'static, Postgres>> {
    let mut tx = pool.begin().await?;
    sqlx::query("select pg_advisory_xact_lock(7264001)")
        .execute(&mut *tx)
        .await?;
    Ok(tx)
}

pub(crate) async fn audit(
    tx: &mut PgConnection,
    actor: Uuid,
    action: &str,
    entity: Uuid,
) -> ApiResult<()> {
    sqlx::query!(
        "insert into audit_log (actor_id, action, entity_id) values ($1, $2, $3)",
        actor,
        action,
        entity
    )
    .execute(tx)
    .await?;
    Ok(())
}

pub(crate) fn required(value: &str, field: &str, max: usize) -> ApiResult<String> {
    let value = value.trim();
    if value.is_empty() || value.chars().count() > max || value.contains('\0') {
        return Err(ApiError::invalid(format!(
            "{field} must have 1 to {max} characters"
        )));
    }
    Ok(value.to_owned())
}

pub(crate) fn optional(
    value: Option<String>,
    field: &str,
    max: usize,
) -> ApiResult<Option<String>> {
    match value.as_deref().map(str::trim) {
        None | Some("") => Ok(None),
        Some(value) => required(value, field, max).map(Some),
    }
}
