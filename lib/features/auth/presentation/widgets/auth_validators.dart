/// Shared form validators for authentication screens (`ISS-13`).
class AuthValidators {
  const AuthValidators._();

  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
  );

  static String? validateDisplayName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Vui lòng nhập tên hiển thị.';
    }
    if (trimmed.length < 2) {
      return 'Tên hiển thị phải có ít nhất 2 ký tự.';
    }
    return null;
  }

  static String? validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Vui lòng nhập email.';
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Email không đúng định dạng.';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    final raw = value ?? '';
    if (raw.isEmpty) {
      return 'Vui lòng nhập mật khẩu.';
    }
    if (raw.length < 6) {
      return 'Mật khẩu phải có ít nhất 6 ký tự.';
    }
    return null;
  }

  static String? validateConfirmPassword(String? value, String password) {
    final raw = value ?? '';
    if (raw.isEmpty) {
      return 'Vui lòng xác nhận mật khẩu.';
    }
    if (raw != password) {
      return 'Mật khẩu xác nhận không khớp.';
    }
    return null;
  }
}
