import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/services/stt_service.dart';
import '../../lessons/data/lessons_providers.dart';
import '../domain/pronunciation_matcher.dart';
import 'character_practice_remote_data_source.dart';
import 'character_practice_repository.dart';
import 'pronunciation_models.dart';

final characterPracticeRemoteDataSourceProvider =
    Provider<CharacterPracticeRemoteDataSource>((ref) {
      return CharacterPracticeRemoteDataSource(
        apiClient: ref.watch(dioApiClientProvider),
      );
    });

final characterPracticeRepositoryProvider =
    Provider<CharacterPracticeRepository>((ref) {
      return OnlineCharacterPracticeRepository(
        remoteDataSource: ref.watch(characterPracticeRemoteDataSourceProvider),
      );
    });

/// Query key for [practiceCharactersProvider].
class CharacterPracticeQuery {
  const CharacterPracticeQuery({this.hskLevel, this.search = ''});

  final int? hskLevel;
  final String search;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CharacterPracticeQuery &&
          hskLevel == other.hskLevel &&
          search == other.search;

  @override
  int get hashCode => Object.hash(hskLevel, search);
}

class PracticeCharactersNotifier extends AsyncNotifier<CharacterPageResult> {
  PracticeCharactersNotifier(this.query);

  final CharacterPracticeQuery query;

  @override
  Future<CharacterPageResult> build() async {
    ref.watch(authCacheScopeProvider);
    final repo = ref.watch(characterPracticeRepositoryProvider);
    return repo.searchCharacters(
      hskLevel: query.hskLevel,
      search: query.search.isEmpty ? null : query.search,
      page: 1,
      pageSize: 20,
    );
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(characterPracticeRepositoryProvider);
      return repo.searchCharacters(
        hskLevel: query.hskLevel,
        search: query.search.isEmpty ? null : query.search,
        page: 1,
        pageSize: 20,
      );
    });
  }
}

final practiceCharactersProvider =
    AsyncNotifierProvider.family<
      PracticeCharactersNotifier,
      CharacterPageResult,
      CharacterPracticeQuery
    >(PracticeCharactersNotifier.new, retry: (_, _) => null);

class CharacterDetailNotifier extends AsyncNotifier<CharacterDetailResult> {
  CharacterDetailNotifier(this.hanzi);

  final String hanzi;

  @override
  Future<CharacterDetailResult> build() async {
    ref.watch(authCacheScopeProvider);
    final repo = ref.watch(characterPracticeRepositoryProvider);
    return repo.getCharacterDetail(hanzi);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(characterPracticeRepositoryProvider);
      return repo.getCharacterDetail(hanzi);
    });
  }
}

final characterDetailProvider =
    AsyncNotifierProvider.family<
      CharacterDetailNotifier,
      CharacterDetailResult,
      String
    >(CharacterDetailNotifier.new, retry: (_, _) => null);

/// Immutable state for live Pronunciation STT practice (`ISS-12`).
class PronunciationPracticeState {
  const PronunciationPracticeState({
    this.targetText = '你好',
    this.targetPinyin = 'nǐ hǎo',
    this.targetMeaning = 'Xin chào',
    this.isListening = false,
    this.liveTranscript = '',
    this.lastResult,
    this.permissionDenied = false,
    this.sttUnavailable = false,
    this.guidanceMessage,
    this.localeUsed,
  });

  final String targetText;
  final String targetPinyin;
  final String targetMeaning;
  final bool isListening;
  final String liveTranscript;
  final PronunciationMatchResult? lastResult;
  final bool permissionDenied;
  final bool sttUnavailable;
  final String? guidanceMessage;
  final String? localeUsed;

  PronunciationPracticeState copyWith({
    String? targetText,
    String? targetPinyin,
    String? targetMeaning,
    bool? isListening,
    String? liveTranscript,
    PronunciationMatchResult? lastResult,
    bool clearLastResult = false,
    bool? permissionDenied,
    bool? sttUnavailable,
    String? guidanceMessage,
    bool clearGuidance = false,
    String? localeUsed,
  }) {
    return PronunciationPracticeState(
      targetText: targetText ?? this.targetText,
      targetPinyin: targetPinyin ?? this.targetPinyin,
      targetMeaning: targetMeaning ?? this.targetMeaning,
      isListening: isListening ?? this.isListening,
      liveTranscript: liveTranscript ?? this.liveTranscript,
      lastResult: clearLastResult ? null : (lastResult ?? this.lastResult),
      permissionDenied: permissionDenied ?? this.permissionDenied,
      sttUnavailable: sttUnavailable ?? this.sttUnavailable,
      guidanceMessage: clearGuidance
          ? null
          : (guidanceMessage ?? this.guidanceMessage),
      localeUsed: localeUsed ?? this.localeUsed,
    );
  }
}

