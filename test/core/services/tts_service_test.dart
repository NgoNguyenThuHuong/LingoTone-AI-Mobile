import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/core/services/tts_service.dart';

class _FakeTtsEngineAdapter implements TtsEngineAdapter {
  Set<String> availableLanguages = {'zh-CN'};
  List<Map<String, String>> voices = const [];
  Object? throwOnCheck;
  Object? throwOnSpeak;
  dynamic speakReturnValue = 1;

  final List<String> spokenTexts = [];
  final List<String> setLanguages = [];
  final List<double> setRates = [];
  int stopCalls = 0;

  @override
  Future<dynamic> isLanguageAvailable(String language) async {
    if (throwOnCheck != null) throw throwOnCheck!;
    return availableLanguages.contains(language);
  }

  @override
  Future<dynamic> getVoices() async {
    if (throwOnCheck != null) throw throwOnCheck!;
    return voices;
  }

  @override
  Future<dynamic> setLanguage(String language) async {
    setLanguages.add(language);
    return 1;
  }

  @override
  Future<dynamic> setSpeechRate(double rate) async {
    setRates.add(rate);
    return 1;
  }

  @override
  Future<dynamic> setPitch(double pitch) async => 1;

  @override
  Future<dynamic> setVolume(double volume) async => 1;

  @override
  Future<dynamic> awaitSpeakCompletion(bool awaitCompletion) async => 1;

  @override
  Future<dynamic> speak(String text) async {
    if (throwOnSpeak != null) throw throwOnSpeak!;
    spokenTexts.add(text);
    return speakReturnValue;
  }

  @override
  Future<dynamic> stop() async {
    stopCalls++;
    return 1;
  }
}

void main() {
  group('TtsService (Chinese zh-CN)', () {
    test(
      'speaks Chinese text with zh-CN and stops previous playback first',
      () async {
        final adapter = _FakeTtsEngineAdapter();
        final service = TtsService(engine: adapter);

        final result = await service.speakChinese('  你好，世界  ');

        expect(result.spoken, isTrue);
        expect(result.status, TtsAvailabilityStatus.available);
        expect(result.languageUsed, 'zh-CN');
        expect(adapter.stopCalls, 1);
        expect(adapter.setLanguages, ['zh-CN']);
        expect(adapter.spokenTexts, ['你好，世界']);
      },
    );

    test('falls back to installed Chinese voice list when primary locale check returns false', () async {
      final adapter = _FakeTtsEngineAdapter()
        ..availableLanguages = {}
        ..voices = const [
          {'name': 'en-us-x-sfg', 'locale': 'en-US'},
          {'name': 'cmn-cn-x-ccc', 'locale': 'zh-CN'},
        ];
      final service = TtsService(engine: adapter);

      final status = await service.checkChineseVoiceAvailability();
      expect(status, TtsAvailabilityStatus.available);
      expect(service.resolvedLanguage, 'zh-CN');

      final result = await service.speakChinese('谢谢');
      expect(result.spoken, isTrue);
      expect(adapter.spokenTexts, ['谢谢']);
    });

    test('returns graceful missingChineseVoice fallback when device lacks Chinese TTS', () async {
      final adapter = _FakeTtsEngineAdapter()
        ..availableLanguages = {'en-US'}
        ..voices = const [
          {'name': 'en-us-x-sfg', 'locale': 'en-US'},
        ];
      final service = TtsService(engine: adapter);

      final result = await service.speakChinese('你好');

      expect(result.spoken, isFalse);
      expect(result.status, TtsAvailabilityStatus.missingChineseVoice);
      expect(result.message, contains('zh-CN'));
      expect(adapter.spokenTexts, isEmpty);
    });

    test(
      'handles MissingPluginException and PlatformException without crashing',
      () async {
        final missingAdapter = _FakeTtsEngineAdapter()
          ..throwOnCheck = MissingPluginException('No implementation');
        final missingService = TtsService(engine: missingAdapter);

        final r1 = await missingService.speakChinese('你好');
        expect(r1.spoken, isFalse);
        expect(r1.status, TtsAvailabilityStatus.unavailable);

        final platformAdapter = _FakeTtsEngineAdapter()
          ..throwOnSpeak = PlatformException(code: 'TTS_ERROR');
        final platformService = TtsService(engine: platformAdapter);

        final r2 = await platformService.speakChinese('你好');
        expect(r2.spoken, isFalse);
        expect(r2.status, TtsAvailabilityStatus.unavailable);
      },
    );

    test('ignores empty text and clamps speech rate to safe bounds', () async {
      final adapter = _FakeTtsEngineAdapter();
      final service = TtsService(engine: adapter);

      final emptyRes = await service.speakChinese('   ');
      expect(emptyRes.spoken, isFalse);
      expect(adapter.spokenTexts, isEmpty);

      await service.setSpeechRate(5.0);
      expect(service.speechRate, TtsService.maxSpeechRate);
      await service.setSpeechRate(0.01);
      expect(service.speechRate, TtsService.minSpeechRate);
    });

    test(
      'ttsServiceProvider injects adapter and stops playback on dispose',
      () async {
        final adapter = _FakeTtsEngineAdapter();
        final container = ProviderContainer(
          overrides: [ttsEngineAdapterProvider.overrideWithValue(adapter)],
        );

        final service = container.read(ttsServiceProvider);
        await service.speakChinese('学习');
        expect(adapter.spokenTexts, ['学习']);

        container.dispose();
        expect(adapter.stopCalls, greaterThanOrEqualTo(2));
      },
    );
  });
}
