import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingotone_backend/config/db_config.dart';
import 'package:lingotone_backend/config/server_config.dart';
import 'package:lingotone_backend/core/database/pg_connection.dart';
import 'package:lingotone_backend/core/errors/api_exception.dart';
import 'package:lingotone_backend/core/security/jwt_service.dart';
import 'package:lingotone_backend/core/security/password_hasher.dart';
import 'package:lingotone_backend/modules/auth/auth_dtos.dart';
import 'package:lingotone_backend/modules/auth/auth_repository.dart';
import 'package:lingotone_backend/modules/auth/auth_service.dart';
import 'package:lingotone_backend/modules/auth/google_token_verifier.dart';
import 'package:test/test.dart';

String _findOpenSsl() {
  final candidates = [
    if (Platform.isWindows) r'C:\Program Files\Git\usr\bin\openssl.exe',
    'openssl',
  ];
  for (final cmd in candidates) {
    try {
      final res = Process.runSync(cmd, ['version']);
      if (res.exitCode == 0) return cmd;
    } catch (_) {}
  }
  throw StateError(
    'openssl binary is required for RSA test keypair generation',
  );
}

({RSAPrivateKey priv, RSAPublicKey pub, Map<String, dynamic> jwk})
_generateRsaKeyPair(String openssl, Directory dir, String name, String kid) {
  final sep = Platform.pathSeparator;
  final privPath = '${dir.path}$sep${name}_priv.pem';
  final pubPath = '${dir.path}$sep${name}_pub.pem';

  final r1 = Process.runSync(openssl, [
    'genpkey',
    '-algorithm',
    'RSA',
    '-pkeyopt',
    'rsa_keygen_bits:2048',
    '-out',
    privPath,
  ]);
  if (r1.exitCode != 0) {
    throw StateError('openssl genpkey failed: ${r1.stderr}');
  }

  final r2 = Process.runSync(openssl, [
    'rsa',
    '-pubout',
    '-in',
    privPath,
    '-out',
    pubPath,
  ]);
  if (r2.exitCode != 0) throw StateError('openssl rsa failed: ${r2.stderr}');

  final priv = RSAPrivateKey(File(privPath).readAsStringSync());
  final pub = RSAPublicKey(File(pubPath).readAsStringSync());
  final jwk = pub.toJWK(keyID: kid);
  jwk['alg'] = 'RS256';
  jwk['use'] = 'sig';
  return (priv: priv, pub: pub, jwk: jwk);
}

String _signRs256(
  Map<String, dynamic> payload,
  RSAPrivateKey priv,
  String kid,
) {
  final jwt = JWT(payload, header: {'alg': 'RS256', 'typ': 'JWT', 'kid': kid});
  return jwt.sign(priv, algorithm: JWTAlgorithm.RS256, noIssueAt: true);
}

class _FakeAuthRepo extends AuthRepository {
  _FakeAuthRepo()
    : super(
        PgConnectionManager(
          const DbConfig(
            host: '127.0.0.1',
            port: 5432,
            database: 'unused',
            username: 'unused',
            password: 'unused',
          ),
        ),
      );

  bool createCalled = false;
  AuthUserRecord? emailMatchRecord;

  @override
  Future<AuthUserRecord?> findByGoogleSub(String googleSub) async => null;

  @override
  Future<AuthUserRecord?> findByEmail(String email) async => emailMatchRecord;

  @override
  Future<UserDto> createGoogleUser({
    required String email,
    required String displayName,
    required String googleSub,
  }) async {
    createCalled = true;
    return UserDto(
      id: 'user-1',
      email: email,
      displayName: displayName,
      authProvider: 'google',
      xp: 0,
      level: 1,
      streak: 0,
    );
  }
}

