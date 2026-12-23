import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/features/quiz/data/quiz_models.dart';
import 'package:lingotone_mobile/features/quiz/data/quiz_providers.dart';
import 'package:lingotone_mobile/features/quiz/data/quiz_repository.dart';
import 'package:lingotone_mobile/features/quiz/presentation/pages/quiz_arena_page.dart';
import 'package:lingotone_mobile/features/quiz/presentation/pages/quiz_play_page.dart';

class _FakeQuizRepository implements QuizRepository {
  @override
  Future<QuizArenaSummary> getArena({CancelToken? cancelToken}) async {
    return const QuizArenaSummary(
      totalQuizzesTaken: 3,
      totalXpEarned: 150,
      completedLessonIds: [1],
      lessonGroups: [
        QuizArenaHskGroup(
          hskLevel: 1,
          lessons: [
            QuizArenaLessonItem(
              lessonId: 1,
              title: 'Bài 1: Xin chào',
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
    return const LessonQuizPayload(
      lessonId: 1,
      lessonTitle: 'Bài 1: Xin chào',
      hskLevel: 1,
      questions: [
        QuizQuestionItem(
          id: 10,
          question: 'Nghĩa của 你好 là gì?',
          optionA: 'Xin chào',
          optionB: 'Tạm biệt',
          optionC: 'Cảm ơn',
          optionD: 'Xin lỗi',
          xpReward: 10,
          questionType: 'meaning',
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
    return const QuizSubmitResult(
      correctCount: 1,
      totalQuestions: 1,
      xpGained: 20,
      totalXp: 170,
      level: 2,
    );
  }
}

void main() {
  group('Issue #18 — Quiz Arena & Quiz Play Widget Tests', () {
    testWidgets('QuizArenaPage renders summary and lesson groups', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quizRepositoryProvider.overrideWithValue(_FakeQuizRepository()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const QuizArenaPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('3 lượt thi'), findsOneWidget);
      expect(find.text('150 XP'), findsOneWidget);
      expect(find.text('Bài 1: Xin chào'), findsOneWidget);
    });

    testWidgets('QuizPlayPage selects answer, submits, and shows result', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quizRepositoryProvider.overrideWithValue(_FakeQuizRepository()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const QuizPlayPage(lessonId: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nghĩa của 你好 là gì?'), findsOneWidget);
      await tester.tap(find.text('Xin chào'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Nộp bài'));
      await tester.pumpAndSettle();

      expect(find.text('Hoàn thành Quiz!'), findsOneWidget);
      expect(find.text('Đúng 1/1 câu (100%)'), findsOneWidget);
      expect(find.text('+20 XP • Tổng: 170 XP (Lv.2)'), findsOneWidget);
    });
  });
}
