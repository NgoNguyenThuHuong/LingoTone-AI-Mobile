# Flutter API Client & Secure Storage Guide (`ISS-04`)

Tài liệu hướng dẫn sử dụng tầng Networking (`DioApiClient`, `AuthInterceptor`) và lưu trữ JWT (`SecureTokenStorage`) cho 4 thành viên (`Phát`, `Hợp`, `Nhung`, `Hương`).

---

## 1. Cấu hình môi trường & Base URL
- Định nghĩa tại `lib/config/app_config.dart`:
  - **Android Emulator:** mặc định `http://10.0.2.2:8080`.
  - **Thiết bị thật / Staging / Production:** truyền qua `--dart-define`:
    ```bash
    flutter run --dart-define=API_BASE_URL=https://api.example.com --dart-define=APP_ENV=production
    ```
  - Khi `APP_ENV=production` (hoặc `prod`), `AppConfig.validateApiBaseUrl` **bắt buộc `https://`**.
  - Cleartext HTTP chỉ được bật trong `android/app/src/debug/AndroidManifest.xml`.
  - Timeouts mặc định: `connectTimeout = 15s`, `receiveTimeout = 15s`, `sendTimeout = 15s`.

---

## 2. Khởi tạo `SecureTokenStorage` & `DioApiClient`

```dart
final tokenStorage = SecureTokenStorage();
final apiClient = DioApiClient(
  tokenStorage: tokenStorage,
  onSessionExpired: () {
    // Điều hướng về màn hình Login (sẽ nối vào GoRouter/Riverpod ở ISS-05)
  },
);
final authDataSource = AuthRemoteDataSource(
  apiClient: apiClient,
  tokenStorage: tokenStorage,
);
```

- `SecureTokenStorage` sử dụng `FlutterSecureStorage` (Android Keystore), **không dùng `SharedPreferences`**, không lưu mật khẩu, không log token.
- `AuthInterceptor` tự động:
  - Gắn `Authorization: Bearer <accessToken>` cho các endpoint cùng origin (không bao giờ gửi tới host ngoài, tắt `followRedirects: false`).
  - Bỏ qua các endpoint public auth (`/api/v1/auth/login`, `/register`, `/google`, `/refresh`, `/forgot-password`).
  - Xử lý **single-flight refresh** khi gặp HTTP `401` (nhiều request `401` đồng thời chỉ gọi `/api/v1/auth/refresh` 1 lần).
  - Không refresh trên `403`, không retry vô hạn, giữ nguyên session nếu refresh gặp lỗi mạng tạm thời, và xóa session nếu refresh bị server từ chối (`401`).

---

## 3. Auth (`AuthRemoteDataSource`)
- `register(email: ..., password: ..., displayName: ...)`
- `login(email: ..., password: ...)`
- `loginWithGoogle(idToken: ...)`
- `getCurrentUser()` (`GET /api/v1/auth/me`)
- `logout()` — gọi `notifyLogout()` để vô hiệu hóa mọi refresh đang chạy song song, gọi `POST /api/v1/auth/logout`, và xóa `SecureTokenStorage`.

---

## 4. Gọi Protected Endpoints, Typed Parsing, Pagination & Cancellation

```dart
// 1. Typed GET
final envelope = await apiClient.requestTyped<Map<String, dynamic>>(
  'GET',
  ApiEndpoints.homeDashboard,
  parser: (data) => data as Map<String, dynamic>,
);

// 2. Paginated GET
final pageResult = await apiClient.getPaginated<Map<String, dynamic>>(
  ApiEndpoints.characters,
  page: 1,
  pageSize: 20,
  queryParameters: {'search': '好', 'hsk': 1},
  itemParser: (item) => item,
);

// 3. Cancellation
final cancelToken = CancelToken();
await apiClient.get(ApiEndpoints.lessons, cancelToken: cancelToken);
```

---

## 5. Xử lý lỗi & Mutation khi hết hạn phiên
- Mọi lỗi được chuẩn hóa thành `AppException(message, type: AppErrorType.*, statusCode, code)`:
  - `network`, `timeout`, `badRequest` (400), `unauthorized` (401), `sessionExpired`, `forbidden` (403), `notFound` (404), `conflict` (409), `unprocessableEntity` (422), `rateLimited` (429), `notImplemented` (501), `server` (500/503), `storageFailure`, `cancelled`.
- **Mutation (`POST`/`PUT`/`PATCH`/`DELETE`):** Để tránh ghi trùng dữ liệu, `AuthInterceptor` **không tự động retry** mutation sau khi refresh token; nếu gặp `code == 'TOKEN_REFRESHED_RETRY_REQUIRED'`, UI/controller thông báo người dùng hoặc chủ động thực hiện lại thao tác một cách an toàn.

---

## 6. Định hướng tích hợp cho nhóm
- **Hợp (`ISS-13`..`ISS-17`):** Dùng `AuthRemoteDataSource` cho Login/Register và `DioApiClient` cho Dashboard, HSK, Lessons, Quiz, Characters.
- **Nhung (`ISS-20`..`ISS-23`):** Dùng `DioApiClient` cho Profile, Missions, Achievements, Leaderboard, Progress, SRS.
- **Phát (`ISS-08`..`ISS-12`):** Dùng `DioApiClient` cho API Data Management & In-memory Cache (online-first), SRS, Quiz và `/api/v1/ai/*`.
