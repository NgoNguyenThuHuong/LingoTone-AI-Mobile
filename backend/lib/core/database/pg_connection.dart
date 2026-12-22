import 'package:postgres/postgres.dart';

import '../../config/db_config.dart';

/// Exception thrown on PostgreSQL connectivity or query errors.
class DatabaseException implements Exception {
  const DatabaseException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() =>
      'DatabaseException: $message${cause != null ? ' ($cause)' : ''}';
}

/// Manages a PostgreSQL connection pool and health checks.
class PgConnectionManager {
  PgConnectionManager(this.config);

  final DbConfig config;
  Pool<void>? _pool;

  static SslMode mapSslMode(DbSslMode mode) {
    switch (mode) {
      case DbSslMode.disable:
        return SslMode.disable;
      case DbSslMode.require:
        return SslMode.require;
      case DbSslMode.verifyFull:
        return SslMode.verifyFull;
    }
  }

  Pool<void> get pool {
    final existing = _pool;
    if (existing != null) return existing;

    final endpoint = Endpoint(
      host: config.host,
      port: config.port,
      database: config.database,
      username: config.username,
      password: config.password,
    );
    final settings = PoolSettings(
      maxConnectionCount: config.maxConnectionCount,
      sslMode: mapSslMode(config.sslMode),
      securityContext: config.buildSecurityContext(),
      connectTimeout: config.connectTimeout,
      queryTimeout: config.queryTimeout,
    );
    final created = Pool<void>.withEndpoints([endpoint], settings: settings);
    _pool = created;
    return created;
  }

  /// Verifies live PostgreSQL connectivity using `SELECT version()`.
  Future<String> healthCheck() async {
    try {
      final result = await pool.execute('SELECT version()');
      if (result.isEmpty) {
        throw const DatabaseException('Empty response from PostgreSQL.');
      }
      return result.first.first.toString();
    } catch (e) {
      if (e is DatabaseException) rethrow;
      throw DatabaseException('PostgreSQL health check failed', e);
    }
  }

  /// Runs [action] inside a single PostgreSQL transaction.
  Future<T> runTransaction<T>(
    Future<T> Function(TxSession session) action,
  ) async {
    try {
      return await pool.runTx(action);
    } catch (e) {
      throw DatabaseException('Transaction failed', e);
    }
  }

  Future<void> close() async {
    await _pool?.close();
    _pool = null;
  }
}
