# LingoTone AI Mobile — Tài liệu Bàn giao Nhóm V2

> **Mục đích:** Tài liệu tự chứa đầy đủ để Phát, Bích Hợp và Cẩm Nhung thiết lập môi trường phát triển độc lập trên máy cá nhân và bắt đầu triển khai các Issue được giao.
> **Lưu ý:** Không chứa bất kỳ secret, password, API key hoặc credentials Cloud nào.

---

## 1. Giới thiệu dự án

**LingoTone AI Mobile** là ứng dụng học tiếng Trung HSK 1–6 trên Android (Flutter/Dart) kết hợp Backend thuần Dart (`shelf` + `shelf_router`) và PostgreSQL. Hiện tại toàn bộ phần nền tảng Core (`#2–#6`), bảo mật Google OAuth RS256/JWKS (`#28`) và Argon2id Password Hashing (`#29`) đã hoàn tất; các tính năng học tập, AI và UI của từng thành viên (`#8–#25`) đang chờ triển khai theo phân công.

---

## 2. Công nghệ chính thức (V2)

- **Mobile:** Flutter `3.50.1`, Dart `3.14.0`, `dio`, `flutter_riverpod`, `go_router`, `flutter_secure_storage`, `google_sign_in`, `material_ui`.
- **Backend:** Dart `3.14.0`, `shelf`, `shelf_router`, `postgres: 3.7.1`, `dart_jsonwebtoken` (HS256 access token + RS256/JWKS Google OAuth), `cryptography` (Argon2id + legacy PBKDF2 verify), Google Gemini REST API gọi qua Backend.
- **Database:** PostgreSQL 16 (Docker local cho mỗi thành viên & GitHub Actions CI) + Supabase PostgreSQL 17.12 (Cloud demo do Hương quản lý).

---

## 3. GitHub Repository & Project Board

- **Repository:** `https://github.com/NgoNguyenThuHuong/LingoTone-AI-Mobile`
- **GitHub Project Board:** `https://github.com/users/NgoNguyenThuHuong/projects/3`
- **Nhánh phát triển chính:** `develop` (bảo vệ bởi Ruleset `Protect develop`, yêu cầu CI xanh).

---

## 4. Develop Baseline SHA

- **Accepted V2 Baseline SHA trên `develop`:** `9efbcea77aa10109f83f1fac16be7459c07afedc`
- Luôn chạy `git switch develop` và `git pull --ff-only origin develop` để lấy phiên bản mới nhất trước khi tạo nhánh làm việc.

---

## 5. Thành viên và phân công

| Thành viên | GitHub Username | Quyền | Phạm vi phụ trách | Issues |
|---|---|---|---|---|
| **Hương** | `NgoNguyenThuHuong` | `admin` | Core Foundation, CI/CD, Review, Cloud | `#2–#6` (`CLOSED`), `#28–#29` (`CLOSED`), `#7`, `#27`, `#30` (`OPEN`) |
| **Phát** | `Nguyen-Truong-Phat` | `write` | Backend AI (Gemini), API Data Cache & TTS, SRS/Quiz, STT/Canvas | `#8–#13` (`OPEN`) |
| **Bích Hợp** | `bichhop05` | `write` | Auth UI, Dashboard, HSK/Lessons UI, Quiz/Character UI, Widget Tests | `#14–#19` (`OPEN`) |
| **Cẩm Nhung** | `NgoCamNhung` | `write` | Splash/Onboarding, Profile/Settings, Missions/Achievements, Leaderboard/Progress, SRS Flashcard UI, UI QA | `#20–#25` (`OPEN`) |

---

## 6. Yêu cầu môi trường

- **Bắt buộc:** Windows 10/11 64-bit, Flutter `3.50.1` (`stable`), Dart `3.14.0`, Git `>= 2.40`, Docker Desktop (PostgreSQL `postgres:16-alpine`), Android Studio + Android SDK (`API 36+`) + Android Emulator (ít nhất 1 AVD).
- **Khuyến nghị:** GitHub CLI (`gh >= 2.40`), Java OpenJDK `17`–`25` (Android Studio JBR mặc định hoạt động sẵn).
- **Không bắt buộc:** Không cần dùng cùng ổ đĩa hay tên AVD với máy của Hương; không cần tài khoản Supabase Cloud.

---

