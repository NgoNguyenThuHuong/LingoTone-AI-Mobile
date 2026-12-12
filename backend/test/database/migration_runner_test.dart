import 'package:lingotone_backend/core/database/hsk_fixture_importer.dart';
import 'package:lingotone_backend/core/database/migration_runner.dart';
import 'package:lingotone_backend/core/database/pg_connection.dart';
import 'package:test/test.dart';

void main() {
  group('MigrationRunner & HskFixtureImporter (unit)', () {
    test('lists migration SQL files in deterministic order', () {
      final files = MigrationRunner.listMigrationFiles(
        '../database/migrations',
      );
      expect(files, isNotEmpty);
      expect(files.first.uri.pathSegments.last, '001_init_schema.sql');
    });

    test('parses explicit test fixture JSON', () {
      final records = HskFixtureImporter.parseTestFixture(
        'test/fixtures/hsk_sample_fixture.json',
      );
      expect(records, hasLength(2));
      expect(records.first.hanzi, '你好');
      expect(records.first.meaningVietnamese, 'xin chào');
      expect(records.first.hskLevel, 1);
    });

    test('throws when migrations directory does not exist', () {
      expect(
        () => MigrationRunner.listMigrationFiles('../database/does_not_exist'),
        throwsA(isA<DatabaseException>()),
      );
    });
  });
}
