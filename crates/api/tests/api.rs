use axum::Router;
use axum::body::Body;
use axum::http::{Method, Request, StatusCode, header};
use base64::Engine;
use base64::engine::general_purpose::STANDARD;
use chrono::{Duration, Utc};
use http_body_util::BodyExt;
use schoolsmart_api::{AppState, Config, create_admin, router};
use serde_json::{Value, json};
use sqlx::PgPool;
use tower::ServiceExt;

const PASSWORD: &str = "correct-horse-battery";

struct Client {
    app: Router,
    token: String,
}

impl Client {
    async fn send(&self, method: Method, path: &str, body: Option<Value>) -> (StatusCode, Value) {
        let mut request = Request::builder()
            .method(method)
            .uri(format!("/api/v1{path}"))
            .header(header::CONTENT_TYPE, "application/json");
        if !self.token.is_empty() {
            request = request.header(header::AUTHORIZATION, format!("Bearer {}", self.token));
        }
        let body = body.map_or_else(Body::empty, |b| Body::from(b.to_string()));
        let response = self
            .app
            .clone()
            .oneshot(request.body(body).unwrap())
            .await
            .unwrap();
        let status = response.status();
        let bytes = response.into_body().collect().await.unwrap().to_bytes();
        (
            status,
            serde_json::from_slice(&bytes).unwrap_or(Value::Null),
        )
    }

    async fn get(&self, path: &str) -> (StatusCode, Value) {
        self.send(Method::GET, path, None).await
    }

    async fn post(&self, path: &str, body: Value) -> (StatusCode, Value) {
        self.send(Method::POST, path, Some(body)).await
    }

    async fn put(&self, path: &str, body: Value) -> (StatusCode, Value) {
        self.send(Method::PUT, path, Some(body)).await
    }

    async fn patch(&self, path: &str, body: Value) -> (StatusCode, Value) {
        self.send(Method::PATCH, path, Some(body)).await
    }

    async fn delete(&self, path: &str) -> (StatusCode, Value) {
        self.send(Method::DELETE, path, None).await
    }

    async fn login(&self, username: &str) -> (Self, String) {
        let (status, body) = self
            .post(
                "/auth/login",
                json!({ "username": username, "password": PASSWORD }),
            )
            .await;
        assert_eq!(status, StatusCode::OK, "{body}");
        let client = Self {
            app: self.app.clone(),
            token: text(&body["access_token"]),
        };
        (client, text(&body["refresh_token"]))
    }
}

fn text(value: &Value) -> String {
    value.as_str().expect("string").to_owned()
}

struct World {
    anonymous: Client,
    admin: Client,
    teacher: Client,
    teacher_id: String,
    class_a: String,
    class_b: String,
}

impl World {
    async fn new(pool: &PgPool) -> Self {
        let key = STANDARD.encode([9; 32]);
        let app = router(AppState::new(
            pool.clone(),
            Config::new(&key, &key).unwrap(),
        ));
        let anonymous = Client {
            app,
            token: String::new(),
        };
        create_admin(pool, "admin", "Admin", PASSWORD)
            .await
            .unwrap();
        let (admin, _) = anonymous.login("admin").await;
        let (status, teacher) = admin
            .post(
                "/users",
                json!({ "username": "Teacher1", "full_name": "T", "password": PASSWORD, "role": "teacher" }),
            )
            .await;
        assert_eq!(status, StatusCode::CREATED, "{teacher}");
        let teacher_id = text(&teacher["id"]);
        let class_a = text(&admin.post("/classes", json!({ "name": "10A" })).await.1["id"]);
        let class_b = text(&admin.post("/classes", json!({ "name": "10B" })).await.1["id"]);
        let (status, _) = admin
            .put(
                &format!("/classes/{class_a}/teachers"),
                json!({ "user_ids": [teacher_id] }),
            )
            .await;
        assert_eq!(status, StatusCode::NO_CONTENT);
        let (teacher, _) = anonymous.login("teacher1").await;
        Self {
            anonymous,
            admin,
            teacher,
            teacher_id,
            class_a,
            class_b,
        }
    }

