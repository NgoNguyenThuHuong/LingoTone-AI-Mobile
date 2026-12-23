import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../lessons/data/lessons_providers.dart';
import 'ai_tutor_remote_data_source.dart';
import 'ai_tutor_repository.dart';
import 'roleplay_models.dart';

final aiTutorRemoteDataSourceProvider = Provider<AiTutorRemoteDataSource>((
  ref,
) {
  return AiTutorRemoteDataSource(apiClient: ref.watch(dioApiClientProvider));
});

final aiTutorRepositoryProvider = Provider<AiTutorRepository>((ref) {
  return OnlineAiTutorRepository(
    remoteDataSource: ref.watch(aiTutorRemoteDataSourceProvider),
  );
});

/// Cached list of AI Roleplay scenarios by optional HSK level (`1..6` or `null`).
class RoleplayScenariosNotifier
    extends AsyncNotifier<AiEnvelopeResult<List<RoleplayScenario>>> {
  RoleplayScenariosNotifier(this.hskLevel);

  final int? hskLevel;

  @override
  Future<AiEnvelopeResult<List<RoleplayScenario>>> build() async {
    ref.watch(authCacheScopeProvider);
    final repo = ref.watch(aiTutorRepositoryProvider);
    return repo.getRoleplayScenarios(hskLevel: hskLevel);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(aiTutorRepositoryProvider);
      return repo.getRoleplayScenarios(hskLevel: hskLevel);
    });
  }
}

final roleplayScenariosProvider =
    AsyncNotifierProvider.family<
      RoleplayScenariosNotifier,
      AiEnvelopeResult<List<RoleplayScenario>>,
      int?
    >(RoleplayScenariosNotifier.new, retry: (_, _) => null);

/// Chat session state for a single AI Roleplay scenario.
class RoleplayChatState {
  const RoleplayChatState({
    required this.scenarioId,
    this.messages = const [],
    this.isSending = false,
    this.isCompleting = false,
    this.isListening = false,
    this.hasFallbackResponse = false,
    this.fallbackBannerMessage,
    this.completionResult,
    this.errorMessage,
  });

  final int scenarioId;
  final List<RoleplayChatMessage> messages;
  final bool isSending;
  final bool isCompleting;
  final bool isListening;
  final bool hasFallbackResponse;
  final String? fallbackBannerMessage;
  final RoleplayCompletionResult? completionResult;
  final String? errorMessage;

  int get userTurnCount => messages.where((m) => m.isUser).length;

  bool get isCompleted => completionResult != null;

  bool get canComplete => userTurnCount >= 1 && !isCompleting && !isSending;

