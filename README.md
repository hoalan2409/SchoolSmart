# SchoolSmart

Điểm danh học sinh bằng khuôn mặt, chạy trực tiếp trên điện thoại và dùng được khi mất mạng.

## Kiến trúc

```
Điện thoại giáo viên                                Máy chủ
┌─────────────────────────────────────┐             ┌────────────────────────────┐
│ Flutter (Riverpod)                  │             │ Caddy (HTTPS tự động)      │
│   camera → face_bridge → face_core  │   HTTPS     │   └─ schoolsmart-api       │
│            (Rust, tract)            │ ──────────► │        (Rust, Axum, SQLx)  │
│   SQLite mã hóa + hàng đợi gửi      │  đồng bộ    │        └─ PostgreSQL 18    │
└─────────────────────────────────────┘             └────────────────────────────┘
```

| Thư mục | Nội dung |
| --- | --- |
| `crates/face-core` | Phát hiện mặt (YuNet), kiểm tra chất lượng ảnh, chống giả mạo (MiniFASNet), tạo embedding (SFace), so khớp |
| `crates/face-bridge` | Cầu nối Dart ↔ Rust (flutter_rust_bridge) |
| `crates/api` | REST API và đồng bộ |
| `school_smart_app` | Ứng dụng Android/iOS |
| `deploy`, `docker-compose.yml`, `Dockerfile` | Triển khai |
| `scripts/fetch_models.py` | Tải model, có kiểm tra SHA-256 |

Các quyết định chính:

- **Nhận diện trên máy.** Ảnh không rời khỏi điện thoại; chỉ embedding 128 số thực được đồng bộ, và được mã hóa ở cả máy chủ (ChaCha20-Poly1305) lẫn thiết bị (SQLite3 Multiple Ciphers).
- **Offline trước.** Mọi lượt điểm danh ghi vào SQLite trước rồi mới gửi. Gửi lại nhiều lần không tạo bản ghi trùng; khi hai thiết bị cùng điểm danh, lượt có thời điểm muộn hơn được giữ.
- **`tract` thay vì ONNX Runtime.** Thuần Rust, không cần thư viện C++ kèm theo cho từng kiến trúc. Trên máy x86 thử nghiệm nó chậm hơn ONNX Runtime khoảng 2 lần ở bước tạo embedding.
- **Không dùng vector database.** Mỗi thiết bị chỉ so khớp trong một lớp, nên duyệt tuần tự trong RAM là đủ.
- **Giấy phép.** YuNet (MIT), SFace và MiniFASNet (Apache-2.0) cho phép dùng thương mại. Các model InsightFace thì không.

## Phát triển

Cần Rust 1.101, Flutter 3.47, PostgreSQL 18, Python 3. Build Android cần thêm Android SDK + NDK; build iOS cần macOS + Xcode.

```bash
python scripts/fetch_models.py

export DATABASE_URL=postgres://postgres:postgres@127.0.0.1:5432/schoolsmart
export JWT_SECRET=$(openssl rand -base64 48 | tr -d '\r\n')
export TEMPLATE_KEY=$(openssl rand -base64 32 | tr -d '\r\n')
ADMIN_PASSWORD='...' cargo run -p schoolsmart-api -- create-admin admin "Quản trị"
cargo run --release -p schoolsmart-api

cd school_smart_app
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
```

`10.0.2.2` là máy tính nhìn từ Android emulator. Trên Windows nên dùng `127.0.0.1` thay cho `localhost` trong `DATABASE_URL`.

### Kiểm tra

```bash
cargo fmt --all --check
cargo clippy --workspace --all-targets
cargo test --workspace

cd school_smart_app
flutter analyze
flutter test
```

Test của API tạo database tạm trên máy chủ trong `DATABASE_URL`. Không chạy hai lượt cùng lúc.

Test cầu nối Dart ↔ Rust chỉ chạy khi có hai biến sau, nếu không sẽ được bỏ qua:

- `FACE_BRIDGE_LIB`: thư viện từ `cargo build --release -p face_bridge`.
- `FACE_SAMPLES`: thư mục ảnh, mỗi người một thư mục con, từ 5 ảnh trở lên; thư mục cuối theo thứ tự tên là "người lạ".

### Sinh lại mã

| Khi sửa | Chạy |
| --- | --- |
| `crates/face-bridge/src/api.rs` | `flutter_rust_bridge_codegen generate` trong `school_smart_app`, rồi `cargo fmt --all` |
| Bảng trong `lib/data/database.dart` | `dart run build_runner build` |
| Câu SQL trong `crates/api` | `cargo sqlx prepare --workspace -- --all-targets -p schoolsmart-api` |
| `lib/l10n/*.arb` | `flutter gen-l10n` |

