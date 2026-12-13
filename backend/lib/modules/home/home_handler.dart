import 'package:shelf/shelf.dart';

import '../../core/http/json_response.dart';
import '../../core/middleware/auth_middleware.dart';
import 'home_service.dart';

class HomeHandler {
  HomeHandler(this._service);

  final HomeService _service;

  Future<Response> getDashboard(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final data = await _service.getDashboard(userId);
    return JsonResponse.ok(data);
  }
}
