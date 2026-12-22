# Hướng dẫn Bàn giao — Phát (`Nguyen-Truong-Phat`)

- **Thành viên:** Nguyễn Trường Phát (`Nguyen-Truong-Phat`)
- **Vai trò:** AI, API Data Management, Practice & Native (`write`)
- **Danh sách Issues được giao (tất cả đang `OPEN`):**
  1. `#8` (`ISS-07`, `M3`, `HARD`): Backend Dart Gemini AI Service & `/api/v1/ai/*` — Dependencies: `#3`, `#4` (đều đã `CLOSED`) → **Issue đầu tiên đủ điều kiện!**
  2. `#9` (`ISS-08`, `M2`, `HARD`): API Data Management, Riverpod In-memory Cache & TTS *(đã đổi scope bỏ SQLite)* — Dependencies: `#4`, `#5`, `#6` (đều đã `CLOSED`) → **Đủ điều kiện ngay!**
  3. `#10` (`ISS-09`, `M3`, `VERY HARD`): SRS Algorithm, Local Notification & Dynamic Quiz Engine — Dependencies: `#4`, `#5`, `#6`
  4. `#11` (`ISS-10`, `M3`, `VERY HARD`): AI Roleplay (Text + TTS/STT) & lưu XP — Dependencies: `#8`, `#9`
  5. `#12` (`ISS-11`, `M3`, `HARD`): AI Writing Coach, Grammar Check, HSK Estimator & Career Roadmap — Dependencies: `#8`
  6. `#13` (`ISS-12`, `M3`, `VERY HARD`): Luyện phát âm (STT) & Canvas luyện viết Hán tự — Dependencies: `#6`, `#9`
- **Thứ tự thực hiện đề xuất:** `#8` (`ISS-07`) → `#9` (`ISS-08`) → `#10` (`ISS-09`) → `#11` / `#12` / `#13`.
- **Required Tools:** Flutter `3.50.1`, Dart `3.14.0`, Android Studio + SDK/Emulator, Git, `gh`, Docker Desktop (PostgreSQL 16 local).
- **API Contracts & Quy tắc kiến trúc:**
  - Gemini API chỉ gọi từ Dart Shelf Backend (`backend/lib/modules/ai/*`), **tuyệt đối không** gọi từ Flutter/APK.
  - `ISS-08`: Online-first qua `DioApiClient` (`apiClientProvider`), cache trên RAM bằng Riverpod (xóa khi logout/đổi user), `flutter_tts` (`zh-CN`). **Không SQLite/sqflite.**
- **Files được phép sửa theo scope:** `backend/lib/modules/ai/*`, `lib/features/lessons/data/*`, `lib/core/services/tts_service.dart`, `lib/features/practice/*`, `lib/features/srs/*`, `lib/features/quiz/*`, `lib/features/ai_tutor/*`, `lib/features/pronunciation/*`, `lib/features/writing/*`.
- **Shared files cần phối hợp Hương:** `pubspec.yaml`, `backend/pubspec.yaml`, `backend/lib/router/app_router.dart`, `lib/config/routes/*`, `lib/core/providers/core_providers.dart`.
- **Tests & Acceptance:** Chạy `.\scripts\verify-project.ps1` (Backend `93+` tests + Flutter `22+` tests + Debug APK) trước khi push feature branch và báo Hương review.
