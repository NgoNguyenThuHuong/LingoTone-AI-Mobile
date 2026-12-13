import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../config/server_config.dart';
import '../core/database/pg_connection.dart';
import '../core/http/json_response.dart';
import '../core/middleware/auth_middleware.dart';
import '../core/middleware/cors_middleware.dart';
import '../core/middleware/error_middleware.dart';
import '../core/middleware/logging_middleware.dart';
import '../core/middleware/rate_limit_middleware.dart';
import '../core/middleware/request_size_middleware.dart';
import '../core/security/jwt_service.dart';
import '../modules/auth/auth_handler.dart';

/// Builds the full Shelf [Handler] pipeline with middlewares and routes.
Handler buildAppHandler({
  required ServerConfig config,
  required PgConnectionManager db,
  required JwtService jwtService,
  required AuthHandler authHandler,
  InMemoryRateLimiter? rateLimiter,
  void Function(String line)? logSink,
}) {
  final limiter =
      rateLimiter ??
      InMemoryRateLimiter(
        maxRequests: config.rateLimitMaxRequests,
        window: config.rateLimitWindow,
      );

  final router = Router();

  // Liveness + Database readiness endpoint
  router.get('/health', (Request request) async {
    try {
      await db.healthCheck();
      return JsonResponse.ok({'status': 'ok', 'db': 'up'});
    } catch (_) {
      return JsonResponse.error(
        statusCode: 503,
        code: 'DATABASE_UNAVAILABLE',
        message: 'Server is alive, but database is unavailable.',
      );
    }
  });

  // Public Auth endpoints
  router.post('/api/v1/auth/register', authHandler.register);
  router.post('/api/v1/auth/login', authHandler.login);
  router.post('/api/v1/auth/google', authHandler.google);
  router.post('/api/v1/auth/refresh', authHandler.refresh);
  router.post('/api/v1/auth/logout', authHandler.logout);
  router.post('/api/v1/auth/forgot-password', authHandler.forgotPassword);

  // Protected Auth check endpoint
  final protectedAuth = const Pipeline()
      .addMiddleware(authMiddleware(jwtService))
      .addHandler(authHandler.me);
  router.get('/api/v1/auth/me', protectedAuth);

  // Catch-all 404 JSON response
  router.all('/<ignored|.*>', (Request request) {
    return JsonResponse.error(
      statusCode: 404,
      code: 'NOT_FOUND',
      message: 'Endpoint not found.',
    );
  });

  return const Pipeline()
      .addMiddleware(corsMiddleware(allowedOrigins: config.corsAllowedOrigins))
      .addMiddleware(loggingMiddleware(logSink: logSink))
      .addMiddleware(errorMiddleware())
      .addMiddleware(requestSizeMiddleware(maxBodyBytes: config.maxBodyBytes))
      .addMiddleware(rateLimitMiddleware(limiter: limiter))
      .addHandler(router.call);
}
