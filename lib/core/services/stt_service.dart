import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Availability & permission state of Speech-to-Text on the current device.
enum SttAvailabilityStatus { unknown, available, permissionDenied, unavailable }

/// Outcome returned when starting Chinese Speech-to-Text capture.
class SttStartResult {
  const SttStartResult({
    required this.started,
    required this.status,
    this.localeUsed,
    this.message,
  });

  final bool started;
  final SttAvailabilityStatus status;
  final String? localeUsed;
  final String? message;
}

/// Platform-agnostic adapter around [SpeechToText] for deterministic unit/widget tests.
abstract interface class SttEngineAdapter {
  bool get isListening;

  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String error)? onError,
  });

  Future<List<String>> availableLocaleIds();

  Future<void> listen({
    required String localeId,
    required void Function(String recognizedWords, bool isFinal) onResult,
    Duration listenFor = const Duration(seconds: 20),
    Duration pauseFor = const Duration(seconds: 3),
  });

  Future<void> stop();

  Future<void> cancel();
}

/// Production [SttEngineAdapter] backed by `speech_to_text` v7.5.0+.
class SpeechToTextEngineAdapter implements SttEngineAdapter {
  SpeechToTextEngineAdapter({SpeechToText? speech})
    : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;

  @override
  bool get isListening => _speech.isListening;

  @override
  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String error)? onError,
  }) {
    return _speech.initialize(
      onStatus: onStatus,
      onError: onError == null ? null : (err) => onError(err.errorMsg),
    );
  }

  @override
  Future<List<String>> availableLocaleIds() async {
    final locales = await _speech.locales();
    return locales.map((l) => l.localeId).toList();
  }

  @override
  Future<void> listen({
    required String localeId,
    required void Function(String recognizedWords, bool isFinal) onResult,
    Duration listenFor = const Duration(seconds: 20),
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    await _speech.listen(
      onResult: (result) =>
          onResult(result.recognizedWords, result.finalResult),
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        partialResults: true,
        cancelOnError: true,
        listenFor: listenFor,
        pauseFor: pauseFor,
        listenMode: ListenMode.dictation,
      ),
    );
  }

  @override
  Future<void> stop() => _speech.stop();

  @override
  Future<void> cancel() => _speech.cancel();
}

/// Shared Chinese (`zh_CN`) Speech-to-Text service for AI Roleplay (`ISS-10`) & Pronunciation (`ISS-12`).
///
/// Handles microphone permission denial and missing Google Speech Services gracefully
/// without crashing on Android Emulators or restricted devices.
class SttService {
  SttService({SttEngineAdapter? engine})
    : _engine = engine ?? SpeechToTextEngineAdapter();

  static const List<String> chineseLocaleCandidates = [
    'zh_CN',
    'zh-CN',
    'cmn_CN',
    'cmn-Hans-CN',
    'zh-Hans-CN',
    'zh',
  ];

  static const String permissionDeniedMessage =
      'Không có quyền Micro hoặc dịch vụ nhận diện giọng nói chưa khả dụng. '
      'Hãy cấp quyền Micro (RECORD_AUDIO) trong Cài đặt ứng dụng để nói tiếng Trung.';

  static const String unavailableMessage =
      'Thiết bị hiện không hỗ trợ nhận diện giọng nói tiếng Trung (STT). '
      'Bạn vẫn có thể nhập văn bản trực tiếp.';

  final SttEngineAdapter _engine;

  bool _initialized = false;
  SttAvailabilityStatus _availability = SttAvailabilityStatus.unknown;
  String _resolvedLocaleId = 'zh_CN';

  SttAvailabilityStatus get availability => _availability;

  String get resolvedLocaleId => _resolvedLocaleId;

  bool get isListening => _engine.isListening;

