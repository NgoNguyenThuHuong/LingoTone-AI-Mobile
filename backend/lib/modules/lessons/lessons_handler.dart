import 'package:shelf/shelf.dart';

import '../../core/http/json_response.dart';
import '../../core/middleware/auth_middleware.dart';
import 'lessons_service.dart';

class LessonsHandler {
  LessonsHandler(this._service);

  final LessonsService _service;

  Future<Response> getHskLevels(Request request) async {
    final userId = request.context[authContextUserIdKey] as String?;
    final levels = await _service.getHskLevels(userId: userId);
    return JsonResponse.ok(levels.map((l) => l.toJson()).toList());
  }

  Future<Response> getLessons(Request request) async {
    final userId = request.context[authContextUserIdKey] as String?;
    final lessons = await _service.getLessons(
      hskLevelRaw: request.url.queryParameters['hskLevel'],
      userId: userId,
    );
    return JsonResponse.ok(lessons.map((l) => l.toJson()).toList());
  }

  Future<Response> getLessonDetail(Request request, String id) async {
    final userId = request.context[authContextUserIdKey] as String?;
    final detail = await _service.getLessonDetail(id, userId: userId);
    return JsonResponse.ok(detail);
  }

  Future<Response> completeLesson(Request request, String id) async {
    final userId = request.context[authContextUserIdKey] as String;
    final result = await _service.completeLesson(userId: userId, rawId: id);
    return JsonResponse.ok(result, message: 'Lesson completed.');
  }

  Future<Response> getVocabularies(Request request) async {
    final list = await _service.getVocabularies(request.url.queryParameters);
    return JsonResponse.ok(list.map((v) => v.toJson()).toList());
  }

  Future<Response> getGrammar(Request request) async {
    final list = await _service.getGrammar(request.url.queryParameters);
    return JsonResponse.ok(list.map((g) => g.toJson()).toList());
  }

  Future<Response> getDialogues(Request request) async {
    final list = await _service.getDialogues(request.url.queryParameters);
    return JsonResponse.ok(list.map((d) => d.toJson()).toList());
  }
}
