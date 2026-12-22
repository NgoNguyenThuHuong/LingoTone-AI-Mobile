# LingoTone AI Mobile

Ứng dụng di động học tiếng Trung thông minh trên nền tảng **Android**, phát triển bằng **Flutter (Dart)**, kế thừa nghiệp vụ từ hệ thống Web gốc `LingoToneMVC` (lộ trình HSK 1–6, SRS, Gamification và trợ lý AI).

---

## 1. Mục tiêu dự án

- Xây dựng ứng dụng di động giúp người học tiếng Trung theo lộ trình **HSK 1–6** mọi lúc, mọi nơi trên thiết bị Android.
- Tích hợp trí tuệ nhân tạo (**Google Gemini AI**) hỗ trợ hội thoại nhập vai (Roleplay), sửa ngữ pháp, chấm bài viết và giải thích Hán tự.
- Ứng dụng phương pháp lặp lại ngắt quãng (**SRS**) và **Gamification** (XP, Level, Streak, Daily Missions) để tăng khả năng ghi nhớ và duy trì động lực học tập.

---

## 2. Công nghệ sử dụng

- **Frontend Mobile:** Flutter, ngôn ngữ Dart, Material 3 (`material_ui`).
- **Nền tảng mục tiêu:** Android (kiểm thử trên Android Emulator).
- **Kiến trúc mã nguồn:** Feature-first (`config/`, `core/`, `shared/`, `features/`).
- **Backend & AI:** Dart Shelf & Shelf Router, PostgreSQL 16 (Docker local / Supabase Cloud), Google Gemini REST API (qua Backend).
- **Kiến trúc dữ liệu:** Online-first, Riverpod in-memory cache (không dùng SQLite/database offline). Xem [TECHNOLOGY_STACK_V2.md](docs/architecture/TECHNOLOGY_STACK_V2.md), [DATABASE_ENVIRONMENTS_V2.md](docs/architecture/DATABASE_ENVIRONMENTS_V2.md) và [ONLINE_FIRST_POLICY.md](docs/architecture/ONLINE_FIRST_POLICY.md).

---

## 3. Phiên bản môi trường đã kiểm thử thực tế

| Công cụ | Phiên bản đã kiểm thử |
| --- | --- |
| **Flutter** | `3.50.1` (channel `stable`) |
| **Dart SDK** | `3.14.0` (stable) |
| **Android SDK** | `36.0.0` (Platform `android-37.0`, Build-Tools `36.0.0`) |
| **Gradle** | `9.5.0` (AGP `9.3.1`, Kotlin `2.4.20`) |
| **Java (JDK)** | `OpenJDK 25.0.4` (Android Studio JBR) |
| **Git** | `2.56.1` trở lên |

---

## 4. Hướng dẫn cài đặt môi trường & chạy dự án

### 4.1. Cài đặt Flutter và Android SDK
1. Cài đặt **Git** và **Flutter SDK** (`3.50.1` stable), thêm `<flutter_sdk>/bin` vào biến môi trường `PATH`.
2. Cài đặt **Android Studio**, mở **SDK Manager** để cài:
   - Android SDK Platform (API 36 / 37) và Android SDK Build-Tools `36.0.0`.
   - Android Emulator và Android SDK Platform-Tools (`adb`).
3. Chấp nhận Android licenses và kiểm tra môi trường:
   ```bash
   flutter doctor --android-licenses
   flutter doctor -v
   ```

### 4.2. Tạo và khởi động Android Emulator
1. Mở Android Studio -> **Device Manager** -> **Create Virtual Device** (ví dụ `Medium Phone`), chọn System Image Android mới và hoàn tất tạo AVD.
2. Khởi động Emulator từ Android Studio hoặc bằng dòng lệnh:
   ```bash
   flutter emulators
   flutter emulators --launch <emulator_id>
   ```
3. Xác nhận thiết bị đã online:
   ```bash
   adb devices
   flutter devices
   ```

