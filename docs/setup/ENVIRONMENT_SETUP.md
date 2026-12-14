# Hướng dẫn cài đặt môi trường Windows — LingoTone AI Mobile

Hướng dẫn từng bước bằng tiếng Việt cho thành viên mới (**Phát, Bích Hợp, Cẩm Nhung**). Bạn có thể cài SDK ở ổ `C:\`, `D:\` hoặc `E:\` tùy máy, **không cần** giống đường dẫn máy Leader.

---

## Bước 1: Cài Git & Đăng nhập GitHub
1. Cài **Git for Windows** (khuyến nghị `>= 2.40`).
2. Cấu hình tên & email cá nhân (dùng đúng email GitHub của bạn):
   ```powershell
   git config --global user.name "Ten Cua Ban"
   git config --global user.email "email_github_cua_ban@example.com"
   ```
3. Cài **GitHub CLI** (`winget install GitHub.cli`) và đăng nhập bằng **tài khoản GitHub của chính bạn**:
   ```powershell
   gh auth login
   gh auth status
   ```
4. **Xác nhận lời mời collaborator:** Mở GitHub notifications/email và bấm **Accept invitation** cho repository `NgoNguyenThuHuong/LingoTone-AI-Mobile` (nếu chưa accept sẽ không push được).

---

## Bước 2: Clone Repository
```powershell
git clone https://github.com/NgoNguyenThuHuong/LingoTone-AI-Mobile.git
cd LingoTone-AI-Mobile
git switch develop
git pull --ff-only origin develop
```

---

## Bước 3: Cài đặt Flutter SDK `3.50.1` (kèm Dart `3.14.0`)
1. Tải Flutter `3.50.1` (channel `stable`) và giải nén vào thư mục có quyền ghi của user hiện tại (ví dụ `C:\src\flutter` — tránh `C:\Program Files`).
2. Thêm `<FLUTTER_ROOT>\bin` vào **User PATH**.
3. Kiểm tra:
   ```powershell
   flutter --version
   dart --version
   ```

---

## Bước 4: Cài Android Studio, Android SDK, JDK & Emulator
1. Cài **Android Studio** (đi kèm JBR / OpenJDK tương thích).
2. Trong **SDK Manager**, cài:
   - Android SDK Platform (khuyến nghị API 36/37)
   - Android SDK Build-Tools (`36.0.0`+)
   - Android SDK Platform-Tools (`adb`)
   - Android Emulator
   - Google APIs x86_64 System Image (bắt buộc nếu test Google Sign-In)
3. Chấp nhận Android licenses:
   ```powershell
   flutter doctor --android-licenses
   flutter doctor -v
   ```
4. Kiểm tra Virtualization (VT-x / AMD-V đã bật trong BIOS) và tạo 1 AVD trong **Device Manager** (ví dụ Pixel / Medium Phone).

---

## Bước 5: Cài WSL 2 & Docker Desktop (cho PostgreSQL 16)
1. Bật WSL 2 (`wsl --install` nếu chưa có) và cài **Docker Desktop for Windows**.
2. Khởi động **Docker Desktop** và chờ Docker Engine ở trạng thái Running.
> **Lưu ý cho máy RAM yếu (8GB):** Bạn không cần mở Android Emulator, Docker và IDE nặng cùng một lúc nếu chỉ làm Backend hoặc chỉ chạy Widget Test (`flutter test`).

---

## Bước 6: Kiểm tra & Khởi tạo tự động bằng Script
Chạy từ thư mục gốc repository (dùng `-ExecutionPolicy Bypass` nếu Windows chặn chạy `.ps1`):
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\check-environment.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\setup-dev.ps1 -RunMigrations
```
- Script `setup-dev.ps1` tự tạo `database\.env` và `backend\.env` từ `.env.example` (không ghi đè file `.env` đã có), chạy `flutter pub get`, `backend dart pub get`, khởi động `lingotone_postgres` và chạy migration.
- Mở `backend\.env` và đổi `JWT_SECRET` thành chuỗi ngẫu nhiên >= 32 ký tự cho môi trường local của bạn.

---

## Bước 7: Khởi động Backend & Chạy Flutter App
1. **Chạy Dart Shelf Backend (Terminal 1):**
   ```powershell
   cd backend
   dart run bin/server.dart
   ```
   Kiểm tra health từ host: mở `http://127.0.0.1:8080/health` (kết quả: `{"success":true,"data":{"status":"ok","db":"up"}}`).
2. **Hiểu địa chỉ API giữa Host, Emulator và Thiết bị thật:**
   - **Host Windows:** `http://127.0.0.1:8080` (hoặc `http://localhost:8080`)
   - **Android Emulator:** `http://10.0.2.2:8080` (mặc định trong `AppConfig` debug)
   - **Thiết bị Android thật (cùng Wi-Fi):** truyền `--dart-define=API_BASE_URL=http://<IP_LAN_MAY_TINH>:8080` khi chạy `flutter run`
   - **Không dùng chung database development qua Internet** — mỗi thành viên dùng PostgreSQL local riêng.
3. **Chạy Flutter trên Android Emulator (Terminal 2):**
   ```powershell
   flutter run
   ```
4. **Chạy kiểm thử toàn dự án:**
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\verify-project.ps1
   ```
