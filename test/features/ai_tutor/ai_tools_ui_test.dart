import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/core/errors/app_exception.dart';
import 'package:lingotone_mobile/core/services/tts_service.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/ai_tools_models.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/ai_tools_providers.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/ai_tools_repository.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/roleplay_models.dart';
import 'package:lingotone_mobile/features/ai_tutor/presentation/pages/career_roadmap_page.dart';
import 'package:lingotone_mobile/features/ai_tutor/presentation/pages/grammar_check_page.dart';
import 'package:lingotone_mobile/features/ai_tutor/presentation/pages/hsk_estimator_page.dart';
import 'package:lingotone_mobile/features/ai_tutor/presentation/pages/writing_coach_page.dart';
import 'package:lingotone_mobile/features/auth/data/auth_models.dart';
import 'package:lingotone_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:material_ui/material_ui.dart';

class _TestAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(
    status: AuthStatus.authenticated,
    user: AuthUserModel(
      id: 'u-ui-tools',
      email: 'uitools@example.test',
      displayName: 'UI Tester',
      authProvider: 'local',
      xp: 0,
      level: 1,
      streak: 0,
    ),
  );

  @override
  Future<void> logout() async {
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

class _FakeTtsAdapter implements TtsEngineAdapter {
  final List<String> spoken = [];

  @override
  Future<dynamic> awaitSpeakCompletion(bool awaitCompletion) async => 1;

  @override
  Future<dynamic> getVoices() async => const [];

  @override
  Future<dynamic> isLanguageAvailable(String language) async => true;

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
    spoken.add(text);
    return 1;
  }

  @override
  Future<dynamic> stop() async => 1;
}

class _FakeUiAiToolsRepository implements AiToolsRepository {
  bool returnFallback = false;
  bool shouldFail = false;

  @override
  Future<AiEnvelopeResult<WritingEvaluationResult>> evaluateWriting({
    required String text,
    String? topic,
    int? hskLevel,
    CancelToken? cancelToken,
  }) async {
    if (shouldFail) {
      throw const AppException(
        'Mất kết nối máy chủ AI.',
        type: AppErrorType.network,
      );
    }
    if (returnFallback) {
      return AiEnvelopeResult(
        data: WritingEvaluationResult(
          correctedText: text,
          feedback: 'Hệ thống AI tạm thời không khả dụng.',
          isEvaluated: false,
          isFallback: true,
          fallbackReason: 'API_KEY_NOT_CONFIGURED',
        ),
        isFallback: true,
        message: 'Fallback',
      );
    }
    return const AiEnvelopeResult(
      data: WritingEvaluationResult(
        overallScore: 91,
        scores: WritingScores(
          grammar: 88,
          vocabulary: 94,
          coherence: 90,
          naturalness: 92,
        ),
        correctedText: '今天天气很好，我和朋友一起去公园散步。',
        errors: [
          WritingErrorItem(
            original: '今天天气很好我朋友去公园',
            correction: '今天天气很好，我和朋友一起去公园散步。',
            explanation: 'Thiếu liên từ 和 và dấu phẩy.',
          ),
        ],
        upgradedVocabulary: [
          UpgradedVocabItem(
            word: '秋高气爽',
            pinyin: 'qiū gāo qì shuǎng',
            meaning: 'Trời thu mát mẻ',
            usage: '今天秋高气爽，真舒服。',
          ),
        ],
        feedback: 'Rất tự nhiên, đạt tốt mức HSK 3.',
      ),
      isFallback: false,
      message: 'OK',
    );
  }

  @override
  Future<AiEnvelopeResult<GrammarCheckResult>> checkGrammar({
    required String text,
    int? hskLevel,
    CancelToken? cancelToken,
  }) async {
    if (shouldFail) {
      throw const AppException(
        'Mất kết nối máy chủ AI.',
        type: AppErrorType.network,
      );
    }
    if (returnFallback) {
      return AiEnvelopeResult(
        data: GrammarCheckResult(
          originalText: text,
          explanation: 'Chưa thể kiểm tra ngữ pháp lúc này.',
          isEvaluated: false,
          isFallback: true,
          fallbackReason: 'UPSTREAM_TIMEOUT',
        ),
        isFallback: true,
        message: 'Fallback',
      );
    }
    return AiEnvelopeResult(
      data: GrammarCheckResult(
        isCorrect: false,
        originalText: text,
        correction: '我昨天去了图书馆。',
        explanation: 'Đặt 昨天 trước động từ 去.',
        issues: const [
          GrammarIssueItem(
            segment: '去昨天',
            correction: '昨天去',
            rule: 'Trạng ngữ thời gian',
            explanation: 'Thời gian đứng trước hành động.',
          ),
        ],
      ),
      isFallback: false,
      message: 'OK',
    );
  }

