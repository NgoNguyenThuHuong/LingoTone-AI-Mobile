import 'package:dio/dio.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/dio_api_client.dart';
import 'quiz_models.dart';

/// Online-first remote data source for Quiz Arena and lesson quizzes (`/api/v1/quiz/*`).
class QuizRemoteDataSource {
  QuizRemoteDataSource({required this.apiClient});

  final DioApiClient apiClient;

  Future<QuizArenaSummary> fetchArena({CancelToken? cancelToken}) async {
    final envelope = await apiClient.requestTyped<QuizArenaSummary>(
      'GET',
      ApiEndpoints.quizArena,
      cancelToken: cancelToken,
      parser: (data) => QuizArenaSummary.fromJson(_expectMap(data)),
    );
    return envelope.data;
  }

  Future<LessonQuizPayload> fetchLessonQuiz(
    int lessonId, {
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<LessonQuizPayload>(
      'GET',
      ApiEndpoints.quizLesson(lessonId),
      cancelToken: cancelToken,
      parser: (data) => LessonQuizPayload.fromJson(_expectMap(data)),
    );
    return envelope.data;
  }

  /// Sends `POST /api/v1/quiz/submit` and returns server-verified score & XP.
  Future<QuizSubmitResult> submitQuiz({
    required int lessonId,
    required List<QuizAnswerSubmission> answers,
    required int maxCombo,
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<QuizSubmitResult>(
      'POST',
      ApiEndpoints.quizSubmit,
      body: {
        'lessonId': lessonId,
        'answers': answers.map((a) => a.toJson()).toList(),
        'maxCombo': maxCombo,
      },
      cancelToken: cancelToken,
      parser: (data) => QuizSubmitResult.fromJson(_expectMap(data)),
    );
    return envelope.data;
  }

  static Map<String, dynamic> _expectMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((key, value) => MapEntry(key.toString(), value));
    }
    throw const AppException(
      'Dữ liệu Quiz từ máy chủ không đúng định dạng.',
      type: AppErrorType.invalidResponse,
    );
  }
}
