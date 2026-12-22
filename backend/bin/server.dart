import 'dart:async';
import 'dart:io';

import 'package:shelf/shelf_io.dart' as shelf_io;

import 'package:lingotone_backend/config/db_config.dart';
import 'package:lingotone_backend/config/server_config.dart';
import 'package:lingotone_backend/core/database/pg_connection.dart';
import 'package:lingotone_backend/core/security/jwt_service.dart';
import 'package:lingotone_backend/core/security/password_hasher.dart';
import 'package:lingotone_backend/modules/ai/ai_handler.dart';
import 'package:lingotone_backend/modules/ai/ai_repository.dart';
import 'package:lingotone_backend/modules/ai/ai_service.dart';
import 'package:lingotone_backend/modules/ai/gemini_service.dart';
import 'package:lingotone_backend/modules/auth/auth_handler.dart';
import 'package:lingotone_backend/modules/auth/auth_repository.dart';
import 'package:lingotone_backend/modules/auth/auth_service.dart';
import 'package:lingotone_backend/modules/auth/google_token_verifier.dart';
import 'package:lingotone_backend/router/app_router.dart';

Future<void> main(List<String> args) async {
  var envFilePath = '.env';
  for (final arg in args) {
    if (arg.startsWith('--env-file=')) {
      envFilePath = arg.substring('--env-file='.length);
    }
  }

  late final DbConfig dbConfig;
  late final ServerConfig serverConfig;
  try {
    dbConfig = DbConfig.fromEnvironment(envFilePath: envFilePath);
    serverConfig = ServerConfig.fromEnvironment(envFilePath: envFilePath);
  } catch (e) {
    stderr.writeln('Configuration error: $e');
    exitCode = 1;
    return;
  }

  final db = PgConnectionManager(dbConfig);
  final jwtService = JwtService(serverConfig);
  final passwordHasher = PasswordHasher();
  final googleVerifier = JwksGoogleTokenVerifier(
    expectedClientId: serverConfig.googleClientId,
  );
  final authRepo = AuthRepository(db);
  final authService = AuthService(
    repository: authRepo,
    passwordHasher: passwordHasher,
    jwtService: jwtService,
    googleVerifier: googleVerifier,
    config: serverConfig,
  );
  final authHandler = AuthHandler(authService, serverConfig);
  final geminiService = GeminiService(
    apiKey: serverConfig.geminiApiKey,
    model: serverConfig.geminiModel,
    baseUrl: serverConfig.geminiBaseUrl,
    timeout: serverConfig.geminiTimeout,
  );
  final aiHandler = AiHandler(
    AiService(geminiService: geminiService, repository: AiRepository(db)),
    serverConfig,
  );

  final handler = buildAppHandler(
    config: serverConfig,
    db: db,
    jwtService: jwtService,
    authHandler: authHandler,
    aiHandler: aiHandler,
  );

  late final HttpServer server;
  try {
    server = await shelf_io.serve(
      handler,
      serverConfig.host,
      serverConfig.port,
    );
  } on SocketException catch (e) {
    stderr.writeln(
      'Failed to bind ${serverConfig.host}:${serverConfig.port}: ${e.message}',
    );
    await db.close();
    geminiService.close();
    exitCode = 1;
    return;
  }

  stdout.writeln(
    'LingoTone Backend listening on http://${server.address.host}:${server.port} '
    '(${serverConfig.environment}) | DB: ${dbConfig.toSafeSummary()}',
  );

  final shutdownCompleter = Completer<void>();
  void triggerShutdown(ProcessSignal _) {
    if (!shutdownCompleter.isCompleted) {
      shutdownCompleter.complete();
    }
  }

  ProcessSignal.sigint.watch().listen(triggerShutdown);
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(triggerShutdown);
  }

  await shutdownCompleter.future;
  stdout.writeln('Shutting down gracefully...');
  await server.close(force: false);
  geminiService.close();
  await db.close();
}
