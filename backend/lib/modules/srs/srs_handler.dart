import 'package:shelf/shelf.dart';

import '../../config/server_config.dart';
import '../../core/http/json_response.dart';
import '../../core/middleware/auth_middleware.dart';
import 'srs_service.dart';

class SrsHandler {
  SrsHandler(this._service, this._config);

  final SrsService _service;
  final ServerConfig _config;

  Future<Response> getDueCards(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final data = await _service.getDueCards(userId);
    return JsonResponse.ok(data);
  }

  Future<Response> reviewCard(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final body = await JsonResponse.readJsonObject(
      request,
      maxBytes: _config.maxBodyBytes,
    );
    final result = await _service.reviewCard(userId: userId, body: body);
    return JsonResponse.ok(result, message: 'SRS review recorded.');
  }
}
