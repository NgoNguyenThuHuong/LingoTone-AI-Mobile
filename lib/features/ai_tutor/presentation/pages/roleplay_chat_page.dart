import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/theme/app_radius.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/services/stt_service.dart';
import '../../../../core/services/tts_service.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/roleplay_models.dart';
import '../../data/roleplay_providers.dart';

/// Interactive AI Roleplay chat screen with Chinese TTS, STT voice input,
/// transparent `isFallback` warning banner, and real XP completion (`ISS-10`).
class RoleplayChatPage extends ConsumerStatefulWidget {
  const RoleplayChatPage({
    super.key,
    required this.scenarioId,
    this.initialScenario,
  });

  final int scenarioId;
  final RoleplayScenario? initialScenario;

  @override
  ConsumerState<RoleplayChatPage> createState() => _RoleplayChatPageState();
}

class _RoleplayChatPageState extends ConsumerState<RoleplayChatPage> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late final SttService _sttService;
  late final TtsService _ttsService;

  @override
  void initState() {
    super.initState();
    _sttService = ref.read(sttServiceProvider);
    _ttsService = ref.read(ttsServiceProvider);
  }

  @override
  void dispose() {
    unawaited(_sttService.cancel());
    unawaited(_ttsService.stop());
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  RoleplayScenario? _resolveScenario() {
    if (widget.initialScenario != null) return widget.initialScenario;
    final cached = ref.watch(roleplayScenariosProvider(null)).value;
    if (cached == null) return null;
    for (final s in cached.data) {
      if (s.id == widget.scenarioId) return s;
    }
    return null;
  }

  Future<void> _handleSend(RoleplayScenario? scenario) async {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;

    final controller = ref.read(
      roleplayChatControllerProvider(widget.scenarioId).notifier,
    );
    if (ref.read(roleplayChatControllerProvider(widget.scenarioId)).isSending) {
      return;
    }

    if (ref.read(sttServiceProvider).isListening) {
      await ref.read(sttServiceProvider).stop();
      controller.setListening(false);
    }

    _inputController.clear();
    try {
      await controller.sendMessage(text: text, hskLevel: scenario?.hskLevel);
      _scrollToBottom();
    } on AppException catch (e) {
      _inputController.text = text;
      if (!mounted) return;
      AppSnackBar.showError(context, e.message);
    } catch (_) {
      _inputController.text = text;
      if (!mounted) return;
      AppSnackBar.showError(
        context,
        'Không thể gửi tin nhắn tới AI Roleplay. Vui lòng thử lại.',
      );
    }
  }

  Future<void> _handleSpeak(String hanzi) async {
    final res = await ref.read(ttsServiceProvider).speakChinese(hanzi);
    if (!mounted) return;
    if (!res.spoken && res.message != null) {
      AppSnackBar.showInfo(context, res.message!);
    }
  }

  Future<void> _handleToggleVoiceInput() async {
    final stt = ref.read(sttServiceProvider);
    final controller = ref.read(
      roleplayChatControllerProvider(widget.scenarioId).notifier,
    );
    final chatState = ref.read(
      roleplayChatControllerProvider(widget.scenarioId),
    );

    if (chatState.isListening) {
      await stt.stop();
      controller.setListening(false);
      return;
    }

    final startResult = await stt.startListeningChinese(
      onResult: (words, isFinal) {
        if (!mounted) return;
        _inputController.text = words;
        _inputController.selection = TextSelection.collapsed(
          offset: words.length,
        );
        if (isFinal) {
          controller.setListening(false);
        }
      },
      onStatus: (status) {
        if (!mounted) return;
        if (status == 'done' || status == 'notListening') {
          controller.setListening(false);
        }
      },
      onError: (_) {
        if (!mounted) return;
        controller.setListening(false);
      },
    );

    if (!mounted) return;
    if (!startResult.started) {
      controller.setListening(false);
      AppSnackBar.showInfo(
        context,
        startResult.message ?? SttService.unavailableMessage,
      );
      return;
    }
    controller.setListening(true);
  }

  Future<void> _handleCompleteSession() async {
    final controller = ref.read(
      roleplayChatControllerProvider(widget.scenarioId).notifier,
    );
    try {
      final result = await controller.completeSession();
      if (!mounted) return;
      AppSnackBar.showInfo(
        context,
        'Hoàn thành Roleplay! +${result.xpEarned} XP (Tổng: ${result.totalXp} XP • Level ${result.level})',
      );
    } on AppException catch (e) {
      if (!mounted) return;
      if (e.code == 'ROLEPLAY_XP_COOLDOWN' ||
          e.code == 'ROLEPLAY_XP_RATE_LIMITED') {
        AppSnackBar.showInfo(context, e.message);
      } else {
        AppSnackBar.showError(context, e.message);
      }
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.showError(
        context,
        'Không thể lưu XP hội thoại. Vui lòng thử lại.',
      );
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final scenario = _resolveScenario();
    final chatState = ref.watch(
      roleplayChatControllerProvider(widget.scenarioId),
    );
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          scenario?.title ?? 'AI Roleplay #${widget.scenarioId}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.xs),
            child: TextButton.icon(
              onPressed: chatState.canComplete ? _handleCompleteSession : null,
              icon: chatState.isCompleting
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.emoji_events_outlined, size: 18),
              label: const Text('Hoàn thành'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (chatState.hasFallbackResponse)
              _FallbackBanner(
                message: chatState.fallbackBannerMessage ?? 'Chế độ dự phòng (isFallback = true): Gemini AI tạm thời không khả dụng.',
              ),
            if (chatState.completionResult != null)
              _CompletionRewardBanner(result: chatState.completionResult!),
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(AppSpacing.md),
                itemCount:
                    1 +
                    chatState.messages.length +
                    (chatState.isSending ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _ScenarioIntroCard(
                      scenario: scenario,
                      onSpeakSample: scenario?.expectedDialogue != null
                          ? () => _handleSpeak(scenario!.expectedDialogue)
                          : null,
                    );
                  }
                  final msgIndex = index - 1;
                  if (msgIndex < chatState.messages.length) {
                    final msg = chatState.messages[msgIndex];
                    return _ChatBubble(
                      message: msg,
                      onSpeak: msg.isUser
                          ? null
                          : () => _handleSpeak(msg.hanzi),
                      onUseSuggestion: !msg.isUser && msg.suggestion.isNotEmpty
                          ? () {
                              _inputController.text = msg.suggestion;
                              _inputController.selection =
                                  TextSelection.collapsed(
                                    offset: msg.suggestion.length,
                                  );
                            }
                          : null,
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          'AI đang phản hồi...',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            if (chatState.isListening)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                color: colorScheme.errorContainer,
                child: Row(
                  children: [
                    Icon(
                      Icons.graphic_eq,
                      size: 18,
                      color: colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        'Đang nghe tiếng Trung (zh-CN)... Bấm Micro để dừng.',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sm,
                AppSpacing.xs,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                border: Border(
                  top: BorderSide(color: colorScheme.outlineVariant),
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: chatState.isListening
                        ? 'Dừng thu âm'
                        : 'Nhập bằng giọng nói tiếng Trung',
                    onPressed: chatState.isSending
                        ? null
                        : _handleToggleVoiceInput,
                    icon: Icon(
                      chatState.isListening ? Icons.mic : Icons.mic_none,
                      color: chatState.isListening
                          ? colorScheme.error
                          : colorScheme.primary,
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      enabled: !chatState.isSending,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _handleSend(scenario),
                      decoration: const InputDecoration(
                        hintText: 'Nhập hoặc nói tiếng Trung...',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  IconButton.filled(
                    tooltip: 'Gửi tin nhắn',
                    onPressed: chatState.isSending
                        ? null
                        : () => _handleSend(scenario),
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FallbackBanner extends StatelessWidget {
  const _FallbackBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      key: const Key('roleplay_fallback_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      color: colorScheme.errorContainer,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            color: colorScheme.onErrorContainer,
            size: 20,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onErrorContainer,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompletionRewardBanner extends StatelessWidget {
  const _CompletionRewardBanner({required this.result});

  final RoleplayCompletionResult result;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      key: const Key('roleplay_xp_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      color: colorScheme.primaryContainer,
      child: Row(
        children: [
          Icon(
            Icons.check_circle_outline,
            color: colorScheme.onPrimaryContainer,
            size: 20,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Đã lưu +${result.xpEarned} XP (${result.turnsCompleted} lượt) • Tổng ${result.totalXp} XP • Level ${result.level}',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScenarioIntroCard extends StatelessWidget {
  const _ScenarioIntroCard({required this.scenario, this.onSpeakSample});

  final RoleplayScenario? scenario;
  final VoidCallback? onSpeakSample;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.theater_comedy_outlined,
                  size: 18,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    scenario == null
                        ? 'Bắt đầu hội thoại tiếng Trung'
                        : 'Bối cảnh (HSK ${scenario!.hskLevel})',
                    style: textTheme.labelLarge?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (scenario != null && scenario!.context.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(scenario!.context, style: textTheme.bodyMedium),
            ],
            if (scenario != null && scenario!.expectedDialogue.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      'Gợi ý mở đầu: ${scenario!.expectedDialogue}',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (onSpeakSample != null)
                    IconButton(
                      tooltip: 'Nghe mẫu câu tiếng Trung',
                      icon: const Icon(Icons.volume_up_outlined, size: 20),
                      onPressed: onSpeakSample,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({
    required this.message,
    this.onSpeak,
    this.onUseSuggestion,
  });

  final RoleplayChatMessage message;
  final VoidCallback? onSpeak;
  final VoidCallback? onUseSuggestion;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (message.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.sm, left: 40),
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Text(
            message.hanzi,
            style: textTheme.bodyLarge?.copyWith(
              color: colorScheme.onPrimaryContainer,
            ),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.md, right: 24),
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: message.isFallback
              ? Border.all(color: colorScheme.error)
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    message.hanzi,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (onSpeak != null)
                  IconButton(
                    tooltip: 'Đọc câu AI bằng tiếng Trung',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    icon: const Icon(Icons.volume_up_outlined, size: 20),
                    onPressed: onSpeak,
                  ),
              ],
            ),
            if (message.pinyin.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                message.pinyin,
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.primary,
                ),
              ),
            ],
            if (message.vietnamese.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(message.vietnamese, style: textTheme.bodyMedium),
            ],
            if (message.correction != null &&
                message.correction!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.xs),
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Text(
                  'Gợi ý sửa lỗi: ${message.correction}',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
            ],
            if (message.suggestion.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              ActionChip(
                avatar: const Icon(Icons.lightbulb_outline, size: 16),
                label: Text(
                  message.suggestion,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onPressed: onUseSuggestion,
              ),
            ],
            if (message.isFallback) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Phản hồi dự phòng (isFallback = true)',
                style: textTheme.labelSmall?.copyWith(color: colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
