import 'dart:io';

import 'package:postgres/postgres.dart';

import 'pg_connection.dart';

/// Applies ordered SQL migrations from a directory and records them in `schema_migrations`.
class MigrationRunner {
  MigrationRunner(this._db);

  final PgConnectionManager _db;

  /// Lists `.sql` files in [migrationsDir] sorted lexicographically by filename.
  static List<File> listMigrationFiles(String migrationsDir) {
    final dir = Directory(migrationsDir);
    if (!dir.existsSync()) {
      throw DatabaseException('Migrations directory not found: $migrationsDir');
    }
    final files =
        dir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.toLowerCase().endsWith('.sql'))
            .toList()
          ..sort(
            (a, b) =>
                a.uri.pathSegments.last.compareTo(b.uri.pathSegments.last),
          );
    return files;
  }

  static const int _migrationLockId = 738192045;

  /// Applies any pending migrations idempotently inside transactions,
  /// serialized across concurrent callers via a PostgreSQL advisory lock.
  Future<List<String>> applyAll(String migrationsDir) async {
    final files = listMigrationFiles(migrationsDir);
    return _db.pool.withConnection((Connection conn) async {
      await conn.execute('SELECT pg_advisory_lock($_migrationLockId)');
      try {
        await conn.execute('''
          CREATE TABLE IF NOT EXISTS schema_migrations (
            version TEXT PRIMARY KEY,
            applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
          );
        ''');

        final appliedRows = await conn.execute(
          'SELECT version FROM schema_migrations',
        );
        final applied = appliedRows.map((r) => r.first.toString()).toSet();

        final newlyApplied = <String>[];
        for (final file in files) {
          final version = file.uri.pathSegments.last;
          if (applied.contains(version)) continue;

          final sql = await file.readAsString();
          await conn.runTx((TxSession tx) async {
            // Simple query mode supports multi-statement DDL migration scripts.
            await tx.execute(sql, queryMode: QueryMode.simple);
            await tx.execute(
              Sql.named(
                'INSERT INTO schema_migrations (version) VALUES (@version) ON CONFLICT DO NOTHING',
              ),
              parameters: {'version': version},
            );
          });
          newlyApplied.add(version);
        }
        return newlyApplied;
      } finally {
        await conn.execute('SELECT pg_advisory_unlock($_migrationLockId)');
      }
    });
  }
}
