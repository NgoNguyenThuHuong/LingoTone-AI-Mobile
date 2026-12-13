import 'dart:convert';

import 'package:lingotone_backend/config/server_config.dart';
import 'package:lingotone_backend/core/middleware/auth_middleware.dart';
import 'package:lingotone_backend/core/middleware/cors_middleware.dart';
import 'package:lingotone_backend/core/middleware/error_middleware.dart';
import 'package:lingotone_backend/core/middleware/logging_middleware.dart';
import 'package:lingotone_backend/core/middleware/rate_limit_middleware.dart';
import 'package:lingotone_backend/core/middleware/request_size_middleware.dart';
import 'package:lingotone_backend/core/security/jwt_service.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  group('Middlewares', () {
    test(
      'corsMiddleware sets allowed origin and handles OPTIONS preflight',
      () async {
        final handler = const Pipeline()
            .addMiddleware(
              corsMiddleware(allowedOrigins: ['http://localhost:3000']),
            )
            .addHandler((_) => Response.ok('ok'));

        final optResp = await handler(
          Request(
            'OPTIONS',
            Uri.parse('http://localhost:8080/api/v1/auth/login'),
            headers: {'origin': 'http://localhost:3000'},
          ),
        );
        expect(optResp.statusCode, 204);
        expect(
          optResp.headers['access-control-allow-origin'],
          'http://localhost:3000',
        );
      },
    );

    test('errorMiddleware hides internal stack traces on 500', () async {
      final handler = const Pipeline()
          .addMiddleware(errorMiddleware())
          .addHandler((_) => throw StateError('sensitive_db_password_leak'));

      final resp = await handler(
        Request('GET', Uri.parse('http://localhost:8080/boom')),
      );
      final body =
          jsonDecode(await resp.readAsString()) as Map<String, dynamic>;

      expect(resp.statusCode, 500);
      expect(body['success'], isFalse);
      expect(body['code'], 'INTERNAL_SERVER_ERROR');
      expect(body.toString(), isNot(contains('sensitive_db_password_leak')));
    });

    test('loggingMiddleware omits Authorization header and secrets', () async {
      final logs = <String>[];
      final handler = const Pipeline()
          .addMiddleware(loggingMiddleware(logSink: logs.add))
          .addHandler((_) => Response.ok('ok'));

      await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/login'),
          headers: {'authorization': 'Bearer super_secret_token'},
        ),
      );

      expect(logs, hasLength(1));
      expect(logs.first, contains('POST /api/v1/auth/login -> 200'));
      expect(logs.first, isNot(contains('super_secret_token')));
    });

    test(
      'requestSizeMiddleware rejects payloads above maxBodyBytes with 413',
      () async {
        final handler = const Pipeline()
            .addMiddleware(errorMiddleware())
            .addMiddleware(requestSizeMiddleware(maxBodyBytes: 10))
            .addHandler((_) => Response.ok('ok'));

        final resp = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/auth/login'),
            body: '01234567890123456789',
          ),
        );
        expect(resp.statusCode, 413);
      },
    );

    test(
      'rateLimitMiddleware returns 429 when auth requests exceed limit',
      () async {
        final limiter = InMemoryRateLimiter(
          maxRequests: 2,
          window: const Duration(seconds: 60),
        );
        final handler = const Pipeline()
            .addMiddleware(rateLimitMiddleware(limiter: limiter))
            .addHandler((_) => Response.ok('ok'));

        final req = Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/auth/login'),
        );
        expect((await handler(req)).statusCode, 200);
        expect((await handler(req)).statusCode, 200);
        final third = await handler(req);
        expect(third.statusCode, 429);
        expect(third.headers['retry-after'], isNotNull);
      },
    );

    test(
      'authMiddleware attaches userId for valid JWT and rejects missing token',
      () async {
        const cfg = ServerConfig(
          host: '127.0.0.1',
          port: 8080,
          environment: 'test',
          jwtSecret: 'test_secret_key_at_least_32_characters_long_1234',
          jwtIssuer: 'lingotone-api',
          jwtAudience: 'lingotone-mobile',
          accessTokenTtl: Duration(minutes: 15),
          refreshTokenTtl: Duration(days: 7),
          corsAllowedOrigins: [],
          rateLimitMaxRequests: 20,
          rateLimitWindow: Duration(seconds: 60),
          maxBodyBytes: 65536,
        );
        final jwt = JwtService(cfg);
        final handler = const Pipeline()
            .addMiddleware(errorMiddleware())
            .addMiddleware(authMiddleware(jwt))
            .addHandler(
              (req) =>
                  Response.ok(req.context[authContextUserIdKey].toString()),
            );

        final unauth = await handler(
          Request('GET', Uri.parse('http://localhost:8080/api/v1/auth/me')),
        );
        expect(unauth.statusCode, 401);

        final token = jwt.issueAccessToken(
          userId: 'uid-99',
          email: 'u@test.vn',
        );
        final authed = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/auth/me'),
            headers: {'authorization': 'Bearer $token'},
          ),
        );
        expect(authed.statusCode, 200);
        expect(await authed.readAsString(), 'uid-99');
      },
    );
  });
}
