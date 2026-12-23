import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../config/theme/app_radius.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/services/stt_service.dart';
import '../../../../core/services/tts_service.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../../ai_tutor/presentation/widgets/ai_tool_banners.dart';
import '../../data/pronunciation_models.dart';
import '../../data/pronunciation_providers.dart';
import '../../domain/pronunciation_matcher.dart';

/// Native Pronunciation Practice page backed by Chinese `SttService` (`zh_CN`),
/// `TtsService` (`zh-CN`), and `/api/v1/characters` (`ISS-12`).
///
/// Strictly avoids random scores and clearly displays STT limitations.
class PronunciationPracticePage extends ConsumerStatefulWidget {
  const PronunciationPracticePage({super.key});

  @override
  ConsumerState<PronunciationPracticePage> createState() =>
      _PronunciationPracticePageState();
}

class _PronunciationPracticePageState
    extends ConsumerState<PronunciationPracticePage> {
  final _customTextController = TextEditingController();
  int? _selectedHskLevel = 1;
  bool _slowSpeech = false;
  late final TtsService _ttsService;
  late final SttService _sttService;

  @override
  void initState() {
    super.initState();
    _ttsService = ref.read(ttsServiceProvider);
    _sttService = ref.read(sttServiceProvider);
  }

  @override
  void dispose() {
    _ttsService.stop();
    _sttService.cancel();
    _customTextController.dispose();
    super.dispose();
  }

  Future<void> _speakTarget(String text) async {
    final result = await _ttsService.speakChinese(
      text,
      speechRate: _slowSpeech ? 0.35 : 0.48,
    );
    if (!mounted) return;
    if (!result.spoken && result.message != null) {
      AppSnackBar.showInfo(context, result.message!);
    }
  }

  Future<void> _toggleRecording() async {
    final state = ref.read(pronunciationControllerProvider);
    final controller = ref.read(pronunciationControllerProvider.notifier);

    if (state.isListening) {
      await controller.stopRecording();
      return;
    }

    await _ttsService.stop();
    final startResult = await controller.startRecording();
    if (!mounted) return;
    if (!startResult.started && startResult.message != null) {
      AppSnackBar.showInfo(context, startResult.message!);
    }
  }

  void _applyCustomTarget() {
    final cleaned = _customTextController.text.trim();
    if (cleaned.isEmpty) {
      AppSnackBar.showError(context, 'Vui lòng nhập từ hoặc câu tiếng Trung.');
      return;
    }
    FocusScope.of(context).unfocus();
    ref
        .read(pronunciationControllerProvider.notifier)
        .selectTarget(hanzi: cleaned);
  }

  @override
  Widget build(BuildContext context) {
    final practiceState = ref.watch(pronunciationControllerProvider);
    final query = CharacterPracticeQuery(hskLevel: _selectedHskLevel);
    final charsAsync = ref.watch(practiceCharactersProvider(query));
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return AppScaffold(
      title: 'Luyện phát âm (STT)',
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TargetCard(
              state: practiceState,
              slowSpeech: _slowSpeech,
              onToggleSlowSpeech: (val) => setState(() => _slowSpeech = val),
              onSpeak: () => _speakTarget(practiceState.targetText),
              onToggleRecord: _toggleRecording,
              onPracticeWriting: () {
                final firstChar = practiceState.targetText.runes.isEmpty
                    ? ''
                    : String.fromCharCode(practiceState.targetText.runes.first);
                if (firstChar.isNotEmpty) {
                  context.push(AppRoutes.handwriting, extra: firstChar);
                }
              },
            ),
            if (practiceState.guidanceMessage != null) ...[
              const SizedBox(height: AppSpacing.md),
              _PermissionGuidanceBanner(
                isPermissionDenied: practiceState.permissionDenied,
                message: practiceState.guidanceMessage!,
                onRetry: _toggleRecording,
              ),
            ],
            if (practiceState.lastResult != null) ...[
              const SizedBox(height: AppSpacing.md),
              _MatchResultCard(result: practiceState.lastResult!),
            ],
            const SizedBox(height: AppSpacing.md),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Hoặc nhập câu tiếng Trung tùy ý để luyện nói',
                    style: textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _customTextController,
                          decoration: const InputDecoration(
                            hintText: 'Ví dụ: 谢谢你，再见！',
                          ),
                          onSubmitted: (_) => _applyCustomTarget(),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      FilledButton(
                        onPressed: _applyCustomTarget,
                        child: const Text('Chọn'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const SectionHeader(title: 'Từ vựng mẫu từ máy chủ'),
            const SizedBox(height: AppSpacing.xs),
            AiHskLevelSelector(
              label: 'Lọc theo HSK',
              selectedLevel: _selectedHskLevel,
              allowNull: true,
              nullLabel: 'Tất cả',
              onChanged: (level) => setState(() => _selectedHskLevel = level),
            ),
            const SizedBox(height: AppSpacing.sm),
            charsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                child: AppLoading(message: 'Đang tải danh sách từ vựng mẫu...'),
              ),
              error: (err, _) => AppErrorState(
                message: err is AppException
                    ? err.message
                    : 'Không thể tải danh sách từ vựng từ máy chủ.',
                onRetry: () => ref
                    .read(practiceCharactersProvider(query).notifier)
                    .refresh(),
              ),
              data: (page) {
                if (page.items.isEmpty) {
                  return const AppEmptyState(
                    title: 'Không có từ vựng phù hợp',
                    subtitle: 'Hãy thử chọn cấp HSK khác.',
                  );
                }

                return Column(
                  children: [
                    for (final item in page.items.take(12)) ...[
                      _PracticeWordTile(
                        item: item,
                        isSelected: item.hanzi == practiceState.targetText,
                        colorScheme: colorScheme,
                        textTheme: textTheme,
                        onSelect: () => ref
                            .read(pronunciationControllerProvider.notifier)
                            .selectTarget(
                              hanzi: item.hanzi,
                              pinyin: item.pinyin,
                              meaning: item.meaningVietnamese,
                            ),
                        onSpeak: () => _speakTarget(item.hanzi),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TargetCard extends StatelessWidget {
  const _TargetCard({
    required this.state,
    required this.slowSpeech,
    required this.onToggleSlowSpeech,
    required this.onSpeak,
    required this.onToggleRecord,
    required this.onPracticeWriting,
  });

  final PronunciationPracticeState state;
  final bool slowSpeech;
  final ValueChanged<bool> onToggleSlowSpeech;
  final VoidCallback onSpeak;
  final VoidCallback onToggleRecord;
  final VoidCallback onPracticeWriting;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Từ / câu mục tiêu',
            style: textTheme.labelMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            state.targetText,
            style: textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: colorScheme.primary,
            ),
            textAlign: TextAlign.center,
          ),
          if (state.targetPinyin.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              state.targetPinyin,
              style: textTheme.titleMedium?.copyWith(
                color: colorScheme.secondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
          if (state.targetMeaning.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              state.targetMeaning,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              OutlinedButton.icon(
                onPressed: onSpeak,
                icon: const Icon(Icons.volume_up_outlined, size: 18),
                label: const Text('Nghe mẫu'),
              ),
              FilterChip(
                label: const Text('Đọc chậm'),
                selected: slowSpeech,
                onSelected: onToggleSlowSpeech,
              ),
              TextButton.icon(
                onPressed: onPracticeWriting,
                icon: const Icon(Icons.draw_outlined, size: 18),
                label: const Text('Tập viết'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: state.isListening
                ? 'Đang nghe... Bấm để dừng'
                : 'Thu âm nói tiếng Trung',
            icon: state.isListening ? Icons.stop_circle_outlined : Icons.mic,
            onPressed: onToggleRecord,
          ),
          if (state.isListening) ...[
            const SizedBox(height: AppSpacing.sm),
            const LinearProgressIndicator(),
            const SizedBox(height: AppSpacing.xs),
            Text(
              state.liveTranscript.isEmpty
                  ? 'Hãy đọc rõ câu tiếng Trung vào micro...'
                  : 'Đang nhận diện: ${state.liveTranscript}',
              style: textTheme.bodySmall?.copyWith(color: colorScheme.primary),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

class _PermissionGuidanceBanner extends StatelessWidget {
  const _PermissionGuidanceBanner({
    required this.isPermissionDenied,
    required this.message,
    required this.onRetry,
  });

  final bool isPermissionDenied;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      key: const Key('pronunciation_permission_banner'),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: isPermissionDenied
            ? colorScheme.errorContainer
            : colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: isPermissionDenied ? colorScheme.error : colorScheme.tertiary,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isPermissionDenied ? Icons.mic_off : Icons.info_outline,
                size: 20,
                color: isPermissionDenied
                    ? colorScheme.onErrorContainer
                    : colorScheme.onTertiaryContainer,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  message,
                  style: textTheme.bodySmall?.copyWith(
                    color: isPermissionDenied
                        ? colorScheme.onErrorContainer
                        : colorScheme.onTertiaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Thử lại'),
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchResultCard extends StatelessWidget {
  const _MatchResultCard({required this.result});

  final PronunciationMatchResult result;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final bandLabel = switch (result.band) {
      PronunciationMatchBand.exact => 'Khớp hoàn toàn văn bản STT',
      PronunciationMatchBand.close => 'Khớp cao văn bản STT',
      PronunciationMatchBand.partial => 'Khớp một phần văn bản STT',
      PronunciationMatchBand.needsRetry => 'Chưa khớp — hãy đọc chậm và rõ hơn',
      PronunciationMatchBand.noSpeech => 'Chưa nhận diện được văn bản',
    };

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  bandLabel,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                key: const Key('pronunciation_match_percent'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Text(
                  '${result.similarityPercent}%',
                  style: textTheme.titleSmall?.copyWith(
                    color: colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'STT nhận diện: ${result.recognizedText.isEmpty ? "(trống)" : result.recognizedText}',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Số ký tự khớp: ${result.matchedCharacters}/${result.totalCharacters}',
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          if (result.characterMatches.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final cm in result.characterMatches)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: cm.isMatched
                          ? colorScheme.primaryContainer
                          : colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Text(
                      cm.character,
                      style: textTheme.titleMedium?.copyWith(
                        color: cm.isMatched
                            ? colorScheme.onPrimaryContainer
                            : colorScheme.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Container(
            key: const Key('pronunciation_stt_disclaimer'),
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text(
              PronunciationMatcher.toneLimitationDisclaimer,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PracticeWordTile extends StatelessWidget {
  const _PracticeWordTile({
    required this.item,
    required this.isSelected,
    required this.colorScheme,
    required this.textTheme,
    required this.onSelect,
    required this.onSpeak,
  });

  final CharacterPracticeItem item;
  final bool isSelected;
  final ColorScheme colorScheme;
  final TextTheme textTheme;
  final VoidCallback onSelect;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onSelect,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: isSelected
                  ? colorScheme.primaryContainer
                  : colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text(
              item.hanzi,
              style: textTheme.titleMedium?.copyWith(
                color: isSelected
                    ? colorScheme.onPrimaryContainer
                    : colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.pinyin,
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (item.meaningVietnamese.isNotEmpty)
                  Text(
                    item.meaningVietnamese,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Nghe phát âm ${item.hanzi}',
            icon: const Icon(Icons.volume_up_outlined, size: 20),
            onPressed: onSpeak,
          ),
        ],
      ),
    );
  }
}
