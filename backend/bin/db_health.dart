import 'dart:io';

import 'package:lingotone_backend/config/db_config.dart';
import 'package:lingotone_backend/core/database/pg_connection.dart';

Future<void> main(List<String> args) async {
  var envFilePath = '.env';
  var showInventory = false;

  for (final arg in args) {
    if (arg.startsWith('--env-file=')) {
      envFilePath = arg.substring('--env-file='.length);
    } else if (arg == '--inventory') {
      showInventory = true;
    }
  }

  final config = DbConfig.fromEnvironment(envFilePath: envFilePath);
  final db = PgConnectionManager(config);
  try {
    final version = await db.healthCheck();
    stdout.writeln('OK: ${config.toSafeSummary()} -> $version');

    if (showInventory) {
      final identity = await db.pool.execute(
        'SELECT current_database(), current_user',
      );
      stdout.writeln(
        'IDENTITY: database=${identity.first[0]}, user=${identity.first[1]}',
      );

      final sslRows = await db.pool.execute(
        'SELECT ssl, version, cipher FROM pg_stat_ssl WHERE pid = pg_backend_pid()',
      );
      if (sslRows.isNotEmpty) {
        stdout.writeln(
          'PG_STAT_SSL: ssl=${sslRows.first[0]}, version=${sslRows.first[1]}, cipher=${sslRows.first[2]}',
        );
      }

      final ownerRows = await db.pool.execute(
        'SELECT pg_catalog.pg_get_userbyid(d.datdba) '
        'FROM pg_catalog.pg_database d WHERE d.datname = current_database()',
      );
      if (ownerRows.isNotEmpty) {
        stdout.writeln('DB_OWNER: ${ownerRows.first[0]}');
      }

      final schemas = await db.pool.execute(
        "SELECT nspname FROM pg_namespace "
        "WHERE nspname NOT LIKE 'pg_%' AND nspname <> 'information_schema' "
        "ORDER BY nspname",
      );
      stdout.writeln(
        'SCHEMAS: ${schemas.map((r) => r.first.toString()).join(', ')}',
      );

      final publicTables = await db.pool.execute(
        "SELECT table_name FROM information_schema.tables "
        "WHERE table_schema = 'public' AND table_type = 'BASE TABLE' "
        "ORDER BY table_name",
      );
      stdout.writeln(
        'PUBLIC_TABLES (${publicTables.length}): '
        '${publicTables.isEmpty ? '<none>' : publicTables.map((r) => r.first.toString()).join(', ')}',
      );

      final extensions = await db.pool.execute(
        'SELECT extname, extversion FROM pg_extension ORDER BY extname',
      );
      stdout.writeln(
        'EXTENSIONS: ${extensions.map((r) => '${r[0]}(${r[1]})').join(', ')}',
      );

      final roles = await db.pool.execute(
        "SELECT rolname, rolsuper, rolbypassrls FROM pg_roles "
        "WHERE rolname IN ('postgres', 'anon', 'authenticated', 'service_role', 'lingotone_runtime') "
        "ORDER BY rolname",
      );
      stdout.writeln(
        'ROLES: ${roles.map((r) => '${r[0]}(super=${r[1]},bypassrls=${r[2]})').join(', ')}',
      );
    }
  } catch (e) {
    stderr.writeln('FAIL: $e');
    exitCode = 1;
  } finally {
    await db.close();
  }
}
