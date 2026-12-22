import 'dart:io';

/// Exception thrown when database configuration or connectivity fails.
class DatabaseConfigException implements Exception {
  const DatabaseConfigException(this.message);

  final String message;

  @override
  String toString() => 'DatabaseConfigException: $message';
}

/// Supported PostgreSQL SSL/TLS modes mapped explicitly to `package:postgres`.
enum DbSslMode {
  disable('disable'),
  require('require'),
  verifyFull('verify-full');

  const DbSslMode(this.pgName);

  final String pgName;

  /// Parses an explicit SSL mode string (`disable`, `require`, `verify-full`).
  static DbSslMode parse(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'disable':
        return DbSslMode.disable;
      case 'require':
        return DbSslMode.require;
      case 'verify-full':
        return DbSslMode.verifyFull;
      case 'verify-ca':
        throw const DatabaseConfigException(
          'PGSSLMODE=verify-ca is not supported separately by package:postgres; '
          'use verify-full for CA and hostname verification.',
        );
      default:
        throw DatabaseConfigException(
          'Invalid SSL mode "$raw". Expected: disable, require, or verify-full.',
        );
    }
  }
}

/// Target database environment.
enum DbEnvironment {
  local,
  test,
  ci,
  cloud;

  /// Parses `DB_ENV` (`local`, `test`, `ci`, `cloud`), defaulting to [local].
  static DbEnvironment parse(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    if (normalized.isEmpty || normalized == 'development') {
      return DbEnvironment.local;
    }
    switch (normalized) {
      case 'local':
        return DbEnvironment.local;
      case 'test':
        return DbEnvironment.test;
      case 'ci':
        return DbEnvironment.ci;
      case 'cloud':
        return DbEnvironment.cloud;
      default:
        throw DatabaseConfigException(
          'Invalid DB_ENV "$raw". Expected: local, test, ci, or cloud.',
        );
    }
  }
}

/// PostgreSQL connection configuration loaded from environment variables.
class DbConfig {
  const DbConfig({
    required this.host,
    required this.port,
    required this.database,
    required this.username,
    required this.password,
    this.sslMode = DbSslMode.disable,
    this.environment = DbEnvironment.local,
    this.sslRootCertPath,
    this.maxConnectionCount = 5,
    this.connectTimeout = const Duration(seconds: 15),
    this.queryTimeout = const Duration(seconds: 30),
  });

  final String host;
  final int port;
  final String database;
  final String username;
  final String password;
  final DbSslMode sslMode;
  final DbEnvironment environment;
  final String? sslRootCertPath;
  final int maxConnectionCount;
  final Duration connectTimeout;
  final Duration queryTimeout;

  bool get useSsl => sslMode != DbSslMode.disable;
  bool get isCloud => environment == DbEnvironment.cloud;

  /// Returns true if [host] appears to be a Supabase Cloud endpoint.
  static bool isCloudHost(String host) {
    final h = host.trim().toLowerCase();
    return h.endsWith('.supabase.co') ||
        h.endsWith('.pooler.supabase.com') ||
        h.endsWith('.supabase.com');
  }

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

    final dbEnv = DbEnvironment.parse(env['DB_ENV']);
    final envRootCert = env['PGSSLROOTCERT']?.trim();
    final sslRootCert = (envRootCert != null && envRootCert.isNotEmpty)
        ? envRootCert
        : null;

    final databaseUrl = env['DATABASE_URL'];
    if (databaseUrl != null && databaseUrl.trim().isNotEmpty) {
      return DbConfig.fromUri(
        databaseUrl.trim(),
        environment: dbEnv,
        sslRootCertPath: sslRootCert,
      );
    }

    final host = (env['PGHOST'] ?? '127.0.0.1').trim();
    final portRaw = (env['PGPORT'] ?? '5432').trim();
    final port = int.tryParse(portRaw);
    if (port == null || port <= 0 || port > 65535) {
      throw DatabaseConfigException('Invalid PGPORT value: $portRaw');
    }

