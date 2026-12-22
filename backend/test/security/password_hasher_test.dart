import 'dart:async';
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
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

class _InMemoryAuthRepo extends AuthRepository {
  _InMemoryAuthRepo()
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

  final Map<String, AuthUserRecord> usersByEmail = {};
  final Map<String, String> refreshTokens = {};
  int upgradeCalls = 0;

  @override
  Future<AuthUserRecord?> findByEmail(String normalizedEmail) async =>
      usersByEmail[normalizedEmail];

  @override
  Future<bool> upgradePasswordHashIfUnchanged({
    required String userId,
    required String expectedOldHash,
    required String newHash,
  }) async {
    upgradeCalls++;
    for (final entry in usersByEmail.entries) {
      if (entry.value.user.id == userId &&
          entry.value.passwordHash == expectedOldHash) {
        usersByEmail[entry.key] = AuthUserRecord(
          user: entry.value.user,
          passwordHash: newHash,
          googleSub: entry.value.googleSub,
        );
        return true;
      }
    }
    return false;
  }

  @override
  Future<void> saveRefreshToken({
    required String userId,
    required String tokenHash,
    required DateTime expiresAt,
  }) async {
    refreshTokens[tokenHash] = userId;
  }
}

class _StubGoogleVerifier implements GoogleTokenVerifier {
  @override
  Future<GoogleIdentity> verifyIdToken(String idToken) async {
    return const GoogleIdentity(
      sub: 'google-sub-1',
      email: 'google@example.test',
      emailVerified: true,
      displayName: 'Google User',
    );
  }
}

ServerConfig _testServerConfig() => const ServerConfig(
  host: '127.0.0.1',
  port: 8080,
  environment: 'test',
  jwtSecret: 'test_secret_at_least_32_characters_long_1234',
  jwtIssuer: 'lingotone-api',
  jwtAudience: 'lingotone-mobile',
  accessTokenTtl: Duration(minutes: 15),
  refreshTokenTtl: Duration(days: 7),
  corsAllowedOrigins: [],
  rateLimitMaxRequests: 20,
  rateLimitWindow: Duration(minutes: 1),
  maxBodyBytes: 65536,
);

