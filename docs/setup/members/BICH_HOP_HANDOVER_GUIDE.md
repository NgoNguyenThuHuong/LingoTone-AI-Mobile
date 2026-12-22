# Hướng dẫn Bàn giao — Bích Hợp (`bichhop05`)

- **Thành viên:** Bích Hợp (`bichhop05`)
- **Vai trò:** Flutter Core UI & Integration (`write`)
- **Danh sách Issues được giao (tất cả đang `OPEN`):**
  1. `#14` (`ISS-13`, `M2`, `MEDIUM`): Màn hình Đăng nhập, Đăng ký & Quên mật khẩu — Dependencies: `#5`, `#6` (đều đã `CLOSED`) → **Issue đầu tiên đủ điều kiện!**
  2. `#15` (`ISS-14`, `M2`, `MEDIUM`): Màn hình Trang chủ Dashboard — Dependencies: `#5`, `#6` (đều đã `CLOSED`) → **Đủ điều kiện ngay!**
  3. `#16` (`ISS-15`, `M2`, `EASY`): Màn hình Lộ trình HSK 1–6 & Danh sách Bài học — Dependencies: `#6`, `#9` (chờ `#9` của Phát cho Data Cache)
  4. `#17` (`ISS-16`, `M2`, `MEDIUM`): Màn hình Chi tiết Bài học (Từ vựng, Ngữ pháp, Hội thoại) — Dependencies: `#6`, `#9`, `#16`
  5. `#18` (`ISS-17`, `M3`, `MEDIUM`): Màn hình Quiz Arena, Trắc nghiệm & Từ điển Hán tự — Dependencies: `#6`, `#10`, `#17`
  6. `#19` (`ISS-18`, `M5`, `EASY`): Loading/Empty/Error states & Widget Test cho Auth, Home, Lessons — Dependencies: `#14–#17`
- **Thứ tự thực hiện đề xuất:** `#14` (`ISS-13`) → `#15` (`ISS-14`) → `#16` (`ISS-15`, sau khi `#9` xong) → `#17` → `#18` → `#19`.
- **Required Tools:** Flutter `3.50.1`, Dart `3.14.0`, Android Studio + SDK/Emulator, Git, `gh`, Docker Desktop (PostgreSQL 16 local).
- **API Contracts & Quy tắc kiến trúc:**
  - Tái sử dụng `authControllerProvider`, `apiClientProvider` (`DioApiClient`), `AppRoutes`, và `lib/shared/widgets/*`.
  - Không tạo `Dio` hoặc `FlutterSecureStorage` riêng; không gọi Supabase trực tiếp; không dùng SQLite.
- **Files được phép sửa theo scope:** `lib/features/auth/presentation/screens/*`, `lib/features/home/presentation/*`, `lib/features/lessons/presentation/*`, `lib/features/quiz/presentation/*`, `lib/features/character/presentation/*`, `test/features/*`.
- **Shared files cần phối hợp Hương:** `lib/config/routes/app_router.dart`, `lib/config/routes/app_routes.dart`, `lib/shared/widgets/*`, `lib/config/theme/*`.
- **Tests & Acceptance:** Chạy `.\scripts\verify-project.ps1` và kiểm thử trên Android Emulator với Backend local trước khi push feature branch và báo Hương review.
