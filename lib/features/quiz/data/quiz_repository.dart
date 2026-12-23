import 'package:dio/dio.dart';

import '../../../core/errors/app_exception.dart';
import 'quiz_models.dart';
import 'quiz_remote_data_source.dart';

/// Repository contract for online-first Quiz Arena & submission.
abstract interface class QuizRepository {
  Future<QuizArenaSummary> getArena({CancelToken? cancelToken});

  Future<LessonQuizPayload> getLessonQuiz(
    int lessonId, {
    CancelToken? cancelToken,
  });

  Future<QuizSubmitResult> submitQuiz({
    required int lessonId,
    required List<QuizAnswerSubmission> answers,
    required int maxCombo,
    CancelToken? cancelToken,
  });
}

/// Online-first [QuizRepository] backed by Dart Shelf Backend (`/api/v1/quiz/*`).
class OnlineQuizRepository implements QuizRepository {
  OnlineQuizRepository({required this.remoteDataSource});

  final QuizRemoteDataSource remoteDataSource;
  static const Set<String> validOptions = {'A', 'B', 'C', 'D'};

  @override
  Future<QuizArenaSummary> getArena({CancelToken? cancelToken}) {
    return remoteDataSource.fetchArena(cancelToken: cancelToken);
  }

  @override
  Future<LessonQuizPayload> getLessonQuiz(
    int lessonId, {
    CancelToken? cancelToken,
  }) {
    if (lessonId <= 0) {
      throw const AppException(
        'Mã bài học không hợp lệ.',
        type: AppErrorType.badRequest,
        code: 'INVALID_LESSON_ID',
      );
    }
    return remoteDataSource.fetchLessonQuiz(lessonId, cancelToken: cancelToken);
  }

  @override
  Future<QuizSubmitResult> submitQuiz({
    required int lessonId,
    required List<QuizAnswerSubmission> answers,
    required int maxCombo,
    CancelToken? cancelToken,
  }) {
    if (lessonId <= 0) {
      throw const AppException(
        'Mã bài học không hợp lệ.',
        type: AppErrorType.badRequest,
        code: 'INVALID_LESSON_ID',
      );
    }
    if (answers.isEmpty) {
      throw const AppException(
        'Bạn cần chọn ít nhất 1 đáp án trước khi nộp bài.',
        type: AppErrorType.badRequest,
        code: 'INVALID_ANSWERS',
      );
    }
    if (maxCombo < 0) {
      throw const AppException(
        'Giá trị maxCombo không hợp lệ.',
        type: AppErrorType.badRequest,
        code: 'INVALID_MAX_COMBO',
      );
    }

    final seenIds = <int>{};
    final normalized = <QuizAnswerSubmission>[];
    for (final ans in answers) {
      if (ans.questionId <= 0) {
        throw const AppException(
          'Mã câu hỏi không hợp lệ.',
          type: AppErrorType.badRequest,
          code: 'INVALID_QUESTION_ID',
        );
      }
      if (!seenIds.add(ans.questionId)) {
        throw const AppException(
          'Phát hiện câu trả lời bị trùng lặp.',
          type: AppErrorType.badRequest,
          code: 'DUPLICATE_QUESTION_ANSWER',
        );
      }
      final opt = ans.selectedOption.trim().toUpperCase();
      if (!validOptions.contains(opt)) {
        throw const AppException(
          'Đáp án được chọn phải là A, B, C hoặc D.',
          type: AppErrorType.badRequest,
          code: 'INVALID_SELECTED_OPTION',
        );
      }
      normalized.add(
        QuizAnswerSubmission(questionId: ans.questionId, selectedOption: opt),
      );
    }

    return remoteDataSource.submitQuiz(
      lessonId: lessonId,
      answers: normalized,
      maxCombo: maxCombo,
      cancelToken: cancelToken,
    );
  }
}
