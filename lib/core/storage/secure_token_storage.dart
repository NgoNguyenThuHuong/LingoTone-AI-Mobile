import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../errors/app_exception.dart';

/// Persisted JWT session payload stored inside encrypted storage.
class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    this.userId,
    this.email,
    this.expiresAt,
  });

  final String accessToken;
  final String refreshToken;
  final String? userId;
  final String? email;
  final DateTime? expiresAt;

  bool get isValid =>
      accessToken.trim().isNotEmpty && refreshToken.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    if (userId != null) 'userId': userId,
    if (email != null) 'email': email,
    if (expiresAt != null) 'expiresAt': expiresAt!.toUtc().toIso8601String(),
  };

  static AuthSession? tryParseJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final access = decoded['accessToken']?.toString() ?? '';
      final refresh = decoded['refreshToken']?.toString() ?? '';
      if (access.trim().isEmpty || refresh.trim().isEmpty) return null;

      DateTime? expiresAt;
      final expRaw = decoded['expiresAt']?.toString();
      if (expRaw != null && expRaw.isNotEmpty) {
        expiresAt = DateTime.tryParse(expRaw)?.toUtc();
      }

      return AuthSession(
        accessToken: access,
        refreshToken: refresh,
        userId: decoded['userId']?.toString(),
        email: decoded['email']?.toString(),
        expiresAt: expiresAt,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Abstract encrypted token storage contract.
abstract class TokenStorage {
  Future<AuthSession?> readSession();
  Future<void> saveSession(AuthSession session);
  Future<void> clearSession();
  Future<String?> readAccessToken();
  Future<String?> readRefreshToken();
}

/// Keystore-backed token storage using [FlutterSecureStorage].
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _sessionKey = 'lingotone_auth_session_v1';
  final FlutterSecureStorage _storage;

  @override
  Future<AuthSession?> readSession() async {
    try {
      final raw = await _storage.read(key: _sessionKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final parsed = AuthSession.tryParseJson(raw);
      if (parsed == null || !parsed.isValid) {
        await clearSession();
        return null;
      }
      return parsed;
    } catch (e) {
      throw const AppException(
        'Không thể đọc thông tin phiên đăng nhập an toàn.',
        type: AppErrorType.storageFailure,
      );
    }
  }

  @override
  Future<void> saveSession(AuthSession session) async {
    if (!session.isValid) {
      throw const AppException(
        'Thông tin phiên đăng nhập không hợp lệ.',
        type: AppErrorType.storageFailure,
      );
    }
    try {
      await _storage.write(
        key: _sessionKey,
        value: jsonEncode(session.toJson()),
      );
    } catch (_) {
      throw const AppException(
        'Không thể lưu thông tin phiên đăng nhập an toàn.',
        type: AppErrorType.storageFailure,
      );
    }
  }

  @override
  Future<void> clearSession() async {
    try {
      await _storage.delete(key: _sessionKey);
    } catch (_) {
      throw const AppException(
        'Không thể xóa thông tin phiên đăng nhập.',
        type: AppErrorType.storageFailure,
      );
    }
  }

  @override
  Future<String?> readAccessToken() async => (await readSession())?.accessToken;

  @override
  Future<String?> readRefreshToken() async =>
      (await readSession())?.refreshToken;
}