## 7. Hướng dẫn cài đặt công cụ

1. Cài **Git for Windows** và **GitHub CLI (`gh`)**, sau đó đăng nhập bằng tài khoản GitHub cá nhân của bạn: `gh auth login`.
2. Cài **Flutter `3.50.1`** (stable) vào thư mục có quyền ghi (ví dụ `C:\src\flutter`) và thêm `<FLUTTER_ROOT>\bin` vào `PATH`.
3. Cài **Android Studio**, mở SDK Manager cài Android SDK Platform, Platform-Tools (`adb`), Build-Tools, và tạo 1 Android Emulator (AVD) trong Device Manager. Chấp nhận licenses: `flutter doctor --android-licenses`.
4. Cài **Docker Desktop for Windows** (bật WSL 2 backend) và khởi động Docker Desktop trước khi chạy setup.

---

## 8. Hướng dẫn Clone Repository

```powershell
git clone https://github.com/NgoNguyenThuHuong/LingoTone-AI-Mobile.git
cd LingoTone-AI-Mobile
git switch develop
git pull --ff-only origin develop
```

---

## 9. Hướng dẫn mở đúng folder trong Antigravity

Trong Antigravity, chọn **File → Open Folder** và mở **đúng thư mục gốc** `LingoTone-AI-Mobile` (nơi chứa `pubspec.yaml`, `backend/`, `database/`, `scripts/`). Không mở thư mục cha bên ngoài hoặc thư mục con `backend/`.

---

## 10. Hướng dẫn Setup PostgreSQL Local

Chạy script tự động an toàn (không ghi đè `.env` đã có, tự tạo từ `.env.example` và chạy migrations):

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\check-environment.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\setup-dev.ps1 -RunMigrations
```

Mặc định Docker tạo 2 database độc lập trên máy bạn: `lingotone_dev` (chạy app) và `lingotone_test` (chạy automated tests).

---

## 11. Hướng dẫn chạy Backend

```powershell
cd backend
dart run bin/db_health.dart
dart run bin/server.dart
```

Server lắng nghe tại `http://127.0.0.1:8080`. Kiểm tra `http://127.0.0.1:8080/health` trả về HTTP `200` (`{"success":true,"data":{"status":"ok","db":"up"}}`).

---

## 12. Hướng dẫn chạy Flutter Android

1. Đảm bảo Backend đang chạy ở terminal khác và Android Emulator đã mở (`adb devices`).
2. Tại thư mục gốc repo, chạy:
   ```powershell
   flutter run
   ```
3. Mặc định Android Emulator kết nối Backend qua `http://10.0.2.2:8080` (`lib/config/app_config.dart`).

---

## 13. Hướng dẫn chạy Tests

Chạy toàn bộ kiểm thử tuần tự bằng script chính thức:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\verify-project.ps1
```

Script chạy tuần tự: Flutter `pub get` → `dart format` check → `flutter analyze` → `flutter test` (`22+` tests) → `flutter build apk --debug` → Backend `dart pub get` → `dart format` check → `dart analyze` → `db_health` → Backend `dart test` với `RUN_PG_TESTS=true` trên `lingotone_test` (`93+` tests).

---

## 14. Master Onboarding Prompt (Copy dùng cho Antigravity trên máy bạn)

```text
Bạn là Trợ lý Kỹ thuật hỗ trợ thành viên nhóm LingoTone AI Mobile thiết lập môi trường phát triển trên máy Windows cá nhân.

Repository cần kiểm tra:
https://github.com/NgoNguyenThuHuong/LingoTone-AI-Mobile

MỤC TIÊU:
Kiểm tra, chuẩn hóa và xác minh môi trường Flutter Android + Dart Shelf Backend + Docker PostgreSQL trên máy của tôi để sẵn sàng làm Issue được phân công.

