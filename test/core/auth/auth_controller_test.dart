import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/config/routes/app_routes.dart';
import 'package:lingotone_mobile/core/constants/api_endpoints.dart';
import 'package:lingotone_mobile/core/errors/app_exception.dart';
import 'package:lingotone_mobile/core/network/dio_api_client.dart';
import 'package:lingotone_mobile/core/providers/core_providers.dart';
import 'package:lingotone_mobile/core/storage/secure_token_storage.dart';
import 'package:lingotone_mobile/features/auth/presentation/providers/auth_provider.dart';

class _InMemoryTokenStorage implements TokenStorage {
  _InMemoryTokenStorage({this.initialSession, this.throwOnRead = false});

  AuthSession? initialSession;
  final bool throwOnRead;

  @override
  Future<void> clearSession() async => initialSession = null;

  @override
  Future<String?> readAccessToken() async => initialSession?.accessToken;

  @override
  Future<String?> readRefreshToken() async => initialSession?.refreshToken;

  @override
  Future<AuthSession?> readSession() async {
    if (throwOnRead) {
      throw const AppException(
        'Storage read failed',
        type: AppErrorType.storageFailure,
      );
    }
    return initialSession;
  }

  @override
  Future<void> saveSession(AuthSession session) async =>
      initialSession = session;
}

typedef _AdapterFn = Future<ResponseBody> Function(
  RequestOptions options,
  Stream<Uint8List>? stream,
);

class _MockHttpAdapter implements HttpClientAdapter {
  _MockHttpAdapter(this._fn);
  final _AdapterFn _fn;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _fn(options, requestStream);
}

ResponseBody _json(Map<String, dynamic> body, int status) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

ProviderContainer _makeContainer({
  required TokenStorage storage,
  required HttpClientAdapter adapter,
}) {
  late ProviderContainer container;
  container = ProviderContainer(
    overrides: [
      tokenStorageProvider.overrideWithValue(storage),
      apiBaseUrlProvider.overrideWithValue('http://10.0.2.2:8080'),
      appEnvironmentProvider.overrideWithValue('dev'),
      dioApiClientProvider.overrideWith((ref) {
        return DioApiClient(
          tokenStorage: storage,
          baseUrl: 'http://10.0.2.2:8080',
          httpClientAdapter: adapter,
          onSessionExpired: () =>
              ref.read(authControllerProvider.notifier).handleSessionExpired(),
        );
      }),
    ],
  );
  return container;
}

