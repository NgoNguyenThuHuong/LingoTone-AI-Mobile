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

    test('parses optional Gemini AI settings with safe defaults', () {
      final defaultCfg = ServerConfig.fromEnvironment(
        environment: {
          'JWT_SECRET': 'a_very_strong_secret_key_with_32_plus_chars!',
        },
      );
      expect(defaultCfg.geminiApiKey, isEmpty);
      expect(defaultCfg.geminiModel, 'gemini-3.5-flash-lite');
      expect(defaultCfg.geminiTimeout, const Duration(seconds: 15));
      expect(defaultCfg.aiRateLimitMaxRequests, 30);
      expect(defaultCfg.aiRateLimitWindow, const Duration(seconds: 60));

      final customCfg = ServerConfig.fromEnvironment(
        environment: {
          'JWT_SECRET': 'a_very_strong_secret_key_with_32_plus_chars!',
          'GEMINI_API_KEY': 'test-key-value',
          'GEMINI_MODEL': 'gemini-2.5-pro',
          'GEMINI_TIMEOUT_SEC': '20',
          'AI_RATE_LIMIT_MAX': '45',
          'AI_RATE_LIMIT_WINDOW_SEC': '120',
        },
      );
      expect(customCfg.geminiApiKey, 'test-key-value');
      expect(customCfg.geminiModel, 'gemini-2.5-pro');
      expect(customCfg.geminiTimeout, const Duration(seconds: 20));
      expect(customCfg.aiRateLimitMaxRequests, 45);
      expect(customCfg.aiRateLimitWindow, const Duration(seconds: 120));
    });

    test('rejects non-positive GEMINI_TIMEOUT_SEC and AI rate limits', () {
      expect(
        () => ServerConfig.fromEnvironment(
          environment: {
            'JWT_SECRET': 'a_very_strong_secret_key_with_32_plus_chars!',
            'GEMINI_TIMEOUT_SEC': '0',
          },
        ),
        throwsA(isA<ServerConfigException>()),
      );

      expect(
        () => ServerConfig.fromEnvironment(
          environment: {
            'JWT_SECRET': 'a_very_strong_secret_key_with_32_plus_chars!',
            'AI_RATE_LIMIT_MAX': '-5',
          },
        ),
        throwsA(isA<ServerConfigException>()),
      );
    });
  });
}
