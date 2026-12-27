import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/core/services/tts_service.dart';
import 'package:lingotone_mobile/features/lessons/data/lesson_models.dart';
import 'package:lingotone_mobile/features/lessons/data/lessons_providers.dart';
import 'package:lingotone_mobile/features/lessons/data/lessons_repository.dart';
import 'package:lingotone_mobile/features/lessons/presentation/pages/lesson_detail_page.dart';

class _FakeTtsEngine implements TtsEngineAdapter {
  final List<String> spokenTexts = [];

  @override
  Future<dynamic> awaitSpeakCompletion(bool awaitCompletion) async => 1;

  @override
  Future<dynamic> getVoices() async => const [
    {'name': 'zh-cn-x-ssa', 'locale': 'zh-CN'},
  ];

  @override
  Future<dynamic> isLanguageAvailable(String language) async => 1;

  @override
  Future<dynamic> setLanguage(String language) async => 1;

  @override
  Future<dynamic> setPitch(double pitch) async => 1;

  @override
  Future<dynamic> setSpeechRate(double rate) async => 1;

  @override
  Future<dynamic> setVolume(double volume) async => 1;

  @override
  Future<dynamic> speak(String text) async {
    spokenTexts.add(text);
    return 1;
  }

  @override
  Future<dynamic> stop() async => 1;
}

class _FakeLessonDetailRepository implements LessonsRepository {
  _FakeLessonDetailRepository({required this.detailLoader, this.onComplete});

  final Future<LessonDetail> Function(int lessonId) detailLoader;
  final Future<LessonCompletionResult> Function(int lessonId)? onComplete;

  @override
  Future<LessonDetail> getLessonDetail(
    int lessonId, {
    CancelToken? cancelToken,
  }) => detailLoader(lessonId);

  @override
  Future<LessonCompletionResult> completeLesson(
    int lessonId, {
    CancelToken? cancelToken,
  }) async {
    if (onComplete != null) return onComplete!(lessonId);
    return const LessonCompletionResult(xpEarned: 100, totalXp: 100, level: 1);
  }

  @override
  Future<List<HskLevelSummary>> getHskLevels({CancelToken? cancelToken}) =>
      Future.value(const []);

  @override
  Future<List<LessonSummary>> getLessons({
    int? hskLevel,
    CancelToken? cancelToken,
  }) => Future.value(const []);

  @override
  Future<List<DialogueItem>> getDialogues({
    int? lessonId,
    CancelToken? cancelToken,
  }) => Future.value(const []);

  @override
  Future<List<GrammarPointItem>> getGrammar({
    int? lessonId,
    CancelToken? cancelToken,
  }) => Future.value(const []);

  @override
  Future<List<VocabularyItem>> getVocabularies({
    int? lessonId,
    String? search,
    int page = 1,
    int pageSize = 50,
    CancelToken? cancelToken,
  }) => Future.value(const []);
}

const _sampleDetail = LessonDetail(
  lesson: LessonSummary(
    id: 1,
    title: 'Bài 1: Xin chào',
    description: 'Chào hỏi cơ bản',
    orderIndex: 1,
    hskLevel: 1,
    imageUrl: null,
    isCompleted: false,
    completionPercent: 0,
  ),
  isCompleted: false,
  vocabularies: [
    VocabularyItem(
      id: 1,
      lessonId: 1,
      chinese: '你好',
      pinyin: 'nǐ hǎo',
      vietnamese: 'Xin chào',
    ),
  ],
  grammarPoints: [
    GrammarPointItem(
      id: 1,
      lessonId: 1,
      title: 'Câu chào với 好',
      pattern: 'Chủ ngữ + 好',
      explanation: 'Dùng để chào hỏi lịch sự.',
      example: '老师好',
      examplePinyin: 'lǎoshī hǎo',
      exampleMeaning: 'Chào thầy/cô',
    ),
  ],
  dialogues: [
    DialogueItem(
      id: 1,
      lessonId: 1,
      title: 'Gặp gỡ lần đầu',
      lines: [
        DialogueLineItem(
          id: 1,
          lineOrder: 1,
          speaker: 'A',
          hanzi: '你好！',
          pinyin: 'Nǐ hǎo!',
          meaningVi: 'Xin chào!',
        ),
      ],
    ),
  ],
);

void main() {
  group('Issue #17 — LessonDetailPage Widget Tests', () {
    testWidgets('renders loading state while fetching lesson detail', (
      WidgetTester tester,
    ) async {
      final completer = Completer<LessonDetail>();
      final repo = _FakeLessonDetailRepository(
        detailLoader: (_) => completer.future,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [lessonsRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const LessonDetailPage(lessonId: 1),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Đang tải chi tiết bài học...'), findsOneWidget);
    });

    testWidgets(
      'switches between 3 tabs, speaks TTS, and completes lesson (+100 XP)',
      (WidgetTester tester) async {
        final fakeEngine = _FakeTtsEngine();
        final ttsService = TtsService(engine: fakeEngine);
        var completed = false;
        final repo = _FakeLessonDetailRepository(
          detailLoader: (_) async => _sampleDetail,
          onComplete: (_) async {
            completed = true;
            return const LessonCompletionResult(
              xpEarned: 100,
              totalXp: 250,
              level: 2,
            );
          },
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              lessonsRepositoryProvider.overrideWithValue(repo),
              ttsServiceProvider.overrideWithValue(ttsService),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const LessonDetailPage(lessonId: 1),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tab 1: Từ vựng + TTS
        expect(find.text('你好'), findsOneWidget);
        expect(find.text('nǐ hǎo'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.volume_up_outlined).first);
        await tester.pumpAndSettle();
        expect(fakeEngine.spokenTexts, contains('你好'));

        // Tab 2: Ngữ pháp
        await tester.tap(find.text('Ngữ pháp'));
        await tester.pumpAndSettle();
        expect(find.text('Câu chào với 好'), findsOneWidget);

        // Tab 3: Hội thoại
        await tester.tap(find.text('Hội thoại'));
        await tester.pumpAndSettle();
        expect(find.text('Gặp gỡ lần đầu'), findsOneWidget);

        // Complete button
        await tester.tap(find.text('Hoàn thành bài học (+100 XP)'));
        await tester.pumpAndSettle();
        expect(completed, isTrue);
        expect(find.textContaining('+100 XP (Tổng: 250 XP)'), findsOneWidget);
      },
    );

    testWidgets('renders ErrorState and retries on tap', (
      WidgetTester tester,
    ) async {
      var fail = true;
      final repo = _FakeLessonDetailRepository(
        detailLoader: (_) async {
          if (fail) throw Exception('Lỗi tải bài');
          return _sampleDetail;
        },
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [lessonsRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const LessonDetailPage(lessonId: 1),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Không thể tải bài học'), findsOneWidget);

      fail = false;
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(find.text('Bài 1: Xin chào'), findsOneWidget);
    });
  });
}
