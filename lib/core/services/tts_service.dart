import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Availability status of Chinese (`zh-CN`) Text-to-Speech on the current device.
enum TtsAvailabilityStatus {
  unknown,
  available,
  missingChineseVoice,
  unavailable,
}

/// Outcome of a [TtsService.speakChinese] invocation with graceful fallback info.
class TtsSpeakResult {
  const TtsSpeakResult({
    required this.spoken,
    required this.status,
    this.languageUsed,
    this.message,
  });

  final bool spoken;
  final TtsAvailabilityStatus status;
  final String? languageUsed;
  final String? message;
}

/// Platform-agnostic adapter around [FlutterTts] to allow deterministic unit tests.
abstract interface class TtsEngineAdapter {
  Future<dynamic> isLanguageAvailable(String language);

  Future<dynamic> getVoices();

  Future<dynamic> setLanguage(String language);

  Future<dynamic> setSpeechRate(double rate);

  Future<dynamic> setPitch(double pitch);

  Future<dynamic> setVolume(double volume);

  Future<dynamic> awaitSpeakCompletion(bool awaitCompletion);

  Future<dynamic> speak(String text);

  Future<dynamic> stop();
}

/// Production [TtsEngineAdapter] backed by `flutter_tts`.
class FlutterTtsEngineAdapter implements TtsEngineAdapter {
  FlutterTtsEngineAdapter({FlutterTts? tts}) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;

  @override
  Future<dynamic> isLanguageAvailable(String language) =>
      _tts.isLanguageAvailable(language);

  @override
  Future<dynamic> getVoices() => _tts.getVoices;

  @override
  Future<dynamic> setLanguage(String language) => _tts.setLanguage(language);

  @override
  Future<dynamic> setSpeechRate(double rate) => _tts.setSpeechRate(rate);

  @override
  Future<dynamic> setPitch(double pitch) => _tts.setPitch(pitch);

  @override
  Future<dynamic> setVolume(double volume) => _tts.setVolume(volume);

  @override
  Future<dynamic> awaitSpeakCompletion(bool awaitCompletion) =>
      _tts.awaitSpeakCompletion(awaitCompletion);

  @override
  Future<dynamic> speak(String text) => _tts.speak(text);

  @override
  Future<dynamic> stop() => _tts.stop();
}

/// Shared Chinese (`zh-CN`) Text-to-Speech service for Lessons (`ISS-16`) & Pronunciation (`ISS-12`).
///
/// Checks Chinese voice availability and falls back gracefully without crashing
/// when a device/emulator does not have a Chinese TTS voice installed.
class TtsService {
  TtsService({
    TtsEngineAdapter? engine,
    double defaultSpeechRate = 0.48,
    double defaultPitch = 1.0,
    double defaultVolume = 1.0,
  }) : _engine = engine ?? FlutterTtsEngineAdapter(),
       _speechRate = defaultSpeechRate.clamp(minSpeechRate, maxSpeechRate),
       _pitch = defaultPitch,
       _volume = defaultVolume;

  static const double minSpeechRate = 0.2;
  static const double maxSpeechRate = 1.0;

  static const List<String> chineseLocaleCandidates = [
    'zh-CN',
    'zh_CN',
    'zh-Hans-CN',
    'cmn-Hans-CN',
    'zh',
  ];

  static const String missingVoiceMessage =
      'Thiết bị chưa hỗ trợ hoặc chưa cài giọng đọc tiếng Trung (zh-CN). '
      'Hãy cài dữ liệu giọng nói tiếng Trung trong Cài đặt TTS của Android.';

  static const String unavailableMessage =
      'Dịch vụ phát âm (TTS) hiện không khả dụng trên thiết bị này.';

  final TtsEngineAdapter _engine;
  double _speechRate;
  final double _pitch;
  final double _volume;

  TtsAvailabilityStatus _availability = TtsAvailabilityStatus.unknown;
  String? _resolvedLanguage;

  TtsAvailabilityStatus get availability => _availability;

  String? get resolvedLanguage => _resolvedLanguage;

  double get speechRate => _speechRate;

  /// Checks whether the device supports Mandarin Chinese (`zh-CN`) TTS.
  Future<TtsAvailabilityStatus> checkChineseVoiceAvailability({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _availability != TtsAvailabilityStatus.unknown) {
      return _availability;
    }

    try {
      for (final candidate in chineseLocaleCandidates) {
        final rawAvailable = await _engine.isLanguageAvailable(candidate);
        if (_isTruthyAvailability(rawAvailable)) {
          _resolvedLanguage = candidate;
          _availability = TtsAvailabilityStatus.available;
          return _availability;
        }
      }

      // Secondary check via installed voice list in case locale formatting differs.
      final rawVoices = await _engine.getVoices();
      final matchedLocale = _findChineseVoiceLocale(rawVoices);
      if (matchedLocale != null) {
        _resolvedLanguage = matchedLocale;
        _availability = TtsAvailabilityStatus.available;
        return _availability;
      }

      _resolvedLanguage = null;
      _availability = TtsAvailabilityStatus.missingChineseVoice;
      return _availability;
    } on MissingPluginException {
      _resolvedLanguage = null;
      _availability = TtsAvailabilityStatus.unavailable;
      return _availability;
    } on PlatformException {
      _resolvedLanguage = null;
      _availability = TtsAvailabilityStatus.unavailable;
      return _availability;
    } catch (_) {
      _resolvedLanguage = null;
      _availability = TtsAvailabilityStatus.unavailable;
      return _availability;
    }
  }