    async fn student(&self, class_id: &str, name: &str) -> String {
        let (status, body) = self
            .admin
            .post(
                "/students",
                json!({ "full_name": name, "class_id": class_id }),
            )
            .await;
        assert_eq!(status, StatusCode::CREATED, "{body}");
        text(&body["id"])
    }
}

fn embedding(axis: usize, wobble: f32) -> String {
    let mut values = vec![0f32; 128];
    values[axis] = 1.0;
    values[axis + 1] = wobble;
    let norm = values.iter().map(|v| v * v).sum::<f32>().sqrt();
    STANDARD.encode(
        values
            .iter()
            .flat_map(|v| (v / norm).to_le_bytes())
            .collect::<Vec<_>>(),
    )
}

fn enrollment(axis: usize) -> Value {
    json!({
        "consent_guardian": "Parent",
        "model": "sface-2021dec",
        "embeddings": [embedding(axis, 0.0), embedding(axis, 0.1), embedding(axis, 0.2)],
    })
}

fn record(student: &str, status: &str, minutes_ago: i64) -> Value {
    let now = Utc::now();
    json!({
        "student_id": student,
        "date": now.date_naive(),
        "status": status,
        "method": "manual",
        "captured_at": now - Duration::minutes(minutes_ago),
    })
}

#[sqlx::test]
async fn every_private_route_needs_a_session(pool: PgPool) {
    let w = World::new(&pool).await;
    let id = &w.class_a;
    let routes = [
        (Method::GET, "/auth/me".to_owned()),
        (Method::PUT, "/auth/password".to_owned()),
        (Method::GET, "/users".to_owned()),
        (Method::POST, "/users".to_owned()),
        (Method::PATCH, format!("/users/{id}")),
        (Method::GET, "/classes".to_owned()),
        (Method::POST, "/classes".to_owned()),
        (Method::PATCH, format!("/classes/{id}")),
        (Method::GET, format!("/classes/{id}/teachers")),
        (Method::PUT, format!("/classes/{id}/teachers")),
        (Method::GET, "/students".to_owned()),
        (Method::POST, "/students".to_owned()),
        (Method::GET, format!("/students/{id}")),
        (Method::PUT, format!("/students/{id}")),
        (Method::DELETE, format!("/students/{id}")),
        (Method::PUT, format!("/students/{id}/faces")),
        (Method::DELETE, format!("/students/{id}/faces")),
        (Method::POST, "/attendance/batch".to_owned()),
        (Method::GET, "/attendance/report".to_owned()),
        (Method::GET, "/sync".to_owned()),
    ];
    for (method, path) in routes {
        let (status, _) = w
            .anonymous
            .send(method.clone(), &path, Some(json!({})))
            .await;
        assert_eq!(status, StatusCode::UNAUTHORIZED, "{method} {path}");
    }
    let forged = Client {
        app: w.anonymous.app.clone(),
        token: "eyJhbGciOiJub25lIn0.eyJzdWIiOiJ4In0.".into(),
    };
    assert_eq!(forged.get("/auth/me").await.0, StatusCode::UNAUTHORIZED);
}

#[sqlx::test]
async fn teachers_cannot_administer(pool: PgPool) {
    let w = World::new(&pool).await;
    let user =
        json!({ "username": "evil", "full_name": "E", "password": PASSWORD, "role": "admin" });
    for (status, _) in [
        w.teacher.post("/users", user).await,
        w.teacher.get("/users").await,
        w.teacher.post("/classes", json!({ "name": "X" })).await,
        w.teacher
            .patch(
                &format!("/users/{}", w.teacher_id),
                json!({ "role": "admin" }),
            )
            .await,
        w.teacher
            .put(
                &format!("/classes/{}/teachers", w.class_b),
                json!({ "user_ids": [w.teacher_id] }),
            )
            .await,
    ] {
        assert_eq!(status, StatusCode::FORBIDDEN);
    }
}

