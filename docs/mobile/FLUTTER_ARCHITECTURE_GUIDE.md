# Flutter Architecture Guide — LingoTone AI Mobile

Tài liệu hướng dẫn kiến trúc nền tảng Flutter (`Phase 1.5 — ISS-05`) dành cho cả nhóm phát triển (**Hương, Phát, Bích Hợp, Cẩm Nhung**).

> **Nguyên tắc bắt buộc:** Toàn bộ ứng dụng Mobile sử dụng **Flutter + Dart + Riverpod + GoRouter + Dio + FlutterSecureStorage**. Không dùng WebView, không tạo thêm `Dio` hoặc `TokenStorage` instance riêng lẻ gây xung đột Refresh Token Rotation.

---

## 1. Cấu trúc thư mục hiện tại

```text
lib/
├── main.dart                                  # Khởi chạy app trong ProviderScope
├── app.dart                                   # LingoToneApp (MaterialApp.router + autoRestoreSession)
├── config/
│   ├── app_config.dart                        # API Base URL, timeouts, env flags
│   ├── routes/
│   │   ├── app_routes.dart                    # Constants đường dẫn + sanitizeRedirectTarget
│   │   └── app_router.dart                    # GoRouter tập trung + Auth Guard + 4-tab Navigation Shell
│   └── theme/
│       ├── app_colors.dart                    # Bảng màu Material 3 (Light & Dark)
│       ├── app_spacing.dart                   # Tokens khoảng cách (xs..xxl)
│       ├── app_radius.dart                    # Tokens bo góc (sm..full)
│       ├── app_typography.dart                # Typography tối ưu tiếng Việt, Pinyin, Hán tự
│       └── app_theme.dart                     # AppTheme.lightTheme & AppTheme.darkTheme
├── core/
│   ├── constants/                             # api_endpoints.dart, app_constants.dart
│   ├── errors/                                # app_exception.dart (AppErrorType)
│   ├── network/                               # api_client.dart, dio_api_client.dart, auth_interceptor.dart
│   ├── providers/
│   │   └── core_providers.dart                # DI tập trung cho Config, Storage, Dio, AuthRemoteDataSource
│   ├── storage/                               # secure_token_storage.dart, local_storage.dart
│   └── utils/                                 # logger.dart
├── features/
│   ├── auth/
│   │   ├── data/                              # auth_models.dart, auth_remote_data_source.dart
│   │   └── presentation/providers/
│   │       └── auth_provider.dart             # AuthStatus, AuthState, AuthController
│   ├── auth_debug/                            # Debug-only OAuth & SecureStorage verification page
│   └── home/                                  # Placeholder chờ ISS-14
└── shared/
    └── widgets/
        ├── app_button.dart                    # Primary / Outlined / Text + loading/disabled
        ├── app_card.dart                      # Material 3 card container
        ├── app_dialog.dart                    # AppDialog.confirm(...)
        ├── app_empty_state.dart               # Empty state chuẩn
        ├── app_error_state.dart               # Error state + Retry button
        ├── app_loading.dart                   # Loading indicator + Semantic label
        ├── app_scaffold.dart                  # Scaffold chuẩn + SafeArea + padding
        ├── app_snackbar.dart                  # AppSnackbar.showSuccess / showError / showInfo
        ├── app_text_field.dart                # Input field chuẩn + validation + password toggle
        ├── route_placeholder_page.dart        # Khung màn hình chờ & AppSplashView
        ├── section_header.dart                # Tiêu đề phân mục + action link
        └── shared_widgets.dart                # Barrel export toàn bộ Shared UI
```

---

## 2. Riverpod Dependency Injection (`core_providers.dart`)

Toàn bộ ứng dụng dùng **duy nhất 1** `SecureTokenStorage`, `DioApiClient`, `AuthInterceptor`, `AuthController` và `GoRouter`:

| Provider | Kiểu | Vai trò |
|---|---|---|
| `appConfigProvider` | `Provider<AppConfig>` | Đọc cấu hình môi trường (`apiBaseUrl`, timeouts). |
| `tokenStorageProvider` | `Provider<TokenStorage>` | Lưu/đọc/xóa JWT session qua `FlutterSecureStorage`. |
| `dioApiClientProvider` | `Provider<DioApiClient>` | Client gọi REST API có gắn `AuthInterceptor` single-flight refresh. |
| `apiClientProvider` | `Provider<ApiClient>` | Alias trừu tượng hóa `DioApiClient` cho các feature repository. |
| `authRemoteDataSourceProvider` | `Provider<AuthRemoteDataSource>` | Gọi `/api/v1/auth/*` (register, login, google, me, logout). |
| `authControllerProvider` | `NotifierProvider<AuthController, AuthState>` | Quản lý trạng thái xác thực toàn app. |
| `appRouterProvider` | `Provider<GoRouter>` | Router duy nhất lắng nghe `authControllerProvider`. |
| `themeModeProvider` | `NotifierProvider<ThemeModeController, ThemeMode>` | Quản lý Light / Dark / System theme. |

