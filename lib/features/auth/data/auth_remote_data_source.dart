import '../../../core/constants/api_endpoints.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/dio_api_client.dart';
import '../../../core/storage/secure_token_storage.dart';
import 'auth_models.dart';

/// Auth API integration using [DioApiClient] and [TokenStorage].
class AuthRemoteDataSource {
  AuthRemoteDataSource({
    required DioApiClient apiClient,
    required TokenStorage tokenStorage,
  }) : _client = apiClient,
       _storage = tokenStorage;

  final DioApiClient _client;
  final TokenStorage _storage;

  Future<AuthSessionResult> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final env = await _client.requestTyped<AuthSessionResult>(
      'POST',
      ApiEndpoints.authRegister,
      body: {'email': email, 'password': password, 'displayName': displayName},
      parser: _parseSessionResult,
    );
    await _storage.saveSession(env.data.toAuthSession());
    return env.data;
  }

  Future<AuthSessionResult> login({
    required String email,
    required String password,
  }) async {
    final env = await _client.requestTyped<AuthSessionResult>(
      'POST',
      ApiEndpoints.authLogin,
      body: {'email': email, 'password': password},
      parser: _parseSessionResult,
    );
    await _storage.saveSession(env.data.toAuthSession());
    return env.data;
  }

  Future<AuthSessionResult> loginWithGoogle({required String idToken}) async {
    final env = await _client.requestTyped<AuthSessionResult>(
      'POST',
      ApiEndpoints.authGoogle,
      body: {'idToken': idToken},
      parser: _parseSessionResult,
    );
    await _storage.saveSession(env.data.toAuthSession());
    return env.data;
  }

  Future<Map<String, dynamic>> getCurrentUser() async {
    final env = await _client.requestTyped<Map<String, dynamic>>(
      'GET',
      ApiEndpoints.authMe,
      parser: (data) => data as Map<String, dynamic>,
    );
    return env.data;
  }

  Future<void> logout() async {
    // Invalidate any in-flight refresh before calling backend or clearing storage.
    _client.authInterceptor.notifyLogout();
    final session = await _storage.readSession();
    try {
      if (session != null && session.refreshToken.isNotEmpty) {
        await _client.post(
          ApiEndpoints.authLogout,
          body: {'refreshToken': session.refreshToken},
        );
      }
    } finally {
      await _storage.clearSession();
    }
  }

  static AuthSessionResult _parseSessionResult(dynamic data) {
    if (data is! Map<String, dynamic>) {
      throw const AppException(
        'Dữ liệu phiên đăng nhập không hợp lệ.',
        type: AppErrorType.invalidResponse,
      );
    }
    return AuthSessionResult.fromJson(data);
  }
}
