import 'package:dio/dio.dart';

import '../../../core/errors/app_exception.dart';
import 'lesson_models.dart';
import 'lessons_remote_data_source.dart';

/// Repository contract for online-first lesson data access (no SQLite/offline DB).
abstract interface class LessonsRepository {
  Future<List<HskLevelSummary>> getHskLevels({CancelToken? cancelToken});

  Future<List<LessonSummary>> getLessons({
    int? hskLevel,
    CancelToken? cancelToken,
  });

  Future<LessonDetail> getLessonDetail(
    int lessonId, {
    CancelToken? cancelToken,
  });

  Future<LessonCompletionResult> completeLesson(
    int lessonId, {
    CancelToken? cancelToken,
  });

  Future<List<VocabularyItem>> getVocabularies({
    int? lessonId,
    String? search,
    int page = 1,
    int pageSize = 50,
    CancelToken? cancelToken,
  });

  Future<List<GrammarPointItem>> getGrammar({
    int? lessonId,
    CancelToken? cancelToken,
  });

  Future<List<DialogueItem>> getDialogues({
    int? lessonId,
    CancelToken? cancelToken,
  });
}

/// Online-first [LessonsRepository] backed directly by [LessonsRemoteDataSource].
class OnlineLessonsRepository implements LessonsRepository {
  OnlineLessonsRepository({required LessonsRemoteDataSource remoteDataSource})
    : _remote = remoteDataSource;

  final LessonsRemoteDataSource _remote;

  @override
  Future<List<HskLevelSummary>> getHskLevels({CancelToken? cancelToken}) {
    return _remote.fetchHskLevels(cancelToken: cancelToken);
  }

  @override
  Future<List<LessonSummary>> getLessons({
    int? hskLevel,
    CancelToken? cancelToken,
  }) {
    if (hskLevel != null && (hskLevel < 1 || hskLevel > 6)) {
      throw const AppException(
        'Cấp độ HSK phải nằm trong khoảng 1 đến 6.',
        type: AppErrorType.badRequest,
        code: 'INVALID_HSK_LEVEL',
      );
    }
    return _remote.fetchLessons(hskLevel: hskLevel, cancelToken: cancelToken);
  }

  @override
  Future<LessonDetail> getLessonDetail(
    int lessonId, {
    CancelToken? cancelToken,
  }) {
    _validatePositiveId(lessonId, 'lessonId');
    return _remote.fetchLessonDetail(lessonId, cancelToken: cancelToken);
  }

  @override
  Future<LessonCompletionResult> completeLesson(
    int lessonId, {
    CancelToken? cancelToken,
  }) {
    _validatePositiveId(lessonId, 'lessonId');
    return _remote.completeLesson(lessonId, cancelToken: cancelToken);
  }

  @override
  Future<List<VocabularyItem>> getVocabularies({
    int? lessonId,
    String? search,
    int page = 1,
    int pageSize = 50,
    CancelToken? cancelToken,
  }) {
    if (lessonId != null) {
      _validatePositiveId(lessonId, 'lessonId');
    }
    if (page < 1) {
      throw const AppException(
        'Số trang phải lớn hơn hoặc bằng 1.',
        type: AppErrorType.badRequest,
        code: 'INVALID_PAGE',
      );
    }
    if (pageSize < 1 || pageSize > 100) {
      throw const AppException(
        'Kích thước trang phải nằm trong khoảng 1 đến 100.',
        type: AppErrorType.badRequest,
        code: 'INVALID_PAGE_SIZE',
      );
    }
    return _remote.fetchVocabularies(
      lessonId: lessonId,
      search: search,
      page: page,
      pageSize: pageSize,
      cancelToken: cancelToken,
    );
  }

  @override
  Future<List<GrammarPointItem>> getGrammar({
    int? lessonId,
    CancelToken? cancelToken,
  }) {
    if (lessonId != null) {
      _validatePositiveId(lessonId, 'lessonId');
    }
    return _remote.fetchGrammar(lessonId: lessonId, cancelToken: cancelToken);
  }

  @override
  Future<List<DialogueItem>> getDialogues({
    int? lessonId,
    CancelToken? cancelToken,
  }) {
    if (lessonId != null) {
      _validatePositiveId(lessonId, 'lessonId');
    }
    return _remote.fetchDialogues(lessonId: lessonId, cancelToken: cancelToken);
  }

  /// Pure helper for local search filtering on cached lesson lists (`ISS-15`).
  static List<LessonSummary> filterLessonsByQuery(
    List<LessonSummary> lessons,
    String query,
  ) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return lessons;
    return lessons
        .where(
          (lesson) =>
              lesson.title.toLowerCase().contains(normalized) ||
              lesson.description.toLowerCase().contains(normalized),
        )
        .toList();
  }

  static void _validatePositiveId(int value, String fieldName) {
    if (value <= 0) {
      throw AppException(
        '$fieldName phải là số nguyên dương.',
        type: AppErrorType.badRequest,
        code: 'INVALID_${fieldName.toUpperCase()}',
      );
    }
  }
}