NGUYÊN TẮC BẮT BUỘC:
1. Tự xác định thư mục gốc repository trên máy hiện tại (không giả định D:\mobi hay E:\mobi).
2. Kiểm tra git config và gh auth status trên máy này. KHÔNG sử dụng tài khoản GitHub của NgoNguyenThuHuong nếu đây là máy của Phát, Bích Hợp hoặc Cẩm Nhung.
3. Không tự ý cài đặt SDK, nâng cấp hệ thống, thay đổi Registry hoặc sửa ACL NTFS nếu chưa hỏi và được tôi đồng ý.
4. Không chạy flutter pub upgrade hoặc dart pub upgrade; không xóa pubspec.lock.
5. Không tạo dữ liệu hoặc kết quả kiểm thử giả. Nếu bước nào chưa thực hiện được, ghi rõ FAIL / BLOCKED / NOT TESTED.
6. Không yêu cầu hoặc sử dụng Supabase Cloud credentials/password; chỉ dùng PostgreSQL Docker local.
7. KHÔNG tự động bắt đầu code Issue trước khi môi trường được Leader nghiệm thu.

THỰC HIỆN TUẦN TỰ:
1. Đọc các tài liệu trong repo:
   - docs/setup/ENVIRONMENT_BASELINE.md
   - docs/setup/ENVIRONMENT_SETUP.md
   - docs/setup/TEAM_ONBOARDING.md
   - docs/setup/TEAM_WORKFLOW.md
   - docs/setup/TEAM_FILE_OWNERSHIP.md
   - docs/setup/TROUBLESHOOTING.md
   - docs/setup/TEAM_ENVIRONMENT_REPORT_TEMPLATE.md
2. Xác định GitHub username của tôi (`gh api user --jq .login`), kiểm tra quyền collaborator trên repo `NgoNguyenThuHuong/LingoTone-AI-Mobile`, và liệt kê các Issue được assign cho tôi.
3. Kiểm tra nhánh hiện tại, đảm bảo đang ở `develop` đồng bộ với `origin/develop` (`git pull --ff-only origin develop`).
4. Chạy `powershell -ExecutionPolicy Bypass -File .\scripts\check-environment.ps1`. Nếu thiếu công cụ nào (Git, gh, Flutter 3.50.1, Android Studio/SDK/Emulator, Docker Desktop), hướng dẫn tôi từng bước để cài đặt/khởi động.
5. Khi môi trường đủ điều kiện, chạy `powershell -ExecutionPolicy Bypass -File .\scripts\setup-dev.ps1 -RunMigrations` (không ghi đè `.env` đã có, không in secret ra màn hình).
6. Chạy `powershell -ExecutionPolicy Bypass -File .\scripts\verify-project.ps1` (tuần tự Flutter analyze, Flutter test, APK build, Backend format/analyze, Backend PostgreSQL tests trên `lingotone_test`).
7. Khởi động Backend (`cd backend; dart run bin/server.dart`), kiểm tra `http://127.0.0.1:8080/health`, khởi động Android Emulator trên máy tôi và chạy ứng dụng Flutter để xác nhận kết nối API thật (`http://10.0.2.2:8080`).
8. Xuất báo cáo theo đúng mẫu `docs/setup/TEAM_ENVIRONMENT_REPORT_TEMPLATE.md`, kết luận trạng thái bằng đúng một trong ba giá trị: `TEAM ONBOARDING READY`, `TEAM ONBOARDING PARTIALLY READY`, hoặc `TEAM ONBOARDING BLOCKED`, và đề xuất Issue đầu tiên đã đủ dependencies để tôi bắt đầu sau khi Leader (Hương) duyệt.
```

---

## 15. Hướng dẫn riêng cho Phát (`Nguyen-Truong-Phat`)

- **Issues:** `#8` (`ISS-07`), `#9` (`ISS-08` — đã đổi sang API Data Management, Riverpod In-memory Cache & TTS), `#10` (`ISS-09`), `#11` (`ISS-10`), `#12` (`ISS-11`), `#13` (`ISS-12`).
- **Issue đầu tiên đủ điều kiện:** **`#8` (`ISS-07`)** (dependencies `#3`, `#4` đã `CLOSED`) và **`#9` (`ISS-08`)** (dependencies `#4`, `#5`, `#6` đã `CLOSED`).
- **Lưu ý:** Gemini API chỉ gọi từ Backend (`backend/lib/modules/ai/*`); tuyệt đối không dùng SQLite/sqflite.

---

## 16. Hướng dẫn riêng cho Bích Hợp (`bichhop05`)