#[sqlx::test]
async fn login_failures_are_uniform_and_limited(pool: PgPool) {
    let w = World::new(&pool).await;
    let attempt = |name: &'static str| {
        w.anonymous.post(
            "/auth/login",
            json!({ "username": name, "password": "wrong-password" }),
        )
    };
    let known = attempt("admin").await;
    let unknown = attempt("nobody").await;
    assert_eq!(known.0, StatusCode::UNAUTHORIZED);
    assert_eq!(known, unknown);
    for _ in 0..9 {
        attempt("admin").await;
    }
    assert_eq!(attempt("admin").await.0, StatusCode::TOO_MANY_REQUESTS);
    w.anonymous.login("teacher1").await;
}

#[sqlx::test]
async fn refresh_rotates_and_detects_reuse(pool: PgPool) {
    let w = World::new(&pool).await;
    let (_, first) = w.anonymous.login("teacher1").await;
    let refresh = |token: String| {
        w.anonymous
            .post("/auth/refresh", json!({ "refresh_token": token }))
    };
    let (status, body) = refresh(first.clone()).await;
    assert_eq!(status, StatusCode::OK);
    let second = text(&body["refresh_token"]);
    assert_ne!(first, second);
    assert_eq!(refresh(first.clone()).await.0, StatusCode::OK);

    sqlx::query("update refresh_tokens set used_at = now() - interval '5 minutes' where used_at is not null")
        .execute(&pool)
        .await
        .unwrap();
    assert_eq!(refresh(first).await.0, StatusCode::UNAUTHORIZED);
    assert_eq!(refresh(second).await.0, StatusCode::UNAUTHORIZED);
}

#[sqlx::test]
async fn deactivation_and_logout_end_sessions(pool: PgPool) {
    let w = World::new(&pool).await;
    let (_, token) = w.anonymous.login("teacher1").await;
    let body = json!({ "refresh_token": token });
    assert_eq!(
        w.anonymous.post("/auth/logout", body.clone()).await.0,
        StatusCode::NO_CONTENT
    );
    assert_eq!(
        w.anonymous.post("/auth/refresh", body).await.0,
        StatusCode::UNAUTHORIZED
    );
    let path = format!("/users/{}", w.teacher_id);
    assert_eq!(
        w.admin.patch(&path, json!({ "is_active": false })).await.0,
        StatusCode::OK
    );
    assert_eq!(w.teacher.get("/auth/me").await.0, StatusCode::UNAUTHORIZED);
}

#[sqlx::test]
async fn password_change_replaces_sessions(pool: PgPool) {
    let w = World::new(&pool).await;
    let (_, old) = w.anonymous.login("teacher1").await;
    let change = |current: &str, new: &str| {
        w.teacher.put(
            "/auth/password",
            json!({ "current_password": current, "new_password": new }),
        )
    };
    assert_eq!(
        change("nope", "a-new-long-password").await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        change(PASSWORD, "short").await.0,
        StatusCode::UNPROCESSABLE_ENTITY
    );
    assert_eq!(
        change(PASSWORD, "a-new-long-password").await.0,
        StatusCode::OK
    );
    let (status, _) = w
        .anonymous
        .post("/auth/refresh", json!({ "refresh_token": old }))
        .await;
    assert_eq!(status, StatusCode::UNAUTHORIZED);
}

#[sqlx::test]
async fn admins_cannot_lock_themselves_out(pool: PgPool) {
    let w = World::new(&pool).await;
    let id = text(&w.admin.get("/auth/me").await.1["id"]);
    for body in [json!({ "is_active": false }), json!({ "role": "teacher" })] {
        assert_eq!(
            w.admin.patch(&format!("/users/{id}"), body).await.0,
            StatusCode::CONFLICT
        );
    }
}

