import 'package:shelf/shelf.dart';

import '../../core/http/json_response.dart';
import '../../core/middleware/auth_middleware.dart';
import 'progress_service.dart';

class ProgressHandler {
  ProgressHandler(this._service);

  final ProgressService _service;

  Future<Response> getProgress(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final data = await _service.getProgress(userId);
    return JsonResponse.ok(data);
  }
}
