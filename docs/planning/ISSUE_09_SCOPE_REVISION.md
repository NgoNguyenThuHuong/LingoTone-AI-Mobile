# Issue #9 (`ISS-08`) Scope Revision Proposal

> **Trạng thái:** Đề xuất cho Phase V2.1 (Chờ Project Owner phê duyệt; chưa cập nhật trực tiếp lên GitHub Issue #9 cho đến Phase V2.5).

---

## 1. Thông tin giữ nguyên

- **Issue Number:** `#9`
- **Issue ID:** `ISS-08`
- **Assignee:** `@Nguyen-Truong-Phat`
- **Milestone:** `M2 — Learning Modules`
- **Dependencies:** `#4` (`ISS-03` — Core REST APIs), `#5` (`ISS-04` — Dio & Secure Storage), `#6` (`ISS-05` — Riverpod & GoRouter)

---

## 2. Đề xuất Title mới

`[ISS-08] [Lessons & Audio] API Data Management, In-memory Cache & TTS`

---

## 3. Phạm vi công việc mới (Scope)

Loại bỏ hoàn toàn SQLite (`sqflite`) và hàng đợi đồng bộ offline. Tập trung vào:

1. **API Data Management:** Fetch dữ liệu HSK levels, bài học, từ vựng, ngữ pháp, hội thoại từ Backend REST API (`/api/v1/hsk/levels`, `/api/v1/lessons*`, `/api/v1/vocabularies*`) thông qua `apiClientProvider` (`DioApiClient`).
2. **State & In-memory Cache (Riverpod):**
   - Quản lý trạng thái `loading`, `empty`, `error` và `retry`.
   - Cache dữ liệu trong bộ nhớ (RAM) bằng Riverpod để tối ưu chuyển màn hình trong cùng phiên.
   - Hỗ trợ cache invalidation / manual refresh.
   - Tự động xóa/invalidate toàn bộ cache người dùng khi logout hoặc đổi tài khoản (lắng nghe `authControllerProvider`).
3. **Network Failure Handling:** Xử lý mất kết nối an toàn, không crash, không báo lưu tiến độ/XP thành công giả.
4. **Chinese TTS (`flutter_tts`):**
   - Đóng gói `TtsService` (`zh-CN`) phục vụ màn hình chi tiết bài học (`ISS-16`) và luyện phát âm (`ISS-12`).
   - Kiểm tra khả năng hỗ trợ ngôn ngữ/voice tiếng Trung trên thiết bị và xử lý graceful fallback khi thiếu voice hoặc TTS không khả dụng.
5. **Testing & Documentation:** Viết unit/widget tests cho repository, Riverpod cache/invalidation, và `TtsService` (mock); bổ sung tài liệu hướng dẫn tích hợp cho Hợp (`ISS-15`, `ISS-16`).

---

## 4. Acceptance Criteria mới

1. Không sử dụng SQLite (`sqflite`) hoặc bất kỳ database offline thay thế nào.
2. Dữ liệu học tập được lấy trực tiếp từ Backend REST API.
3. Cache chỉ tồn tại trong bộ nhớ (Riverpod), không lưu persistent DB.
4. Cache không bị chia sẻ giữa các tài khoản (tự động xóa khi logout/đổi tài khoản).
5. Các trạng thái loading, empty, error và retry hoạt động đúng.
6. Ứng dụng không crash khi mất kết nối mạng.
7. Không báo cáo lưu tiến độ hoặc XP thành công giả khi API thất bại.
8. TTS phát âm tiếng Trung hoạt động trên thiết bị/Emulator có hỗ trợ voice `zh-CN`.
9. Có xử lý trường hợp thiết bị thiếu voice tiếng Trung hoặc TTS không khả dụng.
10. Unit/widget tests liên quan đều PASS.
11. Có tài liệu hướng dẫn tích hợp cho các Issue phụ thuộc (`ISS-12`, `ISS-15`, `ISS-16`).

---

## 5. Đánh giá Difficulty & Estimate

- **Đề xuất chính thức (tạm giữ theo phê duyệt Reviewer):** `Difficulty: HARD`, `Estimate: 12h`.
- **Phương án tham khảo (chờ Reviewer xem xét sau):** `Difficulty: MEDIUM`, `Estimate: 10h` với breakdown:
  - API Data Management & Riverpod in-memory cache + auth-scoped invalidation (`3.5h`)
  - Loading/Empty/Error/Retry & network failure handling (`1.5h`)
  - `TtsService` (`flutter_tts`, `zh-CN`, kiểm tra thiếu voice & fallback) (`2.5h`)
  - Unit/Widget tests (mock API + Riverpod isolation + mock TTS) (`1.5h`)
  - Tài liệu hướng dẫn tích hợp cho `#13`, `#16`, `#17` (`1.0h`)
