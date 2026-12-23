import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../lessons/data/lessons_providers.dart';
import 'quiz_models.dart';
import 'quiz_remote_data_source.dart';
import 'quiz_repository.dart';

final quizRemoteDataSourceProvider = Provider<QuizRemoteDataSource>((ref) {
  return QuizRemoteDataSource(apiClient: ref.watch(dioApiClientProvider));
});

final quizRepositoryProvider = Provider<QuizRepository>((ref) {
  return OnlineQuizRepository(
    remoteDataSource: ref.watch(quizRemoteDataSourceProvider),
  );
});

/// In-memory cached Quiz Arena summary (user-isolated via [authCacheScopeProvider]).
class QuizArenaNotifier extends AsyncNotifier<QuizArenaSummary> {
  @override
  Future<QuizArenaSummary> build() async {
    ref.watch(authCacheScopeProvider);
    final repo = ref.watch(quizRepositoryProvider);
    return repo.getArena();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(quizRepositoryProvider);
      return repo.getArena();
    });
  }
}

final quizArenaProvider =
    AsyncNotifierProvider<QuizArenaNotifier, QuizArenaSummary>(
      QuizArenaNotifier.new,
      retry: (_, _) => null,
    );

/// In-memory cached quiz questions for a specific lesson (user-isolated).
class LessonQuizNotifier extends AsyncNotifier<LessonQuizPayload> {
  LessonQuizNotifier(this.lessonId);

  final int lessonId;

  @override
  Future<LessonQuizPayload> build() async {
    ref.watch(authCacheScopeProvider);
    final repo = ref.watch(quizRepositoryProvider);
    return repo.getLessonQuiz(lessonId);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(quizRepositoryProvider);
      return repo.getLessonQuiz(lessonId);
    });
  }
}

final lessonQuizProvider =
    AsyncNotifierProvider.family<LessonQuizNotifier, LessonQuizPayload, int>(
      LessonQuizNotifier.new,
      retry: (_, _) => null,
    );

/// Interactive Quiz session state consumed by `QuizPlayPage` (`ISS-17`).
class QuizSessionState {
  const QuizSessionState({
    required this.lessonId,
    this.currentIndex = 0,
    this.selectedAnswers = const {},
    this.maxCombo = 0,
    this.isSubmitting = false,
    this.submitResult,
    this.errorMessage,
  });

  final int lessonId;
  final int currentIndex;
  final Map<int, String> selectedAnswers;
  final int maxCombo;
  final bool isSubmitting;
  final QuizSubmitResult? submitResult;
  final String? errorMessage;

  int get answeredCount => selectedAnswers.length;

  bool get isSubmitted => submitResult != null;

  String? selectedOptionFor(int questionId) => selectedAnswers[questionId];

  bool isAllAnswered(int totalQuestions) =>
      totalQuestions > 0 && selectedAnswers.length >= totalQuestions;

  QuizSessionState copyWith({
    int? currentIndex,
    Map<int, String>? selectedAnswers,
    int? maxCombo,
    bool? isSubmitting,
    QuizSubmitResult? submitResult,
    bool clearSubmitResult = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return QuizSessionState(
      lessonId: lessonId,
      currentIndex: currentIndex ?? this.currentIndex,
      selectedAnswers: selectedAnswers ?? this.selectedAnswers,
      maxCombo: maxCombo ?? this.maxCombo,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      submitResult: clearSubmitResult
          ? null
          : (submitResult ?? this.submitResult),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Dynamic Quiz session controller for `QuizPlayPage` (`ISS-17`).
///
/// Tracks selected answers and combo streak, submits answers to PostgreSQL
/// (`POST /api/v1/quiz/submit`), never fakes score/XP on network failure,
/// and invalidates [quizArenaProvider] after HTTP 2xx confirmation.
class QuizSessionNotifier extends Notifier<QuizSessionState> {
  QuizSessionNotifier(this.lessonId);

  final int lessonId;

  @override
  QuizSessionState build() {
    ref.watch(authCacheScopeProvider);
    return QuizSessionState(lessonId: lessonId);
  }

  /// Selects option `A`, `B`, `C`, or `D` for [questionId].
  void selectOption({required int questionId, required String option}) {
    if (state.isSubmitting || state.isSubmitted) return;
    final normalized = option.trim().toUpperCase();
    if (!OnlineQuizRepository.validOptions.contains(normalized)) {
      throw const AppException(
        'Đáp án được chọn phải là A, B, C hoặc D.',
        type: AppErrorType.badRequest,
        code: 'INVALID_SELECTED_OPTION',
      );
    }

    final updated = Map<int, String>.from(state.selectedAnswers)
      ..[questionId] = normalized;
    final nextMaxCombo = updated.length > state.maxCombo
        ? updated.length
        : state.maxCombo;

    state = state.copyWith(
      selectedAnswers: Map.unmodifiable(updated),
      maxCombo: nextMaxCombo,
      clearError: true,
    );
  }

  void nextQuestion(int totalQuestions) {
    if (totalQuestions <= 0) return;
    if (state.currentIndex + 1 < totalQuestions) {
      state = state.copyWith(currentIndex: state.currentIndex + 1);
    }
  }

  void previousQuestion() {
    if (state.currentIndex > 0) {
      state = state.copyWith(currentIndex: state.currentIndex - 1);
    }
  }

  void goToQuestion(int index, int totalQuestions) {
    if (totalQuestions <= 0) return;
    final clamped = index.clamp(0, totalQuestions - 1);
    state = state.copyWith(currentIndex: clamped);
  }

  void reset() {
    state = QuizSessionState(lessonId: lessonId);
  }

  /// Submits answers to `POST /api/v1/quiz/submit` and returns server-confirmed result.
  ///
  /// Preserves selected answers on network failure so the user can retry safely.
  Future<QuizSubmitResult> submit({int? overrideMaxCombo}) async {
    if (state.isSubmitting) {
      throw const AppException(
        'Đang nộp bài Quiz, vui lòng đợi.',
        type: AppErrorType.conflict,
        code: 'SUBMIT_IN_PROGRESS',
      );
    }
    if (state.selectedAnswers.isEmpty) {
      throw const AppException(
        'Bạn cần chọn ít nhất 1 đáp án trước khi nộp bài.',
        type: AppErrorType.badRequest,
        code: 'INVALID_ANSWERS',
      );
    }

    final answers = state.selectedAnswers.entries
        .map(
          (e) =>
              QuizAnswerSubmission(questionId: e.key, selectedOption: e.value),
        )
        .toList();
    final effectiveMaxCombo = overrideMaxCombo ?? state.maxCombo;

    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final repo = ref.read(quizRepositoryProvider);
      final result = await repo.submitQuiz(
        lessonId: lessonId,
        answers: answers,
        maxCombo: effectiveMaxCombo,
      );

      state = state.copyWith(
        isSubmitting: false,
        submitResult: result,
        clearError: true,
      );
      ref.invalidate(quizArenaProvider);
      return result;
    } on AppException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      rethrow;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Không thể nộp bài Quiz. Vui lòng thử lại.',
      );
      rethrow;
    }
  }
}

final quizSessionProvider =
    NotifierProvider.family<QuizSessionNotifier, QuizSessionState, int>(
      QuizSessionNotifier.new,
    );
