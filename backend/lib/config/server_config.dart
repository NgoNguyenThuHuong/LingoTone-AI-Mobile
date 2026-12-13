import 'dart:io';

/// Exception thrown when server configuration is missing or invalid.
class ServerConfigException implements Exception {
  const ServerConfigException(this.message);

  final String message;

  @override
  String toString() => 'ServerConfigException: $message';
}

/// Runtime HTTP, JWT, CORS, and rate-limit configuration loaded from environment.
class ServerConfig {
  const ServerConfig({
    required this.host,
    required this.port,
    required this.environment,
    required this.jwtSecret,
    required this.jwtIssuer,
    required this.jwtAudience,
    required this.accessTokenTtl,
    required this.refreshTokenTtl,
    required this.corsAllowedOrigins,
    required this.rateLimitMaxRequests,
    required this.rateLimitWindow,
    required this.maxBodyBytes,
    this.googleClientId = '',
  });

  final String host;
  final int port;
  final String environment;
  final String jwtSecret;
  final String jwtIssuer;
  final String jwtAudience;

  /// Proposed default: 15 minutes for short-lived access tokens.
  final Duration accessTokenTtl;

  /// Proposed default: 7 days for refresh tokens.
  final Duration refreshTokenTtl;
  final List<String> corsAllowedOrigins;
  final int rateLimitMaxRequests;
  final Duration rateLimitWindow;
  final int maxBodyBytes;
  final String googleClientId;

  bool get isProduction => environment.toLowerCase() == 'production';

  factory ServerConfig.fromEnvironment({
    Map<String, String>? environment,
    String? envFilePath,
  }) {
    final env = <String, String>{};
    if (envFilePath != null) {
      env.addAll(_parseEnvFile(envFilePath));
    }
    env.addAll(environment ?? Platform.environment);

    final appEnv = (env['APP_ENV'] ?? 'development').trim();
    final host = (env['HOST'] ?? '127.0.0.1').trim();
    final port = int.tryParse(env['PORT'] ?? '8080');
    if (port == null || port <= 0 || port > 65535) {
      throw ServerConfigException('Invalid PORT value: ${env['PORT']}');
    }

    final jwtSecret = (env['JWT_SECRET'] ?? '').trim();
    if (jwtSecret.length < 32) {
      throw const ServerConfigException(
        'JWT_SECRET must be at least 32 characters long.',
      );
    }
    if (appEnv.toLowerCase() == 'production' &&
        jwtSecret.startsWith('replace_with_')) {
      throw const ServerConfigException(
        'Placeholder JWT_SECRET is forbidden in production.',
      );
    }

    final accessMins =
        int.tryParse(env['JWT_ACCESS_TTL_MINUTES'] ?? '15') ?? 15;
    final refreshDays = int.tryParse(env['JWT_REFRESH_TTL_DAYS'] ?? '7') ?? 7;
    if (accessMins <= 0 || refreshDays <= 0) {
      throw const ServerConfigException(
        'JWT TTL values must be positive integers.',
      );
    }

    final originsRaw = env['CORS_ALLOWED_ORIGINS'] ?? '';
    final origins = originsRaw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final rateMax = int.tryParse(env['AUTH_RATE_LIMIT_MAX'] ?? '20') ?? 20;
    final rateWindowSec =
        int.tryParse(env['AUTH_RATE_LIMIT_WINDOW_SEC'] ?? '60') ?? 60;
    final maxBodyBytes =
        int.tryParse(env['MAX_BODY_BYTES'] ?? '65536') ?? 65536;
    if (rateMax <= 0 || rateWindowSec <= 0 || maxBodyBytes <= 0) {
      throw const ServerConfigException(
        'Rate limit and MAX_BODY_BYTES must be positive integers.',
      );
    }

    return ServerConfig(
      host: host,
      port: port,
      environment: appEnv,
      jwtSecret: jwtSecret,
      jwtIssuer: (env['JWT_ISSUER'] ?? 'lingotone-api').trim(),
      jwtAudience: (env['JWT_AUDIENCE'] ?? 'lingotone-mobile').trim(),
      accessTokenTtl: Duration(minutes: accessMins),
      refreshTokenTtl: Duration(days: refreshDays),
      corsAllowedOrigins: origins,
      rateLimitMaxRequests: rateMax,
      rateLimitWindow: Duration(seconds: rateWindowSec),
      maxBodyBytes: maxBodyBytes,
      googleClientId: (env['GOOGLE_CLIENT_ID'] ?? '').trim(),
    );
  }

  static Map<String, String> _parseEnvFile(String path) {
    final file = File(path);
    if (!file.existsSync()) return const {};
    final map = <String, String>{};
    for (final rawLine in file.readAsLinesSync()) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final idx = line.indexOf('=');
      if (idx <= 0) continue;
      map[line.substring(0, idx).trim()] = line.substring(idx + 1).trim();
    }
    return map;
  }
}
