import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/core/services/stt_service.dart';

class _FakeSttEngineAdapter implements SttEngineAdapter {
  bool initResult = true;
  Object? throwOnInit;
  Object? throwOnListen;
  List<String> locales = const ['en_US', 'zh_CN'];

  bool _listening = false;
  int stopCalls = 0;
  int cancelCalls = 0;
  String? lastLocaleId;
  void Function(String words, bool isFinal)? _activeOnResult;

  @override
  bool get isListening => _listening;

  @override
  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String error)? onError,
  }) async {
    if (throwOnInit != null) throw throwOnInit!;
    return initResult;
  }

  @override
  Future<List<String>> availableLocaleIds() async => locales;

  @override
  Future<void> listen({
    required String localeId,
    required void Function(String recognizedWords, bool isFinal) onResult,
    Duration listenFor = const Duration(seconds: 20),
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    if (throwOnListen != null) throw throwOnListen!;
    lastLocaleId = localeId;
    _activeOnResult = onResult;
    _listening = true;
  }

  void emitSpeech(String words, {bool isFinal = false}) {
    _activeOnResult?.call(words, isFinal);
    if (isFinal) _listening = false;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    _listening = false;
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
    _listening = false;
  }
}

void main() {
  group('SttService (Chinese zh_CN)', () {
    test('resolves Chinese locale and streams recognized speech', () async {
      final adapter = _FakeSttEngineAdapter()..locales = ['en_US', 'cmn_CN'];
      final service = SttService(engine: adapter);

      String? heard;
      var done = false;
      final result = await service.startListeningChinese(
        onResult: (words, isFinal) {
          heard = words;
          done = isFinal;
        },
      );

      expect(result.started, isTrue);
      expect(result.status, SttAvailabilityStatus.available);
      expect(result.localeUsed, 'cmn_CN');
      expect(adapter.lastLocaleId, 'cmn_CN');

      adapter.emitSpeech('我要一杯咖啡', isFinal: true);
      expect(heard, '我要一杯咖啡');
      expect(done, isTrue);
    });

    test(
      'returns permissionDenied gracefully when initialize returns false',
      () async {
        final adapter = _FakeSttEngineAdapter()..initResult = false;
        final service = SttService(engine: adapter);

        final result = await service.startListeningChinese(onResult: (_, _) {});

        expect(result.started, isFalse);
        expect(result.status, SttAvailabilityStatus.permissionDenied);
        expect(result.message, contains('RECORD_AUDIO'));
      },
    );

    test(
      'handles MissingPluginException and PlatformException without crashing',
      () async {
        final missingAdapter = _FakeSttEngineAdapter()
          ..throwOnInit = MissingPluginException('No implementation');
        final missingService = SttService(engine: missingAdapter);

        final r1 = await missingService.startListeningChinese(
          onResult: (_, _) {},
        );
        expect(r1.started, isFalse);
        expect(r1.status, SttAvailabilityStatus.unavailable);

        final platformAdapter = _FakeSttEngineAdapter()
          ..throwOnListen = PlatformException(code: 'STT_ERROR');
        final platformService = SttService(engine: platformAdapter);

        final r2 = await platformService.startListeningChinese(
          onResult: (_, _) {},
        );
        expect(r2.started, isFalse);
        expect(r2.status, SttAvailabilityStatus.unavailable);
      },
    );

    test('sttServiceProvider cancels active session on dispose', () async {
      final adapter = _FakeSttEngineAdapter();
      final container = ProviderContainer(
        overrides: [sttEngineAdapterProvider.overrideWithValue(adapter)],
      );

      final service = container.read(sttServiceProvider);
      await service.startListeningChinese(onResult: (_, _) {});
      expect(service.isListening, isTrue);

      container.dispose();
      expect(adapter.cancelCalls, 1);
    });
  });
}
