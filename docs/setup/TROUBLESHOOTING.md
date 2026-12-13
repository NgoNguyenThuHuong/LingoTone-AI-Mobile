# Hướng dẫn xử lý sự cố môi trường (Troubleshooting) — LingoTone AI Mobile

Tài liệu này ghi nhận **các lỗi môi trường thực tế đã gặp và cách khắc phục đã kiểm chứng** trong quá trình thiết lập và chạy dự án **LingoTone AI Mobile** (Flutter `3.50.1` / Dart `3.14.0` / Android SDK `36.0.0` / OpenJDK `25.0.4` / Gradle `9.5.0` trên Windows).

> Chỉ ghi nhận nguyên nhân và giải pháp đã kiểm chứng thực tế, không suy đoán.

---

## 1. Lỗi Flutter / Dart CLI bị treo vô hạn (`shared.bat` startup lock)

### Triệu chứng
- Chạy `flutter --version`, `flutter analyze`, `flutter test`, `dart format`, `dart analyze` bị treo không có output đến khi timeout.
- File `E:\src\flutter\bin\cache\flutter.bat.lock` tồn tại với kích thước `0` bytes.

### Nguyên nhân gốc đã xác minh
- Cả `flutter.bat` và `dart.bat` đều gọi `bin/internal/shared.bat`.
- Đoạn `:acquire_lock` trong `shared.bat` thực hiện:
  ```bat
  2>NUL (
    CALL :subroutine %* 2>&3 9> "%cache_dir%\flutter.bat.lock" || GOTO acquire_lock
  )
  ```
- Khi terminal/sandbox chạy ở chế độ không có quyền ghi vào thư mục cài đặt Flutter SDK (ví dụ `E:\src\flutter\bin\cache`), lệnh `9> "%cache_dir%\flutter.bat.lock"` bị `Access to the path ... is denied`, lỗi bị ẩn bởi `2>NUL`, và vòng lặp `GOTO acquire_lock` chạy vô hạn.

### Cách khắc phục đã kiểm chứng
1. Kiểm tra xem có tiến trình `dart` / `flutter` / `java` nào đang chạy thật hay không (`Get-Process`).
2. Đảm bảo tài khoản Windows hiện tại có quyền ghi (Modify) vào thư mục Flutter SDK (`<FLUTTER_ROOT>\bin\cache`), và chạy lệnh Flutter/Dart trong terminal có quyền ghi vào `<FLUTTER_ROOT>` (hoặc ngoài sandbox hạn chế đường dẫn SDK).
3. **Không xóa `pubspec.lock`** để xử lý lỗi startup lock này.
4. Chỉ xóa `flutter.bat.lock` khi đã xác nhận không còn tiến trình Flutter/Dart hợp lệ nào đang giữ lock.

---

## 2. Lỗi `flutter test` bị treo ở Widget Test có `AuthController.logout()` hoặc Platform Channel

### Triệu chứng
- `flutter test` chạy qua các unit test đầu tiên nhưng treo vô hạn ở widget test gọi `controller.logout()` hoặc `restoreSession()`.

### Nguyên nhân gốc đã xác minh
- `FlutterSecureStorage` sử dụng `MethodChannel` native Android/iOS.
- Trong môi trường `flutter test` trên host (không có thiết bị Android), `MethodChannel` không có handler nếu không mock `SecureTokenStorage` hoặc override method gọi `SecureTokenStorage`, khiến `await` chờ phản hồi platform channel vô hạn.

### Cách khắc phục đã kiểm chứng
- Trong `unit/widget test`, dùng `ProviderContainer(overrides: [...])` hoặc `ProviderScope(overrides: [...])` với `FakeSecureTokenStorage` / `_TestAuthController` đã override đầy đủ các method async (`logout()`, `restoreSession()`, `login()`), không để widget test gọi vào `FlutterSecureStorage` thật hoặc network thật.

---

## 3. Lỗi phân quyền NTFS trong Flutter SDK (`buildOutputCleanup` / Gradle cache)