  @override
  Future<AiEnvelopeResult<HskEstimateResult>> estimateHsk({
    required String sampleText,
    int? selfAssessedLevel,
    int? vocabCount,
    CancelToken? cancelToken,
  }) async {
    if (shouldFail) {
      throw const AppException(
        'Mất kết nối máy chủ AI.',
        type: AppErrorType.network,
      );
    }
    if (returnFallback) {
      return const AiEnvelopeResult(
        data: HskEstimateResult(
          summary: 'Chưa thể ước lượng trình độ HSK.',
          nextSteps: ['Thử lại khi AI hoạt động trở lại.'],
          isEvaluated: false,
          isFallback: true,
          fallbackReason: 'UPSTREAM_UNAVAILABLE',
        ),
        isFallback: true,
        message: 'Fallback',
      );
    }
    return const AiEnvelopeResult(
      data: HskEstimateResult(
        estimatedLevel: 4,
        confidence: 0.84,
        strengths: ['Sử dụng câu phức mạch lạc'],
        weaknesses: ['Cần bổ sung từ vựng học thuật'],
        nextSteps: ['Luyện đề đọc hiểu HSK 4 mỗi tuần'],
        summary: 'Bạn đang ở mức HSK 4 ổn định.',
      ),
      isFallback: false,
      message: 'OK',
    );
  }

  @override
  Future<AiEnvelopeResult<CareerRoadmapResult>> generateCareerRoadmap({
    required String targetRole,
    required int currentHskLevel,
    int? weeklyHours,
    int? goalTimelineMonths,
    CancelToken? cancelToken,
  }) async {
    if (shouldFail) {
      throw const AppException(
        'Mất kết nối máy chủ AI.',
        type: AppErrorType.network,
      );
    }
    if (returnFallback) {
      return AiEnvelopeResult(
        data: CareerRoadmapResult(
          targetRole: targetRole,
          currentHskLevel: currentHskLevel,
          summary: 'Chưa thể tạo lộ trình lúc này.',
          isEvaluated: false,
          isFallback: true,
          fallbackReason: 'UPSTREAM_RATE_LIMITED',
        ),
        isFallback: true,
        message: 'Fallback',
      );
    }
    return AiEnvelopeResult(
      data: CareerRoadmapResult(
        targetRole: targetRole,
        currentHskLevel: currentHskLevel,
        targetHskLevel: 5,
        summary: 'Lộ trình tập trung từ vựng đàm phán và hợp đồng.',
        milestones: const [
          CareerMilestone(
            phase: 'Giai đoạn 1: Giao tiếp thương mại cơ bản',
            durationWeeks: 6,
            focus: 'Luyện báo giá và xác nhận đơn hàng.',
            topics: ['Báo giá FOB', 'Xác nhận giao hàng'],
            keyVocabulary: ['合同', '报价'],
          ),
        ],
      ),
      isFallback: false,
      message: 'OK',
    );
  }
}

Widget _wrapPage({
  required Widget child,
  required _FakeUiAiToolsRepository repo,
  _FakeTtsAdapter? tts,
  Size size = const Size(360, 640),
}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(_TestAuthController.new),
      aiToolsRepositoryProvider.overrideWithValue(repo),
      if (tts != null) ttsEngineAdapterProvider.overrideWithValue(tts),
    ],
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: const TextScaler.linear(1.2),
        ),
        child: child,
      ),
    ),
  );
}

