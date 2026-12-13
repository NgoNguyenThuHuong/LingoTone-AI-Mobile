import '../../core/errors/api_exception.dart';

/// Public user projection (never contains `passwordHash`).
class UserDto {
  const UserDto({
    required this.id,
    required this.email,
    required this.displayName,
    required this.authProvider,
    required this.xp,
    required this.level,
    required this.streak,
  });

  final String id;
  final String email;
  final String displayName;
  final String authProvider;
  final int xp;
  final int level;
  final int streak;

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'displayName': displayName,
    'authProvider': authProvider,
    'xp': xp,
    'level': level,
    'streak': streak,
  };
}

/// Validation & normalization helpers for auth payloads.
class AuthValidators {
  const AuthValidators._();

  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String normalizeEmail(Object? raw) {
    final email = (raw ?? '').toString().trim().toLowerCase();
    if (email.isEmpty || email.length > 254 || !_emailRegex.hasMatch(email)) {
      throw ApiException.badRequest(
        'Invalid email address.',
        code: 'INVALID_EMAIL',
      );
    }
    return email;
  }

  static String validatePassword(Object? raw) {
    final password = (raw ?? '').toString();
    if (password.length < 6 || password.length > 128) {
      throw ApiException.badRequest(
        'Password must be between 6 and 128 characters.',
        code: 'INVALID_PASSWORD',
      );
    }
    return password;
  }

  static String validateDisplayName(Object? raw) {
    final name = (raw ?? '').toString().trim();
    if (name.isEmpty || name.length > 100) {
      throw ApiException.badRequest(
        'Display name must be between 1 and 100 characters.',
        code: 'INVALID_DISPLAY_NAME',
      );
    }
    return name;
  }

  static String requireNonEmptyString(Object? raw, String fieldName) {
    final value = (raw ?? '').toString().trim();
    if (value.isEmpty) {
      throw ApiException.badRequest(
        '$fieldName is required.',
        code: 'MISSING_${fieldName.toUpperCase()}',
      );
    }
    return value;
  }
}
