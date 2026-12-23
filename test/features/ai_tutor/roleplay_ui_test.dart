import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/core/services/stt_service.dart';
import 'package:lingotone_mobile/core/services/tts_service.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/ai_tutor_repository.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/roleplay_models.dart';
import 'package:lingotone_mobile/features/ai_tutor/data/roleplay_providers.dart';
import 'package:lingotone_mobile/features/ai_tutor/presentation/pages/roleplay_chat_page.dart';
import 'package:lingotone_mobile/features/ai_tutor/presentation/pages/roleplay_scenarios_page.dart';
import 'package:lingotone_mobile/features/auth/data/auth_models.dart';
import 'package:lingotone_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:material_ui/material_ui.dart';

class _TestAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(
    status: AuthStatus.authenticated,
    user: AuthUserModel(
      id: 'u-ui',
      email: 'ui@example.test',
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

class _FakeSttAdapter implements SttEngineAdapter {
  bool _listening = false;
  String wordsToEmit = '我要一杯冰咖啡';

  @override
  bool get isListening => _listening;

  @override
  Future<List<String>> availableLocaleIds() async => const ['zh_CN'];

  @override
  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String error)? onError,
  }) async => true;

  @override
  Future<void> listen({
    required String localeId,
    required void Function(String recognizedWords, bool isFinal) onResult,
    Duration listenFor = const Duration(seconds: 20),
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    _listening = true;
    onResult(wordsToEmit, true);
    _listening = false;
  }

  @override
  Future<void> stop() async => _listening = false;

  @override
  Future<void> cancel() async => _listening = false;
}

class _FakeUiAiTutorRepository implements AiTutorRepository {
  bool fallbackScenarios = true;
  bool fallbackChat = false;

  @override
  Future<AiEnvelopeResult<List<RoleplayScenario>>> getRoleplayScenarios({
    int? hskLevel,
    CancelToken? cancelToken,
  }) async {
    return AiEnvelopeResult(
      data: const [
        RoleplayScenario(
          id: 1,
          title: 'Gọi đồ uống tại quán cà phê',
          description: 'Luyện gọi trà sữa/cà phê cơ bản.',
          hskLevel: 1,
          context: 'Bạn là nhân viên quán cà phê ở Bắc Kinh.',
          expectedDialogue: '你好！请问你想喝什么？',
        ),
      ],
      isFallback: fallbackScenarios,
      message: 'OK',
    );
  }

  @override
  Future<AiEnvelopeResult<RoleplayAiReply>> sendRoleplayChat({
    required int scenarioId,
    required String message,
    required List<RoleplayHistoryTurn> history,
    int? hskLevel,
    CancelToken? cancelToken,
  }) async {
    if (fallbackChat) {
      return const AiEnvelopeResult(
        data: RoleplayAiReply(
          replyHanzi: '不好意思，AI 导师暂时无法连接。',
          replyPinyin: 'Bù hǎoyìsi, AI dǎoshī zànshí wúfǎ liánjiē.',
          replyVietnamese: 'Xin lỗi, trợ lý AI hiện tạm thời không khả dụng.',
          suggestion: '我要一杯咖啡。',
          isCompleted: false,
          fallbackReason: 'UPSTREAM_UNAVAILABLE',
          isFallback: true,
        ),
        isFallback: true,
        message: 'Fallback',
      );
    }
    return const AiEnvelopeResult(
      data: RoleplayAiReply(
        replyHanzi: '好的，请稍等一下！',
        replyPinyin: 'Hǎo de, qǐng shāoděng yíxià!',
        replyVietnamese: 'Vâng, xin vui lòng đợi một chút!',
        correction: 'Câu của bạn đã rất tự nhiên.',
        suggestion: '多少钱？',
        isCompleted: false,
      ),
      isFallback: false,
      message: 'OK',
    );
  }

  @override
  Future<RoleplayCompletionResult> completeRoleplay({
    required int scenarioId,
    required int turnsCompleted,
    CancelToken? cancelToken,
  }) async {
    return RoleplayCompletionResult(
      scenarioId: scenarioId,
      turnsCompleted: turnsCompleted,
      xpEarned: 10,
      totalXp: 60,
      level: 1,
    );
  }
}

void main() {
  group('AI Roleplay UI Widget Tests', () {
    testWidgets(
      'RoleplayScenariosPage renders scenarios, fallback notice, and no overflow on 320x568 @ 1.5x',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final fakeRepo = _FakeUiAiTutorRepository()..fallbackScenarios = true;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_TestAuthController.new),
              aiTutorRepositoryProvider.overrideWithValue(fakeRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 568),
                  textScaler: TextScaler.linear(1.5),
                ),
                child: const RoleplayScenariosPage(),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.text('Gọi đồ uống tại quán cà phê'), findsOneWidget);
        expect(find.textContaining('isFallback = true'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RoleplayChatPage supports STT voice input, chat reply, TTS playback, fallback banner & real XP complete',
      (tester) async {
        final fakeRepo = _FakeUiAiTutorRepository()..fallbackChat = false;
        final fakeTts = _FakeTtsAdapter();
        final fakeStt = _FakeSttAdapter();

        const scenario = RoleplayScenario(
          id: 1,
          title: 'Gọi đồ uống tại quán cà phê',
          description: 'Luyện gọi đồ uống',
          hskLevel: 1,
          context: 'Bạn là nhân viên quán cà phê.',
          expectedDialogue: '你好！请问你想喝什么？',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_TestAuthController.new),
              aiTutorRepositoryProvider.overrideWithValue(fakeRepo),
              ttsEngineAdapterProvider.overrideWithValue(fakeTts),
              sttEngineAdapterProvider.overrideWithValue(fakeStt),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const RoleplayChatPage(
                scenarioId: 1,
                initialScenario: scenario,
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Tap mic -> STT fills Chinese text into input field
        await tester.tap(find.byIcon(Icons.mic_none));
        await tester.pumpAndSettle();
        expect(find.text('我要一杯冰咖啡'), findsOneWidget);

        // Send message -> AI bubble displays Hanzi, Pinyin, Nghĩa Việt & correction
        await tester.tap(find.byIcon(Icons.send));
        await tester.pumpAndSettle();
        expect(find.text('好的，请稍等一下！'), findsOneWidget);
        expect(find.text('Hǎo de, qǐng shāoděng yíxià!'), findsOneWidget);
        expect(find.text('Vâng, xin vui lòng đợi một chút!'), findsOneWidget);
        expect(find.textContaining('Gợi ý sửa lỗi:'), findsOneWidget);

        // Tap speaker button on AI bubble -> TTS speaks Hanzi
        await tester.tap(find.byTooltip('Đọc câu AI bằng tiếng Trung'));
        await tester.pumpAndSettle();
        expect(fakeTts.spoken, contains('好的，请稍等一下！'));

        // Next turn returns fallback -> transparent fallback banner appears
        fakeRepo.fallbackChat = true;
        await tester.enterText(find.byType(TextField), '谢谢');
        await tester.tap(find.byIcon(Icons.send));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('roleplay_fallback_banner')),
          findsOneWidget,
        );

        // Tap Hoàn thành -> awards real XP from server
        await tester.tap(find.text('Hoàn thành'));
        await tester.pumpAndSettle();
        final xpBanner = find.byKey(const Key('roleplay_xp_banner'));
        expect(xpBanner, findsOneWidget);
        expect(
          find.descendant(
            of: xpBanner,
            matching: find.textContaining('+10 XP'),
          ),
          findsOneWidget,
        );
      },
    );
  });
}
