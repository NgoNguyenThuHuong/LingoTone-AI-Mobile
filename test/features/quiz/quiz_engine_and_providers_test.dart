import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/core/errors/app_exception.dart';
import 'package:lingotone_mobile/core/network/dio_api_client.dart';
import 'package:lingotone_mobile/core/storage/secure_token_storage.dart';
import 'package:lingotone_mobile/features/auth/data/auth_models.dart';
import 'package:lingotone_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:lingotone_mobile/features/quiz/data/quiz_models.dart';
import 'package:lingotone_mobile/features/quiz/data/quiz_providers.dart';
import 'package:lingotone_mobile/features/quiz/data/quiz_remote_data_source.dart';
import 'package:lingotone_mobile/features/quiz/data/quiz_repository.dart';
import 'package:lingotone_mobile/features/quiz/domain/quiz_combo_calculator.dart';

class _InMemoryTokenStorage implements TokenStorage {
  AuthSession? _session;

  @override
  Future<void> clearSession() async => _session = null;

  @override
  Future<String?> readAccessToken() async => _session?.accessToken;

  @override
  Future<String?> readRefreshToken() async => _session?.refreshToken;

  @override
  Future<AuthSession?> readSession() async => _session;

  @override
  Future<void> saveSession(AuthSession session) async => _session = session;
}

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this._onFetch);

  final Future<ResponseBody> Function(RequestOptions options) _onFetch;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _onFetch(options);
}

