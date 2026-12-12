import 'package:lingotone_backend/config/db_config.dart';
import 'package:test/test.dart';

void main() {
  group('DbConfig', () {
    test('parses explicit PG environment variables', () {
      final cfg = DbConfig.fromEnvironment(
        environment: {
          'PGHOST': '127.0.0.1',
          'PGPORT': '5432',
          'PGDATABASE': 'lingotone_test',
          'PGUSER': 'lingotone',
          'PGPASSWORD': 'secret_value',
          'PGSSLMODE': 'disable',
        },
      );

      expect(cfg.host, '127.0.0.1');
      expect(cfg.port, 5432);
      expect(cfg.database, 'lingotone_test');
      expect(cfg.username, 'lingotone');
      expect(cfg.useSsl, isFalse);
      expect(cfg.toSafeSummary(), isNot(contains('secret_value')));
    });

    test('parses DATABASE_URL URI with sslmode=require', () {
      final cfg = DbConfig.fromEnvironment(
        environment: {
          'DATABASE_URL': 'postgres://user1:p%40ss@db.example.local:5433/app_db?sslmode=require',
        },
      );

      expect(cfg.host, 'db.example.local');
      expect(cfg.port, 5433);
      expect(cfg.database, 'app_db');
      expect(cfg.username, 'user1');
      expect(cfg.password, 'p@ss');
      expect(cfg.useSsl, isTrue);
    });

    test('throws when required PG variables are missing', () {
      expect(
        () => DbConfig.fromEnvironment(environment: {}),
        throwsA(isA<DatabaseConfigException>()),
      );
    });
  });
}
