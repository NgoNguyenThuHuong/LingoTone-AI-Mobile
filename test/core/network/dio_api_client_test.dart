import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/config/app_config.dart';
import 'package:lingotone_mobile/core/constants/api_endpoints.dart';
import 'package:lingotone_mobile/core/errors/app_exception.dart';
import 'package:lingotone_mobile/core/network/dio_api_client.dart';
import 'package:lingotone_mobile/core/storage/secure_token_storage.dart';
import 'package:lingotone_mobile/features/auth/data/auth_remote_data_source.dart';

class _InMemoryTokenStorage implements TokenStorage {
  AuthSession? _session;

  @override
  Future<void> clearSession() async => _session = null;

  @override
  Future<String?> readAccessToken() async => _session?.accessToken;

  @override
  Future<String?> readRefreshToken() async => _session?.refreshToken;

  @override
  Future<AuthSession?> readSession() async => _session;

  @override
  Future<void> saveSession(AuthSession session) async => _session = session;
}

typedef _FetchFn = Future<ResponseBody> Function(
  RequestOptions options,
  Stream<Uint8List>? requestStream,
);

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this._onFetch);

  final _FetchFn _onFetch;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return _onFetch(options, requestStream);
  }
}

ResponseBody _jsonBody(Map<String, dynamic> json, int statusCode) {
  return ResponseBody.fromString(
    jsonEncode(json),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  group('AppConfig.validateApiBaseUrl', () {
    test(
      'allows http://10.0.2.2:8080 in dev and enforces https in production',
      () {
        final devUri = AppConfig.validateApiBaseUrl(
          'http://10.0.2.2:8080',
          env: 'dev',
        );
        expect(devUri.host, '10.0.2.2');
        expect(devUri.port, 8080);

        expect(
          () => AppConfig.validateApiBaseUrl(
            'http://api.lingotone.vn',
            env: 'production',
          ),
          throwsArgumentError,
        );

        final prodUri = AppConfig.validateApiBaseUrl(
          'https://api.lingotone.vn',
          env: 'production',
        );
        expect(prodUri.scheme, 'https');
      },
    );
  });

  group('DioApiClient, AuthInterceptor & Refresh Rotation', () {
    test('attaches Bearer token only to protected same-origin requests, never external hosts', () async {
      final storage = _InMemoryTokenStorage();
      await storage.saveSession(
        const AuthSession(accessToken: 'acc-1', refreshToken: 'ref-1'),
      );

      final seenAuthHeaders = <String, String?>{};
      final client = DioApiClient(
        tokenStorage: storage,
        baseUrl: 'http://10.0.2.2:8080',
        httpClientAdapter: _MockAdapter((options, _) async {
          seenAuthHeaders[options.uri.toString()] = options
              .headers['Authorization']
              ?.toString();
          return _jsonBody({
            'success': true,
            'data': {'ok': true},
          }, 200);
        }),
      );

      await client.get(ApiEndpoints.homeDashboard);
      await client.post(ApiEndpoints.authLogin, body: {'email': 'a@b.com'});
      await client.get('https://external.example.com/public');

      expect(
        seenAuthHeaders['http://10.0.2.2:8080/api/v1/home/dashboard'],
        'Bearer acc-1',
      );
      expect(seenAuthHeaders['http://10.0.2.2:8080/api/v1/auth/login'], isNull);
      expect(seenAuthHeaders['https://external.example.com/public'], isNull);
    });

    test('concurrent 401 GET requests trigger single-flight refresh once and rotate tokens', () async {
      final storage = _InMemoryTokenStorage();
      await storage.saveSession(
        const AuthSession(
          accessToken: 'expired-acc',
          refreshToken: 'old-ref',
          userId: 'u1',
          email: 'u1@lingotone.vn',
        ),
      );

      var refreshCalls = 0;
      final client = DioApiClient(
        tokenStorage: storage,
        baseUrl: 'http://10.0.2.2:8080',
        httpClientAdapter: _MockAdapter((options, _) async {
          if (options.path == ApiEndpoints.authRefresh) {
            refreshCalls++;
            await Future<void>.delayed(const Duration(milliseconds: 25));
            return _jsonBody({
              'success': true,
              'data': {
                'accessToken': 'fresh-acc',
                'refreshToken': 'fresh-ref',
                'expiresInSeconds': 900,
              },
            }, 200);
          }

          final auth = options.headers['Authorization']?.toString();
          if (auth == 'Bearer fresh-acc') {
            return _jsonBody({
              'success': true,
              'data': {'path': options.path},
            }, 200);
          }
          return _jsonBody({
            'success': false,
            'code': 'UNAUTHORIZED',
            'message': 'Expired',
          }, 401);
        }),
      );

      final results = await Future.wait([
        client.get(ApiEndpoints.homeDashboard),
        client.get(ApiEndpoints.profile),
        client.get(ApiEndpoints.missions),
      ]);

      expect(refreshCalls, 1);
      expect(results.every((r) => r['success'] == true), isTrue);
      expect(await storage.readAccessToken(), 'fresh-acc');
      expect(await storage.readRefreshToken(), 'fresh-ref');
    });

    test(
      'clears session and invokes onSessionExpired when refresh fails',
      () async {
        final storage = _InMemoryTokenStorage();
        await storage.saveSession(
          const AuthSession(
            accessToken: 'expired',
            refreshToken: 'revoked-ref',
          ),
        );

        var expiredCalled = false;
        final client = DioApiClient(
          tokenStorage: storage,
          baseUrl: 'http://10.0.2.2:8080',
          onSessionExpired: () => expiredCalled = true,
          httpClientAdapter: _MockAdapter((options, _) async {
            return _jsonBody({
              'success': false,
              'code': 'REFRESH_TOKEN_REUSED',
              'message': 'Revoked',
            }, 401);
          }),
        );

        await expectLater(
          () => client.get(ApiEndpoints.homeDashboard),
          throwsA(
            isA<AppException>().having(
              (e) => e.type,
              'type',
              AppErrorType.sessionExpired,
            ),
          ),
        );
        expect(expiredCalled, isTrue);
        expect(await storage.readSession(), isNull);
      },
    );

    test('logout during in-flight refresh discards rotated tokens and does not restore session', () async {
      final storage = _InMemoryTokenStorage();
      await storage.saveSession(
        const AuthSession(accessToken: 'expired', refreshToken: 'ref-1'),
      );

      final refreshStarted = Completer<void>();
      final allowRefreshFinish = Completer<void>();

      final client = DioApiClient(
        tokenStorage: storage,
        baseUrl: 'http://10.0.2.2:8080',
        httpClientAdapter: _MockAdapter((options, _) async {
          if (options.path == ApiEndpoints.authRefresh) {
            refreshStarted.complete();
            await allowRefreshFinish.future;
            return _jsonBody({
              'success': true,
              'data': {
                'accessToken': 'new-acc-should-discard',
                'refreshToken': 'new-ref-should-discard',
                'expiresInSeconds': 900,
              },
            }, 200);
          }
          if (options.path == ApiEndpoints.authLogout) {
            return _jsonBody({
              'success': true,
              'data': {'revoked': true},
            }, 200);
          }
          return _jsonBody({'success': false, 'code': 'UNAUTHORIZED'}, 401);
        }),
      );
      final authDs = AuthRemoteDataSource(
        apiClient: client,
        tokenStorage: storage,
      );

      final reqFuture = client.get(ApiEndpoints.homeDashboard);
      await refreshStarted.future;
      await authDs.logout();
      allowRefreshFinish.complete();

      await expectLater(
        reqFuture,
        throwsA(
          isA<AppException>().having(
            (e) => e.type,
            'type',
            AppErrorType.sessionExpired,
          ),
        ),
      );
      expect(await storage.readSession(), isNull);
    });

    test('does not refresh on 403, does not infinite-retry 401, and does not auto-retry POST', () async {
      final storage = _InMemoryTokenStorage();
      await storage.saveSession(
        const AuthSession(accessToken: 'acc-1', refreshToken: 'ref-1'),
      );

      var refreshCount = 0;
      var postCount = 0;
      final client = DioApiClient(
        tokenStorage: storage,
        baseUrl: 'http://10.0.2.2:8080',
        httpClientAdapter: _MockAdapter((options, _) async {
          if (options.path == ApiEndpoints.authRefresh) {
            refreshCount++;
            return _jsonBody({
              'success': true,
              'data': {
                'accessToken': 'acc-2',
                'refreshToken': 'ref-2',
                'expiresInSeconds': 900,
              },
            }, 200);
          }
          if (options.path == ApiEndpoints.srsReview) {
            postCount++;
            return _jsonBody({'success': false, 'code': 'UNAUTHORIZED'}, 401);
          }
          if (options.path == '/api/v1/forbidden') {
            return _jsonBody({'success': false, 'code': 'FORBIDDEN'}, 403);
          }
          return _jsonBody({'success': false, 'code': 'UNAUTHORIZED'}, 401);
        }),
      );

      // 403 must NOT trigger refresh
      await expectLater(
        () => client.get('/api/v1/forbidden'),
        throwsA(
          isA<AppException>().having(
            (e) => e.type,
            'type',
            AppErrorType.forbidden,
          ),
        ),
      );
      expect(refreshCount, 0);

      // GET 401 -> refresh once -> retry once -> still 401 -> stops (no infinite loop)
      await expectLater(
        () => client.get(ApiEndpoints.homeDashboard),
        throwsA(
          isA<AppException>().having(
            (e) => e.type,
            'type',
            AppErrorType.unauthorized,
          ),
        ),
      );
      expect(refreshCount, 1);

      // POST mutation 401 -> refresh once -> does NOT auto-retry POST
      await expectLater(
        () => client.post(
          ApiEndpoints.srsReview,
          body: {'cardId': 1, 'rating': 2},
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            'TOKEN_REFRESHED_RETRY_REQUIRED',
          ),
        ),
      );
      expect(postCount, 1);
    });

    test('maps HTTP status codes, timeouts, and AuthRemoteDataSource login cleanly', () async {
      final storage = _InMemoryTokenStorage();
      final client = DioApiClient(
        tokenStorage: storage,
        baseUrl: 'http://10.0.2.2:8080',
        httpClientAdapter: _MockAdapter((options, _) async {
          if (options.path == ApiEndpoints.authLogin) {
            return _jsonBody({
              'success': true,
              'data': {
                'accessToken': 'login-acc',
                'refreshToken': 'login-ref',
                'expiresInSeconds': 900,
                'user': {
                  'id': 'u-uuid',
                  'email': 'learner@lingotone.vn',
                  'displayName': 'Learner',
                  'authProvider': 'local',
                  'xp': 10,
                  'level': 1,
                  'streak': 2,
                },
              },
            }, 200);
          }
          if (options.path == ApiEndpoints.authForgotPassword) {
            return _jsonBody({
              'success': false,
              'code': 'PASSWORD_RESET_NOT_IMPLEMENTED',
              'message': 'Deferred',
            }, 501);
          }
          if (options.path == '/api/v1/rate') {
            return _jsonBody({'success': false, 'message': 'Too many'}, 429);
          }
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionTimeout,
          );
        }),
      );

      final authDs = AuthRemoteDataSource(
        apiClient: client,
        tokenStorage: storage,
      );
      final sessionRes = await authDs.login(
        email: 'learner@lingotone.vn',
        password: 'Password123!',
      );
      expect(sessionRes.user.email, 'learner@lingotone.vn');
      expect(await storage.readAccessToken(), 'login-acc');

      await expectLater(
        () => client.post(
          ApiEndpoints.authForgotPassword,
          body: {'email': 'a@b.com'},
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.type,
            'type',
            AppErrorType.notImplemented,
          ),
        ),
      );
      await expectLater(
        () => client.get('/api/v1/rate'),
        throwsA(
          isA<AppException>().having(
            (e) => e.type,
            'type',
            AppErrorType.rateLimited,
          ),
        ),
      );
      await expectLater(
        () => client.get('/api/v1/timeout'),
        throwsA(
          isA<AppException>().having(
            (e) => e.type,
            'type',
            AppErrorType.timeout,
          ),
        ),
      );
    });

    test('late 401 reuses already-rotated token without redundant refresh and transient refresh network error preserves session', () async {
      final storage = _InMemoryTokenStorage();
      await storage.saveSession(
        const AuthSession(accessToken: 'old-acc', refreshToken: 'ref-1'),
      );

      var refreshCalls = 0;
      var failRefreshWithTimeout = false;
      var simulateExternalRotation = true;

      final client = DioApiClient(
        tokenStorage: storage,
        baseUrl: 'http://10.0.2.2:8080',
        httpClientAdapter: _MockAdapter((options, _) async {
          if (options.path == ApiEndpoints.authRefresh) {
            refreshCalls++;
            if (failRefreshWithTimeout) {
              throw DioException(
                requestOptions: options,
                type: DioExceptionType.connectionTimeout,
              );
            }
            return _jsonBody({
              'success': true,
              'data': {
                'accessToken': 'rotated-acc',
                'refreshToken': 'rotated-ref',
                'expiresInSeconds': 900,
              },
            }, 200);
          }

          final auth = options.headers['Authorization']?.toString();
          if (options.path != ApiEndpoints.profile &&
              auth == 'Bearer already-updated-acc') {
            return _jsonBody({
              'success': true,
              'data': {'ok': true},
            }, 200);
          }

          // Simulate another request having already rotated the token before 401 arrives
          if (simulateExternalRotation) {
            simulateExternalRotation = false;
            await storage.saveSession(
              const AuthSession(
                accessToken: 'already-updated-acc',
                refreshToken: 'already-updated-ref',
              ),
            );
          }
          return _jsonBody({'success': false, 'code': 'UNAUTHORIZED'}, 401);
        }),
      );

      final res = await client.get(ApiEndpoints.homeDashboard);
      expect(res['success'], isTrue);
      expect(refreshCalls, 0);

      // Now force transient network timeout on refresh -> session must NOT be cleared
      failRefreshWithTimeout = true;
      await expectLater(
        () => client.get(ApiEndpoints.profile),
        throwsA(
          isA<AppException>().having(
            (e) => e.type,
            'type',
            AppErrorType.timeout,
          ),
        ),
      );
      expect(refreshCalls, 1);
      expect(await storage.readSession(), isNotNull);
    });
  });
}