#[sqlx::test]
async fn teachers_only_see_their_classes(pool: PgPool) {
    let w = World::new(&pool).await;
    let own = w.student(&w.class_a, "An").await;
    let other = w.student(&w.class_b, "Binh").await;
    let (_, list) = w.teacher.get("/students").await;
    assert_eq!(list.as_array().unwrap().len(), 1);
    assert_eq!(
        w.teacher.get("/classes").await.1.as_array().unwrap().len(),
        1
    );
    assert_eq!(
        w.teacher.get(&format!("/students/{own}")).await.0,
        StatusCode::OK
    );
    let path = format!("/students/{other}");
    let input = json!({ "full_name": "X", "class_id": w.class_a });
    assert_eq!(w.teacher.get(&path).await.0, StatusCode::NOT_FOUND);
    assert_eq!(w.teacher.put(&path, input).await.0, StatusCode::NOT_FOUND);
    assert_eq!(w.teacher.delete(&path).await.0, StatusCode::NOT_FOUND);
    assert_eq!(
        w.teacher
            .put(&format!("{path}/faces"), enrollment(0))
            .await
            .0,
        StatusCode::NOT_FOUND
    );
    let (_, outcomes) = w
        .teacher
        .post(
            "/attendance/batch",
            json!({ "device_id": "d", "records": [record(&other, "present", 1)] }),
        )
        .await;
    assert_eq!(outcomes[0]["outcome"], "rejected");
    let today = Utc::now().date_naive();
    let report = format!(
        "/attendance/report?class_id={}&from={today}&to={today}",
        w.class_b
    );
    assert_eq!(w.teacher.get(&report).await.0, StatusCode::NOT_FOUND);
}

#[sqlx::test]
async fn students_get_unique_codes_under_concurrency(pool: PgPool) {
    let w = World::new(&pool).await;
    let ids = tokio::join!(
        w.student(&w.class_a, "1"),
        w.student(&w.class_a, "2"),
        w.student(&w.class_a, "3"),
        w.student(&w.class_a, "4"),
    );
    let mut codes = Vec::new();
    for id in [ids.0, ids.1, ids.2, ids.3] {
        codes.push(text(
            &w.admin.get(&format!("/students/{id}")).await.1["code"],
        ));
    }
    codes.sort();
    assert_eq!(codes, ["10A-001", "10A-002", "10A-003", "10A-004"]);
}

#[sqlx::test]
async fn student_input_is_validated(pool: PgPool) {
    let w = World::new(&pool).await;
    for extra in [
        json!({ "full_name": "  " }),
        json!({ "email": "nope" }),
        json!({ "date_of_birth": "2999-01-01" }),
        json!({ "phone": "1".repeat(40) }),
    ] {
        let mut body = json!({ "full_name": "A", "class_id": w.class_a });
        body.as_object_mut()
            .unwrap()
            .extend(extra.as_object().unwrap().clone());
        let (status, _) = w.admin.post("/students", body.clone()).await;
        assert_eq!(status, StatusCode::UNPROCESSABLE_ENTITY, "{body}");
    }
}

#[sqlx::test]
async fn enrollment_is_validated_encrypted_and_erasable(pool: PgPool) {
    let w = World::new(&pool).await;
    let id = w.student(&w.class_a, "An").await;
    let path = format!("/students/{id}/faces");
    let mut no_consent = enrollment(0);
    no_consent["consent_guardian"] = json!("");
    let mut mixed = enrollment(0);
    mixed["embeddings"][2] = json!(embedding(50, 0.0));
    let mut few = enrollment(0);
    few["embeddings"] = json!([embedding(0, 0.0)]);
    let mut other_model = enrollment(0);
    other_model["model"] = json!("other");
    let mut raw = enrollment(0);
    raw["embeddings"][0] = json!(STANDARD.encode([0u8; 512]));
    for body in [no_consent, mixed, few, other_model, raw] {
        assert_eq!(
            w.teacher.put(&path, body).await.0,
            StatusCode::UNPROCESSABLE_ENTITY
        );
    }
    for _ in 0..2 {
        let (status, body) = w.teacher.put(&path, enrollment(0)).await;
        assert_eq!(status, StatusCode::OK, "{body}");
        assert_eq!(body["face_count"], 3);
    }
    let plain = STANDARD.decode(embedding(0, 0.0)).unwrap();
    let sealed: Vec<Vec<u8>> = sqlx::query_scalar(
        "select sealed_embedding from face_templates where sealed_embedding is not null",
    )
    .fetch_all(&pool)
    .await
    .unwrap();
    assert_eq!(sealed.len(), 3);
    assert!(
        sealed
            .iter()
            .all(|s| !s.windows(16).any(|w| w == &plain[..16]))
    );

    assert_eq!(w.teacher.delete(&path).await.0, StatusCode::NO_CONTENT);
    let left: i64 = sqlx::query_scalar(
        "select count(*) from face_templates where sealed_embedding is not null",
    )
    .fetch_one(&pool)
    .await
    .unwrap();
    assert_eq!(left, 0);
    let (_, student) = w.teacher.get(&format!("/students/{id}")).await;
    assert_eq!(student["consent_at"], Value::Null);
}