void main() {
  group('AuthController & Provider DI', () {
    test(
      'starts in initializing and restores unauthenticated when storage empty',
      () async {
        final storage = _InMemoryTokenStorage();
        final container = _makeContainer(
          storage: storage,
          adapter: _MockHttpAdapter((_, _) async => _json({}, 200)),
        );
        addTearDown(container.dispose);

        expect(
          container.read(authControllerProvider).status,
          AuthStatus.initializing,
        );

        await container.read(authControllerProvider.notifier).restoreSession();
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );
      },
    );

    test('restores valid session via /api/v1/auth/me', () async {
      final storage = _InMemoryTokenStorage(
        initialSession: const AuthSession(
          accessToken: 'valid-acc',
          refreshToken: 'valid-ref',
          userId: 'u-1',
          email: 'u1@lingotone.vn',
        ),
      );
      final container = _makeContainer(
        storage: storage,
        adapter: _MockHttpAdapter((options, _) async {
          if (options.path == ApiEndpoints.authMe) {
            return _json({
              'success': true,
              'data': {'userId': 'u-1', 'email': 'u1@lingotone.vn'},
            }, 200);
          }
          return _json({}, 404);
        }),
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).restoreSession();
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.authenticated);
      expect(state.user?.id, 'u-1');
    });

    test(
      'preserves session on transient network failure during restoreSession',
      () async {
        final storage = _InMemoryTokenStorage(
          initialSession: const AuthSession(
            accessToken: 'acc',
            refreshToken: 'ref',
            userId: 'u-1',
            email: 'u1@lingotone.vn',
          ),
        );
        final container = _makeContainer(
          storage: storage,
          adapter: _MockHttpAdapter((options, _) async {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            );
          }),
        );
        addTearDown(container.dispose);

        await container.read(authControllerProvider.notifier).restoreSession();
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.recoverableNetworkError,
        );
        expect(await storage.readSession(), isNotNull);
      },
    );

    test(
      'handles invalid/expired session and storage failure cleanly',
      () async {
        final badStorage = _InMemoryTokenStorage(throwOnRead: true);
        final c1 = _makeContainer(
          storage: badStorage,
          adapter: _MockHttpAdapter((_, _) async => _json({}, 200)),
        );
        addTearDown(c1.dispose);

        await c1.read(authControllerProvider.notifier).restoreSession();
        expect(c1.read(authControllerProvider).status, AuthStatus.storageError);

        final expiredStorage = _InMemoryTokenStorage(
          initialSession: const AuthSession(
            accessToken: 'bad',
            refreshToken: 'revoked',
          ),
        );
        final c2 = _makeContainer(
          storage: expiredStorage,
          adapter: _MockHttpAdapter((_, _) async {
            return _json({
              'success': false,
              'code': 'REFRESH_TOKEN_REUSED',
              'message': 'Revoked',
            }, 401);
          }),
        );
        addTearDown(c2.dispose);

        await c2.read(authControllerProvider.notifier).restoreSession();
        expect(
          c2.read(authControllerProvider).status,
          AuthStatus.sessionExpired,
        );
        expect(await expiredStorage.readSession(), isNull);
      },
    );

    test(
      'login success/failure, logout, and logout race condition guard',
      () async {
        final storage = _InMemoryTokenStorage();
        final loginGate = Completer<void>();
        var delayLogin = false;

        final container = _makeContainer(
          storage: storage,
          adapter: _MockHttpAdapter((options, _) async {
            if (options.path == ApiEndpoints.authLogin) {
              if (delayLogin) await loginGate.future;
              return _json({
                'success': true,
                'data': {
                  'accessToken': 'acc-login',
                  'refreshToken': 'ref-login',
                  'expiresInSeconds': 900,
                  'user': {
                    'id': 'u-99',
                    'email': 'test@lingotone.vn',
                    'displayName': 'Tester',
                    'authProvider': 'local',
                    'xp': 0,
                    'level': 1,
                    'streak': 0,
                  },
                },
              }, 200);
            }
            if (options.path == ApiEndpoints.authLogout) {
              return _json({
                'success': true,
                'data': {'revoked': true},
              }, 200);
            }
            return _json({'success': false, 'message': 'Invalid'}, 401);
          }),
        );
        addTearDown(container.dispose);

        final ctrl = container.read(authControllerProvider.notifier);
        final ok = await ctrl.login(
          email: 'test@lingotone.vn',
          password: 'Password123!',
        );
        expect(ok, isTrue);
        expect(container.read(authControllerProvider).isAuthenticated, isTrue);

        await ctrl.logout();
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );

        // Logout race: login starts, logout fires before login finishes -> stale login ignored
        delayLogin = true;
        final pendingLogin = ctrl.login(
          email: 'test@lingotone.vn',
          password: 'Password123!',
        );
        await Future<void>.delayed(Duration.zero);
        await ctrl.logout();
        loginGate.complete();
        final raceResult = await pendingLogin;
        expect(raceResult, isFalse);
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );
      },
    );

    test('loginWithGoogle saves session and handleSessionExpired transitions authenticated to sessionExpired', () async {
      final storage = _InMemoryTokenStorage();
      final container = _makeContainer(
        storage: storage,
        adapter: _MockHttpAdapter((options, _) async {
          if (options.path == ApiEndpoints.authGoogle) {
            return _json({
              'success': true,
              'data': {
                'accessToken': 'google-acc',
                'refreshToken': 'google-ref',
                'expiresIn': 900,
                'user': {
                  'id': 'g-1',
                  'email': 'g@lingotone.vn',
                  'displayName': 'Google User',
                  'authProvider': 'google',
                  'xp': 10,
                  'level': 1,
                  'streak': 1,
                },
              },
            }, 200);
          }
          return _json({'success': false, 'message': 'Unauthorized'}, 401);
        }),
      );
      addTearDown(container.dispose);

      final ctrl = container.read(authControllerProvider.notifier);
      final ok = await ctrl.loginWithGoogle(idToken: 'fake-google-id-token');
      expect(ok, isTrue);
      expect(container.read(authControllerProvider).isAuthenticated, isTrue);
      expect(
        container.read(authControllerProvider).user?.authProvider,
        'google',
      );
      expect((await storage.readSession())?.accessToken, 'google-acc');

      ctrl.handleSessionExpired();
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.sessionExpired,
      );
      expect(container.read(authControllerProvider).isAuthenticated, isFalse);
    });
  });

  group('AppRoutes.sanitizeRedirectTarget', () {
    test('rejects external URLs and public routes, allows protected internal paths', () {
      expect(AppRoutes.sanitizeRedirectTarget('https://evil.com'), isNull);
      expect(AppRoutes.sanitizeRedirectTarget('//evil.com/path'), isNull);
      expect(AppRoutes.sanitizeRedirectTarget(AppRoutes.login), isNull);
      expect(AppRoutes.sanitizeRedirectTarget(AppRoutes.splash), isNull);
      expect(AppRoutes.sanitizeRedirectTarget('/lessons/12'), '/lessons/12');
    });
  });
}
