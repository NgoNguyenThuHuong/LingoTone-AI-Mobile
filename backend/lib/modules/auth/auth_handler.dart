import 'package:shelf/shelf.dart';

import '../../config/server_config.dart';
import '../../core/http/json_response.dart';
import '../../core/middleware/auth_middleware.dart';
import 'auth_service.dart';

/// HTTP handlers for `/api/v1/auth/*`.
class AuthHandler {
  AuthHandler(this._service, this._config);

  final AuthService _service;
  final ServerConfig _config;

  Future<Response> register(Request request) async {
    final body = await JsonResponse.readJsonObject(
      request,
      maxBytes: _config.maxBodyBytes,
    );
    final result = await _service.register(body);
    return JsonResponse.ok(
      result,
      message: 'Registered successfully.',
      statusCode: 201,
    );
  }

  Future<Response> login(Request request) async {
    final body = await JsonResponse.readJsonObject(
      request,
      maxBytes: _config.maxBodyBytes,
    );
    final result = await _service.login(body);
    return JsonResponse.ok(result, message: 'Logged in successfully.');
  }

  Future<Response> google(Request request) async {
    final body = await JsonResponse.readJsonObject(
      request,
      maxBytes: _config.maxBodyBytes,
    );
    final result = await _service.loginWithGoogle(body);
    return JsonResponse.ok(result, message: 'Google sign-in successful.');
  }

  Future<Response> refresh(Request request) async {
    final body = await JsonResponse.readJsonObject(
      request,
      maxBytes: _config.maxBodyBytes,
    );
    final result = await _service.refresh(body);
    return JsonResponse.ok(result, message: 'Token refreshed.');
  }

  Future<Response> logout(Request request) async {
    final body = await JsonResponse.readJsonObject(
      request,
      maxBytes: _config.maxBodyBytes,
    );
    await _service.logout(body);
    return JsonResponse.ok({
      'revoked': true,
    }, message: 'Logged out successfully.');
  }

  Future<Response> forgotPassword(Request request) async {
    await _service.forgotPassword();
    return JsonResponse.ok(null);
  }

  /// Minimal protected endpoint to verify [authMiddleware] in tests & health checks.
  Future<Response> me(Request request) async {
    return JsonResponse.ok({
      'userId': request.context[authContextUserIdKey],
      'email': request.context[authContextEmailKey],
    });
  }
}
