import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/core/services/stt_service.dart';
import 'package:lingotone_mobile/core/services/tts_service.dart';
import 'package:lingotone_mobile/features/auth/data/auth_models.dart';
import 'package:lingotone_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:lingotone_mobile/features/character/presentation/widgets/handwriting_canvas.dart';
import 'package:lingotone_mobile/features/pronunciation/data/character_practice_repository.dart';
import 'package:lingotone_mobile/features/pronunciation/data/pronunciation_models.dart';
import 'package:lingotone_mobile/features/pronunciation/data/pronunciation_providers.dart';
import 'package:lingotone_mobile/features/pronunciation/presentation/pages/handwriting_practice_page.dart';
import 'package:lingotone_mobile/features/pronunciation/presentation/pages/pronunciation_practice_page.dart';
import 'package:material_ui/material_ui.dart';

class _TestAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(
    status: AuthStatus.authenticated,
    user: AuthUserModel(
      id: 'u-iss12',
      email: 'iss12@example.test',
      displayName: 'Native Tester',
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
  bool allowPermission = true;
  String wordsToEmit = '你好';
  bool _listening = false;

  @override
  bool get isListening => _listening;

  @override
  Future<List<String>> availableLocaleIds() async => const ['zh_CN'];

  @override
  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String error)? onError,
  }) async => allowPermission;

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

class _FakeCharacterRepository implements CharacterPracticeRepository {
  @override
  Future<CharacterPageResult> searchCharacters({
    String? search,
    int? hskLevel,
    int page = 1,
    int pageSize = 20,
    CancelToken? cancelToken,
  }) async {
    return const CharacterPageResult(
      items: [
        CharacterPracticeItem(
          id: 1,
          hanzi: '你好',
          pinyin: 'nǐ hǎo',
          meaningEnglish: 'hello',
          meaningVietnamese: 'xin chào',
          hskLevel: 1,
          radical: '亻',
          strokeCount: 7,
          exampleChinese: '你好！',
          examplePinyin: 'Nǐ hǎo!',
          exampleVietnamese: 'Xin chào!',
        ),
        CharacterPracticeItem(
          id: 2,
          hanzi: '谢谢',
          pinyin: 'xièxie',
          meaningEnglish: 'thank you',
          meaningVietnamese: 'cảm ơn',
          hskLevel: 1,
          radical: '讠',
          strokeCount: 12,
          exampleChinese: '谢谢你！',
          examplePinyin: 'Xièxie nǐ!',
          exampleVietnamese: 'Cảm ơn bạn!',
        ),
      ],
      page: 1,
      pageSize: 20,
      totalPages: 1,
      totalItems: 2,
    );
  }

  @override
  Future<CharacterDetailResult> getCharacterDetail(
    String hanzi, {
    CancelToken? cancelToken,
  }) async {
    return const CharacterDetailResult(
      word: CharacterWordInfo(
        id: 1,
        character: '你',
        pinyin: 'nǐ',
        hanViet: 'nhĩ',
        meaning: 'bạn',
        radical: '亻',
        strokeCount: 7,
        hskLevel: 1,
      ),
      compounds: [],
    );
  }
}

void main() {
  group('PronunciationPracticePage & HandwritingPracticePage UI Tests', () {
    testWidgets(
      'PronunciationPracticePage plays TTS, matches STT deterministically with disclaimer, and handles permission denial',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final fakeTts = _FakeTtsAdapter();
        final fakeStt = _FakeSttAdapter()..wordsToEmit = '你好';
        final fakeRepo = _FakeCharacterRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_TestAuthController.new),
              ttsEngineAdapterProvider.overrideWithValue(fakeTts),
              sttEngineAdapterProvider.overrideWithValue(fakeStt),
              characterPracticeRepositoryProvider.overrideWithValue(fakeRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(360, 640),
                  textScaler: TextScaler.linear(1.2),
                ),
                child: PronunciationPracticePage(),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Tap Nghe mẫu -> TTS speaks target Hanzi
        await tester.tap(find.text('Nghe mẫu'));
        await tester.pumpAndSettle();
        expect(fakeTts.spoken, contains('你好'));

        // Tap Thu âm -> STT matches deterministically & renders transparent disclaimer
        await tester.tap(find.text('Thu âm nói tiếng Trung'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const Key('pronunciation_match_percent')),
            matching: find.text('100%'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('pronunciation_stt_disclaimer')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Now verify permission denied shows clear guidance banner
        final deniedStt = _FakeSttAdapter()..allowPermission = false;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_TestAuthController.new),
              ttsEngineAdapterProvider.overrideWithValue(fakeTts),
              sttEngineAdapterProvider.overrideWithValue(deniedStt),
              characterPracticeRepositoryProvider.overrideWithValue(fakeRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(360, 640),
                  textScaler: TextScaler.linear(1.2),
                ),
                child: PronunciationPracticePage(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Thu âm nói tiếng Trung'));
        await tester.pumpAndSettle();
        final permBanner = find.byKey(
          const Key('pronunciation_permission_banner'),
        );
        expect(permBanner, findsOneWidget);
        expect(
          find.descendant(
            of: permBanner,
            matching: find.textContaining('RECORD_AUDIO'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'HandwritingPracticePage draws on canvas, updates stroke counter, toggles guide, undo & clear without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final fakeTts = _FakeTtsAdapter();
        final fakeRepo = _FakeCharacterRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_TestAuthController.new),
              ttsEngineAdapterProvider.overrideWithValue(fakeTts),
              characterPracticeRepositoryProvider.overrideWithValue(fakeRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(360, 640),
                  textScaler: TextScaler.linear(1.2),
                ),
                child: HandwritingPracticePage(),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        final canvas = find.byType(HandwritingCanvas);
        expect(canvas, findsOneWidget);
        expect(find.textContaining('Số nét đã vẽ: 0'), findsOneWidget);

        // Draw 2 strokes
        await tester.drag(canvas, const Offset(60, 0));
        await tester.pump();
        await tester.drag(canvas, const Offset(0, 60));
        await tester.pump();
        expect(find.textContaining('Số nét đã vẽ: 2'), findsOneWidget);

        // Toggle guide off
        await tester.ensureVisible(find.text('Ẩn mẫu'));
        await tester.tap(find.text('Ẩn mẫu'));
        await tester.pump();
        expect(find.text('Hiện mẫu'), findsOneWidget);

        // Undo 1 stroke
        await tester.ensureVisible(find.text('Hoàn tác'));
        await tester.tap(find.text('Hoàn tác'));
        await tester.pump();
        expect(find.textContaining('Số nét đã vẽ: 1'), findsOneWidget);

        // Clear all strokes
        await tester.ensureVisible(find.text('Xóa hết'));
        await tester.tap(find.text('Xóa hết'));
        await tester.pump();
        expect(find.textContaining('Số nét đã vẽ: 0'), findsOneWidget);

        expect(tester.takeException(), isNull);
      },
    );
  });
}
