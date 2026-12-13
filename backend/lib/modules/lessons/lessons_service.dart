import '../../core/http/request_validators.dart';
import 'lessons_dtos.dart';
import 'lessons_repository.dart';

class LessonsService {
  LessonsService(this._repo);

  final LessonsRepository _repo;

  Future<List<HskLevelSummaryDto>> getHskLevels({String? userId}) =>
      _repo.getHskLevels(userId: userId);

  Future<List<LessonDto>> getLessons({
    String? hskLevelRaw,
    String? userId,
  }) async {
    final hskLevel = RequestValidators.parseOptionalHskLevel(hskLevelRaw);
    return _repo.getLessons(hskLevel: hskLevel, userId: userId);
  }

  Future<Map<String, dynamic>> getLessonDetail(
    String rawId, {
    String? userId,
  }) async {
    final lessonId = RequestValidators.parsePositiveInt(
      rawId,
      fieldName: 'lessonId',
    );
    return _repo.getLessonDetail(lessonId, userId: userId);
  }

  Future<Map<String, dynamic>> completeLesson({
    required String userId,
    required String rawId,
  }) async {
    final lessonId = RequestValidators.parsePositiveInt(
      rawId,
      fieldName: 'lessonId',
    );
    return _repo.completeLesson(userId: userId, lessonId: lessonId);
  }

  Future<List<VocabularyDto>> getVocabularies(
    Map<String, String> queryParams,
  ) async {
    final lessonId = RequestValidators.parseOptionalPositiveInt(
      queryParams['lessonId'],
      fieldName: 'lessonId',
    );
    final paging = RequestValidators.parsePagination(
      queryParams,
      defaultPageSize: 50,
    );
    return _repo.getVocabularies(
      lessonId: lessonId,
      search: queryParams['search'],
      limit: paging.pageSize,
      offset: paging.offset,
    );
  }

  Future<List<GrammarPointDto>> getGrammar(
    Map<String, String> queryParams,
  ) async {
    final lessonId = RequestValidators.parseOptionalPositiveInt(
      queryParams['lessonId'],
      fieldName: 'lessonId',
    );
    return _repo.getGrammar(lessonId: lessonId);
  }

  Future<List<DialogueDto>> getDialogues(
    Map<String, String> queryParams,
  ) async {
    final lessonId = RequestValidators.parseOptionalPositiveInt(
      queryParams['lessonId'],
      fieldName: 'lessonId',
    );
    return _repo.getDialogues(lessonId: lessonId);
  }
}