void main() {
  group('AI Tools UI Widget Tests (ISS-11)', () {
    testWidgets(
      'WritingCoachPage renders 4 scores, errors, upgraded vocab, TTS, and fallback banner cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo = _FakeUiAiToolsRepository();
        final tts = _FakeTtsAdapter();

        await tester.pumpWidget(
          _wrapPage(child: const WritingCoachPage(), repo: repo, tts: tts),
        );

        await tester.enterText(find.byType(TextField).at(1), '今天天气很好我朋友去公园');
        await tester.tap(find.text('Chấm bài viết'));
        await tester.pumpAndSettle();

        expect(find.text('91/100'), findsOneWidget);
        expect(find.text('Ngữ pháp'), findsOneWidget);
        expect(find.text('Từ vựng'), findsOneWidget);
        expect(find.text('Mạch lạc'), findsOneWidget);
        expect(find.text('Tự nhiên'), findsOneWidget);
        expect(find.text('秋高气爽 (qiū gāo qì shuǎng)'), findsOneWidget);

        // Tap TTS speaker on corrected text
        final speakerFinder = find.byTooltip('Đọc đoạn tiếng Trung');
        await tester.ensureVisible(speakerFinder);
        await tester.tap(speakerFinder);
        await tester.pumpAndSettle();
        expect(tts.spoken, contains('今天天气很好，我和朋友一起去公园散步。'));

        // Switch to fallback mode -> banner visible and no fake score card
        repo.returnFallback = true;
        final submitFinder = find.text('Chấm bài viết');
        await tester.ensureVisible(submitFinder);
        await tester.tap(submitFinder);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('ai_fallback_banner')), findsOneWidget);
        expect(find.text('91/100'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'GrammarCheckPage renders correction, issues, error banner, and fallback banner',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo = _FakeUiAiToolsRepository();
        final tts = _FakeTtsAdapter();

        await tester.pumpWidget(
          _wrapPage(child: const GrammarCheckPage(), repo: repo, tts: tts),
        );

        await tester.enterText(find.byType(TextField).first, '我去昨天图书馆');
        await tester.tap(find.text('Kiểm tra ngữ pháp'));
        await tester.pumpAndSettle();

        expect(find.text('Cần chỉnh sửa'), findsOneWidget);
        expect(find.text('我昨天去了图书馆。'), findsOneWidget);
        expect(find.text('Trạng ngữ thời gian'), findsOneWidget);

        // Network error shows inline error banner
        repo.shouldFail = true;
        await tester.tap(find.text('Kiểm tra ngữ pháp'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('ai_error_banner')), findsOneWidget);

        // Fallback mode shows transparent fallback banner
        repo
          ..shouldFail = false
          ..returnFallback = true;
        await tester.tap(find.text('Kiểm tra ngữ pháp'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('ai_fallback_banner')), findsOneWidget);
        expect(find.text('Chưa thể đánh giá'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'HskEstimatorPage renders estimated HSK level, confidence, bullets, and fallback banner',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo = _FakeUiAiToolsRepository();

        await tester.pumpWidget(
          _wrapPage(child: const HskEstimatorPage(), repo: repo),
        );

        await tester.enterText(find.byType(TextField).first, '我每天用汉语和同事讨论项目。');
        await tester.tap(find.text('Ước lượng trình độ HSK'));
        await tester.pumpAndSettle();

        expect(find.text('HSK 4'), findsWidgets);
        expect(find.text('Độ tin cậy: 84%'), findsOneWidget);
        expect(find.text('Sử dụng câu phức mạch lạc'), findsOneWidget);

        // Fallback mode hides estimated level badge and displays fallback banner
        repo.returnFallback = true;
        await tester.ensureVisible(find.text('Ước lượng trình độ HSK'));
        await tester.tap(find.text('Ước lượng trình độ HSK'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('ai_fallback_banner')), findsOneWidget);
        expect(find.text('Độ tin cậy: 84%'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'CareerRoadmapPage supports role presets, renders milestones, and fallback banner cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo = _FakeUiAiToolsRepository();

        await tester.pumpWidget(
          _wrapPage(child: const CareerRoadmapPage(), repo: repo),
        );

        await tester.tap(find.text('Xuất nhập khẩu'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Tạo lộ trình nghề nghiệp'));
        await tester.tap(find.text('Tạo lộ trình nghề nghiệp'));
        await tester.pumpAndSettle();

        expect(find.text('Mục tiêu: HSK 5'), findsOneWidget);
        expect(
          find.text('Giai đoạn 1: Giao tiếp thương mại cơ bản'),
          findsOneWidget,
        );
        expect(find.text('6 tuần'), findsOneWidget);
        expect(find.text('合同'), findsOneWidget);

        // Fallback mode hides target HSK badge and shows fallback banner
        repo.returnFallback = true;
        await tester.ensureVisible(find.text('Tạo lộ trình nghề nghiệp'));
        await tester.tap(find.text('Tạo lộ trình nghề nghiệp'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('ai_fallback_banner')), findsOneWidget);
        expect(find.text('Mục tiêu: HSK 5'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