void main() {
  const clientId = 'test-google-client-id.apps.googleusercontent.com';
  late Directory tempDir;
  late ({RSAPrivateKey priv, RSAPublicKey pub, Map<String, dynamic> jwk}) key1;
  late ({RSAPrivateKey priv, RSAPublicKey pub, Map<String, dynamic> jwk}) key2;

  setUpAll(() {
    final openssl = _findOpenSsl();
    tempDir = Directory.systemTemp.createTempSync('google_jwks_test_');
    key1 = _generateRsaKeyPair(openssl, tempDir, 'k1', 'kid-1');
    key2 = _generateRsaKeyPair(openssl, tempDir, 'k2', 'kid-2');
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  Map<String, dynamic> baseClaims(DateTime now) {
    final nowSec = now.toUtc().millisecondsSinceEpoch ~/ 1000;
    return {
      'iss': 'https://accounts.google.com',
      'aud': clientId,
      'sub': 'google-sub-12345',
      'email': 'Learner@Gmail.com',
      'email_verified': true,
      'name': 'Lingo Learner',
      'iat': nowSec - 10,
      'nbf': nowSec - 10,
      'exp': nowSec + 3600,
    };
  }

  MockClient jwksClient(
    List<Map<String, dynamic>> keys, {
    Map<String, String>? headers,
    void Function(http.Request)? onRequest,
  }) {
    return MockClient((request) async {
      onRequest?.call(request);
      expect(request.url.host, isNot('oauth2.googleapis.com'));
      return http.Response(
        jsonEncode({'keys': keys}),
        200,
        headers: headers ?? {'cache-control': 'public, max-age=300'},
      );
    });
  }

  group('JwksGoogleTokenVerifier Security Tests', () {
    test('1. accepts valid RS256 Google ID token', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final token = _signRs256(baseClaims(now), key1.priv, 'kid-1');
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );

      final identity = await verifier.verifyIdToken(token);
      expect(identity.sub, 'google-sub-12345');
      expect(identity.email, 'learner@gmail.com');
      expect(identity.emailVerified, isTrue);
      expect(identity.displayName, 'Lingo Learner');
    });

    test('2. rejects token with invalid RSA signature', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      // Signed with key2.priv, but header claims kid-1 (key1.pub)
      final token = _signRs256(baseClaims(now), key2.priv, 'kid-1');
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );

      await expectLater(
        () => verifier.verifyIdToken(token),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.code, 'code', 'INVALID_GOOGLE_TOKEN'),
        ),
      );
    });

    test('3. rejects token with modified payload', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final token = _signRs256(baseClaims(now), key1.priv, 'kid-1');
      final parts = token.split('.');
      final tamperedClaims = baseClaims(now)..['sub'] = 'attacker-sub';
      final tamperedPayload = base64Url
          .encode(utf8.encode(jsonEncode(tamperedClaims)))
          .replaceAll('=', '');
      final tamperedToken = '${parts[0]}.$tamperedPayload.${parts[2]}';

      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );

      await expectLater(
        () => verifier.verifyIdToken(tamperedToken),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('4. rejects alg=none', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final h = base64Url
          .encode(
            utf8.encode(
              jsonEncode({'alg': 'none', 'typ': 'JWT', 'kid': 'kid-1'}),
            ),
          )
          .replaceAll('=', '');
      final p = base64Url
          .encode(utf8.encode(jsonEncode(baseClaims(now))))
          .replaceAll('=', '');
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );

      await expectLater(
        () => verifier.verifyIdToken('$h.$p.sig'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('5. rejects HS256 algorithm confusion', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final jwt = JWT(
        baseClaims(now),
        header: {'alg': 'HS256', 'typ': 'JWT', 'kid': 'kid-1'},
      );
      final token = jwt.sign(SecretKey('some-hmac-secret'));
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );

      await expectLater(
        () => verifier.verifyIdToken(token),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('6. rejects unknown kid', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final token = _signRs256(baseClaims(now), key1.priv, 'unknown-kid');
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );

      await expectLater(
        () => verifier.verifyIdToken(token),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('7. rejects missing kid', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final token = JWT(
        baseClaims(now),
        header: {'alg': 'RS256', 'typ': 'JWT'},
      ).sign(key1.priv, algorithm: JWTAlgorithm.RS256);
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );

      await expectLater(
        () => verifier.verifyIdToken(token),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('8. rejects invalid issuer', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final claims = baseClaims(now)..['iss'] = 'https://evil.example.com';
      final token = _signRs256(claims, key1.priv, 'kid-1');
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );

      await expectLater(
        () => verifier.verifyIdToken(token),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.code, 'code', 'INVALID_GOOGLE_CLAIMS'),
        ),
      );
    });

    test('9. rejects invalid audience', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final claims = baseClaims(now)..['aud'] = 'wrong-client-id';
      final token = _signRs256(claims, key1.priv, 'kid-1');
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );

      await expectLater(
        () => verifier.verifyIdToken(token),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('10. rejects invalid azp when configured or multi-audience', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final claims = baseClaims(now)
        ..['aud'] = [clientId, 'other-aud']
        ..['azp'] = 'unauthorized-azp';
      final token = _signRs256(claims, key1.priv, 'kid-1');
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );

      await expectLater(
        () => verifier.verifyIdToken(token),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('11. rejects expired token beyond clock skew', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final nowSec = now.millisecondsSinceEpoch ~/ 1000;
      final claims = baseClaims(now)..['exp'] = nowSec - 120;
      final token = _signRs256(claims, key1.priv, 'kid-1');
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );

      await expectLater(
        () => verifier.verifyIdToken(token),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('12. rejects future iat beyond clock skew', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final nowSec = now.millisecondsSinceEpoch ~/ 1000;
      final claims = baseClaims(now)..['iat'] = nowSec + 300;
      final token = _signRs256(claims, key1.priv, 'kid-1');
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );

      await expectLater(
        () => verifier.verifyIdToken(token),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('13. rejects invalid nbf (not active yet)', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final nowSec = now.millisecondsSinceEpoch ~/ 1000;
      final claims = baseClaims(now)..['nbf'] = nowSec + 300;
      final token = _signRs256(claims, key1.priv, 'kid-1');
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );

      await expectLater(
        () => verifier.verifyIdToken(token),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('14. rejects missing sub', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final claims = baseClaims(now)..remove('sub');
      final token = _signRs256(claims, key1.priv, 'kid-1');
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );

      await expectLater(
        () => verifier.verifyIdToken(token),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('15. rejects unverified email', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final claims = baseClaims(now)..['email_verified'] = false;
      final token = _signRs256(claims, key1.priv, 'kid-1');
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );

      await expectLater(
        () => verifier.verifyIdToken(token),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('16. rejects malformed JWT', () async {
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
      );

      for (final bad in ['not-a-jwt', 'a.b', '!!!.@@@.###']) {
        await expectLater(
          () => verifier.verifyIdToken(bad),
          throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
        );
      }
    });

    test('17. JWKS cache hit avoids redundant HTTP calls', () async {
      var fetches = 0;
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final token = _signRs256(baseClaims(now), key1.priv, 'kid-1');
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient(
          [key1.jwk],
          headers: {'cache-control': 'public, max-age=300'},
          onRequest: (_) => fetches++,
        ),
        clock: () => now,
      );

      await verifier.verifyIdToken(token);
      await verifier.verifyIdToken(token);
      expect(fetches, 1);
    });

    test('18. JWKS cache expiration triggers fresh fetch', () async {
      var fetches = 0;
      var currentTime = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient(
          [key1.jwk],
          headers: {'cache-control': 'public, max-age=120'},
          onRequest: (_) => fetches++,
        ),
        clock: () => currentTime,
      );

      final t1 = _signRs256(baseClaims(currentTime), key1.priv, 'kid-1');
      await verifier.verifyIdToken(t1);
      expect(fetches, 1);

      currentTime = currentTime.add(const Duration(seconds: 121));
      final t2 = _signRs256(baseClaims(currentTime), key1.priv, 'kid-1');
      await verifier.verifyIdToken(t2);
      expect(fetches, 2);
    });

    test(
      '19. key rotation refreshes JWKS on unknown kid after minRefreshInterval',
      () async {
        var fetches = 0;
        var currentTime = DateTime.utc(2026, 12, 22, 10, 0, 0);
        final client = MockClient((_) async {
          fetches++;
          final keys = fetches == 1 ? [key1.jwk] : [key1.jwk, key2.jwk];
          return http.Response(
            jsonEncode({'keys': keys}),
            200,
            headers: {'cache-control': 'public, max-age=3600'},
          );
        });

        final verifier = JwksGoogleTokenVerifier(
          expectedClientId: clientId,
          httpClient: client,
          clock: () => currentTime,
          minRefreshInterval: const Duration(seconds: 30),
        );

        final t1 = _signRs256(baseClaims(currentTime), key1.priv, 'kid-1');
        await verifier.verifyIdToken(t1);
        expect(fetches, 1);

        // Rotate after 31s -> unknown kid-2 triggers controlled refresh and succeeds
        currentTime = currentTime.add(const Duration(seconds: 31));
        final t2 = _signRs256(baseClaims(currentTime), key2.priv, 'kid-2');
        final id2 = await verifier.verifyIdToken(t2);
        expect(id2.sub, 'google-sub-12345');
        expect(fetches, 2);
      },
    );

    test('20. concurrent JWKS refresh uses single-flight HTTP call', () async {
      var fetches = 0;
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final client = MockClient((_) async {
        fetches++;
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return http.Response(
          jsonEncode({
            'keys': [key1.jwk],
          }),
          200,
          headers: {'cache-control': 'public, max-age=300'},
        );
      });

      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: client,
        clock: () => now,
      );

      final token = _signRs256(baseClaims(now), key1.priv, 'kid-1');
      await Future.wait(
        List.generate(10, (_) => verifier.verifyIdToken(token)),
      );
      expect(fetches, 1);
    });

    test('21. JWKS endpoint timeout returns 503', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final client = MockClient((_) async {
        throw TimeoutException('JWKS timeout');
      });
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: client,
        clock: () => now,
      );

      final token = _signRs256(baseClaims(now), key1.priv, 'kid-1');
      await expectLater(
        () => verifier.verifyIdToken(token),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 503)
              .having((e) => e.code, 'code', 'GOOGLE_VERIFICATION_UNAVAILABLE'),
        ),
      );
    });

    test('22. invalid JWKS response returns 503', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final token = _signRs256(baseClaims(now), key1.priv, 'kid-1');

      for (final resp in [
        http.Response('error', 500),
        http.Response('not-json', 200),
        http.Response('{"keys":[]}', 200),
      ]) {
        final verifier = JwksGoogleTokenVerifier(
          expectedClientId: clientId,
          httpClient: MockClient((_) async => resp),
          clock: () => now,
        );
        await expectLater(
          () => verifier.verifyIdToken(token),
          throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 503)),
        );
      }
    });

    test(
      '23. never falls back to tokeninfo when signature verification fails',
      () async {
        final requestedHosts = <String>[];
        final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
        final badToken = _signRs256(baseClaims(now), key2.priv, 'kid-1');
        final verifier = JwksGoogleTokenVerifier(
          expectedClientId: clientId,
          httpClient: jwksClient([
            key1.jwk,
          ], onRequest: (req) => requestedHosts.add(req.url.host)),
          clock: () => now,
        );

        await expectLater(
          () => verifier.verifyIdToken(badToken),
          throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
        );
        expect(requestedHosts, ['www.googleapis.com']);
        expect(requestedHosts, isNot(contains('oauth2.googleapis.com')));
      },
    );

    test('24 & 25. AuthService does not create user on invalid token and blocks email collision', () async {
      final now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: clientId,
        httpClient: jwksClient([key1.jwk]),
        clock: () => now,
      );
      final fakeRepo = _FakeAuthRepo();
      const serverConfig = ServerConfig(
        host: '127.0.0.1',
        port: 8080,
        environment: 'test',
        jwtSecret: 'test_secret_at_least_32_characters_long',
        jwtIssuer: 'lingotone-api',
        jwtAudience: 'lingotone-mobile',
        accessTokenTtl: Duration(minutes: 15),
        refreshTokenTtl: Duration(days: 7),
        corsAllowedOrigins: [],
        rateLimitMaxRequests: 20,
        rateLimitWindow: Duration(minutes: 1),
        maxBodyBytes: 65536,
      );
      final authService = AuthService(
        repository: fakeRepo,
        passwordHasher: PasswordHasher(),
        jwtService: JwtService(serverConfig),
        googleVerifier: verifier,
        config: serverConfig,
      );

      // 24. Invalid signature -> no user created
      final badToken = _signRs256(baseClaims(now), key2.priv, 'kid-1');
      await expectLater(
        () => authService.loginWithGoogle({'idToken': badToken}),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
      expect(fakeRepo.createCalled, isFalse);

      // 25. Valid token but email belongs to local user -> 409 EMAIL_COLLISION
      fakeRepo.emailMatchRecord = const AuthUserRecord(
        user: UserDto(
          id: 'local-1',
          email: 'learner@gmail.com',
          displayName: 'Local User',
          authProvider: 'local',
          xp: 10,
          level: 1,
          streak: 0,
        ),
        passwordHash: 'some-hash',
        googleSub: null,
      );
      final validToken = _signRs256(baseClaims(now), key1.priv, 'kid-1');
      await expectLater(
        () => authService.loginWithGoogle({'idToken': validToken}),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 409)
              .having((e) => e.code, 'code', 'EMAIL_COLLISION'),
        ),
      );
      expect(fakeRepo.createCalled, isFalse);
    });

    test('returns 503 when GOOGLE_CLIENT_ID is not configured', () async {
      final verifier = JwksGoogleTokenVerifier(
        expectedClientId: '',
        httpClient: jwksClient([key1.jwk]),
      );

      await expectLater(
        () => verifier.verifyIdToken('any.token.here'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 503)),
      );
    });
  });
}
