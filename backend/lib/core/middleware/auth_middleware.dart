import 'package:shelf/shelf.dart';

import '../errors/api_exception.dart';
import '../security/jwt_service.dart';

/// Context keys set by [authMiddleware] for downstream protected handlers.
const String authContextUserIdKey = 'auth.userId';
const String authContextEmailKey = 'auth.email';

/// Verifies `Authorization: Bearer <accessToken>` using [jwtService].
Middleware authMiddleware(JwtService jwtService) {
  return (Handler innerHandler) {
    return (Request request) async {
      final header = request.headers['authorization'] ?? '';
      if (!header.startsWith('Bearer ')) {
        throw ApiException.unauthorized('Missing Bearer authorization token.');
      }
      final token = header.substring('Bearer '.length).trim();
      if (token.isEmpty) {
        throw ApiException.unauthorized('Empty Bearer authorization token.');
      }

      final claims = jwtService.verifyAccessToken(token);
      final updated = request.change(
        context: {
          authContextUserIdKey: claims.userId,
          authContextEmailKey: claims.email,
        },
      );
      return innerHandler(updated);
    };
  };
}

/// Attaches verified `userId`/`email` if a `Bearer` header is present; allows unauthenticated requests through.
Middleware optionalAuthMiddleware(JwtService jwtService) {
  return (Handler innerHandler) {
    return (Request request) async {
      final header = request.headers['authorization'];
      if (header == null || header.trim().isEmpty) {
        return innerHandler(request);
      }
      if (!header.startsWith('Bearer ')) {
        throw ApiException.unauthorized('Invalid authorization header format.');
      }
      final token = header.substring('Bearer '.length).trim();
      if (token.isEmpty) {
        throw ApiException.unauthorized('Empty Bearer authorization token.');
      }
      final claims = jwtService.verifyAccessToken(token);
      final updated = request.change(
        context: {
          authContextUserIdKey: claims.userId,
          authContextEmailKey: claims.email,
        },
      );
      return innerHandler(updated);
    };
  };
}
