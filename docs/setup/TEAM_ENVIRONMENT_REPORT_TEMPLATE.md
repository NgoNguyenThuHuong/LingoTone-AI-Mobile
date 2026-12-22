# Team Environment Validation Report Template

> Điền đầy đủ kết quả thực tế (không chứa secret, password, token) và gửi cho Leader nghiệm thu trước khi bắt đầu Issue đầu tiên.

- **Thành viên:** `<Họ và tên>`
- **GitHub username:** `<username>`
- **Windows version:** `<ví dụ: Windows 11 26H2>`
- **Repository path:** `<đường dẫn repo trên máy bạn>`
- **Develop HEAD:** `<git rev-parse HEAD>`
- **GitHub access:** `<write / pending invitation / ...>`
- **ENVIRONMENT_READINESS:** `<TEAM ONBOARDING READY / TEAM ONBOARDING PARTIALLY READY / TEAM ONBOARDING BLOCKED>`

---

## 1. Phiên bản công cụ thực tế
- **Flutter version:** `<flutter --version>`
- **Dart version:** `<dart --version>`
- **Java version:** `<java / Android Studio JBR>`
- **Gradle version:** `<từ gradle-wrapper.properties / gradlew>`
- **Android SDK:** `<API / Build-Tools>`
- **Emulator / Device:** `<AVD name hoặc device>`
- **Docker & WSL:** `<docker --version / wsl --version>`
- **PostgreSQL:** `<container status & version>`

---

## 2. Kết quả kiểm thử (`PASS` / `FAIL` / `SKIP` / `NOT TESTED`)
| Hạng mục | Kết quả | Exit Code / Duration | Ghi chú |
|---|---|---|---|
| `check-environment.ps1` | | | |
| `setup-dev.ps1 -RunMigrations` | | | |
| `flutter analyze` | | | |
| `flutter test` | | | |
| `flutter build apk --debug` | | | |
| `backend dart analyze` | | | |
| `backend dart format check` | | | |
| `backend db_health` & `migrate` | | | |
| `backend dart test (lingotone_test)` | | | |
| Live Shelf `/health` | | | |
| Android Emulator app launch & API | | | |
| Secret safety (no `.env` tracked) | | | |

---

## 3. Blockers, Known Limitations & Đề xuất
- **Blockers (nếu có):** `<mô tả chính xác>`
- **Known Limitations:** `<ví dụ: cấu hình máy yếu, chưa test Google OAuth...>`
- **Issue đầu tiên đề xuất triển khai (đủ dependencies):** `<ví dụ: #8 / ISS-07 hoặc #14 / ISS-13 hoặc #20 / ISS-19>`
