import 'dart:io';

import 'package:lingotone_backend/config/db_config.dart';
import 'package:lingotone_backend/core/database/pg_connection.dart';

Future<void> main() async {
  final config = DbConfig.fromEnvironment(envFilePath: '.env');
  final db = PgConnectionManager(config);
  try {
    final version = await db.healthCheck();
    stdout.writeln('OK: ${config.toSafeSummary()} -> $version');
  } catch (e) {
    stderr.writeln('FAIL: $e');
    exitCode = 1;
  } finally {
    await db.close();
  }
}