#[sqlx::test]
async fn attendance_is_idempotent_and_latest_wins(pool: PgPool) {
    let w = World::new(&pool).await;
    let id = w.student(&w.class_a, "An").await;
    let submit = |r: Value| {
        w.teacher.post(
            "/attendance/batch",
            json!({ "device_id": "phone", "records": [r] }),
        )
    };
    let late = record(&id, "late", 5);
    assert_eq!(submit(late.clone()).await.1[0]["outcome"], "applied");
    assert_eq!(submit(late).await.1[0]["outcome"], "superseded");
    assert_eq!(
        submit(record(&id, "absent", 60)).await.1[0]["outcome"],
        "superseded"
    );
    assert_eq!(
        submit(record(&id, "excused", 1)).await.1[0]["outcome"],
        "applied"
    );
    let mut future = record(&id, "present", -600);
    assert_eq!(submit(future.clone()).await.1[0]["outcome"], "applied");
    let ahead: bool = sqlx::query_scalar("select captured_at > now() from attendance")
        .fetch_one(&pool)
        .await
        .unwrap();
    assert!(!ahead);
    future["date"] = json!("2020-01-01");
    assert_eq!(submit(future).await.1[0]["outcome"], "rejected");
    assert_eq!(
        submit(record(&id, "asleep", 0)).await.1[0]["outcome"],
        "rejected"
    );

    let today = Utc::now().date_naive();
    let path = format!(
        "/attendance/report?class_id={}&from={today}&to={today}",
        w.class_a
    );
    let (status, report) = w.teacher.get(&path).await;
    assert_eq!(status, StatusCode::OK);
    assert_eq!(report["days"], 1);
    assert_eq!(report["students"][0]["present"], 1);
}

async fn pull_all(client: &Client, since: i64, scope: &str, limit: i64) -> (Value, usize) {
    let scope = scope.replace('+', "%2B").replace('/', "%2F");
    let mut total = json!({ "classes": [], "students": [], "templates": [], "attendance": [] });
    let mut cursor = since;
    let mut scope = scope;
    let mut pages = 0;
    loop {
        let (status, page) = client
            .get(&format!("/sync?since={cursor}&scope={scope}&limit={limit}"))
            .await;
        assert_eq!(status, StatusCode::OK, "{page}");
        if pages == 0 {
            total["reset"] = page["reset"].clone();
        }
        for key in ["classes", "students", "templates", "attendance"] {
            let rows = page[key].as_array().unwrap().clone();
            total[key].as_array_mut().unwrap().extend(rows);
        }
        cursor = page["cursor"].as_i64().unwrap();
        total["scope"] = page["scope"].clone();
        total["cursor"] = page["cursor"].clone();
        scope = text(&page["scope"]).replace('+', "%2B").replace('/', "%2F");
        pages += 1;
        assert!(pages < 100);
        if page["has_more"] == false {
            return (total, pages);
        }
    }
}

fn count(changes: &Value, key: &str) -> usize {
    changes[key].as_array().unwrap().len()
}

#[sqlx::test]
async fn sync_pages_without_gaps_or_duplicates(pool: PgPool) {
    let w = World::new(&pool).await;
    for n in 0..7 {
        let id = w.student(&w.class_a, &format!("S{n}")).await;
        w.teacher
            .put(&format!("/students/{id}/faces"), enrollment(n * 2))
            .await;
        w.teacher
            .post(
                "/attendance/batch",
                json!({ "device_id": "d", "records": [record(&id, "present", 1)] }),
            )
            .await;
    }
    w.student(&w.class_b, "Hidden").await;
    let (full, _) = pull_all(&w.teacher, 0, "", 500).await;
    assert_eq!(full["reset"], true);
    assert_eq!(count(&full, "students"), 7);
    assert_eq!(count(&full, "templates"), 21);
    assert_eq!(count(&full, "attendance"), 7);
    assert_eq!(full["templates"][0]["embedding"], embedding(0, 0.0));
    let (paged, pages) = pull_all(&w.teacher, 0, "", 2).await;
    assert!(pages > 5);
    for key in ["classes", "students", "templates", "attendance"] {
        assert_eq!(paged[key], full[key], "{key}");
    }
    let since = full["cursor"].as_i64().unwrap();
    let (idle, _) = pull_all(&w.teacher, since, &text(&full["scope"]), 500).await;
    assert_eq!(idle["reset"], false);
    assert_eq!(count(&idle, "students") + count(&idle, "attendance"), 0);
}

