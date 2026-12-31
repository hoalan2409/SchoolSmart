mod attendance;
mod auth;
mod classes;
mod config;
mod crypto;
mod db;
mod error;
mod faces;
mod limiter;
mod students;
mod sync;
mod users;

use std::sync::Arc;
use std::time::Duration;

use axum::extract::State;
use axum::http::StatusCode;
use axum::routing::{get, post, put};
use axum::{Router, middleware};
use sqlx::PgPool;
use tokio::sync::Semaphore;
use tower_http::catch_panic::CatchPanicLayer;
use tower_http::limit::RequestBodyLimitLayer;
use tower_http::timeout::TimeoutLayer;
use tower_http::trace::TraceLayer;

pub use config::Config;
pub use error::ApiError;
pub use users::create_admin;

pub static MIGRATOR: sqlx::migrate::Migrator = sqlx::migrate!();

const MAX_BODY_BYTES: usize = 1024 * 1024;

#[derive(Clone)]
pub struct AppState {
    pub(crate) pool: PgPool,
    pub(crate) config: Arc<Config>,
    pub(crate) limiter: Arc<limiter::LoginLimiter>,
    pub(crate) hashing: Arc<Semaphore>,
}

impl AppState {
    pub fn new(pool: PgPool, config: Config) -> Self {
        let workers = std::thread::available_parallelism().map_or(2, usize::from);
        Self {
            pool,
            config: Arc::new(config),
            limiter: Arc::default(),
            hashing: Arc::new(Semaphore::new(workers.div_ceil(2))),
        }
    }
}

pub fn router(state: AppState) -> Router {
    let private = Router::new()
        .route("/auth/me", get(auth::me))
        .route("/auth/password", put(auth::change_password))
        .route("/users", get(users::list).post(users::create))
        .route("/users/{id}", axum::routing::patch(users::update))
        .route("/classes", get(classes::list).post(classes::create))
        .route("/classes/{id}", axum::routing::patch(classes::update))
        .route(
            "/classes/{id}/teachers",
            get(classes::teachers).put(classes::set_teachers),
        )
        .route("/students", get(students::list).post(students::create))
        .route(
            "/students/{id}",
            get(students::get)
                .put(students::update)
                .delete(students::delete),
        )
        .route(
            "/students/{id}/faces",
            put(faces::enroll).delete(faces::erase),
        )
        .route("/attendance/batch", post(attendance::submit))
        .route("/attendance/report", get(attendance::report))
        .route("/sync", get(sync::pull))
        .route_layer(middleware::from_fn_with_state(
            state.clone(),
            auth::authenticate,
        ));

    let api = Router::new()
        .route("/auth/login", post(auth::login))
        .route("/auth/refresh", post(auth::refresh))
        .route("/auth/logout", post(auth::logout))
        .merge(private);

    Router::new()
        .nest("/api/v1", api)
        .route("/health", get(|| async { StatusCode::NO_CONTENT }))
        .route("/ready", get(ready))
        .fallback(|| async { ApiError::NotFound })
        .layer(RequestBodyLimitLayer::new(MAX_BODY_BYTES))
        .layer(TimeoutLayer::with_status_code(
            StatusCode::GATEWAY_TIMEOUT,
            Duration::from_secs(30),
        ))
        .layer(CatchPanicLayer::new())
        .layer(TraceLayer::new_for_http())
        .with_state(state)
}

async fn ready(State(state): State<AppState>) -> Result<StatusCode, ApiError> {
    sqlx::query!("select 1 as ok")
        .fetch_one(&state.pool)
        .await?;
    Ok(StatusCode::NO_CONTENT)
}