  /// Updates speech rate (clamped to `[0.2, 1.0]`).
  Future<void> setSpeechRate(double rate) async {
    _speechRate = rate.clamp(minSpeechRate, maxSpeechRate);
    try {
      await _engine.setSpeechRate(_speechRate);
    } catch (_) {
      // Ignore engine errors; rate will be applied again before next speak.
    }
  }

  /// Speaks Chinese [text] using `zh-CN` voice, returning a safe [TtsSpeakResult].
  Future<TtsSpeakResult> speakChinese(String text, {double? speechRate}) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) {
      return TtsSpeakResult(
        spoken: false,
        status: _availability,
        languageUsed: _resolvedLanguage,
        message: 'Không có nội dung văn bản để phát âm.',
      );
    }

    final status = await checkChineseVoiceAvailability();
    if (status == TtsAvailabilityStatus.missingChineseVoice) {
      return const TtsSpeakResult(
        spoken: false,
        status: TtsAvailabilityStatus.missingChineseVoice,
        message: missingVoiceMessage,
      );
    }
    if (status == TtsAvailabilityStatus.unavailable) {
      return const TtsSpeakResult(
        spoken: false,
        status: TtsAvailabilityStatus.unavailable,
        message: unavailableMessage,
      );
    }

    final language = _resolvedLanguage ?? 'zh-CN';
    final effectiveRate = (speechRate ?? _speechRate).clamp(
      minSpeechRate,
      maxSpeechRate,
    );

    try {
      await _engine.stop();
      await _engine.awaitSpeakCompletion(false);
      await _engine.setLanguage(language);
      await _engine.setSpeechRate(effectiveRate);
      await _engine.setPitch(_pitch);
      await _engine.setVolume(_volume);
      final speakResult = await _engine.speak(cleaned);

      if (speakResult == 0 || speakResult == false) {
        return TtsSpeakResult(
          spoken: false,
          status: TtsAvailabilityStatus.unavailable,
          languageUsed: language,
          message: unavailableMessage,
        );
      }

      return TtsSpeakResult(
        spoken: true,
        status: TtsAvailabilityStatus.available,
        languageUsed: language,
      );
    } on MissingPluginException {
      _availability = TtsAvailabilityStatus.unavailable;
      return const TtsSpeakResult(
        spoken: false,
        status: TtsAvailabilityStatus.unavailable,
        message: unavailableMessage,
      );
    } on PlatformException {
      _availability = TtsAvailabilityStatus.unavailable;
      return const TtsSpeakResult(
        spoken: false,
        status: TtsAvailabilityStatus.unavailable,
        message: unavailableMessage,
      );
    } catch (_) {
      return const TtsSpeakResult(
        spoken: false,
        status: TtsAvailabilityStatus.unavailable,
        message: unavailableMessage,
      );
    }
  }

  /// Stops any active speech playback safely.
  Future<void> stop() async {
    try {
      await _engine.stop();
    } catch (_) {
      // Never throw on stop during widget disposal or unavailable engine.
    }
  }

  static bool _isTruthyAvailability(dynamic raw) {
    if (raw is bool) return raw;
    if (raw is num) return raw == 1;
    if (raw is String) {
      final normalized = raw.trim().toLowerCase();
      return normalized == 'true' || normalized == '1';
    }
    return false;
  }

  static String? _findChineseVoiceLocale(dynamic rawVoices) {
    if (rawVoices is! List) return null;
    for (final voice in rawVoices) {
      if (voice is Map) {
        final locale = (voice['locale'] ?? voice['language'] ?? '')
            .toString()
            .trim();
        final lower = locale.toLowerCase();
        if (lower.startsWith('zh') || lower.startsWith('cmn')) {
          return locale;
        }
      }
    }
    return null;
  }
}

/// Overridable engine adapter provider for unit/widget testing.
final ttsEngineAdapterProvider = Provider<TtsEngineAdapter>(
  (ref) => FlutterTtsEngineAdapter(),
);

/// Single shared Chinese [TtsService] provider for Lessons (`ISS-16`), AI Roleplay (`ISS-10`), and Pronunciation (`ISS-12`).
final ttsServiceProvider = Provider<TtsService>((ref) {
  final service = TtsService(engine: ref.watch(ttsEngineAdapterProvider));
  ref.onDispose(() {
    unawaited(service.stop());
  });
  return service;
});