  RoleplayChatState copyWith({
    List<RoleplayChatMessage>? messages,
    bool? isSending,
    bool? isCompleting,
    bool? isListening,
    bool? hasFallbackResponse,
    String? fallbackBannerMessage,
    bool clearFallbackBanner = false,
    RoleplayCompletionResult? completionResult,
    bool clearCompletionResult = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return RoleplayChatState(
      scenarioId: scenarioId,
      messages: messages ?? this.messages,
      isSending: isSending ?? this.isSending,
      isCompleting: isCompleting ?? this.isCompleting,
      isListening: isListening ?? this.isListening,
      hasFallbackResponse: hasFallbackResponse ?? this.hasFallbackResponse,
      fallbackBannerMessage: clearFallbackBanner
          ? null
          : (fallbackBannerMessage ?? this.fallbackBannerMessage),
      completionResult: clearCompletionResult
          ? null
          : (completionResult ?? this.completionResult),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages an active AI Roleplay chat session, transparent `isFallback` tracking,
/// and real PostgreSQL XP persistence via `POST /api/v1/ai/roleplay/complete`.
class RoleplayChatController extends Notifier<RoleplayChatState> {
  RoleplayChatController(this.scenarioId);

  final int scenarioId;
  int _msgSeq = 0;

  @override
  RoleplayChatState build() {
    ref.watch(authCacheScopeProvider);
    return RoleplayChatState(scenarioId: scenarioId);
  }

  /// Sends a learner message to `POST /api/v1/ai/roleplay/chat`.
  ///
  /// Never fabricates an AI reply on network/server error; preserves transparent
  /// `isFallback` flag when Backend falls back due to Gemini unavailability.
  Future<RoleplayAiReply> sendMessage({
    required String text,
    int? hskLevel,
  }) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) {
      throw const AppException(
        'Vui lòng nhập hoặc nói câu tiếng Trung trước khi gửi.',
        type: AppErrorType.badRequest,
        code: 'INVALID_MESSAGE',
      );
    }
    if (state.isSending) {
      throw const AppException(
        'AI đang phản hồi lượt trước, vui lòng đợi.',
        type: AppErrorType.conflict,
        code: 'CHAT_IN_PROGRESS',
      );
    }

    final historyBefore = state.messages
        .map(
          (m) => RoleplayHistoryTurn(
            role: m.isUser ? 'user' : 'assistant',
            content: m.hanzi,
          ),
        )
        .toList();

    final userMessage = RoleplayChatMessage(
      id: 'u_${++_msgSeq}',
      isUser: true,
      hanzi: cleaned,
      timestamp: DateTime.now().toUtc(),
    );

    final withUserMsg = [...state.messages, userMessage];
    state = state.copyWith(
      messages: List.unmodifiable(withUserMsg),
      isSending: true,
      clearError: true,
    );

    try {
      final repo = ref.read(aiTutorRepositoryProvider);
      final result = await repo.sendRoleplayChat(
        scenarioId: scenarioId,
        message: cleaned,
        history: historyBefore,
        hskLevel: hskLevel,
      );

      final reply = result.data;
      final aiMessage = RoleplayChatMessage(
        id: 'a_${++_msgSeq}',
        isUser: false,
        hanzi: reply.replyHanzi,
        pinyin: reply.replyPinyin,
        vietnamese: reply.replyVietnamese,
        correction: reply.correction,
        suggestion: reply.suggestion,
        isFallback: result.isFallback,
        fallbackReason: reply.fallbackReason,
        timestamp: DateTime.now().toUtc(),
      );

      state = state.copyWith(
        messages: List.unmodifiable([...withUserMsg, aiMessage]),
        isSending: false,
        hasFallbackResponse: state.hasFallbackResponse || result.isFallback,
        fallbackBannerMessage: result.isFallback
            ? _friendlyFallbackNotice(reply.fallbackReason)
            : state.fallbackBannerMessage,
        clearError: true,
      );
      return reply;
    } on AppException catch (e) {
      // Revert optimistic user bubble on request error so history stays accurate.
      final reverted = state.messages
          .where((m) => m.id != userMessage.id)
          .toList();
      state = state.copyWith(
        messages: List.unmodifiable(reverted),
        isSending: false,
        errorMessage: e.message,
      );
      rethrow;
    } catch (_) {
      final reverted = state.messages
          .where((m) => m.id != userMessage.id)
          .toList();
      state = state.copyWith(
        messages: List.unmodifiable(reverted),
        isSending: false,
        errorMessage: 'Không thể kết nối tới AI Roleplay. Vui lòng thử lại.',
      );
      rethrow;
    }
  }

  /// Persists real Roleplay XP to PostgreSQL via `POST /api/v1/ai/roleplay/complete`.
  ///
  /// Never fakes XP or completion state when the Backend call fails.
  Future<RoleplayCompletionResult> completeSession() async {
    if (state.userTurnCount < 1) {
      throw const AppException(
        'Hãy gửi ít nhất 1 câu hội thoại trước khi hoàn thành để nhận XP.',
        type: AppErrorType.badRequest,
        code: 'INVALID_TURNS_COMPLETED',
      );
    }
    if (state.isCompleting) {
      throw const AppException(
        'Đang lưu kết quả hội thoại, vui lòng đợi.',
        type: AppErrorType.conflict,
        code: 'COMPLETE_IN_PROGRESS',
      );
    }

    state = state.copyWith(isCompleting: true, clearError: true);
    try {
      final repo = ref.read(aiTutorRepositoryProvider);
      final result = await repo.completeRoleplay(
        scenarioId: scenarioId,
        turnsCompleted: state.userTurnCount,
      );
      state = state.copyWith(
        isCompleting: false,
        completionResult: result,
        clearError: true,
      );
      return result;
    } on AppException catch (e) {
      state = state.copyWith(isCompleting: false, errorMessage: e.message);
      rethrow;
    } catch (_) {
      state = state.copyWith(
        isCompleting: false,
        errorMessage: 'Không thể lưu XP hội thoại. Vui lòng thử lại.',
      );
      rethrow;
    }
  }

  void setListening(bool listening) {
    if (state.isListening == listening) return;
    state = state.copyWith(isListening: listening);
  }

  void reset() {
    state = RoleplayChatState(scenarioId: scenarioId);
  }

  static String _friendlyFallbackNotice(String? reason) {
    return switch (reason) {
      'API_KEY_NOT_CONFIGURED' => 'Chế độ dự phòng (Fallback): Backend chưa cấu hình GEMINI_API_KEY nên đây không phải phản hồi AI thật.',
      'UPSTREAM_RATE_LIMITED' => 'Chế độ dự phòng (Fallback): Dịch vụ Gemini AI đang quá tải (429). Vui lòng thử lại sau giây lát.',
      'UPSTREAM_TIMEOUT' =>
        'Chế độ dự phòng (Fallback): Kết nối tới Gemini AI quá thời gian chờ.',
      _ => 'Chế độ dự phòng (Fallback): Dịch vụ Gemini AI tạm thời không khả dụng — phản hồi hiển thị chỉ mang tính thay thế.',
    };
  }
}

final roleplayChatControllerProvider =
    NotifierProvider.family<RoleplayChatController, RoleplayChatState, int>(
      RoleplayChatController.new,
    );
