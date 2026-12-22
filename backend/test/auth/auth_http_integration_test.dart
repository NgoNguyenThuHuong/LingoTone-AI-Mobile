import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import 'package:lingotone_backend/config/db_config.dart';
import 'package:lingotone_backend/config/server_config.dart';
import 'package:lingotone_backend/core/database/migration_runner.dart';
import 'package:lingotone_backend/core/database/pg_connection.dart';
import 'package:lingotone_backend/core/middleware/rate_limit_middleware.dart';
import 'package:lingotone_backend/core/security/jwt_service.dart';
import 'package:lingotone_backend/core/security/password_hasher.dart';
import 'package:lingotone_backend/modules/auth/auth_handler.dart';
import 'package:lingotone_backend/modules/auth/auth_repository.dart';
import 'package:lingotone_backend/modules/auth/auth_service.dart';
import 'package:lingotone_backend/modules/auth/google_token_verifier.dart';
import 'package:lingotone_backend/router/app_router.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';

void main() {
  final runLive = Platform.environment['RUN_PG_TESTS'] == 'true';

  group(
    'Auth HTTP & PostgreSQL Integration (lingotone_test)',
    skip: runLive
        ? false
        : 'Requires running PostgreSQL instance (set RUN_PG_TESTS=true)',
    () {
      late PgConnectionManager db;
      late HttpServer server;
      late Uri baseUri;
      late InMemoryRateLimiter rateLimiter;

      setUpAll(() async {
        final dbConfig = DbConfig.fromEnvironment(envFilePath: '.env');
        dbConfig.assertSafeForAutomatedTests();
        db = PgConnectionManager(dbConfig);
        await MigrationRunner(db).applyAll('../database/migrations');

        const serverConfig = ServerConfig(
          host: '127.0.0.1',
          port: 0,
          environment: 'test',
          jwtSecret: 'integration_test_jwt_secret_at_least_32_chars!',
          jwtIssuer: 'lingotone-api',
          jwtAudience: 'lingotone-mobile',
          accessTokenTtl: Duration(minutes: 15),
          refreshTokenTtl: Duration(days: 7),
          corsAllowedOrigins: ['http://localhost:3000'],
          rateLimitMaxRequests: 50,
          rateLimitWindow: Duration(seconds: 60),
          maxBodyBytes: 65536,
        );

        final jwtService = JwtService(serverConfig);
        final hasher = PasswordHasher(memoryKiB: 1024, iterations: 1);
        final repo = AuthRepository(db);
        final service = AuthService(
          repository: repo,
          passwordHasher: hasher,
          jwtService: jwtService,
          googleVerifier: JwksGoogleTokenVerifier(expectedClientId: ''),
          config: serverConfig,
        );
        final handler = AuthHandler(service, serverConfig);
        rateLimiter = InMemoryRateLimiter(
          maxRequests: 50,
          window: const Duration(seconds: 60),
        );

        final app = buildAppHandler(
          config: serverConfig,
          db: db,
          jwtService: jwtService,
          authHandler: handler,
          rateLimiter: rateLimiter,
          logSink: (_) {},
        );
        server = await shelf_io.serve(app, '127.0.0.1', 0);
        baseUri = Uri.parse('http://127.0.0.1:${server.port}');
      });

      tearDownAll(() async {
        await db.pool.execute(
          "DELETE FROM users WHERE email LIKE '%@lingotone.test' OR email LIKE '%@example.test' OR email LIKE '%@example.com'",
        );
        await server.close(force: true);
        await db.close();
      });

      Future<http.Response> postJson(String path, Map<String, dynamic> body) {
        return http.post(
          baseUri.resolve(path),
          headers: {'content-type': 'application/json'},
          body: jsonEncode(body),
        );
      }

      test('GET /health returns 200 and db=up', () async {
        final resp = await http.get(baseUri.resolve('/health'));
        final json = jsonDecode(resp.body) as Map<String, dynamic>;
        expect(resp.statusCode, 200);
        expect(json['success'], isTrue);
        expect(json['data']['db'], 'up');
      });

      test('register, duplicate email, concurrent register, and no plaintext in DB', () async {
        final email =
            'reg_${DateTime.now().microsecondsSinceEpoch}@lingotone.test';

        final r1 = await postJson('/api/v1/auth/register', {
          'email': '  $email  ',
          'password': 'Password123!',
          'displayName': 'Test Learner',
        });
        expect(r1.statusCode, 201);
        final d1 =
            (jsonDecode(r1.body) as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(d1['accessToken'], isNotEmpty);
        expect(d1['refreshToken'], isNotEmpty);
        expect(d1['user']['passwordHash'], isNull);

        // Verify password_hash and refresh token_hash are NOT stored in plaintext
        final dbUser = await db.pool.execute(
          Sql.named('SELECT password_hash FROM users WHERE email = @email'),
          parameters: {'email': email},
        );
        expect(dbUser.first.first.toString(), startsWith(r'$argon2id$v=19$'));

        final rawRefresh = d1['refreshToken'] as String;
        final dbRt = await db.pool.execute(
          Sql.named(
            'SELECT token_hash FROM refresh_tokens WHERE token_hash = @raw',
          ),
          parameters: {'raw': rawRefresh},
        );
        expect(dbRt, isEmpty);

        // Duplicate email returns 409
        final rDup = await postJson('/api/v1/auth/register', {
          'email': email,
          'password': 'Password123!',
          'displayName': 'Dup',
        });
        expect(rDup.statusCode, 409);

        // Concurrent registration with same new email: 1 succeeds, 1 conflicts
        final concEmail =
            'conc_${DateTime.now().microsecondsSinceEpoch}@lingotone.test';
        final results = await Future.wait([
          postJson('/api/v1/auth/register', {
            'email': concEmail,
            'password': 'Password123!',
            'displayName': 'C1',
          }),
          postJson('/api/v1/auth/register', {
            'email': concEmail,
            'password': 'Password123!',
            'displayName': 'C2',
          }),
        ]);
        final codes = results.map((r) => r.statusCode).toList()..sort();
        expect(codes, [201, 409]);
      });

      test('login, SQL injection defense, protected /me, refresh rotation, concurrent refresh & logout', () async {
        final email =
            'auth_${DateTime.now().microsecondsSinceEpoch}@lingotone.test';
        await postJson('/api/v1/auth/register', {
          'email': email,
          'password': 'SecretPass99!',
          'displayName': 'Auth User',
        });

        // Wrong password -> 401
        final badLogin = await postJson('/api/v1/auth/login', {
          'email': email,
          'password': 'WrongPassword',
        });
        expect(badLogin.statusCode, 401);

        // SQL injection attempt -> safely rejected (400 invalid email or 401)
        final sqli = await postJson('/api/v1/auth/login', {
          'email': "' OR 1=1 --@x.com",
          'password': 'Password123!',
        });
        expect(sqli.statusCode, anyOf(400, 401));

        // Valid login -> 200
        final okLogin = await postJson('/api/v1/auth/login', {
          'email': email,
          'password': 'SecretPass99!',
        });
        expect(okLogin.statusCode, 200);
        final loginData =
            (jsonDecode(okLogin.body) as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        final access1 = loginData['accessToken'] as String;
        final refresh1 = loginData['refreshToken'] as String;

        // Protected /api/v1/auth/me
        final meUnauth = await http.get(baseUri.resolve('/api/v1/auth/me'));
        expect(meUnauth.statusCode, 401);
        final meOk = await http.get(
          baseUri.resolve('/api/v1/auth/me'),
          headers: {'authorization': 'Bearer $access1'},
        );
        expect(meOk.statusCode, 200);

        // Refresh token rotation
        final refResp = await postJson('/api/v1/auth/refresh', {
          'refreshToken': refresh1,
        });
        expect(refResp.statusCode, 200);
        final refresh2 =
            ((jsonDecode(refResp.body) as Map<String, dynamic>)['data']
                    as Map<String, dynamic>)['refreshToken']
                as String;
        expect(refresh2, isNot(equals(refresh1)));

        // Reusing old refresh1 must fail (401) AND revoke active refresh2
        final replayResp = await postJson('/api/v1/auth/refresh', {
          'refreshToken': refresh1,
        });
        expect(replayResp.statusCode, 401);
        final afterReplay = await postJson('/api/v1/auth/refresh', {
          'refreshToken': refresh2,
        });
        expect(afterReplay.statusCode, 401);

        // Login again to test concurrent refresh + logout
        final okLogin2 = await postJson('/api/v1/auth/login', {
          'email': email,
          'password': 'SecretPass99!',
        });
        final refresh3 =
            ((jsonDecode(okLogin2.body) as Map<String, dynamic>)['data']
                    as Map<String, dynamic>)['refreshToken']
                as String;

        final concRef = await Future.wait([
          postJson('/api/v1/auth/refresh', {'refreshToken': refresh3}),
          postJson('/api/v1/auth/refresh', {'refreshToken': refresh3}),
        ]);
        final refCodes = concRef.map((r) => r.statusCode).toList()..sort();
        expect(refCodes, [200, 401]);

        final okIdx = concRef.indexWhere((r) => r.statusCode == 200);
        final refresh4 =
            ((jsonDecode(concRef[okIdx].body) as Map<String, dynamic>)['data']
                    as Map<String, dynamic>)['refreshToken']
                as String;

        // Logout revokes refresh4
        final outResp = await postJson('/api/v1/auth/logout', {
          'refreshToken': refresh4,
        });
        expect(outResp.statusCode, 200);
        final afterLogout = await postJson('/api/v1/auth/refresh', {
          'refreshToken': refresh4,
        });
        expect(afterLogout.statusCode, 401);
      });

      test('forgot-password returns 501 Not Implemented & google returns 503 when unconfigured', () async {
        final fp = await postJson('/api/v1/auth/forgot-password', {
          'email': 'user@lingotone.vn',
        });
        expect(fp.statusCode, 501);

        final g = await postJson('/api/v1/auth/google', {
          'idToken': 'fake.token',
        });
        expect(g.statusCode, 503);
      });

      test('validation errors, non-existent account, malformed JSON, and oversized body', () async {
        // Invalid email -> 400
        final badEmail = await postJson('/api/v1/auth/register', {
          'email': 'not-an-email',
          'password': 'Password123!',
          'displayName': 'Tester',
        });
        expect(badEmail.statusCode, 400);
        expect(
          (jsonDecode(badEmail.body) as Map<String, dynamic>)['code'],
          'INVALID_EMAIL',
        );

        // Invalid password (too short) -> 400
        final badPass = await postJson('/api/v1/auth/register', {
          'email': 'valid@lingotone.test',
          'password': '123',
          'displayName': 'Tester',
        });
        expect(badPass.statusCode, 400);
        expect(
          (jsonDecode(badPass.body) as Map<String, dynamic>)['code'],
          'INVALID_PASSWORD',
        );

        // Non-existent account login -> 401 generic message
        final noAccount = await postJson('/api/v1/auth/login', {
          'email':
              'nonexistent_${DateTime.now().microsecondsSinceEpoch}@lingotone.test',
          'password': 'Password123!',
        });
        expect(noAccount.statusCode, 401);
        final noAccountJson =
            jsonDecode(noAccount.body) as Map<String, dynamic>;
        expect(noAccountJson['message'], 'Invalid email or password.');

        // Malformed JSON -> 400
        final malformed = await http.post(
          baseUri.resolve('/api/v1/auth/login'),
          headers: {'content-type': 'application/json'},
          body: '{bad json',
        );
        expect(malformed.statusCode, 400);

        // Oversized body (> 65536 bytes) -> 413
        final hugeBody = jsonEncode({
          'email': 'a@b.com',
          'password': 'x' * 70000,
        });
        final tooBig = await http.post(
          baseUri.resolve('/api/v1/auth/login'),
          headers: {'content-type': 'application/json'},
          body: hugeBody,
        );
        expect(tooBig.statusCode, 413);
      });

      test('HTTP rate limiting returns 429 and /health returns 503 when DB is unavailable', () async {
        const tightConfig = ServerConfig(
          host: '127.0.0.1',
          port: 0,
          environment: 'test',
          jwtSecret: 'integration_test_jwt_secret_at_least_32_chars!',
          jwtIssuer: 'lingotone-api',
          jwtAudience: 'lingotone-mobile',
          accessTokenTtl: Duration(minutes: 15),
          refreshTokenTtl: Duration(days: 7),
          corsAllowedOrigins: ['http://localhost:3000'],
          rateLimitMaxRequests: 2,
          rateLimitWindow: Duration(seconds: 60),
          maxBodyBytes: 65536,
        );

        final badDb = PgConnectionManager(
          const DbConfig(
            host: '127.0.0.1',
            port: 59999,
            database: 'lingotone_test',
            username: 'lingotone',
            password: 'wrong',
            sslMode: DbSslMode.disable,
            maxConnectionCount: 1,
          ),
        );
        final jwt = JwtService(tightConfig);
        final repo = AuthRepository(badDb);
        final svc = AuthService(
          repository: repo,
          passwordHasher: PasswordHasher(memoryKiB: 1024, iterations: 1),
          jwtService: jwt,
          googleVerifier: JwksGoogleTokenVerifier(expectedClientId: ''),
          config: tightConfig,
        );
        final limitedApp = buildAppHandler(
          config: tightConfig,
          db: badDb,
          jwtService: jwt,
          authHandler: AuthHandler(svc, tightConfig),
          logSink: (_) {},
        );
        final limitedServer = await shelf_io.serve(limitedApp, '127.0.0.1', 0);
        final limitedUri = Uri.parse('http://127.0.0.1:${limitedServer.port}');

        try {
          // /health when DB is unreachable -> 503 DATABASE_UNAVAILABLE
          final healthResp = await http.get(limitedUri.resolve('/health'));
          expect(healthResp.statusCode, 503);
          final healthJson =
              jsonDecode(healthResp.body) as Map<String, dynamic>;
          expect(healthJson['code'], 'DATABASE_UNAVAILABLE');

          // Rate limiting: 2 requests allowed, 3rd returns 429
          for (var i = 0; i < 2; i++) {
            final r = await http.post(
              limitedUri.resolve('/api/v1/auth/login'),
              headers: {'content-type': 'application/json'},
              body: '{"email":"not-email","password":"123"}',
            );
            expect(r.statusCode, 400);
          }
          final blocked = await http.post(
            limitedUri.resolve('/api/v1/auth/login'),
            headers: {'content-type': 'application/json'},
            body: '{"email":"not-email","password":"123"}',
          );
          expect(blocked.statusCode, 429);
        } finally {
          await limitedServer.close(force: true);
          await badDb.close();
        }
      });

      test('Google OAuth account linking (no duplicate) and 409 EMAIL_COLLISION against local user', () async {
        final ts = DateTime.now().microsecondsSinceEpoch;
        final localEmail = 'local_col_$ts@lingotone.test';
        final googleEmail = 'g_user_$ts@lingotone.test';

        // Seed a local password user first
        final regResp = await postJson('/api/v1/auth/register', {
          'email': localEmail,
          'password': 'Password123!',
          'displayName': 'Local Owner',
        });
        expect(regResp.statusCode, 201);

        const cfg = ServerConfig(
          host: '127.0.0.1',
          port: 0,
          environment: 'test',
          jwtSecret: 'integration_test_jwt_secret_at_least_32_chars!',
          jwtIssuer: 'lingotone-api',
          jwtAudience: 'lingotone-mobile',
          accessTokenTtl: Duration(minutes: 15),
          refreshTokenTtl: Duration(days: 7),
          corsAllowedOrigins: ['http://localhost:3000'],
          rateLimitMaxRequests: 50,
          rateLimitWindow: Duration(seconds: 60),
          maxBodyBytes: 65536,
        );
        final jwt = JwtService(cfg);
        final repo = AuthRepository(db);
        final svc = AuthService(
          repository: repo,
          passwordHasher: PasswordHasher(memoryKiB: 1024, iterations: 1),
          jwtService: jwt,
          googleVerifier: _StubGoogleVerifier({
            'token-new': GoogleIdentity(
              sub: 'sub-$ts',
              email: googleEmail,
              emailVerified: true,
              displayName: 'Google User',
            ),
            'token-collision': GoogleIdentity(
              sub: 'sub-col-$ts',
              email: localEmail,
              emailVerified: true,
              displayName: 'Collision User',
            ),
          }),
          config: cfg,
        );
        final app = buildAppHandler(
          config: cfg,
          db: db,
          jwtService: jwt,
          authHandler: AuthHandler(svc, cfg),
          logSink: (_) {},
        );
        final srv = await shelf_io.serve(app, '127.0.0.1', 0);
        final uri = Uri.parse('http://127.0.0.1:${srv.port}');

        try {
          // 1st Google login creates user
          final g1 = await http.post(
            uri.resolve('/api/v1/auth/google'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({'idToken': 'token-new'}),
          );
          expect(g1.statusCode, 200);
          final id1 =
              ((jsonDecode(g1.body) as Map<String, dynamic>)['data']['user']
                  as Map<String, dynamic>)['id'];

          // 2nd Google login with same sub returns same user ID (no duplicate)
          final g2 = await http.post(
            uri.resolve('/api/v1/auth/google'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({'idToken': 'token-new'}),
          );
          expect(g2.statusCode, 200);
          final id2 =
              ((jsonDecode(g2.body) as Map<String, dynamic>)['data']['user']
                  as Map<String, dynamic>)['id'];
          expect(id2, equals(id1));

          // Email collision with existing local user -> 409 EMAIL_COLLISION
          final col = await http.post(
            uri.resolve('/api/v1/auth/google'),
            headers: {'content-type': 'application/json'},
            body: jsonEncode({'idToken': 'token-collision'}),
          );
          expect(col.statusCode, 409);
          expect(
            (jsonDecode(col.body) as Map<String, dynamic>)['code'],
            'EMAIL_COLLISION',
          );
        } finally {
          await srv.close(force: true);
        }
      });

      test('legacy pbkdf2_sha256 user lazy rehashes to Argon2id on valid login only', () async {
        final email =
            'legacy_${DateTime.now().microsecondsSinceEpoch}@example.test';
        const rawPass = 'LegacyPgPass123!';
        final salt = List<int>.generate(16, (i) => i + 42);
        final pbkdf2 = Pbkdf2(
          macAlgorithm: Hmac.sha256(),
          iterations: 10000,
          bits: 256,
        );
        final sk = await pbkdf2.deriveKeyFromPassword(
          password: rawPass,
          nonce: salt,
        );
        final derived = await sk.extractBytes();
        final legacyHash =
            'pbkdf2_sha256\$10000\$${base64UrlEncode(salt)}\$${base64UrlEncode(derived)}';

        await db.pool.execute(
          Sql.named('''
            INSERT INTO users (email, display_name, password_hash, auth_provider)
            VALUES (@email, 'Legacy PG', @hash, 'local')
          '''),
          parameters: {'email': email, 'hash': legacyHash},
        );

        // Wrong password -> 401 and legacy hash unchanged
        final badLogin = await postJson('/api/v1/auth/login', {
          'email': email,
          'password': 'WrongPassword!',
        });
        expect(badLogin.statusCode, 401);
        final beforeRow = await db.pool.execute(
          Sql.named('SELECT password_hash FROM users WHERE email = @email'),
          parameters: {'email': email},
        );
        expect(beforeRow.first.first.toString(), legacyHash);

        // Correct password -> 200 and lazy rehash to Argon2id
        final goodLogin = await postJson('/api/v1/auth/login', {
          'email': email,
          'password': rawPass,
        });
        expect(goodLogin.statusCode, 200);
        final afterRow = await db.pool.execute(
          Sql.named('SELECT password_hash FROM users WHERE email = @email'),
          parameters: {'email': email},
        );
        final upgradedHash = afterRow.first.first.toString();
        expect(upgradedHash, startsWith(r'$argon2id$v=19$'));

        // Re-login with upgraded Argon2id hash -> 200
        final secondLogin = await postJson('/api/v1/auth/login', {
          'email': email,
          'password': rawPass,
        });
        expect(secondLogin.statusCode, 200);
      });
    },
  );
}

class _StubGoogleVerifier implements GoogleTokenVerifier {
  _StubGoogleVerifier(this._identities);

  final Map<String, GoogleIdentity> _identities;

  @override
  Future<GoogleIdentity> verifyIdToken(String idToken) async {
    final identity = _identities[idToken];
    if (identity == null) {
      throw UnimplementedError('Unexpected test token');
    }
    return identity;
  }
}