- **Issues:** `#14` (`ISS-13`), `#15` (`ISS-14`), `#16` (`ISS-15`), `#17` (`ISS-16`), `#18` (`ISS-17`), `#19` (`ISS-18`).
- **Issue đầu tiên đủ điều kiện:** **`#14` (`ISS-13` — Auth UI)** và **`#15` (`ISS-14` — Dashboard UI)** (dependencies `#5`, `#6` đã `CLOSED`). `#16`/`#17` phụ thuộc `#9` của Phát.
- **Lưu ý:** Dùng lại `authControllerProvider`, `apiClientProvider`, `lib/shared/widgets/*`, `AppRoutes`.

---

## 17. Hướng dẫn riêng cho Cẩm Nhung (`NgoCamNhung`)

- **Issues:** `#20` (`ISS-19`), `#21` (`ISS-20`), `#22` (`ISS-21`), `#23` (`ISS-22`), `#24` (`ISS-23`), `#25` (`ISS-24`).
- **Issue đầu tiên đủ điều kiện:** **`#20` (`ISS-19` — Splash & Onboarding)** (dependency `#6` đã `CLOSED`) và **`#21` (`ISS-20` — Profile & Settings)** (`#4`, `#5`, `#6` đã `CLOSED`).
- **Lưu ý:** Không tự viết lại Auth, GoRouter Auth Guard hoặc DB layer.

---

## 18. Workflow GitHub (NO PULL REQUEST)

1. `git switch develop && git pull --ff-only origin develop`
2. Tạo feature branch: `git switch -c feat/iss-xx-ten-ngan`
3. Code đúng phạm vi Issue, chạy `.\scripts\verify-project.ps1` PASS.
4. Commit & push feature branch: `git push -u origin feat/iss-xx-ten-ngan`.
5. Chờ cả 2 CI jobs (`Flutter Android CI`, `Backend Dart CI`) xanh trên feature branch.
6. Báo Hương review; sau khi duyệt mới fast-forward `develop` (không tạo PR, không force push, không push `main`).

---

## 19. Quy tắc bảo mật

- **Không** commit `.env`, API key, password, Google token, hoặc keystore.
- **Không** gọi Gemini API trực tiếp từ Flutter/APK; **không** gọi Supabase trực tiếp từ Flutter.
- **Không** gửi secret vào chat/báo cáo.

---

## 20. Quy tắc không SQLite

- Không thêm `sqflite`, `sqlite3`, `drift`, `floor`, `moor`, `hive`, `isar`, `objectbox`.
- Dữ liệu học tập dùng API Online-First + Riverpod In-memory Cache (tự xóa khi logout/đổi user). `FlutterSecureStorage` chỉ dùng cho JWT tokens.

---

## 21. Template báo cáo môi trường

Dùng mẫu tại `docs/setup/TEAM_ENVIRONMENT_REPORT_TEMPLATE.md` (điền thông tin máy, versions, kết quả kiểm thử `PASS/FAIL/SKIP`, `TEAM ONBOARDING READY / PARTIALLY READY / BLOCKED`, Issue đầu tiên đề xuất).

---

## 22. Troubleshooting

- **Docker Engine chưa chạy:** Mở Docker Desktop, chờ biểu tượng xanh rồi chạy lại `setup-dev.ps1`.
- **Port `5432` bận:** Kiểm tra PostgreSQL local khác đang chạy trên máy và dừng service trùng hoặc đổi port trong `.env` local.
- **Emulator không kết nối `10.0.2.2:8080`:** Đảm bảo Shelf Backend đang chạy (`dart run bin/server.dart`) và kiểm tra `http://127.0.0.1:8080/health`.
- **Flutter cache permission denied:** Đảm bảo user Windows có quyền Modify trên thư mục Flutter SDK.

---

## 23. Các việc chưa hoàn thành

- Các Issue chức năng của Phát (`#8–#13`), Bích Hợp (`#14–#19`), Cẩm Nhung (`#20–#25`).
- Các Issue kỹ thuật của Leader/Hệ thống: `#7` (E2E cuối dự án), `#27` (Password Reset & Email), `#30` (Distributed Rate Limiting).
- Dữ liệu HSK chính thức (chờ xác minh bản quyền).

---

## 24. Quy trình gửi báo cáo cho Hương

Sau khi chạy Master Onboarding Prompt trên máy bạn, copy toàn bộ báo cáo theo mẫu (đã kiểm tra không chứa password/token/secret) gửi cho Hương qua kênh nhóm để nghiệm thu môi trường trước khi tạo nhánh làm Issue đầu tiên.
