import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/core/errors/app_exception.dart';
import 'package:lingotone_mobile/core/network/dio_api_client.dart';
import 'package:lingotone_mobile/core/services/stt_service.dart';
import 'package:lingotone_mobile/core/storage/secure_token_storage.dart';
import 'package:lingotone_mobile/features/auth/data/auth_models.dart';
import 'package:lingotone_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:lingotone_mobile/features/pronunciation/data/character_practice_remote_data_source.dart';
import 'package:lingotone_mobile/features/pronunciation/data/character_practice_repository.dart';
import 'package:lingotone_mobile/features/pronunciation/data/pronunciation_providers.dart';
import 'package:lingotone_mobile/features/pronunciation/domain/pronunciation_matcher.dart';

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

  @override
  Future<void> logout() async {
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

class _FakeSttAdapter implements SttEngineAdapter {
  bool allowPermission = true;
  bool throwPlatformError = false;
  String wordsToEmit = '你好';
  bool _listening = false;

  @override
  bool get isListening => _listening;

  @override
  Future<List<String>> availableLocaleIds() async => const ['zh_CN', 'en_US'];

  @override
  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String error)? onError,
  }) async {
    if (throwPlatformError) {
      throw Exception('Speech service missing');
    }
    return allowPermission;
  }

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

void main() {
  group('PronunciationMatcher (deterministic, zero randomness)', () {
    test('returns 100% exact match ignoring Chinese and ASCII punctuation', () {
      final result = PronunciationMatcher.evaluate(
        targetText: '你好，欢迎光临！',
        recognizedText: '  你好 欢迎光临. ',
      );

      expect(result.isExactMatch, isTrue);
      expect(result.similarityPercent, 100);
      expect(result.matchedCharacters, 6);
      expect(result.totalCharacters, 6);
      expect(result.editDistance, 0);
      expect(result.band, PronunciationMatchBand.exact);
      expect(result.characterMatches.every((c) => c.isMatched), isTrue);
    });

    test('computes deterministic partial match and per-character flags', () {
      final r1 = PronunciationMatcher.evaluate(
        targetText: '我喜欢学习中文',
        recognizedText: '我喜欢中文',
      );
      final r2 = PronunciationMatcher.evaluate(
        targetText: '我喜欢学习中文',
        recognizedText: '我喜欢中文',
      );

      // Identical output across repeated calls (proves zero randomness)
      expect(r1.similarityPercent, r2.similarityPercent);
      expect(r1.characterMatches, r2.characterMatches);

      // 5 of 7 chars matched, edit distance = 2 -> round((5/7)*100) = 71%
      expect(r1.isExactMatch, isFalse);
      expect(r1.editDistance, 2);
      expect(r1.similarityPercent, 71);
      expect(r1.matchedCharacters, 5);
      expect(r1.totalCharacters, 7);
      expect(r1.band, PronunciationMatchBand.close);

      final unmatched = r1.characterMatches
          .where((c) => !c.isMatched)
          .map((c) => c.character)
          .toList();
      expect(unmatched, ['学', '习']);
    });

    test('returns 0% noSpeech when recognized text is empty', () {
      final result = PronunciationMatcher.evaluate(
        targetText: '谢谢',
        recognizedText: '   ',
      );
      expect(result.similarityPercent, 0);
      expect(result.matchedCharacters, 0);
      expect(result.band, PronunciationMatchBand.noSpeech);
      expect(result.characterMatches.every((c) => !c.isMatched), isTrue);
    });
  });

  group('OnlineCharacterPracticeRepository (/api/v1/characters/*)', () {
    test('parses character search page and character detail cleanly', () async {
      final storage = _InMemoryTokenStorage();
      final adapter = _MockAdapter((options) async {
        if (options.path == '/api/v1/characters') {
          return _jsonResponse({
            'success': true,
            'message': 'OK',
            'data': {
              'items': [
                {
                  'id': 1,
                  'hanzi': '你好',
                  'pinyin': 'nǐ hǎo',
                  'meaningEnglish': 'hello',
                  'meaningVietnamese': 'xin chào',
                  'hskLevel': 1,
                  'radical': '亻',
                  'strokeCount': 7,
                  'exampleChinese': '你好吗？',
                  'examplePinyin': 'Nǐ hǎo ma?',
                  'exampleVietnamese': 'Bạn khỏe không?',
                },
              ],
              'page': 1,
              'pageSize': 20,
              'totalPages': 1,
              'totalItems': 1,
            },
          });
        }
        if (options.path.startsWith('/api/v1/characters/')) {
          return _jsonResponse({
            'success': true,
            'message': 'OK',
            'data': {
              'word': {
                'id': 10,
                'character': '你',
                'pinyin': 'nǐ',
                'hanViet': 'nhĩ',
                'meaning': 'bạn',
                'radical': '亻',
                'strokeCount': 7,
                'hskLevel': 1,
              },
              'compounds': [
                {
                  'id': 1,
                  'hanzi': '你好',
                  'pinyin': 'nǐ hǎo',
                  'meaningEnglish': 'hello',
                  'meaningVietnamese': 'xin chào',
                  'hskLevel': 1,
                },
              ],
            },
          });
        }
        return _jsonResponse({
          'success': false,
          'message': 'Not found',
        }, statusCode: 404);
      });

      final client = DioApiClient(
        tokenStorage: storage,
        baseUrl: 'http://10.0.2.2:8080',
        environment: 'dev',
        httpClientAdapter: adapter,
      );
      final repo = OnlineCharacterPracticeRepository(
        remoteDataSource: CharacterPracticeRemoteDataSource(apiClient: client),
      );

      final page = await repo.searchCharacters(hskLevel: 1);
      expect(page.items.single.hanzi, '你好');
      expect(page.items.single.primaryCharacter, '你');

      final detail = await repo.getCharacterDetail('你');
      expect(detail.word?.hanViet, 'nhĩ');
      expect(detail.compounds.single.hanzi, '你好');

      expect(
        () => repo.searchCharacters(hskLevel: 7),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            'INVALID_HSK_LEVEL',
          ),
        ),
      );
      expect(
        () => repo.getCharacterDetail('   '),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', 'INVALID_HANZI'),
        ),
      );
    });
  });

  group('PronunciationController lifecycle', () {
    test('evaluates STT result, handles permission denied cleanly, and resets on logout', () async {
      final fakeStt = _FakeSttAdapter();
      final authCtrl = _MutableAuthController(
        const AuthState(
          status: AuthStatus.authenticated,
          user: AuthUserModel(
            id: 'u-pron',
            email: 'pron@example.test',
            displayName: 'Pronunciation Tester',
            authProvider: 'local',
            xp: 0,
            level: 1,
            streak: 0,
          ),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => authCtrl),
          sttEngineAdapterProvider.overrideWithValue(fakeStt),
        ],
      );
      addTearDown(container.dispose);

      final sub = container.listen(pronunciationControllerProvider, (_, _) {});
      addTearDown(sub.close);

      final ctrl = container.read(pronunciationControllerProvider.notifier);
      ctrl.selectTarget(hanzi: '谢谢你', pinyin: 'xièxie nǐ', meaning: 'Cảm ơn');

      // 1. Live STT match
      fakeStt.wordsToEmit = '谢谢你';
      final start = await ctrl.startRecording();
      expect(start.started, isTrue);
      final afterMatch = container.read(pronunciationControllerProvider);
      expect(afterMatch.lastResult?.similarityPercent, 100);
      expect(afterMatch.permissionDenied, isFalse);

      // 2. Permission denied sets clear guidance without crashing
      final deniedStt = _FakeSttAdapter()..allowPermission = false;
      final deniedContainer = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _MutableAuthController(
              const AuthState(status: AuthStatus.authenticated),
            ),
          ),
          sttEngineAdapterProvider.overrideWithValue(deniedStt),
        ],
      );
      addTearDown(deniedContainer.dispose);
      final deniedStart = await deniedContainer
          .read(pronunciationControllerProvider.notifier)
          .startRecording();
      expect(deniedStart.started, isFalse);
      final deniedState = deniedContainer.read(pronunciationControllerProvider);
      expect(deniedState.permissionDenied, isTrue);
      expect(deniedState.guidanceMessage, contains('RECORD_AUDIO'));

      // 3. Logout resets pronunciation session
      await authCtrl.logout();
      expect(
        container.read(pronunciationControllerProvider).lastResult,
        isNull,
      );
    });
  });
}
