import 'dart:io';

import 'package:lingotone_backend/config/db_config.dart';
import 'package:lingotone_backend/core/database/pg_connection.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

void main() {
  group('DbConfig & Security', () {
    test('1. local configuration is valid and defaults DB_ENV to local', () {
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

      expect(cfg.environment, DbEnvironment.local);
      expect(cfg.host, '127.0.0.1');
      expect(cfg.port, 5432);
      expect(cfg.database, 'lingotone_test');
      expect(cfg.username, 'lingotone');
      expect(cfg.sslMode, DbSslMode.disable);
      expect(cfg.useSsl, isFalse);
      expect(PgConnectionManager.mapSslMode(cfg.sslMode), SslMode.disable);
    });

    test('2. cloud configuration with verify-full is valid', () {
      final cfg = DbConfig.fromEnvironment(
        environment: {
          'DB_ENV': 'cloud',
          'PGHOST': 'db.exampleproj.supabase.co',
          'PGPORT': '5432',
          'PGDATABASE': 'postgres',
          'PGUSER': 'lingotone_runtime',
          'PGPASSWORD': 'strong_cloud_password',
          'PGSSLMODE': 'verify-full',
        },
      );

      expect(cfg.environment, DbEnvironment.cloud);
      expect(cfg.isCloud, isTrue);
      expect(cfg.sslMode, DbSslMode.verifyFull);
      expect(cfg.useSsl, isTrue);
      expect(PgConnectionManager.mapSslMode(cfg.sslMode), SslMode.verifyFull);
    });

    test('3. cloud configuration missing credentials is rejected', () {
      expect(
        () => DbConfig.fromEnvironment(
          environment: {
            'DB_ENV': 'cloud',
            'PGHOST': 'db.exampleproj.supabase.co',
            'PGDATABASE': 'postgres',
            'PGUSER': 'lingotone_runtime',
            'PGSSLMODE': 'verify-full',
          },
        ),
        throwsA(isA<DatabaseConfigException>()),
      );

      expect(
        () => DbConfig.fromEnvironment(
          environment: {
            'DB_ENV': 'cloud',
            'DATABASE_URL': 'postgres://lingotone_runtime@db.exampleproj.supabase.co:5432/postgres?sslmode=verify-full',
          },
        ),
        throwsA(isA<DatabaseConfigException>()),
      );
    });

    test('4. cloud configuration with TLS disabled is rejected', () {
      expect(
        () => DbConfig.fromEnvironment(
          environment: {
            'DB_ENV': 'cloud',
            'PGHOST': 'db.exampleproj.supabase.co',
            'PGDATABASE': 'postgres',
            'PGUSER': 'lingotone_runtime',
            'PGPASSWORD': 'strong_cloud_password',
            'PGSSLMODE': 'disable',
          },
        ),
        throwsA(isA<DatabaseConfigException>()),
      );
    });

    test(
      '5. cloud configuration with sslmode=require (no verify) is rejected',
      () {
        expect(
          () => DbConfig.fromEnvironment(
            environment: {
              'DB_ENV': 'cloud',
              'PGHOST': 'db.exampleproj.supabase.co',
              'PGDATABASE': 'postgres',
              'PGUSER': 'lingotone_runtime',
              'PGPASSWORD': 'strong_cloud_password',
              'PGSSLMODE': 'require',
            },
          ),
          throwsA(isA<DatabaseConfigException>()),
        );

        expect(
          () => DbConfig.fromEnvironment(
            environment: {
              'DB_ENV': 'cloud',
              'DATABASE_URL': 'postgres://user:pass@db.exampleproj.supabase.co:5432/postgres?sslmode=require',
            },
          ),
          throwsA(isA<DatabaseConfigException>()),
        );
      },
    );

    test('6. invalid SSL mode and unsupported verify-ca are rejected', () {
      for (final mode in ['invalid', 'prefer', 'allow', 'verify-ca']) {
        expect(
          () => DbConfig.fromEnvironment(
            environment: {
              'PGHOST': '127.0.0.1',
              'PGDATABASE': 'lingotone_test',
              'PGUSER': 'lingotone',
              'PGPASSWORD': 'secret_value',
              'PGSSLMODE': mode,
            },
          ),
          throwsA(isA<DatabaseConfigException>()),
          reason: 'Mode "$mode" should be rejected',
        );
      }
    });

    test('7. environment variables override .env file precedence', () {
      final tempDir = Directory.systemTemp.createTempSync('db_cfg_prec_');
      try {
        final envFile = File('${tempDir.path}${Platform.pathSeparator}.env')
          ..writeAsStringSync('''
DB_ENV=local
PGHOST=127.0.0.1
PGPORT=5432
PGDATABASE=from_file_db
PGUSER=file_user
PGPASSWORD=file_pass
PGSSLMODE=disable
''');

        final cfg = DbConfig.fromEnvironment(
          envFilePath: envFile.path,
          environment: {
            'PGDATABASE': 'lingotone_test',
            'PGUSER': 'override_user',
          },
        );

        expect(cfg.database, 'lingotone_test');
        expect(cfg.username, 'override_user');
        expect(cfg.password, 'file_pass');
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      '8. cloud host in non-cloud DB_ENV is rejected (no silent fallback)',
      () {
        expect(
          () => DbConfig.fromEnvironment(
            environment: {
              'DB_ENV': 'local',
              'PGHOST': 'aws-0-ap-southeast-1.pooler.supabase.com',
              'PGDATABASE': 'postgres',
              'PGUSER': 'lingotone',
              'PGPASSWORD': 'secret_value',
              'PGSSLMODE': 'verify-full',
            },
          ),
          throwsA(isA<DatabaseConfigException>()),
        );
      },
    );

    test('9. toSafeSummary never exposes password', () {
      final cfg = DbConfig.fromEnvironment(
        environment: {
          'DATABASE_URL': 'postgres://user1:SuperSecretP%40ss@db.example.local:5433/app_db?sslmode=require',
        },
      );

      final summary = cfg.toSafeSummary();
      expect(cfg.password, 'SuperSecretP@ss');
      expect(cfg.sslMode, DbSslMode.require);
      expect(summary, contains('user1@db.example.local:5433/app_db'));
      expect(summary, contains('ssl=require'));
      expect(summary, isNot(contains('SuperSecret')));
      expect(summary, isNot(contains('P@ss')));
    });

    test('10. test database guard rejects Cloud target and non-test DB', () {
      final cloudCfg = DbConfig.fromEnvironment(
        environment: {
          'DB_ENV': 'cloud',
          'PGHOST': 'db.exampleproj.supabase.co',
          'PGDATABASE': 'lingotone_test',
          'PGUSER': 'lingotone_runtime',
          'PGPASSWORD': 'strong_cloud_password',
          'PGSSLMODE': 'verify-full',
        },
      );
      expect(
        () => cloudCfg.assertSafeForAutomatedTests(),
        throwsA(isA<DatabaseConfigException>()),
      );

      final devCfg = DbConfig.fromEnvironment(
        environment: {
          'DB_ENV': 'local',
          'PGHOST': '127.0.0.1',
          'PGDATABASE': 'lingotone_dev',
          'PGUSER': 'lingotone',
          'PGPASSWORD': 'dev_password',
          'PGSSLMODE': 'disable',
        },
      );
      expect(
        () => devCfg.assertSafeForAutomatedTests(),
        throwsA(isA<DatabaseConfigException>()),
      );
    });

    test('missing PGSSLROOTCERT file is rejected fail-fast', () {
      expect(
        () => DbConfig.fromEnvironment(
          environment: {
            'DB_ENV': 'cloud',
            'PGHOST': 'db.exampleproj.supabase.co',
            'PGDATABASE': 'postgres',
            'PGUSER': 'lingotone_runtime',
            'PGPASSWORD': 'strong_cloud_password',
            'PGSSLMODE': 'verify-full',
            'PGSSLROOTCERT': 'non_existent_ca_cert_12345.crt',
          },
        ),
        throwsA(isA<DatabaseConfigException>()),
      );
    });
  });
}
