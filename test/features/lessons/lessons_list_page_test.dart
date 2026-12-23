import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/features/lessons/data/lesson_models.dart';
import 'package:lingotone_mobile/features/lessons/data/lessons_providers.dart';
import 'package:lingotone_mobile/features/lessons/data/lessons_repository.dart';
import 'package:lingotone_mobile/features/lessons/presentation/pages/hsk_levels_page.dart';
import 'package:lingotone_mobile/features/lessons/presentation/pages/lessons_list_page.dart';

class _FakeLessonsRepository implements LessonsRepository {
  _FakeLessonsRepository({this.levelsLoader, this.lessonsLoader});

  final Future<List<HskLevelSummary>> Function()? levelsLoader;
  final Future<List<LessonSummary>> Function(int? hskLevel)? lessonsLoader;
  int getLessonsCalls = 0;

  @override
  Future<List<HskLevelSummary>> getHskLevels({CancelToken? cancelToken}) {
    return levelsLoader?.call() ?? Future.value(const []);
  }

  @override
  Future<List<LessonSummary>> getLessons({
    int? hskLevel,
    CancelToken? cancelToken,
  }) {
    getLessonsCalls++;
    return lessonsLoader?.call(hskLevel) ?? Future.value(const []);
  }

  @override
  Future<LessonCompletionResult> completeLesson(
    int lessonId, {
    CancelToken? cancelToken,
  }) => throw UnimplementedError();

  @override
  Future<List<DialogueItem>> getDialogues({
    int? lessonId,
    CancelToken? cancelToken,
  }) => throw UnimplementedError();

  @override
  Future<List<GrammarPointItem>> getGrammar({
    int? lessonId,
    CancelToken? cancelToken,
  }) => throw UnimplementedError();

  @override
  Future<LessonDetail> getLessonDetail(
    int lessonId, {
    CancelToken? cancelToken,
  }) => throw UnimplementedError();

  @override
  Future<List<VocabularyItem>> getVocabularies({
    int? lessonId,
    String? search,
    int page = 1,
    int pageSize = 50,
    CancelToken? cancelToken,
  }) => throw UnimplementedError();
}

const _sampleLessons = [
  LessonSummary(
    id: 1,
    title: 'Xin chào - 你好',
    description: 'Chào hỏi cơ bản HSK 1',
    orderIndex: 1,
    hskLevel: 1,
    imageUrl: null,
    isCompleted: true,
    completionPercent: 100,
  ),
  LessonSummary(
    id: 2,
    title: 'Gia đình - 家人',
    description: 'Từ vựng gia đình HSK 2',
    orderIndex: 2,
    hskLevel: 2,
    imageUrl: null,
    isCompleted: false,
    completionPercent: 0,
  ),
];

void main() {
  group('Issue #16 — HSK Levels & Lessons List Widget Tests', () {
    testWidgets('LessonsListPage renders loading state', (
      WidgetTester tester,
    ) async {
      final completer = Completer<List<LessonSummary>>();
      final repo = _FakeLessonsRepository(
        lessonsLoader: (_) => completer.future,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [lessonsRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const LessonsListPage(),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Đang tải danh sách bài học...'), findsOneWidget);
    });

    testWidgets(
      'LessonsListPage filters by HSK 1-6 chip, searches, and shows completion badge',
      (WidgetTester tester) async {
        final repo = _FakeLessonsRepository(
          lessonsLoader: (lvl) async {
            if (lvl == null) return _sampleLessons;
            return _sampleLessons.where((e) => e.hskLevel == lvl).toList();
          },
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [lessonsRepositoryProvider.overrideWithValue(repo)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LessonsListPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Xin chào - 你好'), findsOneWidget);
        expect(find.text('Gia đình - 家人'), findsOneWidget);
        expect(find.text('Đã hoàn thành'), findsOneWidget);
        expect(find.text('Chưa hoàn thành'), findsOneWidget);

        // Filter HSK 2
        await tester.tap(find.widgetWithText(FilterChip, 'HSK 2'));
        await tester.pumpAndSettle();
        expect(find.text('Xin chào - 你好'), findsNothing);
        expect(find.text('Gia đình - 家人'), findsOneWidget);

        // Search empty
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Tìm kiếm bài học'),
          'khong_ton_tai',
        );
        await tester.pumpAndSettle();
        expect(find.text('Không tìm thấy bài học phù hợp'), findsOneWidget);
      },
    );

    testWidgets('LessonsListPage renders ErrorState and retries on tap', (
      WidgetTester tester,
    ) async {
      var fail = true;
      final repo = _FakeLessonsRepository(
        lessonsLoader: (_) async {
          if (fail) throw Exception('Lỗi mạng');
          return _sampleLessons;
        },
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [lessonsRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const LessonsListPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Không thể tải bài học'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(repo.getLessonsCalls, 2);
      expect(find.text('Xin chào - 你好'), findsOneWidget);
    });

    testWidgets('HskLevelsPage renders HSK 1-6 summaries', (
      WidgetTester tester,
    ) async {
      final repo = _FakeLessonsRepository(
        levelsLoader: () async => const [
          HskLevelSummary(
            level: 1,
            totalLessons: 10,
            completedLessons: 4,
            totalWords: 150,
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [lessonsRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const HskLevelsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('HSK 1'), findsOneWidget);
      expect(find.text('4/10 bài • 150 từ vựng'), findsOneWidget);
      expect(find.text('40%'), findsOneWidget);
    });

    testWidgets(
      'LessonsListPage renders on 320x568 with 1.5x text scale without overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final repo = _FakeLessonsRepository(
          lessonsLoader: (_) async => _sampleLessons,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [lessonsRepositoryProvider.overrideWithValue(repo)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
                child: const LessonsListPage(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
