# Database Environments V2 — LingoTone AI Mobile

> **Database Engine:** PostgreSQL 16
> **Driver Backend:** Dart `postgres: 3.7.1` (`PgConnectionManager` + `MigrationRunner`)

---

## 1. Environment Separation (`DB_ENV`)

`DbConfig` phân tách rõ 4 môi trường thông qua biến `DB_ENV` (mặc định: `local`):

| `DB_ENV` | Mục đích | Host mặc định | SSL Mode bắt buộc | Ghi chú |
|---|---|---|---|---|
| `local` | Local Development (Docker PostgreSQL) | `127.0.0.1:5432` | `disable` (hoặc `verify-full` nếu có TLS) | Mặc định; từ chối host `*.supabase.co` / `*.pooler.supabase.com` |
| `test` | Automated Integration Tests (`lingotone_test`) | `127.0.0.1:5432` | `disable` | `assertSafeForAutomatedTests()` từ chối mọi target không phải `lingotone_test` |
| `ci` | GitHub Actions (`backend_ci`) | `127.0.0.1:5432` | `disable` | PostgreSQL container `postgres:16-alpine` độc lập |
| `cloud` | Supabase Cloud Demo | `db.<ref>.supabase.co` hoặc pooler | **`verify-full`** (bắt buộc) | Fail-closed nếu thiếu password, dùng `disable`/`require`, hoặc sai CA/hostname |

- **Không fallback tự động:** Local lỗi không chuyển sang Cloud; Cloud lỗi không chuyển sang Local.
- **Không lộ secrets:** `DbConfig.toSafeSummary()` ẩn toàn bộ password và chỉ in `postgres://user@host:port/db (env=..., ssl=...)`.

---

## 2. Local Development & CI

- **Local:** Docker Compose (`database/docker-compose.yml`, `postgres:16-alpine`, `127.0.0.1:5432`) với 2 database `lingotone_dev` và `lingotone_test`.
- **CI:** `.github/workflows/flutter-ci.yml` (`backend_ci`) chạy `MigrationRunner` và `dart test` với `RUN_PG_TESTS=true` trên `lingotone_test`.
- **File cấu hình:** `backend/.env` và `database/.env` luôn nằm trong `.gitignore`; chỉ commit `backend/.env.example` và `backend/.env.cloud.example`.

---

## 3. Supabase Cloud Architecture & Connectivity

- **Người quản lý:** Project Owner (`NgoNguyenThuHuong`).
- **So sánh phương thức kết nối (Supabase Docs):**
  1. **Direct Connection (`db.<ref>.supabase.co:5432`):** IPv6-only (IPv4 cần paid add-on), hỗ trợ đầy đủ TLS, prepared statements và `MigrationRunner` (DDL). Ưu tiên nếu mạng hỗ trợ IPv6.
  2. **Session Pooler (`aws-0-<region>.pooler.supabase.com:5432`):** IPv4 + IPv6 (Supavisor session mode), hỗ trợ TLS, prepared statements (`QueryMode.extended` mặc định của `postgres`), và persistent Dart Shelf backend. **Khuyến nghị dự phòng nếu máy Windows không có IPv6 outbound.**
  3. **Transaction Pooler (`:6543`):** Không giữ session state và hạn chế prepared statements; **không mặc định dùng** cho Dart Shelf (`postgres: 3.7.1`).

---

## 4. TLS Security Policy

- `package:postgres: 3.7.1` có 3 giá trị `SslMode`: `disable`, `require` (bỏ qua lỗi certificate qua `onBadCertificate: (_) => true`), và `verifyFull` (sử dụng `RawSecureSocket.secure` kiểm tra cả chuỗi CA lẫn hostname, ném `BadCertificateException` khi sai).
- **Quy tắc Cloud bắt buộc:**
  - `DB_ENV=cloud` chỉ chấp nhận `PGSSLMODE=verify-full` (từ chối `disable`, `require`, `verify-ca`, `prefer`, `allow`).
  - Hỗ trợ `PGSSLROOTCERT` (hoặc `?sslrootcert=`) để pin Supabase root CA (`prod-ca-2021.crt`) qua `SecurityContext(withTrustedRoots: false)..setTrustedCertificates(...)`.
  - Fail-closed khi certificate không tin cậy, hostname không khớp, hoặc server từ chối SSL.

---

## 5. Migration, Access Control & SSL Enforcement (Đã triển khai V2.2.3)

- **Migration Compatibility:** `database/migrations/001_init_schema.sql` tương thích cả PostgreSQL 16 (local/CI) và PostgreSQL 17.12 (Supabase Cloud); đã áp dụng idempotent lên `lingotone-ai-mobile-sg` (`22` bảng trong `public`, `48` indexes).
- **Tách quyền (Least Privilege):**
  - **Migration Role (`postgres.dkhhjacsuxhcfajdofyl` trong `.env.cloud`):** Chỉ dùng khi chạy `dart run bin/migrate.dart --env-file=.env.cloud`; không dùng làm runtime credentials của Shelf.
  - **Runtime Role (`lingotone_runtime` / `lingotone_runtime.dkhhjacsuxhcfajdofyl` trong `.env.cloud.runtime`):** `LOGIN`, `NOSUPERUSER`, `NOCREATEDB`, `NOCREATEROLE`, `NOREPLICATION`, `NOBYPASSRLS`. Chỉ cấp `USAGE` trên `public`, quyền tối thiểu theo từng bảng (`SELECT` cho catalog/content, `SELECT/INSERT` cho activity, `SELECT/INSERT/UPDATE` cho `users`/`user_progresses`, `SELECT/INSERT/UPDATE/DELETE` cho `refresh_tokens`/`srs_cards`, không có quyền trên `schema_migrations`), và `USAGE, SELECT` trên sequences.
  - **Supabase Data API & RLS:** Đã thu hồi toàn bộ quyền `PUBLIC`, `anon`, `authenticated`, `service_role` trên schema `public` và các bảng/sequences; bật RLS trên cả 22 bảng (chỉ có policy `runtime_backend_access` cho `lingotone_runtime` trên 21 bảng ứng dụng; `schema_migrations` khóa hoàn toàn).
  - **SSL Enforcement:** Đã bật trên Supabase Dashboard (`verify-full` bắt buộc phía client với `certs/prod-ca-2021.crt`).
- **Dữ liệu:** Không copy user/token/test data từ local lên Cloud; giữ nguyên trạng thái `UNVERIFIED` cho dữ liệu HSK ngoài fixture test.