## Triển khai

1. Trỏ DNS của tên miền về máy chủ, mở cổng 80 và 443.
2. `cp .env.example .env` rồi điền:

   | Biến | Giá trị |
   | --- | --- |
   | `SITE_ADDRESS` | Tên miền, ví dụ `api.truong.edu.vn` |
   | `POSTGRES_PASSWORD` | `openssl rand -hex 24` |
   | `JWT_SECRET` | `openssl rand -base64 48` (một dòng) |
   | `TEMPLATE_KEY` | `openssl rand -base64 32` |

3. Khởi động và tạo tài khoản quản trị:

   ```bash
   docker compose up -d --build
   docker compose run --rm -e ADMIN_PASSWORD='...' api create-admin admin "Quản trị"
   ```

Migration chạy tự động khi API khởi động.

**Sao lưu `TEMPLATE_KEY` tách khỏi bản sao lưu database.** Mất khóa này thì mọi khuôn mặt phải đăng ký lại. Đổi `JWT_SECRET` chỉ khiến access token hiện tại hết hiệu lực.

```bash
docker compose exec -T postgres pg_dump -U schoolsmart -Fc schoolsmart > schoolsmart.dump
```

### Phát hành ứng dụng

1. Đổi `com.example.school_smart_app` thành mã ứng dụng của trường ở `android/app/build.gradle.kts` và trong Xcode. Google Play không nhận `com.example`.
2. Tạo `school_smart_app/android/key.properties` với `storeFile`, `storePassword`, `keyAlias`, `keyPassword`. Thiếu file này, bản release được ký bằng khóa debug và không dùng để phát hành được.
3. `flutter build appbundle --release --dart-define=API_BASE_URL=https://<tên miền>/api/v1`

Bản release từ chối địa chỉ không phải `https`.

## API

Tất cả nằm dưới `/api/v1`, dùng `Authorization: Bearer <access_token>` trừ ba đường dẫn đầu.

| Phương thức | Đường dẫn | Quyền |
| --- | --- | --- |
| POST | `/auth/login`, `/auth/refresh`, `/auth/logout` | công khai |
| GET, PUT | `/auth/me`, `/auth/password` | đã đăng nhập |
| GET, POST, PATCH | `/users`, `/users/{id}` | quản trị |
| GET, POST, PATCH | `/classes`, `/classes/{id}` | xem: theo lớp; sửa: quản trị |
| GET, PUT | `/classes/{id}/teachers` | quản trị |
| GET, POST, PUT, DELETE | `/students`, `/students/{id}` | theo lớp |
| PUT, DELETE | `/students/{id}/faces` | theo lớp |
| POST | `/attendance/batch` | theo lớp |
| GET | `/attendance/report` | theo lớp |
| GET | `/sync?since=&scope=` | theo lớp |

`/health` cho biết tiến trình còn sống, `/ready` kiểm tra thêm database. Không có đăng ký công khai: quản trị viên tạo tài khoản giáo viên.

## Độ chính xác và giới hạn

Trên 2.000 cặp ảnh LFW, SFace đạt khoảng 99,3% ở ngưỡng tốt nhất. Ứng dụng dùng ngưỡng chặt hơn: độ giống ≥ 0,45, hơn người thứ hai ≥ 0,06, và 3 trong 5 khung hình gần nhất phải khớp. Ở ngưỡng gần đó (0,46), 95,2% cặp cùng người được chấp nhận và không cặp khác người nào bị nhận nhầm.

Trước khi dùng thật cần đo thêm:

- Độ chính xác trên học sinh của trường. LFW chủ yếu là người lớn, nên không đại diện cho trẻ em, anh chị em ruột hay sinh đôi.
- Khả năng chặn ảnh in và màn hình. Hiện mới biết 88,4% ảnh LFW thật vượt ngưỡng chống giả mạo; tỷ lệ chặn ảnh giả chưa được đo.
- Tốc độ trên điện thoại thật.

Khuôn mặt là dữ liệu sinh trắc học của trẻ em. Nhà trường cần có sự đồng ý của phụ huynh và rà soát pháp lý về bảo vệ dữ liệu cá nhân trước khi triển khai. Điểm danh thủ công luôn có sẵn cho học sinh không đăng ký khuôn mặt.