### Triệu chứng
- `flutter build apk --debug` hoặc Gradle báo `AccessDeniedException` tại `<FLUTTER_ROOT>\packages\flutter_tools\gradle\.gradle`.

### Nguyên nhân gốc đã xác minh
- Do quyền NTFS / ownership trên thư mục Gradle cache bên trong Flutter SDK không thuộc user Windows hiện tại.

### Cách khắc phục đã kiểm chứng
- Sao lưu ACL trước khi chỉnh sửa (`icacls ... /save`).
- Cấp quyền `Modify` cho đúng user Windows hiện tại (ví dụ `ngo24`) trên `<FLUTTER_ROOT>\packages\flutter_tools\gradle`, chuyển ownership nếu cần, và xóa cache `buildOutputCleanup` bị khóa.
- **Không** cấp `Full Control` cho `Everyone`, **không** đổi quyền toàn bộ ổ đĩa, **không** tắt Windows Defender.

---

## 4. Lỗi Gradle: `IllegalStateException: The settings are not yet available for build` / `kotlin.incremental`

### Triệu chứng
- Build APK Debug trên Android với OpenJDK 25.0.4 và Gradle 9.5.0 có thể gặp lỗi incremental Kotlin compilation hoặc cache Gradle.

### Cách khắc phục đã kiểm chứng
- Cấu hình trong `android/gradle.properties` của dự án (đã đồng bộ trên Git):
  - `kotlin.incremental=false` (workaround cho môi trường JDK 25 / Kotlin hiện tại).
- Nếu đổi JDK cho riêng Flutter mà không ảnh hưởng toàn hệ thống:
  ```powershell
  flutter config --jdk-dir="E:\Android\Android Studio\jbr"
  ```
- Kiểm tra `flutter doctor -v` để xác nhận Android toolchain (`Android SDK 36.0.0`, `platform android-37.0`, `JBR OpenJDK 25.0.4`) và toàn bộ Android licenses đã được chấp nhận.

---

## 5. Lỗi UTF-8 / Mojibake tiếng Việt và chữ Hán trên Windows PowerShell

### Triệu chứng
- Chữ tiếng Việt (`Đăng nhập`, `Bài học`, `Đã xảy ra lỗi`) hoặc chữ Hán (`汉语`, `汉字`) bị biến thành `Ä Äƒng nháº­p`, `BÃ i há» c` sau khi chỉnh sửa file qua PowerShell.

### Nguyên nhân gốc đã xác minh
- PowerShell 5.1 mặc định đọc/ghi file theo codepage Windows (`Windows-1252` / `ANSI`) nếu không chỉ định `-Encoding UTF8` hoặc `[System.Text.Encoding]::UTF8`.

### Cách khắc phục đã kiểm chứng
- Luôn chỉnh sửa file `.dart` bằng IDE/editor chuẩn UTF-8 (VS Code / Android Studio) với cấu hình UTF-8 không BOM.
- Nếu dùng PowerShell 5.1 đọc/ghi text, bắt buộc dùng `[System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)` và `[System.Text.UTF8Encoding]::new($false)`.

---

## 6. Lỗi `adb` không nhận diện trên PowerShell

### Triệu chứng
- Chạy `adb devices` báo `The term 'adb' is not recognized`.

### Cách khắc phục đã kiểm chứng
- Thêm `E:\Android\Sdk\platform-tools` vào `PATH` hoặc gọi trực tiếp:
  ```powershell
  & "E:\Android\Sdk\platform-tools\adb.exe" devices
  ```

---

## 7. Cấu hình Android Emulator kết nối Shelf Backend local

### Triệu chứng
- Ứng dụng trên Android Emulator không gọi được Backend đang chạy ở `127.0.0.1:8080` trên máy host.

### Cách khắc phục đã kiểm chứng
- Trên Android Emulator, địa chỉ loopback của máy host là `http://10.0.2.2:8080` (đã cấu hình mặc định trong `AppConfig` ở chế độ debug).
- Đảm bảo Shelf Server đang chạy (`dart run bin/server.dart`) và Docker container `lingotone_postgres` ở trạng thái `healthy` tại `127.0.0.1:5432`.
