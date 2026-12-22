import 'dart:io';

import 'package:lingotone_backend/config/db_config.dart';
import 'package:lingotone_backend/core/database/migration_runner.dart';
import 'package:lingotone_backend/core/database/pg_connection.dart';

Future<void> main(List<String> args) async {
  var envFilePath = '.env';
  String? migrationsDir;
  for (final arg in args) {
    if (arg.startsWith('--env-file=')) {
      envFilePath = arg.substring('--env-file='.length);
    } else if (!arg.startsWith('--') && migrationsDir == null) {
      migrationsDir = arg;
    }
  }
  migrationsDir ??= '../database/migrations';

  final config = DbConfig.fromEnvironment(envFilePath: envFilePath);
  stdout.writeln('Connecting to ${config.toSafeSummary()}');

  final db = PgConnectionManager(config);
  try {
    final runner = MigrationRunner(db);
    final applied = await runner.applyAll(migrationsDir);
    if (applied.isEmpty) {
      stdout.writeln('No pending migrations.');
    } else {
      stdout.writeln('Applied migrations: ${applied.join(', ')}');
    }
  } finally {
    await db.close();
  }
}
