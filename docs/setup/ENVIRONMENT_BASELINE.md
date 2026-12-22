# Environment Baseline — LingoTone AI Mobile

Tài liệu này ghi nhận **Environment Baseline đã kiểm chứng thực tế** trên hệ thống và GitHub Actions CI. Thành viên mới **không bắt buộc** dùng cùng ổ đĩa (`D:\`, `E:\`) hay tên Emulator (`emulator-5554`) với Leader.

---

## 1. Phân loại phiên bản

| Thành phần | Phiên bản thực tế đã kiểm chứng | Phân loại | Ghi chú |
|---|---|---|---|
| **Flutter SDK** | `3.50.1` (`channel stable`, rev `ae9b586f34`) | **Bắt buộc / CI Baseline** | Khớp `.github/workflows/flutter-ci.yml`. |
| **Dart SDK** | `3.14.0` (`^3.14.0` trong `pubspec.yaml` & `backend/pubspec.yaml`) | **Bắt buộc** | Đi kèm Flutter `3.50.1` và khớp CI. |
| **Android Gradle Plugin (AGP)** | `9.3.1` (`android/settings.gradle.kts`) | **Khóa trong repo** | Không tự nâng cấp. |
| **Gradle Wrapper** | `9.5.0` (`gradle-9.5.0-all.zip`) | **Khóa trong repo** | Tự tải qua `gradlew`. |
| **Kotlin Gradle Plugin** | `2.4.20` (`android/settings.gradle.kts`) | **Khóa trong repo** | Kèm `kotlin.incremental=false` trong `android/gradle.properties`. |
| **Java JDK** | OpenJDK `25.0.4` (Android Studio JBR) / Temurin `25` trên CI | **Đã kiểm chứng tương thích** | `compileOptions` dùng `JavaVersion.VERSION_17`; JDK `17`–`25` tương thích. |
| **Android SDK** | Platform `android-37.0` / Build-Tools `36.0.0` / Emulator `37.3.10.0` | **Khuyến nghị** | `compileSdk`, `minSdk`, `targetSdk`, `ndkVersion` kế thừa từ `flutter.*` trong `android/app/build.gradle.kts`. |
| **PostgreSQL** | `postgres:16-alpine` (Docker Compose) | **Bắt buộc** | Chạy local qua `database/docker-compose.yml` tại `127.0.0.1:5432`. |
| **Git** | `2.56.1.windows.2` (khuyến nghị `>= 2.40`) | **Bắt buộc** | Cần trên Windows PATH. |
| **GitHub CLI (`gh`)** | `2.106.1` | **Khuyến nghị** | Dùng để kiểm tra Issue/CI và xác thực GitHub. |
| **Docker Desktop / WSL** | Docker `29.10.1`, Compose `v5.8.1`, WSL `3.0.5.0` | **Khuyến nghị** | Cần cho PostgreSQL local; có thể dùng PostgreSQL 16 native nếu máy yếu. |
| **Ổ đĩa / Đường dẫn máy Hương** | `E:\mobi\LingoTone-AI-Mobile`, `E:\src\flutter`, `E:\Android\Sdk`, `emulator-5554` | **Chỉ máy Hương (Không bắt buộc)** | Thành viên dùng đường dẫn và AVD riêng trên máy mình. |

---

## 2. Dependency Reproducibility

- **Mobile (`pubspec.yaml` + `pubspec.lock`):**
  - `sdk: ^3.14.0`, `material_ui: ^1.1.0`, `google_sign_in: ^7.2.0`, `dio: ^5.11.1`, `flutter_secure_storage: ^11.2.0`, `flutter_riverpod: ^3.5.0`, `go_router: ^18.2.0`, `flutter_lints: ^6.0.0`.
- **Backend (`backend/pubspec.yaml` + `backend/pubspec.lock`):**
  - `sdk: ^3.14.0`, `cryptography: ^2.9.0`, `dart_jsonwebtoken: ^3.4.1`, `http: ^1.7.0`, `postgres: ^3.7.1`, `shelf: ^1.4.3`, `shelf_router: ^1.1.5`.
- **Quy tắc bắt buộc:**
  - **Không** chạy `flutter pub upgrade` hoặc `dart pub upgrade` ngoài phạm vi Issue được duyệt.
  - **Không** xóa `pubspec.lock` hoặc `backend/pubspec.lock` để xử lý lỗi môi trường.
  - Luôn giữ `.editorconfig` và `.gitattributes` để thống nhất UTF-8 và line endings (`LF` cho Dart/YAML/MD/SQL, `CRLF` cho `.ps1`/`.bat`).
