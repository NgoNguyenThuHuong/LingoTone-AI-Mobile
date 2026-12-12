import 'dart:io';

/// Exception thrown when database configuration or connectivity fails.
class DatabaseConfigException implements Exception {
  const DatabaseConfigException(this.message);

  final String message;

  @override
  String toString() => 'DatabaseConfigException: $message';
}

/// PostgreSQL connection configuration loaded from environment variables.
class DbConfig {
  const DbConfig({
    required this.host,
    required this.port,
    required this.database,
    required this.username,
    required this.password,
    this.useSsl = false,
    this.maxConnectionCount = 5,
  });

  final String host;
  final int port;
  final String database;
  final String username;
  final String password;
  final bool useSsl;
  final int maxConnectionCount;

  /// Loads configuration from [environment] (or [Platform.environment]) and optional `.env` file.
  factory DbConfig.fromEnvironment({
    Map<String, String>? environment,
    String? envFilePath,
  }) {
    final env = <String, String>{};
    if (envFilePath != null) {
      env.addAll(_parseEnvFile(envFilePath));
    }
    env.addAll(environment ?? Platform.environment);

    final databaseUrl = env['DATABASE_URL'];
    if (databaseUrl != null && databaseUrl.trim().isNotEmpty) {
      return DbConfig.fromUri(databaseUrl.trim());
    }

    final host = env['PGHOST'] ?? '127.0.0.1';
    final portRaw = env['PGPORT'] ?? '5432';
    final port = int.tryParse(portRaw);
    if (port == null || port <= 0 || port > 65535) {
      throw DatabaseConfigException('Invalid PGPORT value: $portRaw');
    }

    final database = env['PGDATABASE'] ?? '';
    final username = env['PGUSER'] ?? '';
    final password = env['PGPASSWORD'] ?? '';
    if (database.isEmpty || username.isEmpty || password.isEmpty) {
      throw const DatabaseConfigException(
        'PGDATABASE, PGUSER, and PGPASSWORD must be provided via environment.',
      );
    }

    final sslMode = (env['PGSSLMODE'] ?? 'disable').toLowerCase();
    return DbConfig(
      host: host,
      port: port,
      database: database,
      username: username,
      password: password,
      useSsl: sslMode == 'require' || sslMode == 'verify-full',
    );
  }

  /// Parses a standard `postgres://user:pass@host:port/db` URI.
  factory DbConfig.fromUri(String rawUri) {
    final uri = Uri.tryParse(rawUri);
    if (uri == null || !uri.scheme.startsWith('postgres')) {
      throw const DatabaseConfigException('Invalid DATABASE_URL format.');
    }
    final userInfo = uri.userInfo.split(':');
    final username = userInfo.isNotEmpty
        ? Uri.decodeComponent(userInfo[0])
        : '';
    final password = userInfo.length > 1
        ? Uri.decodeComponent(userInfo.sublist(1).join(':'))
        : '';
    final database = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : '';
    if (uri.host.isEmpty || database.isEmpty || username.isEmpty) {
      throw const DatabaseConfigException(
        'DATABASE_URL must include host, user, and database name.',
      );
    }
    final sslParam = uri.queryParameters['sslmode']?.toLowerCase();
    return DbConfig(
      host: uri.host,
      port: uri.hasPort ? uri.port : 5432,
      database: database,
      username: username,
      password: password,
      useSsl: sslParam == 'require' || sslParam == 'verify-full',
    );
  }

  /// Safe summary for logs without exposing password.
  String toSafeSummary() =>
      'postgres://$username@$host:$port/$database (ssl=${useSsl ? 'require' : 'disable'})';

  static Map<String, String> _parseEnvFile(String path) {
    final file = File(path);
    if (!file.existsSync()) return const {};
    final map = <String, String>{};
    for (final rawLine in file.readAsLinesSync()) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final idx = line.indexOf('=');
      if (idx <= 0) continue;
      final key = line.substring(0, idx).trim();
      final value = line.substring(idx + 1).trim();
      map[key] = value;
    }
    return map;
  }
}
