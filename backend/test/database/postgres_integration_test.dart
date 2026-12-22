import 'dart:io';

import 'package:lingotone_backend/config/db_config.dart';
import 'package:lingotone_backend/core/database/hsk_fixture_importer.dart';
import 'package:lingotone_backend/core/database/migration_runner.dart';
import 'package:lingotone_backend/core/database/pg_connection.dart';
import 'package:test/test.dart';

void main() {
  final runLive = Platform.environment['RUN_PG_TESTS'] == 'true';

  group(
    'Live PostgreSQL integration',
    skip: runLive
        ? false
        : 'Requires running PostgreSQL instance (set RUN_PG_TESTS=true)',
    () {
      late PgConnectionManager db;

      setUpAll(() {
        final config = DbConfig.fromEnvironment(envFilePath: '.env');
        config.assertSafeForAutomatedTests();
        db = PgConnectionManager(config);
      });

      tearDownAll(() async {
        await db.close();
      });

      test('healthCheck returns PostgreSQL version', () async {
        final version = await db.healthCheck();
        expect(version.toLowerCase(), contains('postgresql'));
      });

      test('migrations apply idempotently without data loss', () async {
        final runner = MigrationRunner(db);
        await runner.applyAll('../database/migrations');
        final secondRun = await runner.applyAll('../database/migrations');
        expect(secondRun, isEmpty);

        final tables = await db.pool.execute(
          "SELECT count(*) FROM information_schema.tables "
          "WHERE table_schema = 'public' AND table_type = 'BASE TABLE'",
        );
        expect((tables.first.first as int), 22);
      });

      test(
        'enforces FK & CHECK constraints and rolls back failed tx',
        () async {
          // Ensure migrations are applied first.
          await MigrationRunner(db).applyAll('../database/migrations');

          final beforeRows = await db.pool.execute(
            'SELECT count(*) FROM lessons',
          );
          final beforeCount = beforeRows.first.first as int;

          // Transaction inserts a valid lesson then violates CHECK (hsk_level = 99) -> must roll back both.
          await expectLater(
            db.runTransaction((tx) async {
              await tx.execute(
                "INSERT INTO lessons (title, hsk_level) VALUES ('Rollback Check', 1)",
              );
              await tx.execute(
                "INSERT INTO lessons (title, hsk_level) VALUES ('Invalid', 99)",
              );
            }),
            throwsA(isA<DatabaseException>()),
          );

          final afterRows = await db.pool.execute(
            'SELECT count(*) FROM lessons',
          );
          expect(afterRows.first.first as int, beforeCount);

          // Foreign key violation (non-existent lesson_id in vocabularies).
          await expectLater(
            db.runTransaction((tx) async {
              await tx.execute(
                "INSERT INTO vocabularies (lesson_id, chinese) VALUES (999999, '测试')",
              );
            }),
            throwsA(isA<DatabaseException>()),
          );
        },
      );

      test('imports sample HSK fixture inside a transaction', () async {
        await MigrationRunner(db).applyAll('../database/migrations');
        final importer = HskFixtureImporter(db);
        final count = await importer.importFixture(
          'test/fixtures/hsk_sample_fixture.json',
        );
        expect(count, 2);
      });
    },
  );
}
