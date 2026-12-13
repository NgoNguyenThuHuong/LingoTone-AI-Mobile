import '../../core/errors/api_exception.dart';
import '../../core/http/request_validators.dart';
import 'quiz_repository.dart';

class QuizService {
  QuizService(this._repo);

  final QuizRepository _repo;
  static const Set<String> _validOptions = {'A', 'B', 'C', 'D'};

  Future<Map<String, dynamic>> getArena(String userId) =>
      _repo.getArena(userId);

  Future<Map<String, dynamic>> getLessonQuiz(String rawLessonId) async {
    final lessonId = RequestValidators.parsePositiveInt(
      rawLessonId,
      fieldName: 'lessonId',
    );
    return _repo.getLessonQuiz(lessonId);
  }

  Future<Map<String, dynamic>> submitQuiz({
    required String userId,
    required Map<String, dynamic> body,
  }) async {
    final lessonIdRaw = body['lessonId'];
    final lessonId = lessonIdRaw is int
        ? lessonIdRaw
        : int.tryParse('$lessonIdRaw');
    if (lessonId == null || lessonId <= 0) {
      throw ApiException.badRequest(
        'lessonId must be a positive integer.',
        code: 'INVALID_LESSON_ID',
      );
    }

    final rawAnswers = body['answers'];
    if (rawAnswers is! List || rawAnswers.isEmpty) {
      throw ApiException.badRequest(
        'answers must be a non-empty list.',
        code: 'INVALID_ANSWERS',
      );
    }

    final parsedAnswers = <QuizAnswerInput>[];
    for (final item in rawAnswers) {
      if (item is! Map<String, dynamic>) {
        throw ApiException.badRequest(
          'Each answer must be a JSON object.',
          code: 'INVALID_ANSWERS',
        );
      }
      final qIdRaw = item['questionId'];
      final qId = qIdRaw is int ? qIdRaw : int.tryParse('$qIdRaw');
      if (qId == null || qId <= 0) {
        throw ApiException.badRequest(
          'questionId must be a positive integer.',
          code: 'INVALID_QUESTION_ID',
        );
      }
      final opt = (item['selectedOption'] ?? '')
          .toString()
          .trim()
          .toUpperCase();
      if (!_validOptions.contains(opt)) {
        throw ApiException.badRequest(
          'selectedOption must be A, B, C, or D.',
          code: 'INVALID_SELECTED_OPTION',
        );
      }
      parsedAnswers.add(QuizAnswerInput(questionId: qId, selectedOption: opt));
    }

    final maxComboRaw = body['maxCombo'] ?? 0;
    final maxCombo = maxComboRaw is int
        ? maxComboRaw
        : int.tryParse('$maxComboRaw') ?? -1;
    if (maxCombo < 0) {
      throw ApiException.badRequest(
        'maxCombo must be a non-negative integer.',
        code: 'INVALID_MAX_COMBO',
      );
    }

    return _repo.submitQuiz(
      userId: userId,
      lessonId: lessonId,
      answers: parsedAnswers,
      maxCombo: maxCombo,
    );
  }
}
