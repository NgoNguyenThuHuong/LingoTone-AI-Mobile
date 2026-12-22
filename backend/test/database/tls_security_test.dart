import 'dart:async';
import 'dart:io';

import 'package:lingotone_backend/config/db_config.dart';
import 'package:lingotone_backend/core/database/pg_connection.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

String? _findOpenSsl() {
  final candidates = [
    if (Platform.isWindows) r'C:\Program Files\Git\usr\bin\openssl.exe',
    'openssl',
  ];
  for (final cmd in candidates) {
    try {
      final res = Process.runSync(cmd, ['version']);
      if (res.exitCode == 0) return cmd;
    } catch (_) {
      // Try next candidate.
    }
  }
  return null;
}

void main() {
  final openssl = _findOpenSsl();

  group(
    'Local TLS Handshake Security Verification',
    skip: openssl == null
        ? 'Requires openssl binary for ephemeral test certificates'
        : false,
    () {
      late Directory tempDir;
      late String validCertPath;
      late String validKeyPath;
      late String wrongHostCertPath;
      late String wrongHostKeyPath;
      late String untrustedCertPath;

      setUpAll(() {
        tempDir = Directory.systemTemp.createTempSync('pg_tls_test_');
        final sep = Platform.pathSeparator;
        validCertPath = '${tempDir.path}${sep}valid.crt';
        validKeyPath = '${tempDir.path}${sep}valid.key';
        wrongHostCertPath = '${tempDir.path}${sep}wrong.crt';
        wrongHostKeyPath = '${tempDir.path}${sep}wrong.key';
        untrustedCertPath = '${tempDir.path}${sep}untrusted.crt';
        final untrustedKeyPath = '${tempDir.path}${sep}untrusted.key';

        // 1. Valid self-signed cert for 127.0.0.1 / localhost
        final res1 = Process.runSync(openssl!, [
          'req',
          '-x509',
          '-newkey',
          'rsa:2048',
          '-nodes',
          '-keyout',
          validKeyPath,
          '-out',
          validCertPath,
          '-days',
          '1',
          '-subj',
          '/CN=localhost',
          '-addext',
          'subjectAltName=DNS:localhost,IP:127.0.0.1',
        ]);
        if (res1.exitCode != 0) {
          throw StateError('openssl failed: ${res1.stderr}');
        }

        // 2. Cert for wrong hostname (wrong.example.com)
        final res2 = Process.runSync(openssl, [
          'req',
          '-x509',
          '-newkey',
          'rsa:2048',
          '-nodes',
          '-keyout',
          wrongHostKeyPath,
          '-out',
          wrongHostCertPath,
          '-days',
          '1',
          '-subj',
          '/CN=wrong.example.com',
          '-addext',
          'subjectAltName=DNS:wrong.example.com',
        ]);
        if (res2.exitCode != 0) {
          throw StateError('openssl failed: ${res2.stderr}');
        }

        // 3. Separate untrusted CA cert
        final res3 = Process.runSync(openssl, [
          'req',
          '-x509',
          '-newkey',
          'rsa:2048',
          '-nodes',
          '-keyout',
          untrustedKeyPath,
          '-out',
          untrustedCertPath,
          '-days',
          '1',
          '-subj',
          '/CN=untrusted.local',
        ]);
        if (res3.exitCode != 0) {
          throw StateError('openssl failed: ${res3.stderr}');
        }
      });

      tearDownAll(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      Future<({RawServerSocket server, Future<bool> tlsSucceeded})>
      startMockPgTlsServer({
        required String certPath,
        required String keyPath,
        bool rejectSsl = false,
      }) async {
        final server = await RawServerSocket.bind('127.0.0.1', 0);
        final completer = Completer<bool>();

        server.listen((RawSocket client) async {
          late StreamSubscription<RawSocketEvent> sub;
          final buffer = <int>[];
          var upgraded = false;

          sub = client.listen(
            (RawSocketEvent event) async {
              if (upgraded) return;
              if (event == RawSocketEvent.read) {
                final data = client.read();
                if (data != null) buffer.addAll(data);
                if (buffer.length >= 8) {
                  upgraded = true;
                  if (rejectSsl) {
                    client.write(['N'.codeUnitAt(0)]);
                    if (!completer.isCompleted) completer.complete(false);
                    await client.close();
                    return;
                  }

                  client.write(['S'.codeUnitAt(0)]);
                  try {
                    final serverContext = SecurityContext()
                      ..useCertificateChain(certPath)
                      ..usePrivateKey(keyPath);
                    final secureClient = await RawSecureSocket.secureServer(
                      client,
                      serverContext,
                      subscription: sub,
                    );
                    if (!completer.isCompleted) completer.complete(true);
                    // Keep socket open briefly so client completes TLS
                    // handshake and proceeds to PostgreSQL StartupMessage.
                    secureClient.listen((RawSocketEvent e) {
                      if (e == RawSocketEvent.read) {
                        secureClient.read();
                        secureClient.close();
                      }
                    }, onError: (_) {});
                  } catch (_) {
                    if (!completer.isCompleted) completer.complete(false);
                  }
                }
              } else if (event == RawSocketEvent.closed ||
                  event == RawSocketEvent.readClosed) {
                if (!completer.isCompleted) completer.complete(false);
              }
            },
            onError: (_) {
              if (!completer.isCompleted) completer.complete(false);
            },
          );
        });

        return (server: server, tlsSucceeded: completer.future);
      }

      test(
        '11. trusted certificate with matching hostname succeeds TLS handshake',
        () async {
          final mock = await startMockPgTlsServer(
            certPath: validCertPath,
            keyPath: validKeyPath,
          );
          final cfg = DbConfig(
            host: '127.0.0.1',
            port: mock.server.port,
            database: 'postgres',
            username: 'lingotone_runtime',
            password: 'test_password',
            sslMode: DbSslMode.verifyFull,
            environment: DbEnvironment.cloud,
            sslRootCertPath: validCertPath,
            connectTimeout: const Duration(seconds: 5),
          );
          final db = PgConnectionManager(cfg);

          try {
            // Connection will fail at startup message after TLS closes,
            // so we verify the TLS handshake succeeded on the server side
            // and NO BadCertificateException/HandshakeException occurred.
            Object? caught;
            try {
              await db.healthCheck();
            } catch (e) {
              caught = e;
            }
            expect(caught, isNotNull);
            expect(
              caught.toString(),
              isNot(contains('BadCertificateException')),
            );
            expect(caught.toString(), isNot(contains('HandshakeException')));
            expect(await mock.tlsSucceeded, isTrue);
          } finally {
            await db.close();
            await mock.server.close();
          }
        },
      );

      test('12. untrusted certificate is rejected (fail closed)', () async {
        final mock = await startMockPgTlsServer(
          certPath: validCertPath,
          keyPath: validKeyPath,
        );
        final cfg = DbConfig(
          host: '127.0.0.1',
          port: mock.server.port,
          database: 'postgres',
          username: 'lingotone_runtime',
          password: 'test_password',
          sslMode: DbSslMode.verifyFull,
          environment: DbEnvironment.cloud,
          sslRootCertPath: untrustedCertPath,
          connectTimeout: const Duration(seconds: 5),
        );
        final db = PgConnectionManager(cfg);

        try {
          await expectLater(
            db.healthCheck(),
            throwsA(
              predicate<Object>(
                (e) =>
                    e is DatabaseException &&
                    (e.cause is BadCertificateException ||
                        e.cause is HandshakeException ||
                        e.toString().contains('BadCertificateException') ||
                        e.toString().contains('HandshakeException')),
              ),
            ),
          );
          expect(await mock.tlsSucceeded, isFalse);
        } finally {
          await db.close();
          await mock.server.close();
        }
      });

      test('13. hostname mismatch is rejected (fail closed)', () async {
        final mock = await startMockPgTlsServer(
          certPath: wrongHostCertPath,
          keyPath: wrongHostKeyPath,
        );
        final cfg = DbConfig(
          host: '127.0.0.1',
          port: mock.server.port,
          database: 'postgres',
          username: 'lingotone_runtime',
          password: 'test_password',
          sslMode: DbSslMode.verifyFull,
          environment: DbEnvironment.cloud,
          sslRootCertPath: wrongHostCertPath,
          connectTimeout: const Duration(seconds: 5),
        );
        final db = PgConnectionManager(cfg);

        try {
          await expectLater(
            db.healthCheck(),
            throwsA(
              predicate<Object>(
                (e) =>
                    e is DatabaseException &&
                    (e.cause is BadCertificateException ||
                        e.cause is HandshakeException ||
                        e.toString().contains('BadCertificateException') ||
                        e.toString().contains('HandshakeException')),
              ),
            ),
          );
          expect(await mock.tlsSucceeded, isFalse);
        } finally {
          await db.close();
          await mock.server.close();
        }
      });

      test(
        '8b. server without SSL support is rejected (no plaintext fallback)',
        () async {
          final mock = await startMockPgTlsServer(
            certPath: validCertPath,
            keyPath: validKeyPath,
            rejectSsl: true,
          );
          final cfg = DbConfig(
            host: '127.0.0.1',
            port: mock.server.port,
            database: 'postgres',
            username: 'lingotone_runtime',
            password: 'test_password',
            sslMode: DbSslMode.verifyFull,
            environment: DbEnvironment.cloud,
            sslRootCertPath: validCertPath,
            connectTimeout: const Duration(seconds: 5),
          );
          final db = PgConnectionManager(cfg);

          try {
            await expectLater(
              db.healthCheck(),
              throwsA(
                predicate<Object>(
                  (e) =>
                      e is DatabaseException &&
                      e.toString().contains('does not support SSL'),
                ),
              ),
            );
            expect(await mock.tlsSucceeded, isFalse);
          } finally {
            await db.close();
            await mock.server.close();
          }
        },
      );
    },
  );
}