    final database = (env['PGDATABASE'] ?? '').trim();
    final username = (env['PGUSER'] ?? '').trim();
    final password = env['PGPASSWORD'] ?? '';
    if (database.isEmpty || username.isEmpty || password.isEmpty) {
      throw const DatabaseConfigException(
        'PGDATABASE, PGUSER, and PGPASSWORD must be provided via environment.',
      );
    }

    final rawSslMode = env['PGSSLMODE']?.trim();
    final sslMode = (rawSslMode == null || rawSslMode.isEmpty)
        ? DbSslMode.disable
        : DbSslMode.parse(rawSslMode);

    final config = DbConfig(
      host: host,
      port: port,
      database: database,
      username: username,
      password: password,
      sslMode: sslMode,
      environment: dbEnv,
      sslRootCertPath: sslRootCert,
    );
    config._validate();
    return config;
  }

  /// Parses a standard `postgres://user:pass@host:port/db` URI.
  factory DbConfig.fromUri(
    String rawUri, {
    DbEnvironment environment = DbEnvironment.local,
    String? sslRootCertPath,
  }) {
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

    final sslParam = uri.queryParameters['sslmode']?.trim();
    final sslMode = (sslParam == null || sslParam.isEmpty)
        ? DbSslMode.disable
        : DbSslMode.parse(sslParam);

    final uriRootCert = uri.queryParameters['sslrootcert']?.trim();
    final effectiveRootCert = (uriRootCert != null && uriRootCert.isNotEmpty)
        ? uriRootCert
        : sslRootCertPath;

    final config = DbConfig(
      host: uri.host,
      port: uri.hasPort ? uri.port : 5432,
      database: database,
      username: username,
      password: password,
      sslMode: sslMode,
      environment: environment,
      sslRootCertPath: effectiveRootCert,
    );
    config._validate();
    return config;
  }

  void _validate() {
    if (environment == DbEnvironment.cloud) {
      if (password.isEmpty) {
        throw const DatabaseConfigException(
          'Cloud database configuration requires a non-empty password.',
        );
      }
      if (sslMode != DbSslMode.verifyFull) {
        throw DatabaseConfigException(
          'Cloud database environment requires sslmode=verify-full '
          '(got ${sslMode.pgName}). Plaintext or unverified TLS is forbidden.',
        );
      }
    } else if (isCloudHost(host)) {
      throw DatabaseConfigException(
        'Cloud host "$host" cannot be used with DB_ENV=${environment.name}. '
        'Set DB_ENV=cloud and PGSSLMODE=verify-full explicitly.',
      );
    }

    final certPath = sslRootCertPath;
    if (certPath != null && certPath.isNotEmpty) {
      if (!File(certPath).existsSync()) {
        throw DatabaseConfigException(
          'SSL root certificate file not found: $certPath',
        );
      }
    }
  }

  /// Ensures automated tests never target a Cloud or non-test database.
  void assertSafeForAutomatedTests({String expectedTestDb = 'lingotone_test'}) {
    if (environment == DbEnvironment.cloud || isCloudHost(host)) {
      throw DatabaseConfigException(
        'Refusing to run automated tests against Cloud target ($host).',
      );
    }
    if (database != expectedTestDb) {
      throw DatabaseConfigException(
        'Refusing to run automated tests against non-test DB: $database',
      );
    }
  }

  /// Builds a [SecurityContext] pinning [sslRootCertPath] if configured.
  SecurityContext? buildSecurityContext() {
    final certPath = sslRootCertPath;
    if (certPath == null || certPath.isEmpty) {
      return null;
    }
    if (!File(certPath).existsSync()) {
      throw DatabaseConfigException(
        'SSL root certificate file not found: $certPath',
      );
    }
    return SecurityContext(withTrustedRoots: false)
      ..setTrustedCertificates(certPath);
  }

  /// Safe summary for logs without exposing password.
  String toSafeSummary() =>
      'postgres://$username@$host:$port/$database '
      '(env=${environment.name}, ssl=${sslMode.pgName})';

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
