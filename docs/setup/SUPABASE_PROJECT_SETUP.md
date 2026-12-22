# Hướng dẫn thiết lập Supabase Project (Phase V2.2.2)

> **Lưu ý bảo mật:** Không gửi database password, connection string chứa credentials, hoặc private key vào chat hay commit lên Git. Nhập trực tiếp các giá trị nhạy cảm vào file cục bộ được Git ignore (ví dụ `backend/.env.cloud`).

---

## 1. Thông tin Project đề xuất

- **Owner:** Hương (`NgoNguyenThuHuong`)
- **Organization:** `LingoTone AI`
- **Project Name:** `lingotone-ai-mobile`
- **Plan:** `Free`
- **Region:** `Southeast Asia (Singapore)` (`ap-southeast-1`) nếu khả dụng
- **Database Password:** Tạo mật khẩu ngẫu nhiên mạnh (>= 20 ký tự, không chứa ký tự dễ lỗi URL hoặc encode chuẩn khi dùng URI) và lưu vào Password Manager.

---

## 2. Cấu hình trên Supabase Dashboard (sau khi Project khởi tạo xong)

1. **Lấy CA Certificate cho `verify-full`:**
   - Vào **Project Settings → Database → SSL Configuration**.
   - Bật **Enforce SSL on incoming connections** (nếu gói hỗ trợ) và tải **SSL Certificate** (`prod-ca-2021.crt`).
   - Lưu file vào thư mục cục bộ được Git ignore (ví dụ `backend/certs/prod-ca-2021.crt`). *(Kiểm tra `.gitignore` hoặc lưu ngoài repo nếu cần).*
2. **Lấy thông tin kết nối (Connect dialog):**
   - Kiểm tra **Direct Connection** (`db.<PROJECT_REF>.supabase.co:5432`) nếu máy có IPv6.
   - Nếu mạng local chỉ có IPv4, chọn **Session Pooler** (`aws-0-ap-southeast-1.pooler.supabase.com:5432`, user dạng `postgres.<PROJECT_REF>` cho bước admin/migration).
   - **Không** dùng Transaction Pooler (`:6543`) làm cấu hình mặc định cho Dart Shelf.
3. **Khóa truy cập Data API (chuẩn bị cho V2.2.3):**
   - Do Flutter chỉ gọi Dart Shelf REST API (không dùng Supabase Auth hay PostgREST Data API), ở bước cấu hình bảo mật Cloud sẽ thu hồi quyền `anon`/`authenticated` trên các bảng ứng dụng `public` và chỉ cấp quyền tối thiểu cho `lingotone_runtime`.

---

## 3. Cấu hình cục bộ an toàn

1. Sao chép mẫu `backend/.env.cloud.example` thành `backend/.env.cloud` (đã nằm trong `.gitignore`).
2. Điền thông tin vào `backend/.env.cloud`:
   - `DB_ENV=cloud`
   - `PGHOST=...`
   - `PGPORT=5432`
   - `PGDATABASE=postgres`
   - `PGUSER=...` (dùng migration role khi chạy `migrate.dart`, sau đó chuyển sang `lingotone_runtime` khi chạy `server.dart`)
   - `PGPASSWORD=<nhập trực tiếp tại máy>`
   - `PGSSLMODE=verify-full`
   - `PGSSLROOTCERT=./certs/prod-ca-2021.crt`
3. Không ghi đè `backend/.env` local (giữ nguyên Docker local làm môi trường mặc định cho phát triển và `lingotone_test`).

---

## 4. Tái lập Provisioning & Vận hành Cloud Backend

1. **Khóa `public` schema trước migrate:**
   ```powershell
   dart run bin/cloud_provision.dart --pre-lockdown --confirm-apply --env-file=.env.cloud
   ```
2. **Chạy Migration:**
   ```powershell
   dart run bin/migrate.dart --env-file=.env.cloud
   ```
3. **Tạo `lingotone_runtime`, cấp quyền tối thiểu & bật RLS:**
   ```powershell
   dart run bin/cloud_provision.dart --apply-roles-and-rls --confirm-apply --env-file=.env.cloud
   ```
   *(Lệnh này sinh password ngẫu nhiên an toàn và ghi vào `backend/.env.cloud.runtime` mà không in secret ra màn hình; không tự đổi password nếu role đã tồn tại trừ khi truyền `--rotate-password`.)*
4. **Kiểm tra read-only:**
   ```powershell
   dart run bin/cloud_provision.dart --verify --env-file=.env.cloud.runtime
   ```
5. **Chạy Dart Shelf trỏ Cloud (cho Android Emulator kết nối qua `http://10.0.2.2:8080`):**
   ```powershell
   dart run bin/server.dart --env-file=.env.cloud.runtime
   ```