void main() {
  group('PasswordHasher OWASP Hardening & Compatibility', () {
    final defaultHasher = PasswordHasher();
    final fastHasher = PasswordHasher(memoryKiB: 1024, iterations: 1);

    test(
      '1-4. hashes with OWASP Argon2id, unique salts, and verifies',
      () async {
        final h1 = await defaultHasher.hash('StrongPass123!');
        final h2 = await defaultHasher.hash('StrongPass123!');

        expect(h1, startsWith(r'$argon2id$v=19$m=19456,t=2,p=1$'));
        expect(h1, isNot(equals(h2)));
        expect(h1, isNot(contains('StrongPass123!')));
        expect(await defaultHasher.verify('StrongPass123!', h1), isTrue);
        expect(await defaultHasher.verify('WrongPass123!', h1), isFalse);
        expect(defaultHasher.needsRehash(h1), isFalse);
      },
    );

    test('known-answer vector: Argon2id matches reference output', () async {
      // Known-answer test using cryptography Argon2id directly
      final alg = Argon2id(
        memory: 1024,
        iterations: 1,
        parallelism: 1,
        hashLength: 32,
      );
      final salt = List<int>.generate(16, (i) => i + 1);
      final key = await alg.deriveKeyFromPassword(
        password: 'VectorPassword!',
        nonce: salt,
      );
      final bytes = await key.extractBytes();
      final saltB64 = base64UrlEncode(salt).replaceAll('=', '');
      final hashB64 = base64UrlEncode(bytes).replaceAll('=', '');
      final phc = '\$argon2id\$v=19\$m=1024,t=1,p=1\$$saltB64\$$hashB64';

      expect(await fastHasher.verify('VectorPassword!', phc), isTrue);
      expect(await fastHasher.verify('WrongVector!', phc), isFalse);
    });

    test('5. verifies legacy pbkdf2_sha256 hash and flags needsRehash', () async {
      final salt = List<int>.generate(16, (i) => i + 10);
      final pbkdf2 = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: 100000,
        bits: 256,
      );
      final sk = await pbkdf2.deriveKeyFromPassword(
        password: 'LegacyUserPass1!',
        nonce: salt,
      );
      final derived = await sk.extractBytes();
      final legacyHash =
          'pbkdf2_sha256\$100000\$${base64UrlEncode(salt)}\$${base64UrlEncode(derived)}';

      expect(await fastHasher.verify('LegacyUserPass1!', legacyHash), isTrue);
      expect(await fastHasher.verify('WrongLegacyPass!', legacyHash), isFalse);
      expect(fastHasher.needsRehash(legacyHash), isTrue);
      expect(defaultHasher.needsRehash(legacyHash), isTrue);
    });

    test('6-8. lazy rehash upgrades legacy hash, ignores wrong pass, never downgrades', () async {
      final salt = List<int>.generate(16, (i) => i + 20);
      final pbkdf2 = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: 10000,
        bits: 256,
      );
      final sk = await pbkdf2.deriveKeyFromPassword(
        password: 'LegacyPass99!',
        nonce: salt,
      );
      final derived = await sk.extractBytes();
      final legacyHash =
          'pbkdf2_sha256\$10000\$${base64UrlEncode(salt)}\$${base64UrlEncode(derived)}';

      final repo = _InMemoryAuthRepo();
      repo.usersByEmail['legacy@example.test'] = AuthUserRecord(
        user: const UserDto(
          id: 'u-legacy',
          email: 'legacy@example.test',
          displayName: 'Legacy',
          authProvider: 'local',
          xp: 0,
          level: 1,
          streak: 0,
        ),
        passwordHash: legacyHash,
        googleSub: null,
      );

      final service = AuthService(
        repository: repo,
        passwordHasher: fastHasher,
        jwtService: JwtService(_testServerConfig()),
        googleVerifier: _StubGoogleVerifier(),
        config: _testServerConfig(),
      );

      // Wrong password must NOT rehash
      await expectLater(
        () => service.login({
          'email': 'legacy@example.test',
          'password': 'WrongPassword!',
        }),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
      expect(repo.upgradeCalls, 0);
      expect(
        repo.usersByEmail['legacy@example.test']!.passwordHash,
        legacyHash,
      );

      // Correct password triggers lazy rehash
      final res = await service.login({
        'email': 'legacy@example.test',
        'password': 'LegacyPass99!',
      });
      expect(res['accessToken'], isNotEmpty);
      expect(repo.upgradeCalls, 1);
      final upgraded = repo.usersByEmail['legacy@example.test']!.passwordHash!;
      expect(upgraded, startsWith(r'$argon2id$v=19$'));

      // Stronger hash must not be downgraded by weaker hasher
      final strongerHash = await defaultHasher.hash('LegacyPass99!');
      expect(fastHasher.needsRehash(strongerHash), isFalse);
    });

    test('9-12. rejects malformed, unsupported alg, invalid lengths, and unsafe work factor', () async {
      final badHashes = [
        '',
        'not-a-hash',
        r'$bcrypt$2b$12$abcdefghijklmnopqrstuv',
        r'$argon2i$v=19$m=19456,t=2,p=1$aaaaaaaaaaaaaaaaaaaaaa$aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        r'$argon2id$v=18$m=19456,t=2,p=1$aaaaaaaaaaaaaaaaaaaaaa$aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        // Unsafe high memory (DoS attempt: m=9999999)
        r'$argon2id$v=19$m=9999999,t=2,p=1$aaaaaaaaaaaaaaaaaaaaaa$aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        // Unsafe high iterations (DoS attempt: t=999)
        r'$argon2id$v=19$m=19456,t=999,p=1$aaaaaaaaaaaaaaaaaaaaaa$aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        // Salt too short (<16 bytes)
        r'$argon2id$v=19$m=19456,t=2,p=1$AAAA$aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        // Hash too short (<16 bytes)
        r'$argon2id$v=19$m=19456,t=2,p=1$aaaaaaaaaaaaaaaaaaaaaa$AAAA',
        // Legacy PBKDF2 unsafe iterations
        'pbkdf2_sha256\$99999999\$aaaaaaaaaaaaaaaaaaaaaa\$aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      ];

      for (final h in badHashes) {
        expect(
          await fastHasher.verify('any', h),
          isFalse,
          reason: 'Failed for $h',
        );
        expect(
          fastHasher.needsRehash(h),
          isFalse,
          reason: 'needsRehash for $h',
        );
      }
    });

    test('13-14. supports Unicode passwords and enforces length bounds without silent truncation', () async {
      const unicodePass = 'MậtKhẩuTiếngViệt_中文_🔑_123';
      final h = await fastHasher.hash(unicodePass);
      expect(await fastHasher.verify(unicodePass, h), isTrue);
      expect(await fastHasher.verify('${unicodePass}x', h), isFalse);

      expect(
        () => AuthValidators.validatePassword('12345'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 400)),
      );
      expect(
        () => AuthValidators.validatePassword('a' * 129),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 400)),
      );
      expect(AuthValidators.validatePassword('a' * 128).length, 128);
    });

    test('15-17. concurrent login & Google-only account compatibility', () async {
      final salt = List<int>.generate(16, (i) => i + 30);
      final pbkdf2 = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: 10000,
        bits: 256,
      );
      final sk = await pbkdf2.deriveKeyFromPassword(
        password: 'ConcurrentPass1!',
        nonce: salt,
      );
      final derived = await sk.extractBytes();
      final legacyHash =
          'pbkdf2_sha256\$10000\$${base64UrlEncode(salt)}\$${base64UrlEncode(derived)}';

      final repo = _InMemoryAuthRepo();
      repo.usersByEmail['conc@example.test'] = AuthUserRecord(
        user: const UserDto(
          id: 'u-conc',
          email: 'conc@example.test',
          displayName: 'Conc',
          authProvider: 'local',
          xp: 0,
          level: 1,
          streak: 0,
        ),
        passwordHash: legacyHash,
        googleSub: null,
      );
      repo.usersByEmail['google@example.test'] = const AuthUserRecord(
        user: UserDto(
          id: 'u-google',
          email: 'google@example.test',
          displayName: 'Google',
          authProvider: 'google',
          xp: 0,
          level: 1,
          streak: 0,
        ),
        passwordHash: null,
        googleSub: 'google-sub-1',
      );

      final service = AuthService(
        repository: repo,
        passwordHasher: fastHasher,
        jwtService: JwtService(_testServerConfig()),
        googleVerifier: _StubGoogleVerifier(),
        config: _testServerConfig(),
      );

      // Two concurrent logins succeed without corrupting hash
      final results = await Future.wait([
        service.login({
          'email': 'conc@example.test',
          'password': 'ConcurrentPass1!',
        }),
        service.login({
          'email': 'conc@example.test',
          'password': 'ConcurrentPass1!',
        }),
      ]);
      expect(results[0]['accessToken'], isNotEmpty);
      expect(results[1]['accessToken'], isNotEmpty);
      expect(
        repo.usersByEmail['conc@example.test']!.passwordHash,
        startsWith(r'$argon2id$v=19$'),
      );

      // Google-only account cannot login with password and has no password generated
      await expectLater(
        () => service.login({
          'email': 'google@example.test',
          'password': 'AnyPassword123!',
        }),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
      expect(repo.usersByEmail['google@example.test']!.passwordHash, isNull);
    });

    test('21-24. bounded worker concurrency, queue overload, and main event loop responsiveness', () async {
      final tinyHasher = PasswordHasher(
        memoryKiB: 1024,
        iterations: 1,
        maxConcurrentJobs: 1,
        maxQueueSize: 1,
      );

      // Launch 4 concurrent jobs when capacity is 1 active + 1 queued -> at least 2 must fail with 503 HASH_QUEUE_OVERLOAD
      var overloadCount = 0;
      var successCount = 0;
      var ticks = 0;
      final timer = Timer.periodic(
        const Duration(milliseconds: 5),
        (_) => ticks++,
      );

      try {
        await Future.wait(
          List.generate(4, (i) async {
            try {
              await tinyHasher.hash('LoadPass_$i!');
              successCount++;
            } on ApiException catch (e) {
              if (e.code == 'HASH_QUEUE_OVERLOAD') {
                overloadCount++;
              } else {
                rethrow;
              }
            }
          }),
        );
      } finally {
        timer.cancel();
      }

      expect(successCount, 2);
      expect(overloadCount, 2);
      // Main event loop stayed responsive (timer ticks fired during hashing)
      expect(ticks, greaterThan(0));
    });

    test(
      'timeout does not release concurrency slot before isolate finishes',
      () async {
        // Argon2id with m=32768, t=4 takes ~300-600ms; 10ms timeout must trigger HASH_TIMEOUT
        // while keeping activeJobs == 1 until the isolate completes.
        final slowHasher = PasswordHasher(
          memoryKiB: 32768,
          iterations: 4,
          maxConcurrentJobs: 1,
          maxQueueSize: 0,
          jobTimeout: const Duration(milliseconds: 10),
        );

        await expectLater(
          () => slowHasher.hash('SlowTimeoutPass1!'),
          throwsA(
            isA<ApiException>()
                .having((e) => e.statusCode, 'statusCode', 503)
                .having((e) => e.code, 'code', 'HASH_TIMEOUT'),
          ),
        );

        // Immediately after timeout, the slot is still held by the running isolate,
        // so a second request with maxQueueSize=0 is rejected with HASH_QUEUE_OVERLOAD.
        expect(slowHasher.activeJobs, 1);
        await expectLater(
          () => slowHasher.hash('SecondPass1!'),
          throwsA(
            isA<ApiException>()
                .having((e) => e.statusCode, 'statusCode', 503)
                .having((e) => e.code, 'code', 'HASH_QUEUE_OVERLOAD'),
          ),
        );

        // Wait for the background isolate to finish and verify slot is cleanly released.
        for (var i = 0; i < 60 && slowHasher.activeJobs > 0; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        expect(slowHasher.activeJobs, 0);
      },
    );

    test(
      'timeout does not release concurrency slot before isolate finishes',
      () async {
        // Argon2id with m=32768, t=4 takes ~300-600ms; 10ms timeout must trigger HASH_TIMEOUT
        // while keeping activeJobs == 1 until the isolate completes.
        final slowHasher = PasswordHasher(
          memoryKiB: 32768,
          iterations: 4,
          maxConcurrentJobs: 1,
          maxQueueSize: 0,
          jobTimeout: const Duration(milliseconds: 10),
        );

        await expectLater(
          () => slowHasher.hash('SlowTimeoutPass1!'),
          throwsA(
            isA<ApiException>()
                .having((e) => e.statusCode, 'statusCode', 503)
                .having((e) => e.code, 'code', 'HASH_TIMEOUT'),
          ),
        );

        // Immediately after timeout, the slot is still held by the running isolate,
        // so a second request with maxQueueSize=0 is rejected with HASH_QUEUE_OVERLOAD.
        expect(slowHasher.activeJobs, 1);
        await expectLater(
          () => slowHasher.hash('SecondPass1!'),
          throwsA(
            isA<ApiException>()
                .having((e) => e.statusCode, 'statusCode', 503)
                .having((e) => e.code, 'code', 'HASH_QUEUE_OVERLOAD'),
          ),
        );

        // Wait for the background isolate to finish and verify slot is cleanly released.
        for (var i = 0; i < 60 && slowHasher.activeJobs > 0; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        expect(slowHasher.activeJobs, 0);
      },
    );
  });
}