---

## 3. `AuthController` & `AuthState`

### Các trạng thái (`AuthStatus`)
- `initializing`: Đang kiểm tra session trong `FlutterSecureStorage` lúc khởi động.
- `unauthenticated`: Chưa đăng nhập hoặc session hết hạn/đã logout.
- `authenticating`: Đang thực hiện login/register/Google OAuth.
- `authenticated`: Đã xác thực (`AuthUserModel` hợp lệ).
- `error`: Lỗi xác thực có thông báo (sai mật khẩu, email trùng, ...).
- `recoverableNetworkError`: Khởi động app có token nhưng mất mạng/server chưa sẵn sàng — giữ session để người dùng bấm **Thử lại** mà không bắt đăng nhập lại.
- `storageError`: Lỗi đọc `FlutterSecureStorage` — hiển thị màn hình thử lại an toàn.

### Cơ chế chống race condition (`_sessionEpoch`)
- Mỗi lần `logout()` hoặc `handleSessionExpired()` chạy, `_sessionEpoch` tăng lên.
- Các tác vụ async đang chạy (`restoreSession()`, `login()`, `register()`, `loginWithGoogle()`) nếu hoàn tất sau khi `_sessionEpoch` đã đổi sẽ tự hủy kết quả, không ghi đè trạng thái đã đăng xuất.

---

## 4. GoRouter, Auth Guard & Navigation Shell

- **Public routes (`AppRoutes.isPublicPath`)**: `/`, `/onboarding`, `/login`, `/register`, và `/debug/auth` (chỉ mount khi `kDebugMode == true`).
- **Protected routes**: `/dashboard`, `/lessons`, `/ai-tutor`, `/progress`, `/hsk-levels`, `/lessons/:id`, `/quiz`, `/character`, `/srs`, `/missions`, `/achievements`, `/leaderboard`, `/profile`, `/settings`.
- **Auth Guard**:
  - `initializing` / `recoverableNetworkError` (khi chưa authenticated) -> giữ tại `/`.
  - Chưa đăng nhập truy cập route bảo vệ -> chuyển về `/login?from=<encoded-path>`.
  - `AppRoutes.sanitizeRedirectTarget()` chặn URL ngoài (`http://...`, `//...`) để chống Open Redirect.
  - Đã đăng nhập truy cập `/`, `/login`, `/register` -> chuyển vào `from` hợp lệ hoặc `/dashboard`.
- **Navigation Shell**: `StatefulShellRoute.indexedStack` với 4 tab chính (`Trang chủ`, `Bài học`, `Luyện tập`, `Tiến độ`).

---

## 5. Hướng dẫn triển khai cho từng thành viên

### Dành cho Bích Hợp (ISS-13..18) & Cẩm Nhung (ISS-19..24)
1. Thay `RoutePlaceholderPage` trong `lib/config/routes/app_router.dart` bằng màn hình thật của từng Issue.
2. Sử dụng `Shared UI` từ `package:lingotone_mobile/shared/widgets/shared_widgets.dart` (`AppScaffold`, `AppButton`, `AppTextField`, `AppCard`, `AppLoading`, `AppEmptyState`, `AppErrorState`, `AppDialog`, `AppSnackbar`).
3. Không hardcode màu sắc hoặc khoảng cách — dùng `Theme.of(context).colorScheme`, `AppSpacing`, `AppRadius`.
4. Gọi `ref.read(authControllerProvider.notifier).login(...)` / `register(...)` / `logout(...)` khi làm màn hình Auth/Profile.

### Dành cho Trường Phát (ISS-07..12)
1. Các DataSource/Repository gọi Backend (SRS, Quiz, AI Roleplay, Writing, Pronunciation...) nhận `ref.read(apiClientProvider)` thay vì tự tạo `Dio()` mới.
2. Khi cần kiểm tra user hiện tại, đọc `ref.watch(authControllerProvider).user`.

### Hướng dẫn viết Unit / Widget Test
- Override providers bằng `ProviderContainer(overrides: [...])` hoặc `ProviderScope(overrides: [...])`.
- Với widget test cần `GoRouter` và `AuthController`, tạo subclass `AuthController` override `build()` và `logout()` để tránh gọi `FlutterSecureStorage` platform channel thật trong môi trường host test.