#[sqlx::test]
async fn sync_propagates_removals_and_moves(pool: PgPool) {
    let w = World::new(&pool).await;
    let deleted = w.student(&w.class_a, "Deleted").await;
    let moved = w.student(&w.class_a, "Moved").await;
    let arriving = w.student(&w.class_b, "Arriving").await;
    for (n, id) in [&deleted, &moved, &arriving].into_iter().enumerate() {
        w.admin
            .put(&format!("/students/{id}/faces"), enrollment(n * 10))
            .await;
    }
    let (start, _) = pull_all(&w.teacher, 0, "", 500).await;
    w.admin.delete(&format!("/students/{deleted}")).await;
    for (id, class) in [(&moved, &w.class_b), (&arriving, &w.class_a)] {
        let (status, _) = w
            .admin
            .put(
                &format!("/students/{id}"),
                json!({ "full_name": "Changed", "class_id": class }),
            )
            .await;
        assert_eq!(status, StatusCode::OK);
    }
    let (changes, _) = pull_all(
        &w.teacher,
        start["cursor"].as_i64().unwrap(),
        &text(&start["scope"]),
        500,
    )
    .await;
    assert_eq!(changes["reset"], false);
    let removed = |id: &str| {
        changes["students"]
            .as_array()
            .unwrap()
            .iter()
            .find(|s| s["id"] == id)
            .map(|s| s["removed"].as_bool().unwrap())
    };
    assert_eq!(removed(&deleted), Some(true));
    assert_eq!(removed(&moved), Some(true));
    assert_eq!(removed(&arriving), Some(false));
    let arrived = changes["templates"]
        .as_array()
        .unwrap()
        .iter()
        .filter(|t| t["student_id"] == arriving.as_str() && !t["embedding"].is_null())
        .count();
    assert_eq!(arrived, 3);
}

#[sqlx::test]
async fn scope_change_forces_a_full_resync(pool: PgPool) {
    let w = World::new(&pool).await;
    w.student(&w.class_b, "B").await;
    let (start, _) = pull_all(&w.teacher, 0, "", 500).await;
    assert_eq!(count(&start, "students"), 0);
    w.admin
        .put(
            &format!("/classes/{}/teachers", w.class_b),
            json!({ "user_ids": [w.teacher_id] }),
        )
        .await;
    let (after, _) = pull_all(
        &w.teacher,
        start["cursor"].as_i64().unwrap(),
        &text(&start["scope"]),
        500,
    )
    .await;
    assert_eq!(after["reset"], true);
    assert_eq!(count(&after, "students"), 1);
}

#[sqlx::test]
async fn versions_follow_commit_order(pool: PgPool) {
    let w = World::new(&pool).await;
    let mut slow = pool.begin().await.unwrap();
    sqlx::query("insert into classes (name) values ('slow')")
        .execute(&mut *slow)
        .await
        .unwrap();
    let fast = w.admin.post("/classes", json!({ "name": "fast" }));
    tokio::pin!(fast);
    let blocked = tokio::time::timeout(std::time::Duration::from_millis(300), &mut fast).await;
    assert!(blocked.is_err());
    slow.commit().await.unwrap();
    assert_eq!(fast.await.0, StatusCode::CREATED);
    let names: Vec<String> =
        sqlx::query_scalar("select name from classes order by version desc limit 2")
            .fetch_all(&pool)
            .await
            .unwrap();
    assert_eq!(names, ["fast", "slow"]);
}
