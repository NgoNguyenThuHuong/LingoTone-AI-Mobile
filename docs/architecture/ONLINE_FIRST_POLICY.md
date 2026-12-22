# Online-First & In-Memory Cache Policy — LingoTone AI Mobile

> **Phạm vi:** Quy định kiến trúc bắt buộc cho tầng dữ liệu Flutter (`ISS-08` và các module UI `ISS-13`..`ISS-24`).

---

## 1. Nguyên tắc Online-First

1. **Backend là nguồn dữ liệu chính thức (Single Source of Truth):** Mọi dữ liệu bài học, từ vựng, tiến độ, XP, streak và AI đều được đọc/ghi qua Dart Shelf REST API (`DioApiClient`).
2. **Không hỗ trợ học offline đầy đủ:** Ứng dụng không lưu SQLite, Hive, Isar, ObjectBox hay JSON file làm cơ sở dữ liệu bài học offline, và không xếp hàng đợi đồng bộ tiến độ offline.
3. **Không báo cáo thành công giả:** Không hiển thị hoàn thành bài học, cộng XP hoặc lưu tiến độ thành công nếu Backend chưa trả về xác nhận HTTP 2xx.
4. **Không tự động retry mutation có nguy cơ ghi trùng:** Theo chính sách `AuthInterceptor`, các request `POST`/`PUT`/`PATCH`/`DELETE` không tự động retry mù quáng sau lỗi mạng hoặc refresh token; UI/Controller phải để người dùng chủ động thử lại an toàn.

---

## 2. Chính sách In-Memory Cache (Riverpod)

1. **Chỉ tồn tại trong bộ nhớ (RAM):** Sử dụng Riverpod providers (`AsyncNotifier` / `Notifier` / `FutureProvider`) để giữ cache tạm thời trong phiên chạy hiện tại. Dữ liệu cache không được cam kết tồn tại sau khi đóng app.
2. **Cô lập theo tài khoản người dùng:**
   - Khi người dùng **logout**, **session expired** hoặc **đổi tài khoản**, toàn bộ provider chứa dữ liệu học tập/cá nhân của người dùng cũ **bắt buộc phải được invalidate/reset**.
   - Tuyệt đối không hiển thị dữ liệu cache của tài khoản cũ cho tài khoản mới.
3. **Cache Invalidation & Refresh:**
   - Hỗ trợ pull-to-refresh hoặc nút làm mới để tải lại dữ liệu mới nhất từ Backend.
   - Sau các mutation thành công (ví dụ hoàn thành bài học, claim mission, review SRS), invalidate các provider liên quan (dashboard, lessons, progress).

---

## 3. Trạng thái UI bắt buộc

Mọi màn hình đọc dữ liệu từ API phải xử lý đầy đủ 4 trạng thái bằng Shared UI (`lib/shared/widgets/`):
- **Loading:** `AppLoading`
- **Empty:** `AppEmptyState` (ví dụ khi danh sách rỗng `[]`)
- **Error:** `AppErrorState` kèm nút **Thử lại (Retry)**
- **Success / Data:** Hiển thị nội dung; không crash khi mất kết nối mạng.
