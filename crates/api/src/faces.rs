use axum::Json;
use axum::extract::State;
use axum::http::StatusCode;
use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use serde::Deserialize;
use sqlx::PgConnection;
use uuid::Uuid;

use crate::auth::CurrentUser;
use crate::error::{ApiError, ApiResult, Body, Id};
use crate::students::{self, Student};
use crate::{AppState, crypto, db};

const MODEL: &str = "sface-2021dec";
const DIMENSIONS: usize = 128;
const MIN_TEMPLATES: usize = 3;
const MAX_TEMPLATES: usize = 10;
const MIN_SELF_SIMILARITY: f32 = 0.4;

#[derive(Deserialize)]
pub(crate) struct Enrollment {
    consent_guardian: String,
    model: String,
    embeddings: Vec<String>,
}

fn decode(encoded: &str) -> ApiResult<Vec<f32>> {
    let raw = STANDARD
        .decode(encoded)
        .map_err(|_| ApiError::invalid("embedding is not base64"))?;
    if raw.len() != DIMENSIONS * 4 {
        return Err(ApiError::invalid(format!(
            "embedding must hold {DIMENSIONS} floats"
        )));
    }
    let values: Vec<f32> = raw
        .as_chunks::<4>()
        .0
        .iter()
        .map(|bytes| f32::from_le_bytes(*bytes))
        .collect();
    let norm = values.iter().map(|v| v * v).sum::<f32>().sqrt();
    if !norm.is_finite() || (norm - 1.0).abs() > 0.01 {
        return Err(ApiError::invalid("embedding is not normalized"));
    }
    Ok(values)
}

pub(crate) async fn enroll(
    State(state): State<AppState>,
    user: CurrentUser,
    Id(id): Id<Uuid>,
    Body(input): Body<Enrollment>,
) -> ApiResult<Json<Student>> {
    let guardian = db::required(&input.consent_guardian, "consent_guardian", 200)?;
    if input.model != MODEL {
        return Err(ApiError::invalid(format!("model must be {MODEL}")));
    }
    if !(MIN_TEMPLATES..=MAX_TEMPLATES).contains(&input.embeddings.len()) {
        return Err(ApiError::invalid(format!(
            "provide {MIN_TEMPLATES} to {MAX_TEMPLATES} embeddings"
        )));
    }
    let embeddings = input
        .embeddings
        .iter()
        .map(|e| decode(e))
        .collect::<ApiResult<Vec<_>>>()?;
    for (i, a) in embeddings.iter().enumerate() {
        for b in &embeddings[i + 1..] {
            let similarity: f32 = a.iter().zip(b).map(|(a, b)| a * b).sum();
            if similarity < MIN_SELF_SIMILARITY {
                return Err(ApiError::invalid(
                    "the captures do not look like the same person",
                ));
            }
        }
    }

    let mut tx = db::begin_write(&state.pool).await?;
    students::load(&mut tx, &user, id).await?;
    erase_templates(&mut tx, id).await?;
    for values in &embeddings {
        let template_id = Uuid::now_v7();
        let plain: Vec<u8> = values.iter().flat_map(|v| v.to_le_bytes()).collect();
        let sealed = crypto::seal(&state.config.template_key, template_id, id, &plain)?;
        sqlx::query!(
            "insert into face_templates (id, student_id, model, sealed_embedding)
             values ($1, $2, $3, $4)",
            template_id,
            id,
            MODEL,
            sealed
        )
        .execute(&mut *tx)
        .await?;
    }
    sqlx::query!(
        "update students set consent_guardian = $2, consent_at = now(), consent_recorded_by = $3
         where id = $1",
        id,
        guardian,
        user.id
    )
    .execute(&mut *tx)
    .await?;
    db::audit(&mut tx, user.id, "face.enrolled", id).await?;
    let student = students::load(&mut tx, &user, id).await?;
    tx.commit().await?;
    Ok(Json(student))
}

pub(crate) async fn erase_templates(
    connection: &mut PgConnection,
    student_id: Uuid,
) -> ApiResult<()> {
    sqlx::query!(
        "update face_templates set sealed_embedding = null
         where student_id = $1 and sealed_embedding is not null",
        student_id
    )
    .execute(connection)
    .await?;
    Ok(())
}

pub(crate) async fn erase(
    State(state): State<AppState>,
    user: CurrentUser,
    Id(id): Id<Uuid>,
) -> ApiResult<StatusCode> {
    let mut tx = db::begin_write(&state.pool).await?;
    students::load(&mut tx, &user, id).await?;
    erase_templates(&mut tx, id).await?;
    sqlx::query!(
        "update students set consent_guardian = null, consent_at = null, consent_recorded_by = null
         where id = $1",
        id
    )
    .execute(&mut *tx)
    .await?;
    db::audit(&mut tx, user.id, "face.erased", id).await?;
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}
