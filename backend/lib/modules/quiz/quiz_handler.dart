import 'package:shelf/shelf.dart';

import '../../config/server_config.dart';
import '../../core/http/json_response.dart';
import '../../core/middleware/auth_middleware.dart';
import 'quiz_service.dart';

class QuizHandler {
  QuizHandler(this._service, this._config);

  final QuizService _service;
  final ServerConfig _config;

  Future<Response> getArena(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final data = await _service.getArena(userId);
    return JsonResponse.ok(data);
  }

  Future<Response> getLessonQuiz(Request request, String lessonId) async {
    final data = await _service.getLessonQuiz(lessonId);
    return JsonResponse.ok(data);
  }

  Future<Response> submitQuiz(Request request) async {
    final userId = request.context[authContextUserIdKey] as String;
    final body = await JsonResponse.readJsonObject(
      request,
      maxBytes: _config.maxBodyBytes,
    );
    final result = await _service.submitQuiz(userId: userId, body: body);
    return JsonResponse.ok(result, message: 'Quiz submitted.');
  }
}
