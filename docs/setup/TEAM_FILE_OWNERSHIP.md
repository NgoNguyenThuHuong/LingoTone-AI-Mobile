# Team File Ownership & Conflict Prevention — LingoTone AI Mobile

Tài liệu phân định phạm vi file theo kiến trúc thực tế để **4 thành viên** lập trình song song mà không ghi đè hoặc xung đột kiến trúc.

---

## 1. Phân định phạm vi theo thành viên

### 1.1. Hương (`NgoNguyenThuHuong`) — Core & Foundation (`#2–#7`)
- `lib/core/providers/core_providers.dart`, `lib/core/network/*`, `lib/core/storage/*`, `lib/core/errors/*`
- `lib/features/auth/presentation/providers/auth_provider.dart`
- `lib/config/routes/app_router.dart`, `lib/config/routes/app_routes.dart`
- `lib/config/theme/*`, `lib/shared/widgets/*`
- `database/*`, `backend/lib/core/*`, `backend/lib/modules/*` (Core M1), `.github/workflows/*`, `scripts/*`

### 1.2. Phát (`Nguyen-Truong-Phat`) — AI, Data Cache, Practice & Native (`#8–#13`)
- **Backend AI (`ISS-07`):** `backend/lib/modules/ai/*` (Gemini HTTP service, `/api/v1/ai/*`)
- **Mobile Features:**
  - `lib/features/lessons/data/*` & `lib/core/services/tts_service.dart` (API Data Management, Riverpod In-memory Cache & TTS — `ISS-08`)
  - `lib/features/practice/*` / `lib/features/srs/*` / `lib/features/quiz/*` (SRS, Notification, Quiz Engine — `ISS-09`)
  - `lib/features/ai_tutor/*` (AI Roleplay, Writing Coach, Grammar, HSK Estimator, Career — `ISS-10`, `ISS-11`)
  - `lib/features/pronunciation/*` & `lib/features/writing/*` (STT & Canvas Hán tự — `ISS-12`)

### 1.3. Bích Hợp (`bichhop05`) — UI Core (`#14–#19`)
- `lib/features/auth/presentation/screens/*` (Login, Register, Forgot Password UI — `ISS-13`)
- `lib/features/home/presentation/*` (Dashboard UI — `ISS-14`)
- `lib/features/lessons/presentation/*` (HSK 1–6, Lessons List, Lesson Detail — `ISS-15`, `ISS-16`)
- `lib/features/quiz/presentation/*` & `lib/features/character/presentation/*` (`ISS-17`)
- `test/features/*` (Widget tests Auth, Home, Lessons — `ISS-18`)

### 1.4. Cẩm Nhung (`NgoCamNhung`) — UI Features (`#20–#25`)
- `lib/features/onboarding/presentation/*` & Splash (`ISS-19`)
- `lib/features/profile/presentation/*` & `lib/features/settings/presentation/*` (`ISS-20`)
- `lib/features/gamification/presentation/*` (Daily Missions, Achievements, Leaderboard — `ISS-21`, `ISS-22`)
- `lib/features/progress/presentation/*` (Progress charts `fl_chart` — `ISS-22`)
- `lib/features/srs/presentation/*` (SRS Flashcard UI — `ISS-23`)
- `test/features/*` & Emulator UI QA (`ISS-24`)

---

## 2. File dùng chung dễ xung đột & Quy tắc phối hợp

| File dùng chung | Rủi ro xung đột | Quy trình phối hợp |
|---|---|---|
| `pubspec.yaml` & `pubspec.lock` | Thêm package trùng/xung đột version | Báo Leader trước khi `flutter pub add`; không chạy `pub upgrade`. |
| `lib/config/routes/app_router.dart` & `app_routes.dart` | Thay `RoutePlaceholderPage` cùng lúc | Chỉ sửa đúng nhánh `GoRoute` của Issue mình; không đổi Auth Guard. |
| `lib/core/providers/core_providers.dart` | Tạo provider trùng hoặc phá DI | Dùng lại `apiClientProvider`, `authControllerProvider`; không tạo `Dio` hoặc `TokenStorage` riêng. |
| `lib/shared/widgets/*` & `lib/config/theme/*` | Sửa component làm vỡ màn hình khác | Ưu tiên dùng sẵn; nếu cần mở rộng, báo Leader trước. |
| `backend/lib/routes/*` & `database/migrations/*` | Trùng route hoặc số migration | Phối hợp Leader cấp số migration và kiểm tra API Contract. |
| `.github/workflows/*` | Hỏng Required Status Checks | Không tự sửa workflow ngoài `ISS-06`. |
