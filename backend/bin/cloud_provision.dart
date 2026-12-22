import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:lingotone_backend/config/db_config.dart';
import 'package:lingotone_backend/core/database/pg_connection.dart';
import 'package:postgres/postgres.dart';

const List<String> _readOnlyTables = [
  'lessons',
  'vocabularies',
  'hsk_words',
  'chinese_characters',
  'grammar_points',
  'dialogues',
  'dialogue_lines',
  'roleplay_scenarios',
  'quiz_questions',
  'achievements',
];

const List<String> _appendOnlyTables = [
  'quiz_results',
  'user_quiz_attempts',
  'user_srs_reviews',
  'user_learned_words',
  'daily_mission_claims',
  'user_daily_logins',
  'user_achievements',
];

const List<String> _readWriteTables = ['users', 'user_progresses'];

const List<String> _fullCrudTables = ['refresh_tokens', 'srs_cards'];

String _randomToken(int byteLength) {
  final rng = Random.secure();
  final bytes = List<int>.generate(byteLength, (_) => rng.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

Future<void> _expectDenied(String label, Future<void> Function() action) async {
  try {
    await action();
    throw StateError('SECURITY FAILURE: $label was NOT denied!');
  } catch (e) {
    if (e is StateError) rethrow;
    stdout.writeln('DENIED_OK [$label]: ${e.runtimeType}');
  }
}

Future<void> main(List<String> args) async {
  var envFilePath = '.env.cloud';
  var mode = '';
  var confirmApply = false;
  var rotatePassword = false;
  var allowLocal = false;

  for (final arg in args) {
    if (arg.startsWith('--env-file=')) {
      envFilePath = arg.substring('--env-file='.length);
    } else if (arg == '--verify') {
      mode = 'verify';
    } else if (arg == '--pre-lockdown') {
      mode = 'pre';
    } else if (arg == '--apply-roles-and-rls') {
      mode = 'post';
    } else if (arg == '--confirm-apply') {
      confirmApply = true;
    } else if (arg == '--rotate-password') {
      rotatePassword = true;
    } else if (arg == '--allow-local') {
      allowLocal = true;
    }
  }

  if (mode.isEmpty) {
    stderr.writeln(
      'Usage: dart run bin/cloud_provision.dart '
      '[--verify | --pre-lockdown --confirm-apply | --apply-roles-and-rls --confirm-apply] '
      '[--env-file=.env.cloud] [--rotate-password] [--allow-local]',
    );
    exitCode = 1;
    return;
  }

  final config = DbConfig.fromEnvironment(envFilePath: envFilePath);
  if (!config.isCloud && !allowLocal) {
    stderr.writeln(
      'Refusing to run cloud provisioning against non-cloud DB_ENV=${config.environment.name} '
      'without --allow-local.',
    );
    exitCode = 1;
    return;
  }

  final db = PgConnectionManager(config);
  try {
    if (mode == 'verify') {
      stdout.writeln('Verifying ${config.toSafeSummary()} ...');
      final version = await db.healthCheck();
      final whoami = await db.pool.execute(
        'SELECT current_database(), current_user, session_user',
      );
      stdout.writeln('HEALTH: $version');
      stdout.writeln(
        'IDENTITY: db=${whoami.first[0]}, current_user=${whoami.first[1]}, session_user=${whoami.first[2]}',
      );

      final roleFlags = await db.pool.execute(
        "SELECT rolcanlogin, rolsuper, rolcreatedb, rolcreaterole, rolreplication, rolbypassrls "
        "FROM pg_roles WHERE rolname = 'lingotone_runtime'",
      );
      if (roleFlags.isEmpty) {
        throw StateError('lingotone_runtime role does not exist.');
      }
      stdout.writeln('RUNTIME_ROLE_FLAGS: ${roleFlags.first}');

      final anonExists =
          (await db.pool.execute(
                "SELECT count(*) FROM pg_roles WHERE rolname IN ('anon', 'authenticated')",
              )).first.first
              as int;
      if (anonExists > 0) {
        final privs = await db.pool.execute(
          "SELECT has_schema_privilege('anon', 'public', 'USAGE'), "
          "has_schema_privilege('authenticated', 'public', 'USAGE')",
        );
        stdout.writeln(
          'PUBLIC_SCHEMA_USAGE: anon=${privs.first[0]}, authenticated=${privs.first[1]}',
        );
        final apiGrants = await db.pool.execute(
          "SELECT count(*) FROM information_schema.role_table_grants "
          "WHERE table_schema = 'public' AND grantee IN ('anon', 'authenticated', 'PUBLIC')",
        );
        stdout.writeln(
          'ANON_AUTH_PUBLIC_TABLE_GRANTS=${apiGrants.first.first}',
        );
      }

      if (whoami.first[1].toString() == 'lingotone_runtime') {
        await _expectDenied('CREATE TABLE', () async {
          await db.pool.execute('CREATE TABLE public._probe_unauth (id int)');
        });
        await _expectDenied('ALTER TABLE', () async {
          await db.pool.execute(
            'ALTER TABLE public.lessons ADD COLUMN _probe text',
          );
        });
        await _expectDenied('DROP TABLE', () async {
          await db.pool.execute('DROP TABLE public.lessons');
        });
        await _expectDenied('TRUNCATE TABLE', () async {
          await db.pool.execute('TRUNCATE TABLE public.lessons');
        });
        await _expectDenied('SELECT schema_migrations', () async {
          await db.pool.execute(
            'SELECT count(*) FROM public.schema_migrations',
          );
        });
        await _expectDenied('SET ROLE postgres', () async {
          await db.pool.execute('SET ROLE postgres');
        });
      }
      stdout.writeln('VERIFY_RESULT=PASS');
      return;
    }

    if (!confirmApply) {
      stderr.writeln(
        'Refusing to modify database without --confirm-apply flag.',
      );
      exitCode = 1;
      return;
    }

    if (mode == 'pre') {
      await db.runTransaction((TxSession tx) async {
        await tx.execute('REVOKE ALL ON SCHEMA public FROM PUBLIC');
        await tx.execute('''
DO \$\$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    REVOKE ALL ON SCHEMA public FROM anon;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    REVOKE ALL ON SCHEMA public FROM authenticated;
  END IF;
END
\$\$;
''', queryMode: QueryMode.simple);
      });
      stdout.writeln('PRE_MIGRATION_LOCKDOWN=OK');
      return;
    }

    if (mode == 'post') {
      final existingRole = await db.pool.execute(
        "SELECT 1 FROM pg_roles WHERE rolname = 'lingotone_runtime'",
      );
      final roleExists = existingRole.isNotEmpty;
      String? newPassword;
      if (!roleExists || rotatePassword) {
        newPassword = _randomToken(24);
      }

      await db.runTransaction((TxSession tx) async {
        if (!roleExists) {
          final escapedPw = newPassword!.replaceAll("'", "''");
          await tx.execute(
            "CREATE ROLE lingotone_runtime LOGIN NOSUPERUSER NOCREATEDB "
            "NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD '$escapedPw'",
          );
        } else if (rotatePassword) {
          final escapedPw = newPassword!.replaceAll("'", "''");
          await tx.execute(
            "ALTER ROLE lingotone_runtime WITH LOGIN NOSUPERUSER NOCREATEDB "
            "NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD '$escapedPw'",
          );
        }

        await tx.execute(
          'REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC',
        );
        await tx.execute(
          'REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM PUBLIC',
        );
        await tx.execute('''
DO \$\$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    REVOKE ALL ON ALL TABLES IN SCHEMA public FROM anon;
    REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM anon;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    REVOKE ALL ON ALL TABLES IN SCHEMA public FROM authenticated;
    REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM authenticated;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    REVOKE ALL ON ALL TABLES IN SCHEMA public FROM service_role;
    REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM service_role;
  END IF;
END
\$\$;
''', queryMode: QueryMode.simple);

        await tx.execute(
          'REVOKE ALL ON ALL TABLES IN SCHEMA public FROM lingotone_runtime',
        );
        await tx.execute(
          'REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM lingotone_runtime',
        );
        await tx.execute(
          'GRANT CONNECT ON DATABASE ${config.database} TO lingotone_runtime',
        );
        await tx.execute('GRANT USAGE ON SCHEMA public TO lingotone_runtime');

        for (final t in _readOnlyTables) {
          await tx.execute(
            'GRANT SELECT ON TABLE public.$t TO lingotone_runtime',
          );
        }
        for (final t in _appendOnlyTables) {
          await tx.execute(
            'GRANT SELECT, INSERT ON TABLE public.$t TO lingotone_runtime',
          );
        }
        for (final t in _readWriteTables) {
          await tx.execute(
            'GRANT SELECT, INSERT, UPDATE ON TABLE public.$t TO lingotone_runtime',
          );
        }
        for (final t in _fullCrudTables) {
          await tx.execute(
            'GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.$t TO lingotone_runtime',
          );
        }
        await tx.execute(
          'GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO lingotone_runtime',
        );

        await tx.execute(
          'ALTER TABLE public.schema_migrations ENABLE ROW LEVEL SECURITY',
        );
        for (final t in [
          ..._readOnlyTables,
          ..._appendOnlyTables,
          ..._readWriteTables,
          ..._fullCrudTables,
        ]) {
          await tx.execute('ALTER TABLE public.$t ENABLE ROW LEVEL SECURITY');
          await tx.execute(
            'DROP POLICY IF EXISTS runtime_backend_access ON public.$t',
          );
          await tx.execute(
            'CREATE POLICY runtime_backend_access ON public.$t '
            'FOR ALL TO lingotone_runtime USING (true) WITH CHECK (true)',
          );
        }
      });

      stdout.writeln(
        'APPLY_ROLES_AND_RLS=OK (passwordRotated=${newPassword != null})',
      );
      if (newPassword != null && config.isCloud) {
        final jwtSecret = _randomToken(36);
        final projectRef = config.username.contains('.')
            ? config.username.split('.').last
            : '<PROJECT_REF>';
        final runtimeEnv =
            '''# Git-ignored Cloud Runtime Environment (lingotone_runtime)
DB_ENV=cloud
PGHOST=${config.host}
PGPORT=${config.port}
PGDATABASE=${config.database}
PGUSER=lingotone_runtime.$projectRef
PGPASSWORD=$newPassword
PGSSLMODE=verify-full
PGSSLROOTCERT=${config.sslRootCertPath ?? 'certs/prod-ca-2021.crt'}

HOST=127.0.0.1
PORT=8080
APP_ENV=development

JWT_SECRET=$jwtSecret
JWT_ISSUER=lingotone-api
JWT_AUDIENCE=lingotone-mobile
JWT_ACCESS_TTL_MINUTES=15
JWT_REFRESH_TTL_DAYS=7

CORS_ALLOWED_ORIGINS=http://localhost:3000,http://10.0.2.2:8080
AUTH_RATE_LIMIT_MAX=20
AUTH_RATE_LIMIT_WINDOW_SEC=60
MAX_BODY_BYTES=65536
GOOGLE_CLIENT_ID=
''';
        File('.env.cloud.runtime').writeAsStringSync(runtimeEnv);
        stdout.writeln('RUNTIME_ENV_WRITTEN=.env.cloud.runtime');
      }
    }
  } finally {
    await db.close();
  }
}
