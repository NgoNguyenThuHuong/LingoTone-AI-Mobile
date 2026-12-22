# Hướng dẫn Bàn giao — Cẩm Nhung (`NgoCamNhung`)

- **Thành viên:** Ngô Cẩm Nhung (`NgoCamNhung`)
- **Vai trò:** Flutter Personalization, Gamification & UI QA (`write` — đã chấp nhận invitation)
- **Danh sách Issues được giao (tất cả đang `OPEN`):**
  1. `#20` (`ISS-19`, `M4`, `VERY EASY`): Màn hình Splash Screen & Onboarding 3 bước — Dependencies: `#6` (đã `CLOSED`) → **Issue đầu tiên đủ điều kiện!**
  2. `#21` (`ISS-20`, `M4`, `VERY EASY`): Màn hình Hồ sơ cá nhân (Profile) & Cài đặt (Settings) — Dependencies: `#4`, `#5`, `#6` (đều đã `CLOSED`) → **Đủ điều kiện ngay!**
  3. `#22` (`ISS-21`, `M4`, `EASY`): Màn hình Nhiệm vụ hằng ngày & Thành tựu — Dependencies: `#4`, `#6` (đều đã `CLOSED`)
  4. `#23` (`ISS-22`, `M4`, `EASY`): Màn hình Bảng xếp hạng & Thống kê tiến độ (`fl_chart`) — Dependencies: `#4`, `#6`
  5. `#24` (`ISS-23`, `M4`, `EASY`): Giao diện Thẻ Flashcard SRS (Lật thẻ & nút đánh giá) — Dependencies: `#6`, `#10` (chờ `#10` của Phát)
  6. `#25` (`ISS-24`, `M5`, `VERY EASY`): Kiểm thử UI trên Android Emulator, Widget Test & sửa lỗi UI — Dependencies: `#20–#24`
- **Thứ tự thực hiện đề xuất:** `#20` (`ISS-19`) → `#21` (`ISS-20`) → `#22` (`ISS-21`) → `#23` (`ISS-22`) → `#24` (`ISS-23`) → `#25` (`ISS-24`).
- **Required Tools:** Flutter `3.50.1`, Dart `3.14.0`, Android Studio + SDK/Emulator, Git, `gh`, Docker Desktop (PostgreSQL 16 local).
- **API Contracts & Quy tắc kiến trúc:**
  - Tái sử dụng `authControllerProvider`, `apiClientProvider`, `lib/shared/widgets/*`, `lib/config/theme/*`.
  - Không tự xây dựng lại authentication, GoRouter Auth Guard hoặc database layer; không dùng SQLite.
- **Files được phép sửa theo scope:** `lib/features/onboarding/presentation/*`, `lib/features/profile/presentation/*`, `lib/features/settings/presentation/*`, `lib/features/gamification/presentation/*`, `lib/features/progress/presentation/*`, `lib/features/srs/presentation/*`, `test/features/*`.
- **Shared files cần phối hợp Hương:** `pubspec.yaml` (nếu thêm `fl_chart`), `lib/config/routes/app_router.dart`, `lib/shared/widgets/*`, `lib/config/theme/*`.
- **Tests & Acceptance:** Chạy `.\scripts\verify-project.ps1` và kiểm thử trên Android Emulator trước khi push feature branch và báo Hương review.