/// Manages real Chinese STT recording and deterministic transcript matching.
class PronunciationController extends Notifier<PronunciationPracticeState> {
  static const String emulatorPermissionGuide =
      'Ứng dụng chưa có quyền Micro (RECORD_AUDIO). '
      'Hãy mở Cài đặt ứng dụng → Quyền → Micro → Cho phép. '
      'Nếu đang chạy trên Android Emulator, hãy bật Virtual Microphone và cập nhật Google Speech Services.';

  static const String sttUnavailableGuide =
      'Dịch vụ nhận diện giọng nói tiếng Trung (STT) hiện chưa khả dụng trên thiết bị này. '
      'Hãy cài đặt/bật Google Speech Services và gói ngôn ngữ Tiếng Trung (zh-CN), '
      'hoặc bạn vẫn có thể bấm Nghe mẫu (TTS) để tự luyện đọc.';

  @override
  PronunciationPracticeState build() {
    ref.watch(authCacheScopeProvider);
    return const PronunciationPracticeState();
  }

  /// Selects a new target Chinese word/phrase and clears previous attempt output.
  void selectTarget({
    required String hanzi,
    String pinyin = '',
    String meaning = '',
  }) {
    final cleaned = hanzi.trim();
    if (cleaned.isEmpty) return;
    state = state.copyWith(
      targetText: cleaned,
      targetPinyin: pinyin.trim(),
      targetMeaning: meaning.trim(),
      liveTranscript: '',
      clearLastResult: true,
      clearGuidance: true,
      permissionDenied: false,
      sttUnavailable: false,
    );
  }

  /// Starts Mandarin Chinese (`zh_CN`) speech capture via [SttService].
  Future<SttStartResult> startRecording() async {
    final stt = ref.read(sttServiceProvider);
    state = state.copyWith(
      isListening: true,
      liveTranscript: '',
      clearLastResult: true,
      permissionDenied: false,
      sttUnavailable: false,
      clearGuidance: true,
    );

    final startResult = await stt.startListeningChinese(
      onResult: (words, isFinal) {
        final evaluation = PronunciationMatcher.evaluate(
          targetText: state.targetText,
          recognizedText: words,
        );
        state = state.copyWith(
          liveTranscript: words,
          lastResult: evaluation,
          isListening: isFinal ? false : state.isListening,
        );
      },
      onStatus: (status) {
        if (status == 'done' || status == 'notListening') {
          if (state.isListening) {
            state = state.copyWith(isListening: false);
          }
        }
      },
      onError: (err) {
        final lower = err.toLowerCase();
        final isPerm = lower.contains('permission') || lower.contains('denied');
        state = state.copyWith(
          isListening: false,
          permissionDenied: isPerm || state.permissionDenied,
          guidanceMessage: isPerm
              ? emulatorPermissionGuide
              : 'Không thu được giọng nói rõ ràng ($err). Vui lòng nói gần micro hơn và thử lại.',
        );
      },
    );

    if (!startResult.started) {
      final isDenied =
          startResult.status == SttAvailabilityStatus.permissionDenied;
      state = state.copyWith(
        isListening: false,
        permissionDenied: isDenied,
        sttUnavailable: !isDenied,
        guidanceMessage: isDenied
            ? emulatorPermissionGuide
            : sttUnavailableGuide,
      );
      return startResult;
    }

    state = state.copyWith(localeUsed: startResult.localeUsed);
    return startResult;
  }

  /// Stops active capture and finalizes evaluation on any captured transcript.
  Future<void> stopRecording() async {
    final stt = ref.read(sttServiceProvider);
    await stt.stop();
    final transcript = state.liveTranscript.trim();
    if (transcript.isNotEmpty) {
      final evaluation = PronunciationMatcher.evaluate(
        targetText: state.targetText,
        recognizedText: transcript,
      );
      state = state.copyWith(isListening: false, lastResult: evaluation);
    } else {
      state = state.copyWith(isListening: false);
    }
  }

  void clearAttempt() {
    state = state.copyWith(
      liveTranscript: '',
      clearLastResult: true,
      clearGuidance: true,
      permissionDenied: false,
      sttUnavailable: false,
    );
  }
}

final pronunciationControllerProvider =
    NotifierProvider<PronunciationController, PronunciationPracticeState>(
      PronunciationController.new,
    );
