# Technology Stack V2 — LingoTone AI Mobile

> **Trạng thái:** Chính thức (Approved by Project Owner `NgoNguyenThuHuong` — Phase V2.1)
> **Kiến trúc tổng thể:** Online-First Client–Server (không dùng SQLite / database offline trên thiết bị)

---

## 1. Kiến trúc tổng thể (Architecture V2)

```text
Flutter Mobile (Android)
   │  Dio REST API (HTTPS / JSON + JWT Bearer)
   ▼
Dart Shelf Backend (shelf + shelf_router)
   ├──► PostgreSQL 16 (Docker local / CI / Supabase Cloud)
   └──► Google Gemini REST API (server-side only)
```

- **Flutter Mobile không kết nối trực tiếp** tới PostgreSQL, Supabase Data API hoặc Google Gemini API.
- **Database credentials, JWT secrets và Gemini API Key** chỉ được lưu và quản lý ở Backend (`backend/.env` hoặc environment variables).

---

## 2. Stack chi tiết theo tầng

| Tầng | Công nghệ chính thức | Ghi chú & Chính sách |
|---|---|---|
| **Mobile Frontend** | Flutter `3.50.1`, Dart `3.14.0`, Material 3 (`material_ui`) | Chỉ chạy Android (debug/release APK). |
| **State & In-memory Cache** | `flutter_riverpod` (`^3.5.0`) | Quản lý state + cache dữ liệu học tập trong RAM (xem [ONLINE_FIRST_POLICY.md](ONLINE_FIRST_POLICY.md)). |
| **Navigation** | `go_router` (`^18.2.0`) | Auth Guard tập trung + 4-tab `StatefulShellRoute`. |
| **Networking** | `dio` (`^5.11.1`) | `DioApiClient` + `AuthInterceptor` single-flight JWT refresh. |
| **Secure Token Storage** | `flutter_secure_storage` (`^11.2.0`) | Chỉ lưu JWT session (`AuthSession`) qua Android Keystore. **Không** lưu bài học/từ vựng/tiến độ. |
| **Google Sign-In (Client)** | `google_sign_in` (`^7.2.0`) | Lấy Google ID Token gửi lên Backend `/api/v1/auth/google`. |
| **TTS & STT (Giữ nguyên)** | `flutter_tts` (`ISS-08`), `speech_to_text` (`ISS-12`) | Tích hợp ở các Issue tương ứng của Phát; không dùng điểm ngẫu nhiên. |
| **Backend Server** | Dart `3.14.0`, `shelf` (`^1.4.3`), `shelf_router` (`^1.1.5`), `http` (`^1.7.0`) | REST API chuẩn envelope JSON. Chưa triển khai hosting công khai ở Phase V2.1. |
| **Authentication** | `dart_jsonwebtoken` (`^3.4.1`), `cryptography` (`^2.9.0`) | JWT Access/Refresh Token rotation + Google OAuth. **Không** chuyển sang Supabase Auth. |
| **Database** | PostgreSQL 16 (`postgres: ^3.7.1`) | Docker PostgreSQL (local/CI) + Supabase Free PostgreSQL (demo/cloud sau này). |

---

## 3. Công nghệ bị loại bỏ / không sử dụng

- **SQLite (`sqflite`, `sqlite3`, `sqflite_common`, `drift`, `floor`, `moor`, `SQLCipher`):** Loại bỏ khỏi kế hoạch và kiến trúc. Không dùng để lưu bài học, từ vựng hoặc hàng đợi đồng bộ offline.
- **Database local thay thế (`Hive`, `Isar`, `ObjectBox`, `Sembast`, JSON file persistent DB):** Không sử dụng.
- **Supabase Auth & Flutter Supabase SDK (`supabase_flutter`):** Không sử dụng. Authentication do Dart Shelf Backend đảm nhiệm hoàn toàn.
- **ASP.NET Core (`LingoToneMVC`):** Chỉ là tài liệu/source tham khảo nghiệp vụ từ đồ án Web cũ, không dùng trong dự án Mobile.