  Future<SttAvailabilityStatus> initialize({
    void Function(String status)? onStatus,
    void Function(String error)? onError,
  }) async {
    if (_initialized && _availability == SttAvailabilityStatus.available) {
      return _availability;
    }

    try {
      final ok = await _engine.initialize(onStatus: onStatus, onError: onError);
      if (!ok) {
        _initialized = false;
        _availability = SttAvailabilityStatus.permissionDenied;
        return _availability;
      }

      _initialized = true;
      _availability = SttAvailabilityStatus.available;
      try {
        final locales = await _engine.availableLocaleIds();
        _resolvedLocaleId = _pickChineseLocale(locales);
      } catch (_) {
        _resolvedLocaleId = 'zh_CN';
      }
      return _availability;
    } on MissingPluginException {
      _initialized = false;
      _availability = SttAvailabilityStatus.unavailable;
      return _availability;
    } on PlatformException {
      _initialized = false;
      _availability = SttAvailabilityStatus.unavailable;
      return _availability;
    } catch (_) {
      _initialized = false;
      _availability = SttAvailabilityStatus.unavailable;
      return _availability;
    }
  }

  /// Starts capturing Mandarin Chinese speech and streams recognized text to [onResult].
  Future<SttStartResult> startListeningChinese({
    required void Function(String recognizedWords, bool isFinal) onResult,
    void Function(String status)? onStatus,
    void Function(String error)? onError,
    Duration listenFor = const Duration(seconds: 20),
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    final status = await initialize(onStatus: onStatus, onError: onError);
    if (status == SttAvailabilityStatus.permissionDenied) {
      return const SttStartResult(
        started: false,
        status: SttAvailabilityStatus.permissionDenied,
        message: permissionDeniedMessage,
      );
    }
    if (status != SttAvailabilityStatus.available) {
      return const SttStartResult(
        started: false,
        status: SttAvailabilityStatus.unavailable,
        message: unavailableMessage,
      );
    }

    try {
      await _engine.listen(
        localeId: _resolvedLocaleId,
        onResult: onResult,
        listenFor: listenFor,
        pauseFor: pauseFor,
      );
      return SttStartResult(
        started: true,
        status: SttAvailabilityStatus.available,
        localeUsed: _resolvedLocaleId,
      );
    } on MissingPluginException {
      _availability = SttAvailabilityStatus.unavailable;
      return const SttStartResult(
        started: false,
        status: SttAvailabilityStatus.unavailable,
        message: unavailableMessage,
      );
    } on PlatformException {
      _availability = SttAvailabilityStatus.unavailable;
      return const SttStartResult(
        started: false,
        status: SttAvailabilityStatus.unavailable,
        message: unavailableMessage,
      );
    } catch (_) {
      return const SttStartResult(
        started: false,
        status: SttAvailabilityStatus.unavailable,
        message: unavailableMessage,
      );
    }
  }

  Future<void> stop() async {
    try {
      await _engine.stop();
    } catch (_) {}
  }

  Future<void> cancel() async {
    try {
      await _engine.cancel();
    } catch (_) {}
  }

  static String _pickChineseLocale(List<String> availableIds) {
    if (availableIds.isEmpty) return 'zh_CN';

    final lowerMap = <String, String>{
      for (final id in availableIds) id.toLowerCase(): id,
    };
    for (final candidate in chineseLocaleCandidates) {
      final matched = lowerMap[candidate.toLowerCase()];
      if (matched != null) return matched;
    }
    for (final id in availableIds) {
      final lower = id.toLowerCase();
      if (lower.startsWith('zh') || lower.startsWith('cmn')) {
        return id;
      }
    }
    return 'zh_CN';
  }
}

/// Overridable engine adapter provider for unit & widget tests.
final sttEngineAdapterProvider = Provider<SttEngineAdapter>(
  (ref) => SpeechToTextEngineAdapter(),
);

/// Single shared Chinese [SttService] provider for AI Roleplay (`ISS-10`) and Pronunciation (`ISS-12`).
final sttServiceProvider = Provider<SttService>((ref) {
  final service = SttService(engine: ref.watch(sttEngineAdapterProvider));
  ref.onDispose(() {
    unawaited(service.cancel());
  });
  return service;
});
