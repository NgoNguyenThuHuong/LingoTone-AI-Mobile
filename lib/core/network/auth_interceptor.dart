import 'dart:async';

import 'package:dio/dio.dart';

import '../constants/api_endpoints.dart';
import '../errors/app_exception.dart';
import '../storage/secure_token_storage.dart';

/// Dio interceptor that attaches Bearer JWTs to same-origin protected endpoints
/// and performs single-flight refresh token rotation on HTTP 401.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required TokenStorage tokenStorage,
    required Dio refreshDio,
    required Dio retryDio,
    required Uri baseUri,
    this.onSessionExpired,
  }) : _storage = tokenStorage,
       _refreshClient = refreshDio,
       _retryClient = retryDio,
       _origin = baseUri;

  final TokenStorage _storage;
  final Dio _refreshClient;
  final Dio _retryClient;
  final Uri _origin;
  final void Function()? onSessionExpired;

  static const String retriedExtraKey = '_retriedAfterRefresh';
  static const String allowMutationRetryExtraKey = '_allowMutationRetry';

  Future<String?>? _inFlightRefresh;
  int _sessionEpoch = 0;

  /// Invalidates any in-flight refresh so a concurrent logout never restores stale tokens.
  void notifyLogout() {
    _sessionEpoch++;
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_isSameOrigin(options.uri) ||
        ApiEndpoints.isUnauthenticatedPath(options.uri.path)) {
      handler.next(options);
      return;
    }

    try {
      final token = await _storage.readAccessToken();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
      handler.next(options);
    } on AppException catch (e) {
      handler.reject(
        DioException(
          requestOptions: options,
          error: e,
          type: DioExceptionType.unknown,
        ),
      );
    }
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final statusCode = err.response?.statusCode;
    final options = err.requestOptions;

    if (statusCode != 401 ||
        !_isSameOrigin(options.uri) ||
        ApiEndpoints.isUnauthenticatedPath(options.uri.path) ||
        options.uri.path == ApiEndpoints.authRefresh ||
        options.extra[retriedExtraKey] == true) {
      handler.next(err);
      return;
    }

    final sentToken = _extractBearerToken(options.headers['Authorization']);
    final String? newAccessToken;
    try {
      newAccessToken = await _refreshSingleFlight(sentToken: sentToken);
    } on AppException catch (e) {
      handler.reject(
        DioException(
          requestOptions: options,
          response: err.response,
          type: DioExceptionType.connectionError,
          error: e,
        ),
      );
      return;
    }
    if (newAccessToken == null) {
      handler.reject(
        DioException(
          requestOptions: options,
          response: err.response,
          type: DioExceptionType.badResponse,
          error: const AppException(
            'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
            type: AppErrorType.sessionExpired,
            statusCode: 401,
            code: 'SESSION_EXPIRED',
          ),
        ),
      );
      return;
    }

    final method = options.method.toUpperCase();
    final isSafeRetry =
        method == 'GET' ||
        method == 'HEAD' ||
        method == 'OPTIONS' ||
        options.extra[allowMutationRetryExtraKey] == true;

    if (!isSafeRetry) {
      handler.reject(
        DioException(
          requestOptions: options,
          response: err.response,
          type: DioExceptionType.badResponse,
          error: const AppException(
            'Phiên đã được làm mới. Vui lòng thực hiện lại thao tác.',
            type: AppErrorType.unauthorized,
            statusCode: 401,
            code: 'TOKEN_REFRESHED_RETRY_REQUIRED',
          ),
        ),
      );
      return;
    }

    try {
      final clonedHeaders = Map<String, dynamic>.from(options.headers)
        ..['Authorization'] = 'Bearer $newAccessToken';
      final clonedExtra = Map<String, dynamic>.from(options.extra)
        ..[retriedExtraKey] = true;

      final retryResponse = await _retryClient.request<dynamic>(
        options.path,
        data: options.data,
        queryParameters: options.queryParameters,
        cancelToken: options.cancelToken,
        options: Options(
          method: options.method,
          headers: clonedHeaders,
          extra: clonedExtra,
          contentType: options.contentType,
          responseType: options.responseType,
          sendTimeout: options.sendTimeout,
          receiveTimeout: options.receiveTimeout,
        ),
      );
      handler.resolve(retryResponse);
    } on DioException catch (retryErr) {
      handler.next(retryErr);
    }
  }

  Future<String?> _refreshSingleFlight({String? sentToken}) {
    final existing = _inFlightRefresh;
    if (existing != null) return existing;

    final epochAtStart = _sessionEpoch;
    final completer = Completer<String?>();
    _inFlightRefresh = completer.future;

    _performRefresh(epochAtStart, sentToken: sentToken)
        .then(completer.complete)
        .catchError((Object err, StackTrace st) {
          completer.completeError(err, st);
        })
        .whenComplete(() {
          if (identical(_inFlightRefresh, completer.future)) {
            _inFlightRefresh = null;
          }
        });

    return completer.future;
  }

  Future<String?> _performRefresh(int epochAtStart, {String? sentToken}) async {
    final session = await _storage.readSession();
    if (session == null || !session.isValid) {
      return null;
    }
    if (epochAtStart != _sessionEpoch) {
      return null;
    }

    // Late-401 guard: if another request already rotated the token, reuse it without refreshing again.
    if (sentToken != null &&
        sentToken.isNotEmpty &&
        session.accessToken != sentToken) {
      return session.accessToken;
    }

    try {
      final response = await _refreshClient.post<dynamic>(
        ApiEndpoints.authRefresh,
        data: {'refreshToken': session.refreshToken},
      );

      if (epochAtStart != _sessionEpoch) {
        return null;
      }

      final body = response.data;
      if (response.statusCode != 200 || body is! Map<String, dynamic>) {
        await _clearOnExpired(epochAtStart);
        return null;
      }

      final data = body['data'];
      if (data is! Map<String, dynamic>) {
        await _clearOnExpired(epochAtStart);
        return null;
      }

      final newAccess = data['accessToken']?.toString() ?? '';
      final newRefresh = data['refreshToken']?.toString() ?? '';
      if (newAccess.isEmpty || newRefresh.isEmpty) {
        await _clearOnExpired(epochAtStart);
        return null;
      }

      final expiresIn = data['expiresInSeconds'] is int
          ? data['expiresInSeconds'] as int
          : int.tryParse('${data['expiresInSeconds']}');
      final expiresAt = expiresIn != null
          ? DateTime.now().toUtc().add(Duration(seconds: expiresIn))
          : null;

      await _storage.saveSession(
        AuthSession(
          accessToken: newAccess,
          refreshToken: newRefresh,
          userId: session.userId,
          email: session.email,
          expiresAt: expiresAt,
        ),
      );
      return newAccess;
    } on DioException catch (e) {
      // Preserve session on temporary network/timeout failures; clear only on auth rejection.
      if (_isTransientNetworkError(e)) {
        throw AppException.fromDioException(e);
      }
      await _clearOnExpired(epochAtStart);
      return null;
    } catch (_) {
      await _clearOnExpired(epochAtStart);
      return null;
    }
  }

  bool _isTransientNetworkError(DioException e) {
    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.connectionError ||
      DioExceptionType.transformTimeout => true,
      DioExceptionType.badResponse =>
        (e.response?.statusCode ?? 0) >= 500 && e.response?.statusCode != 501,
      _ => false,
    };
  }

  Future<void> _clearOnExpired(int epochAtStart) async {
    if (epochAtStart != _sessionEpoch) return;
    try {
      await _storage.clearSession();
    } catch (_) {
      // Ignore storage clear error while handling expired session.
    }
    onSessionExpired?.call();
  }

  String? _extractBearerToken(Object? header) {
    final raw = header?.toString() ?? '';
    if (!raw.startsWith('Bearer ')) return null;
    return raw.substring('Bearer '.length).trim();
  }

  bool _isSameOrigin(Uri target) {
    return target.scheme.toLowerCase() == _origin.scheme.toLowerCase() &&
        target.host.toLowerCase() == _origin.host.toLowerCase() &&
        target.port == _origin.port;
  }
}
