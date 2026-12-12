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
      sslMode: config.useSsl ? SslMode.require : SslMode.disable,
    );
    final created = Pool<void>.withEndpoints([endpoint], settings: settings);
    _pool = created;
    return created;
  }

  /// Verifies live PostgreSQL connectivity using `SELECT 1` and `version()`.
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
