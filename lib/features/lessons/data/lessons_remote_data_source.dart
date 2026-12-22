import 'package:dio/dio.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/dio_api_client.dart';
import 'lesson_models.dart';

/// Online-first remote data source for HSK levels, lessons, vocabularies, grammar, and dialogues.
///
/// Always communicates exclusively with the Dart Shelf Backend via [DioApiClient].
class LessonsRemoteDataSource {
  LessonsRemoteDataSource({required this.apiClient});

  final DioApiClient apiClient;

  Future<List<HskLevelSummary>> fetchHskLevels({
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<List<HskLevelSummary>>(
      'GET',
      ApiEndpoints.hskLevels,
      cancelToken: cancelToken,
      parser: (data) => _parseList(data, HskLevelSummary.fromJson),
    );
    return envelope.data;
  }

  Future<List<LessonSummary>> fetchLessons({
    int? hskLevel,
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<List<LessonSummary>>(
      'GET',
      ApiEndpoints.lessons,
      queryParameters: hskLevel == null ? null : {'hskLevel': hskLevel},
      cancelToken: cancelToken,
      parser: (data) => _parseList(data, LessonSummary.fromJson),
    );
    return envelope.data;
  }

  Future<LessonDetail> fetchLessonDetail(
    int lessonId, {
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<LessonDetail>(
      'GET',
      ApiEndpoints.lessonDetail(lessonId),
      cancelToken: cancelToken,
      parser: (data) => LessonDetail.fromJson(_expectMap(data)),
    );
    return envelope.data;
  }

  /// Sends `POST /api/v1/lessons/{id}/complete` and returns server-verified XP & level.
  ///
  /// Never fabricates local XP/progress when the server request fails.
  Future<LessonCompletionResult> completeLesson(
    int lessonId, {
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<LessonCompletionResult>(
      'POST',
      ApiEndpoints.completeLesson(lessonId),
      cancelToken: cancelToken,
      parser: (data) => LessonCompletionResult.fromJson(_expectMap(data)),
    );
    return envelope.data;
  }

  Future<List<VocabularyItem>> fetchVocabularies({
    int? lessonId,
    String? search,
    int page = 1,
    int pageSize = 50,
    CancelToken? cancelToken,
  }) async {
    final query = <String, dynamic>{
      'page': page,
      'pageSize': pageSize,
      'lessonId': ?lessonId,
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
    };
    final envelope = await apiClient.requestTyped<List<VocabularyItem>>(
      'GET',
      ApiEndpoints.vocabularies,
      queryParameters: query,
      cancelToken: cancelToken,
      parser: (data) => _parseList(data, VocabularyItem.fromJson),
    );
    return envelope.data;
  }

  Future<List<GrammarPointItem>> fetchGrammar({
    int? lessonId,
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<List<GrammarPointItem>>(
      'GET',
      ApiEndpoints.grammar,
      queryParameters: lessonId == null ? null : {'lessonId': lessonId},
      cancelToken: cancelToken,
      parser: (data) => _parseList(data, GrammarPointItem.fromJson),
    );
    return envelope.data;
  }

  Future<List<DialogueItem>> fetchDialogues({
    int? lessonId,
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<List<DialogueItem>>(
      'GET',
      ApiEndpoints.dialogues,
      queryParameters: lessonId == null ? null : {'lessonId': lessonId},
      cancelToken: cancelToken,
      parser: (data) => _parseList(data, DialogueItem.fromJson),
    );
    return envelope.data;
  }

  static List<T> _parseList<T>(
    dynamic raw,
    T Function(Map<String, dynamic> json) fromJson,
  ) {
    if (raw is! List) {
      throw const AppException(
        'Dữ liệu danh sách từ máy chủ không đúng định dạng.',
        type: AppErrorType.invalidResponse,
      );
    }
    return raw.map((item) => fromJson(_expectMap(item))).toList();
  }

  static Map<String, dynamic> _expectMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((key, value) => MapEntry(key.toString(), value));
    }
    throw const AppException(
      'Dữ liệu đối tượng từ máy chủ không đúng định dạng.',
      type: AppErrorType.invalidResponse,
    );
  }
}