ResponseBody _jsonResponse(Map<String, dynamic> body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

class _MutableAuthController extends AuthController {
  _MutableAuthController(this._initial);

  final AuthState _initial;

  @override
  AuthState build() => _initial;

  void setAuth(AuthState next) => state = next;

  @override
  Future<void> logout() async {
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

AuthUserModel _user(String id) => AuthUserModel(
  id: id,
  email: '$id@example.test',
  displayName: 'User $id',
  authProvider: 'local',
  xp: 0,
  level: 1,
  streak: 0,
);

class _FakeQuizRepository implements QuizRepository {
  int arenaCalls = 0;
  int submitCalls = 0;
  bool failSubmit = false;
  int completedCount = 0;
  List<QuizAnswerSubmission>? lastAnswers;
  int? lastMaxCombo;

  @override
  Future<QuizArenaSummary> getArena({CancelToken? cancelToken}) async {
    arenaCalls++;
    return QuizArenaSummary(
      totalQuizzesTaken: completedCount,
      totalXpEarned: completedCount * 66,
      completedLessonIds: completedCount > 0 ? const [1] : const [],
      lessonGroups: const [
        QuizArenaHskGroup(
          hskLevel: 1,
          lessons: [
            QuizArenaLessonItem(
              lessonId: 1,
              title: 'Bài 1',
              hskLevel: 1,
              questionCount: 2,
            ),
          ],
        ),
      ],
    );
  }

  @override
  Future<LessonQuizPayload> getLessonQuiz(
    int lessonId, {
    CancelToken? cancelToken,
  }) async {
    return LessonQuizPayload(
      lessonId: lessonId,
      lessonTitle: 'Bài $lessonId',
      hskLevel: 1,
      questions: const [
        QuizQuestionItem(
          id: 10,
          question: '"你好" nghĩa là gì?',
          optionA: 'Xin chào',
          optionB: 'Tạm biệt',
          optionC: 'Cảm ơn',
          optionD: 'Xin lỗi',
          xpReward: 20,
          questionType: 'multiple_choice',
        ),
        QuizQuestionItem(
          id: 11,
          question: '"谢谢" nghĩa là gì?',
          optionA: 'Xin chào',
          optionB: 'Cảm ơn',
          optionC: 'Không có gì',
          optionD: 'Hẹn gặp lại',
          xpReward: 20,
          questionType: 'multiple_choice',
        ),
      ],
    );
  }

  @override
  Future<QuizSubmitResult> submitQuiz({
    required int lessonId,
    required List<QuizAnswerSubmission> answers,
    required int maxCombo,
    CancelToken? cancelToken,
  }) async {
    submitCalls++;
    lastAnswers = answers;
    lastMaxCombo = maxCombo;
    if (failSubmit) {
      throw const AppException(
        'Không thể kết nối tới máy chủ.',
        type: AppErrorType.network,
      );
    }
    completedCount++;
    return const QuizSubmitResult(
      correctCount: 2,
      totalQuestions: 2,
      xpGained: 44,
      totalXp: 44,
      level: 1,
    );
  }
}

void main() {
  group('QuizComboCalculator (matching Backend Combo XP)', () {
    test('tracks streak, resets on wrong answer, and calculates bonus XP', () {
      final result = QuizComboCalculator.evaluateSequence([
        (isCorrect: true, xpReward: 20), // combo 1, max 1
        (isCorrect: true, xpReward: 20), // combo 2, max 2
        (isCorrect: true, xpReward: 20), // combo 3, max 3
        (isCorrect: false, xpReward: 20), // combo 0, max 3
        (isCorrect: true, xpReward: 20), // combo 1, max 3
      ]);

      expect(result.currentCombo, 1);
      expect(result.maxCombo, 3);
      expect(result.correctCount, 4);
      expect(result.answeredCount, 5);
      expect(result.baseXp, 80);
      expect(result.comboBonusXp, 6); // 3 * 2
      expect(result.totalXp, 86);
    });

    test(
      'clamps maxCombo by correctCount to match Backend anti-cheat rule',
      () {
        expect(
          QuizComboCalculator.calculateComboBonusXp(
            maxCombo: 10,
            correctCount: 2,
          ),
          4,
        );
        expect(
          QuizComboCalculator.calculateTotalXp(
            baseXp: 40,
            maxCombo: 10,
            correctCount: 2,
          ),
          44,
        );
        expect(
          QuizComboCalculator.calculateComboBonusXp(
            maxCombo: 5,
            correctCount: 0,
          ),
          0,
        );
      },
    );
  });

  group('OnlineQuizRepository (DioApiClient)', () {
    test('fetches arena/lesson quiz, validates inputs, and submits answers', () async {
      final storage = _InMemoryTokenStorage();
      await storage.saveSession(
        AuthSession(
          accessToken: 'jwt-quiz',
          refreshToken: 'ref-quiz',
          expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 15)),
          userId: 'u1',
          email: 'u1@example.test',
        ),
      );

      final adapter = _MockAdapter((options) async {
        switch (options.path) {
          case '/api/v1/quiz/arena':
            return _jsonResponse({
              'success': true,
              'message': 'OK',
              'isFallback': false,
              'data': {
                'totalQuizzesTaken': 2,
                'totalXpEarned': 88,
                'completedLessonIds': [1],
                'lessonGroups': [
                  {
                    'hskLevel': 1,
                    'lessons': [
                      {
                        'lessonId': 1,
                        'title': 'Bài 1',
                        'hskLevel': 1,
                        'questionCount': 2,
                      },
                    ],
                  },
                ],
              },
            });
          case '/api/v1/quiz/lesson/1':
            return _jsonResponse({
              'success': true,
              'message': 'OK',
              'isFallback': false,
              'data': {
                'lessonId': 1,
                'lessonTitle': 'Bài 1',
                'hskLevel': 1,
                'questions': [
                  {
                    'id': 10,
                    'question': '你好?',
                    'optionA': 'Xin chào',
                    'optionB': 'Tạm biệt',
                    'optionC': 'Cảm ơn',
                    'optionD': 'Xin lỗi',
                    'xpReward': 20,
                    'questionType': 'multiple_choice',
                  },
                ],
              },
            });
          case '/api/v1/quiz/submit':
            return _jsonResponse({
              'success': true,
              'message': 'Quiz submitted.',
              'isFallback': false,
              'data': {
                'correctCount': 1,
                'totalQuestions': 1,
                'xpGained': 22,
                'totalXp': 110,
                'level': 2,
              },
            });
          default:
            return _jsonResponse({
              'success': false,
              'message': 'Not found',
            }, statusCode: 404);
        }
      });

      final client = DioApiClient(
        tokenStorage: storage,
        baseUrl: 'http://10.0.2.2:8080',
        environment: 'dev',
        httpClientAdapter: adapter,
      );
      final repo = OnlineQuizRepository(
        remoteDataSource: QuizRemoteDataSource(apiClient: client),
      );

      final arena = await repo.getArena();
      expect(arena.totalQuizzesTaken, 2);
      expect(arena.isLessonCompleted(1), isTrue);

      final quiz = await repo.getLessonQuiz(1);
      expect(quiz.questions.first.options['A'], 'Xin chào');

      final submitted = await repo.submitQuiz(
        lessonId: 1,
        answers: const [
          QuizAnswerSubmission(questionId: 10, selectedOption: 'a'),
        ],
        maxCombo: 1,
      );
      expect(submitted.xpGained, 22);
      expect(submitted.level, 2);

      // Validation checks: empty answers, duplicate questionId, invalid option.
      expect(
        () => repo.submitQuiz(lessonId: 1, answers: const [], maxCombo: 0),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', 'INVALID_ANSWERS'),
        ),
      );
      expect(
        () => repo.submitQuiz(
          lessonId: 1,
          answers: const [
            QuizAnswerSubmission(questionId: 10, selectedOption: 'A'),
            QuizAnswerSubmission(questionId: 10, selectedOption: 'B'),
          ],
          maxCombo: 0,
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            'DUPLICATE_QUESTION_ANSWER',
          ),
        ),
      );
      expect(
        () => repo.submitQuiz(
          lessonId: 1,
          answers: const [
            QuizAnswerSubmission(questionId: 10, selectedOption: 'Z'),
          ],
          maxCombo: 0,
        ),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            'INVALID_SELECTED_OPTION',
          ),
        ),
      );
    });
  });

  group('QuizSessionNotifier & Auth Isolation', () {
    test('preserves answers on failed submit, invalidates arena on 2xx, and resets on logout', () async {
      final fakeRepo = _FakeQuizRepository()..failSubmit = true;
      final authCtrl = _MutableAuthController(
        AuthState(status: AuthStatus.authenticated, user: _user('user-q')),
      );

      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => authCtrl),
          quizRepositoryProvider.overrideWithValue(fakeRepo),
        ],
      );
      addTearDown(container.dispose);

      final subArena = container.listen(quizArenaProvider, (_, _) {});
      final subSession = container.listen(quizSessionProvider(1), (_, _) {});
      addTearDown(() {
        subArena.close();
        subSession.close();
      });

      await container.read(quizArenaProvider.future);
      expect(fakeRepo.arenaCalls, 1);

      final ctrl = container.read(quizSessionProvider(1).notifier);
      ctrl.selectOption(questionId: 10, option: 'a');
      ctrl.nextQuestion(2);
      ctrl.selectOption(questionId: 11, option: 'B');

      final midState = container.read(quizSessionProvider(1));
      expect(midState.currentIndex, 1);
      expect(midState.answeredCount, 2);
      expect(midState.maxCombo, 2);

      // Network failure keeps selectedAnswers intact and does not fake submitResult.
      await expectLater(() => ctrl.submit(), throwsA(isA<AppException>()));
      final errState = container.read(quizSessionProvider(1));
      expect(errState.submitResult, isNull);
      expect(errState.answeredCount, 2);
      expect(errState.errorMessage, isNotNull);

      // Retry after network recovers -> 2xx saves result and invalidates quizArenaProvider.
      fakeRepo.failSubmit = false;
      final result = await ctrl.submit();
      expect(result.xpGained, 44);
      expect(fakeRepo.lastMaxCombo, 2);
      expect(container.read(quizSessionProvider(1)).isSubmitted, isTrue);

      final refreshedArena = await container.read(quizArenaProvider.future);
      expect(refreshedArena.totalQuizzesTaken, 1);
      expect(fakeRepo.arenaCalls, 2);

      // Logging out resets session answers completely.
      await authCtrl.logout();
      expect(container.read(quizSessionProvider(1)).answeredCount, 0);
    });
  });
}
