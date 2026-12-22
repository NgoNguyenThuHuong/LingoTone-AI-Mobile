import 'dart:convert';

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:lingotone_backend/config/server_config.dart';
import 'package:lingotone_backend/core/errors/api_exception.dart';
import 'package:lingotone_backend/core/security/jwt_service.dart';
import 'package:lingotone_backend/core/security/password_hasher.dart';
import 'package:test/test.dart';

ServerConfig _testConfig({
  Duration accessTtl = const Duration(minutes: 15),
  String secret = 'test_secret_key_at_least_32_characters_long_1234',
  String issuer = 'lingotone-api',
  String audience = 'lingotone-mobile',
}) {
  return ServerConfig(
    host: '127.0.0.1',
    port: 8080,
    environment: 'test',
    jwtSecret: secret,
    jwtIssuer: issuer,
    jwtAudience: audience,
    accessTokenTtl: accessTtl,
    refreshTokenTtl: const Duration(days: 7),
    corsAllowedOrigins: const ['http://localhost:3000'],
    rateLimitMaxRequests: 20,
    rateLimitWindow: const Duration(seconds: 60),
    maxBodyBytes: 65536,
  );
}

void main() {
  group('PasswordHasher', () {
    final hasher = PasswordHasher(memoryKiB: 1024, iterations: 1);

    test(
      'hashes with unique random salts and verifies matching password',
      () async {
        final h1 = await hasher.hash('MyStrongPass123!');
        final h2 = await hasher.hash('MyStrongPass123!');

        expect(h1, isNot(equals(h2)));
        expect(h1, startsWith(r'$argon2id$v=19$m=1024,t=1,p=1$'));
        expect(h1, isNot(contains('MyStrongPass123!')));
        expect(await hasher.verify('MyStrongPass123!', h1), isTrue);
        expect(await hasher.verify('WrongPass', h1), isFalse);
      },
    );

    test('returns false for malformed stored hash', () async {
      expect(await hasher.verify('pass', 'not_a_valid_hash'), isFalse);
    });
  });

  group('JwtService', () {
    test('issues and verifies valid HS256 access token', () {
      final service = JwtService(_testConfig());
      final token = service.issueAccessToken(
        userId: 'user-uuid-1',
        email: 'learner@lingotone.vn',
      );

      final claims = service.verifyAccessToken(token);
      expect(claims.userId, 'user-uuid-1');
      expect(claims.email, 'learner@lingotone.vn');
      expect(claims.tokenType, 'access');
    });

    test('rejects expired token', () async {
      final service = JwtService(
        _testConfig(accessTtl: const Duration(milliseconds: 1)),
      );
      final token = service.issueAccessToken(
        userId: 'user-1',
        email: 'a@b.com',
      );
      await Future<void>.delayed(const Duration(milliseconds: 25));

      expect(
        () => service.verifyAccessToken(token),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('rejects token with invalid signature', () {
      final issuer = JwtService(
        _testConfig(secret: 'secret_one_123456789012345678901234'),
      );
      final verifier = JwtService(
        _testConfig(secret: 'secret_two_123456789012345678901234'),
      );
      final token = issuer.issueAccessToken(userId: 'u1', email: 'a@b.com');

      expect(
        () => verifier.verifyAccessToken(token),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('rejects token with wrong issuer or audience', () {
      final wrongIss = JwtService(_testConfig(issuer: 'other-issuer'));
      final wrongAud = JwtService(_testConfig(audience: 'other-aud'));
      final verifier = JwtService(_testConfig());

      expect(
        () => verifier.verifyAccessToken(
          wrongIss.issueAccessToken(userId: 'u1', email: 'a@b.com'),
        ),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => verifier.verifyAccessToken(
          wrongAud.issueAccessToken(userId: 'u1', email: 'a@b.com'),
        ),
        throwsA(isA<ApiException>()),
      );
    });

    test('rejects token with wrong token_type claim', () {
      final cfg = _testConfig();
      final jwt = JWT(
        {'sub': 'u1', 'email': 'a@b.com', 'token_type': 'refresh'},
        issuer: cfg.jwtIssuer,
        audience: Audience.one(cfg.jwtAudience),
      );
      final token = jwt.sign(
        SecretKey(cfg.jwtSecret),
        algorithm: JWTAlgorithm.HS256,
      );
      final verifier = JwtService(cfg);

      expect(
        () => verifier.verifyAccessToken(token),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('rejects unsigned alg=none JWT', () {
      final header = base64UrlEncode(utf8.encode('{"alg":"none","typ":"JWT"}'));
      final payload = base64UrlEncode(
        utf8.encode('{"sub":"u1","token_type":"access"}'),
      );
      final forged = '$header.$payload.';
      final verifier = JwtService(_testConfig());

      expect(
        () => verifier.verifyAccessToken(forged),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });

    test('hashes refresh tokens deterministically with SHA-256', () async {
      final service = JwtService(_testConfig());
      final raw = service.generateRefreshToken();
      final h1 = await service.hashRefreshToken(raw);
      final h2 = await service.hashRefreshToken(raw);

      expect(h1, equals(h2));
      expect(h1, isNot(equals(raw)));
      expect(h1, hasLength(64));
    });
  });
}
