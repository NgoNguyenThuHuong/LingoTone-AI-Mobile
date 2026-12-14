# Hướng dẫn xử lý sự cố môi trường (Troubleshooting) — LingoTone AI Mobile

Tài liệu này ghi nhận **các lỗi môi trường thực tế đã gặp và cách khắc phục đã kiểm chứng** trong quá trình phát triển **LingoTone AI Mobile** (Phase 0.1 đến Phase 1.5).

> Chỉ ghi nhận nguyên nhân và giải pháp đã kiểm chứng thực tế; **không** hướng dẫn cấp `Full Control` cho `Everyone` và **không** tắt toàn bộ bảo mật hệ thống.

---

## 1. PowerShell chặn chạy script `.ps1` (`ExecutionPolicy`)
- **Triệu chứng:** Chạy `.\scripts\check-environment.ps1` báo `running scripts is disabled on this system`.
- **Cách khắc phục:** Chạy kèm `-ExecutionPolicy Bypass`:
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\scripts\check-environment.ps1
  ```

## 2. Flutter / Dart CLI bị treo vô hạn (`shared.bat` startup lock)
- **Nguyên nhân thực tế:** `bin/internal/shared.bat` mở ghi `<FLUTTER_ROOT>\bin\cache\flutter.bat.lock` (`9>`). Nếu chạy trong môi trường không có quyền ghi vào `<FLUTTER_ROOT>\bin\cache`, `2>NUL` ẩn lỗi `Access denied` và vòng lặp `GOTO acquire_lock` treo vô hạn.
- **Cách khắc phục:** Cấp quyền ghi (`Modify`) cho đúng user Windows của bạn trên `<FLUTTER_ROOT>\bin\cache`, hoặc cài Flutter ở thư mục user có quyền ghi (ví dụ `C:\src\flutter`). **Không** xóa `pubspec.lock`; chỉ xóa `flutter.bat.lock` khi đã xác nhận không còn tiến trình `dart`/`flutter` nào đang chạy.

## 3. Lỗi phân quyền NTFS trong Flutter SDK (`buildOutputCleanup` / Gradle cache)
- **Triệu chứng:** `flutter build apk --debug` báo `AccessDeniedException` tại `<FLUTTER_ROOT>\packages\flutter_tools\gradle\.gradle`.
- **Cách khắc phục:** Sao lưu ACL (`icacls ... /save`), cấp quyền `Modify` cho đúng tài khoản Windows hiện tại trên `<FLUTTER_ROOT>\packages\flutter_tools\gradle` (không cấp `Everyone`), chuyển ownership nếu cần và xóa cache `buildOutputCleanup` bị khóa.

## 4. Lỗi Gradle / JDK / Android SDK Licenses
- **Gradle cache / Kotlin:** Dự án đã bật sẵn `kotlin.incremental=false` trong `android/gradle.properties`.
- **JDK:** Nếu cần trỏ riêng JDK cho Flutter:
  ```powershell
  flutter config --jdk-dir="<PATH_TO_ANDROID_STUDIO>\jbr"
  ```
- **Android Licenses:** Nếu `flutter doctor` báo chưa chấp nhận license, chạy:
  ```powershell
  flutter doctor --android-licenses
  ```

## 5. Android Emulator không khởi động hoặc không nhận `adb`
- **Virtualization:** Kiểm tra **VT-x / AMD-V** đã bật trong BIOS và Windows Hypervisor Platform / AEHD đã cài trong Android Studio SDK Manager.
- **`adb` not recognized:** Thêm `<ANDROID_SDK>\platform-tools` vào User `PATH` hoặc gọi trực tiếp `<ANDROID_SDK>\platform-tools\adb.exe devices`.

## 6. Docker Desktop, WSL 2, Named Pipe & PostgreSQL (`5432` / `8080`)
- **Docker Engine named pipe (`open //./pipe/dockerDesktopLinuxEngine: The system cannot find the file specified`):** Docker Desktop chưa khởi động xong hoặc WSL 2 / Virtual Machine Platform chưa bật. Mở Docker Desktop, chờ biểu tượng cá voi ổn định trước khi chạy `docker compose up -d`.
- **PostgreSQL `connection refused`:** Kiểm tra container `lingotone_postgres` ở trạng thái `healthy` (`docker ps`), kiểm tra `database/.env` và `backend/.env` khớp `PGUSER`/`PGPASSWORD`/`PGDATABASE` trên `127.0.0.1:5432`.
- **Port `5432` hoặc `8080` bị chiếm:** Kiểm tra bằng `Get-NetTCPConnection -LocalPort 5432,8080 -State Listen` để tắt dịch vụ xung đột (ví dụ PostgreSQL cài sẵn trùng port 5432).
- **Migration errors:** Đảm bảo database trống hoặc chạy `dart run bin/migrate.dart` (migration của dự án có tính idempotent); **không** reset `lingotone_dev` tùy tiện.

## 7. Widget test treo ở `FlutterSecureStorage` platform channel
- **Nguyên nhân thực tế:** `FlutterSecureStorage` gọi `MethodChannel` native không có handler trong `flutter test` trên host.
- **Cách khắc phục:** Override `tokenStorageProvider` hoặc `authControllerProvider` (kể cả `logout()`) bằng fake trong `ProviderContainer` / `ProviderScope` của test.

## 8. UTF-8 / Mojibake tiếng Việt & chữ Hán trên Windows PowerShell
- **Nguyên nhân thực tế:** PowerShell 5.1 mặc định đọc/ghi theo ANSI/Windows-1252 nếu thiếu encoding.
- **Cách khắc phục:** Luôn chỉnh sửa `.dart` bằng VS Code / Android Studio (UTF-8 no BOM); trong PowerShell dùng `[System.IO.File]::ReadAllText(..., [System.Text.Encoding]::UTF8)`. Repo đã có `.editorconfig` và `.gitattributes` để giữ chuẩn UTF-8 và line endings.

## 9. Dữ liệu test tích lũy (`lingotone_test`)
- Luôn chạy Backend integration test với `RUN_PG_TESTS=true` và `PGDATABASE=lingotone_test` (tự tạo/cô lập dữ liệu test, **không** chạy trên `lingotone_dev`).

## 10. Git, GitHub Invitation, Required Status Checks & Non-fast-forward
- **Git authentication / `gh`:** Mỗi thành viên phải dùng tài khoản GitHub riêng (`gh auth login`), **không** dùng tài khoản Leader.
- **GitHub invitation:** `NgoCamNhung` cần chấp nhận lời mời collaborator trước khi push/assign.
- **Required Status Checks & Non-fast-forward:** Ruleset `Protect develop` chặn `force push` và yêu cầu `Flutter Android CI` + `Backend Dart CI` PASS. Nếu `origin/develop` có commit mới từ thành viên khác khiến `git merge --ff-only` báo lỗi, tạo integration branch từ `origin/develop`, merge & giải quyết conflict, chạy `verify-project.ps1`, push integration branch chờ CI PASS rồi mới fast-forward `develop`.
