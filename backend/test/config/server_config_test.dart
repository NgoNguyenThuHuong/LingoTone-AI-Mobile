import 'package:lingotone_backend/config/server_config.dart';
import 'package:test/test.dart';

void main() {
  group('ServerConfig', () {
    test('parses valid environment configuration', () {
      final cfg = ServerConfig.fromEnvironment(
        environment: {
          'HOST': '127.0.0.1',
          'PORT': '8080',
          'APP_ENV': 'development',
          'JWT_SECRET': 'a_very_strong_secret_key_with_32_plus_chars!',
          'JWT_ISSUER': 'lingotone-api',
          'JWT_AUDIENCE': 'lingotone-mobile',
          'JWT_ACCESS_TTL_MINUTES': '15',
          'JWT_REFRESH_TTL_DAYS': '7',
          'CORS_ALLOWED_ORIGINS': 'http://localhost:3000,http://10.0.2.2:8080',
        },
      );

      expect(cfg.host, '127.0.0.1');
      expect(cfg.port, 8080);
      expect(cfg.accessTokenTtl, const Duration(minutes: 15));
      expect(cfg.refreshTokenTtl, const Duration(days: 7));
      expect(cfg.corsAllowedOrigins, hasLength(2));
    });

    test('rejects weak JWT_SECRET shorter than 32 characters', () {
      expect(
        () => ServerConfig.fromEnvironment(
          environment: {'JWT_SECRET': 'short_secret'},
        ),
        throwsA(isA<ServerConfigException>()),
      );
    });

    test('rejects placeholder JWT_SECRET in production', () {
      expect(
        () => ServerConfig.fromEnvironment(
          environment: {
            'APP_ENV': 'production',
            'JWT_SECRET': 'replace_with_at_least_32_characters_random_secret',
          },
        ),
        throwsA(isA<ServerConfigException>()),
      );
    });

    test('rejects invalid port', () {
      expect(
        () => ServerConfig.fromEnvironment(
          environment: {
            'PORT': '99999',
            'JWT_SECRET': 'a_very_strong_secret_key_with_32_plus_chars!',
          },
        ),
        throwsA(isA<ServerConfigException>()),
      );
    });
  });
}
