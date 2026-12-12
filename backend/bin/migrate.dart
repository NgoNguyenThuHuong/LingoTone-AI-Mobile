import 'dart:io';

import 'package:lingotone_backend/config/db_config.dart';
import 'package:lingotone_backend/core/database/migration_runner.dart';
import 'package:lingotone_backend/core/database/pg_connection.dart';

Future<void> main(List<String> args) async {
  final migrationsDir = args.isNotEmpty ? args.first : '../database/migrations';

  final config = DbConfig.fromEnvironment(envFilePath: '.env');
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