### 4.3. Clone repository và chạy ứng dụng
```bash
# 1. Clone repository
git clone https://github.com/NgoNguyenThuHuong/LingoTone-AI-Mobile.git
cd LingoTone-AI-Mobile

# 2. Cài đặt dependencies
flutter pub get

# 3. Kiểm tra tĩnh & chạy test
flutter analyze
flutter test

# 4. Chạy trên Android Emulator
flutter run
# Hoặc truyền URL Backend qua --dart-define (mặc định: http://10.0.2.2:8080)
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080 --dart-define=APP_ENV=dev
```

---

## 5. Cấu trúc thư mục (Feature-first)

```text
lib/
├── config/                  # Cấu hình app, theme Material 3, routing
├── core/                    # Hạ tầng dùng chung (constants, errors, network, storage, utils)
├── shared/                  # Widget, model, extension dùng chung giữa các feature
├── features/                # Chia theo nghiệp vụ (data / domain / presentation)
│   ├── ai_tutor/
│   ├── auth/
│   ├── character/
│   ├── home/
│   ├── lessons/
│   ├── progress/
│   ├── pronunciation/
│   ├── quiz/
│   └── srs/
├── app.dart                 # Root widget (LingoToneApp)
└── main.dart                # Entry point
```

---

## 6. Trạng thái phát triển hiện tại

### Đã hoàn thành (Phase 0 / 0.1)
- Khởi tạo dự án Flutter `lingotone_mobile` theo cấu trúc Feature-first cho 4 thành viên.
- Thiết lập cấu hình nền tảng: `AppConfig` (`--dart-define`), `AppTheme` (Material 3), `AppRoutes`, và các contract `ApiClient` / `LocalStorage` (skeleton).
- Màn hình khởi chạy `HomePlaceholderPage` và smoke test (`test/widget_test.dart`).
- Xác thực build `app-debug.apk` và chạy thực tế trên Android Emulator.

### Dự kiến phát triển (Các giai đoạn tiếp theo)
- **Auth & Home:** Đăng nhập, Đăng ký, Google Sign-In, Onboarding, Dashboard (XP, Level, Streak, Daily Missions, Leaderboard).
- **Lessons & Progress:** Lộ trình HSK 1–6 (Từ vựng, Ngữ pháp, Hội thoại), API data management với Riverpod in-memory cache (online-first), thống kê tiến độ & Thành tựu.
- **Quiz, SRS & Character:** Dynamic Quiz Arena, Flashcard lặp lại ngắt quãng (SRS), Từ điển Hán tự & Luyện viết tay trên màn hình cảm ứng.
- **AI Tutor & Pronunciation:** AI Roleplay, Writing Coach, Kiểm tra ngữ pháp, Ước lượng HSK, Lộ trình nghề nghiệp và Luyện phát âm/thanh điệu.

---

## 7. Quy trình làm việc nhóm (4 thành viên)

1. **Hệ thống nhánh:**
   - `main`: Nhánh ổn định, chỉ merge từ `develop` khi hoàn thành mốc.
   - `develop`: Nhánh tích hợp chung của cả nhóm.
   - `feat/<issue-id>-<ten-ngan>`: Nhánh phát triển tính năng theo từng GitHub Issue.
   - `fix/<issue-id>-<ten-ngan>`: Nhánh sửa lỗi.
2. **Quy tắc GitHub Issues & Pull Request:**
   - Mỗi công việc đều gắn với một **GitHub Issue** trên GitHub Project của nhóm.
   - Luôn cập nhật nhánh `develop` mới nhất (`git pull origin develop`) trước khi tách nhánh `feat/...`.
   - Không push trực tiếp lên `main` hoặc `develop`; mọi thay đổi phải đi qua **Pull Request**, chạy đạt `flutter analyze` + `flutter test` và được ít nhất 1 thành viên khác review.
3. **Quy tắc bảo mật:**
   - **Tuyệt đối không** commit API Key (Gemini API Key, Google Client Secret), mật khẩu, JWT token, file `.env`, `google-services.json`, `local.properties`, keystore hoặc thông tin kết nối Database lên GitHub.
