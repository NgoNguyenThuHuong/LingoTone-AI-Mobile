import 'package:shelf/shelf.dart';

import '../../config/server_config.dart';
import '../../core/http/json_response.dart';
import '../../core/middleware/auth_middleware.dart';
import 'ai_service.dart';

/// Shelf HTTP handler for `/api/v1/ai/*` endpoints.
class AiHandler {
  AiHandler(this._service, this._config);

  final AiService _service;
  final ServerConfig _config;

  Future<Response> getRoleplayScenarios(Request request) async {
    final result = await _service.getRoleplayScenarios(
      hskLevelRaw: request.url.queryParameters['hskLevel'],
    );
    return JsonResponse.ok(
      result.data,
      message: result.message,
      isFallback: result.isFallback,
    );
  }

  Future<Response> roleplayChat(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final body = await JsonResponse.readJsonObject(
      request,
      maxBytes: _config.maxBodyBytes,
    );
    final result = await _service.roleplayChat(userId: userId, body: body);
    return JsonResponse.ok(
      result.data,
      message: result.message,
      isFallback: result.isFallback,
    );
  }

  Future<Response> completeRoleplay(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final body = await JsonResponse.readJsonObject(
      request,
      maxBytes: _config.maxBodyBytes,
    );
    final result = await _service.completeRoleplay(userId: userId, body: body);
    return JsonResponse.ok(
      result.data,
      message: result.message,
      isFallback: result.isFallback,
    );
  }

  Future<Response> evaluateWriting(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final body = await JsonResponse.readJsonObject(
      request,
      maxBytes: _config.maxBodyBytes,
    );
    final result = await _service.evaluateWriting(userId: userId, body: body);
    return JsonResponse.ok(
      result.data,
      message: result.message,
      isFallback: result.isFallback,
    );
  }

  Future<Response> checkGrammar(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final body = await JsonResponse.readJsonObject(
      request,
      maxBytes: _config.maxBodyBytes,
    );
    final result = await _service.checkGrammar(userId: userId, body: body);
    return JsonResponse.ok(
      result.data,
      message: result.message,
      isFallback: result.isFallback,
    );
  }

  Future<Response> estimateHsk(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final body = await JsonResponse.readJsonObject(
      request,
      maxBytes: _config.maxBodyBytes,
    );
    final result = await _service.estimateHsk(userId: userId, body: body);
    return JsonResponse.ok(
      result.data,
      message: result.message,
      isFallback: result.isFallback,
    );
  }

  Future<Response> generateHanziStory(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final body = await JsonResponse.readJsonObject(
      request,
      maxBytes: _config.maxBodyBytes,
    );
    final result = await _service.generateHanziStory(
      userId: userId,
      body: body,
    );
    return JsonResponse.ok(
      result.data,
      message: result.message,
      isFallback: result.isFallback,
    );
  }

  Future<Response> generateCareerRoadmap(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final body = await JsonResponse.readJsonObject(
      request,
      maxBytes: _config.maxBodyBytes,
    );
    final result = await _service.generateCareerRoadmap(
      userId: userId,
      body: body,
    );
    return JsonResponse.ok(
      result.data,
      message: result.message,
      isFallback: result.isFallback,
    );
  }
}
