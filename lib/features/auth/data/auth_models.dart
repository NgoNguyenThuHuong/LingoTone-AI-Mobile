import '../../../core/errors/app_exception.dart';
import '../../../core/storage/secure_token_storage.dart';

class AuthUserModel {
  const AuthUserModel({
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

  factory AuthUserModel.fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString() ?? '';
    final email = json['email']?.toString() ?? '';
    if (id.isEmpty || email.isEmpty) {
      throw const AppException(
        'Thông tin người dùng trả về không hợp lệ.',
        type: AppErrorType.invalidResponse,
      );
    }
    return AuthUserModel(
      id: id,
      email: email,
      displayName: json['displayName']?.toString() ?? '',
      authProvider: json['authProvider']?.toString() ?? 'local',
      xp: json['xp'] as int? ?? 0,
      level: json['level'] as int? ?? 1,
      streak: json['streak'] as int? ?? 0,
    );
  }
}

class AuthSessionResult {
  const AuthSessionResult({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresInSeconds,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresInSeconds;
  final AuthUserModel user;

  AuthSession toAuthSession() => AuthSession(
    accessToken: accessToken,
    refreshToken: refreshToken,
    userId: user.id,
    email: user.email,
    expiresAt: DateTime.now().toUtc().add(Duration(seconds: expiresInSeconds)),
  );

  factory AuthSessionResult.fromJson(Map<String, dynamic> json) {
    final accessToken = json['accessToken']?.toString() ?? '';
    final refreshToken = json['refreshToken']?.toString() ?? '';
    final userRaw = json['user'];
    if (accessToken.isEmpty ||
        refreshToken.isEmpty ||
        userRaw is! Map<String, dynamic>) {
      throw const AppException(
        'Phản hồi xác thực từ máy chủ không hợp lệ.',
        type: AppErrorType.invalidResponse,
      );
    }
    return AuthSessionResult(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresInSeconds: json['expiresInSeconds'] as int? ?? 900,
      user: AuthUserModel.fromJson(userRaw),
    );
  }
}
