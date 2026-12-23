import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/theme/app_radius.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/services/tts_service.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/ai_tools_models.dart';
import '../../data/ai_tools_providers.dart';
import '../widgets/ai_tool_banners.dart';

/// AI Writing Coach page backed by `POST /api/v1/ai/writing/evaluate` (`ISS-11`).
class WritingCoachPage extends ConsumerStatefulWidget {
  const WritingCoachPage({super.key});

  @override
  ConsumerState<WritingCoachPage> createState() => _WritingCoachPageState();
}

class _WritingCoachPageState extends ConsumerState<WritingCoachPage> {
  final _textController = TextEditingController();
  final _topicController = TextEditingController();
  int _selectedHskLevel = 3;
  late final TtsService _ttsService;

  @override
  void initState() {
    super.initState();
    _ttsService = ref.read(ttsServiceProvider);
  }

  @override
  void dispose() {
    _ttsService.stop();
    _textController.dispose();
    _topicController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    try {
      await ref
          .read(writingCoachControllerProvider.notifier)
          .evaluate(
            text: _textController.text,
            topic: _topicController.text,
            hskLevel: _selectedHskLevel,
          );
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.showError(
        context,
        'Không thể chấm bài viết lúc này. Vui lòng thử lại.',
      );
    }
  }

  Future<void> _speakChinese(String text) async {
    final result = await _ttsService.speakChinese(text);
    if (!mounted) return;
    if (!result.spoken && result.message != null) {
      AppSnackBar.showInfo(context, result.message!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(writingCoachControllerProvider);
    final result = state.result;

    return AppScaffold(
      title: 'AI Writing Coach',
      actions: [
        if (state.hasResult)
          IconButton(
            tooltip: 'Xóa kết quả',
            icon: const Icon(Icons.refresh),
            onPressed: state.isSubmitting
                ? null
                : () =>
                      ref.read(writingCoachControllerProvider.notifier).reset(),
          ),
      ],
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Chấm bài viết tiếng Trung theo 4 tiêu chí HSK',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextField(
                    label: 'Chủ đề bài viết (tùy chọn)',
                    controller: _topicController,
                    hintText: 'Ví dụ: 我的周末 / Du lịch Bắc Kinh',
                    enabled: !state.isSubmitting,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _textController,
                    enabled: !state.isSubmitting,
                    minLines: 4,
                    maxLines: 8,
                    maxLength: 4000,
                    decoration: const InputDecoration(
                      labelText: 'Đoạn văn tiếng Trung',
                      hintText: 'Nhập đoạn văn tiếng Trung bạn muốn AI chấm...',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  AiHskLevelSelector(
                    label: 'Mục tiêu cấp độ HSK',
                    selectedLevel: _selectedHskLevel,
                    enabled: !state.isSubmitting,
                    onChanged: (level) {
                      if (level != null) {
                        setState(() => _selectedHskLevel = level);
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppButton(
                    label: 'Chấm bài viết',
                    icon: Icons.auto_fix_high_outlined,
                    isLoading: state.isSubmitting,
                    onPressed: _submit,
                  ),
                ],
              ),
            ),
            if (state.isSubmitting) ...[
              const SizedBox(height: AppSpacing.sm),
              const LinearProgressIndicator(),
            ],
            if (state.errorMessage != null) ...[
              const SizedBox(height: AppSpacing.md),
              AiErrorBanner(message: state.errorMessage!, onRetry: _submit),
            ],
            if (state.isFallback && state.fallbackBannerMessage != null) ...[
              const SizedBox(height: AppSpacing.md),
              AiFallbackBanner(message: state.fallbackBannerMessage!),
            ],
            if (result != null) ...[
              const SizedBox(height: AppSpacing.md),
              _WritingResultView(result: result, onSpeak: _speakChinese),
            ],
          ],
        ),
      ),
    );
  }
}

class _WritingResultView extends StatelessWidget {
  const _WritingResultView({required this.result, required this.onSpeak});

  final WritingEvaluationResult result;
  final ValueChanged<String> onSpeak;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (result.isEvaluated &&
            result.overallScore != null &&
            result.scores != null) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Điểm tổng quan',
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                      child: Text(
                        '${result.overallScore}/100',
                        style: textTheme.titleMedium?.copyWith(
                          color: colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                _ScoreBar(label: 'Ngữ pháp', score: result.scores!.grammar),
                const SizedBox(height: AppSpacing.xs),
                _ScoreBar(label: 'Từ vựng', score: result.scores!.vocabulary),
                const SizedBox(height: AppSpacing.xs),
                _ScoreBar(label: 'Mạch lạc', score: result.scores!.coherence),
                const SizedBox(height: AppSpacing.xs),
                _ScoreBar(label: 'Tự nhiên', score: result.scores!.naturalness),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (result.feedback.isNotEmpty) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(title: 'Nhận xét của AI'),
                const SizedBox(height: AppSpacing.xs),
                Text(result.feedback, style: textTheme.bodyMedium),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (result.correctedText.isNotEmpty) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        result.isEvaluated
                            ? 'Bản viết đề xuất cải thiện'
                            : 'Nội dung gốc đã gửi',
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đọc đoạn tiếng Trung',
                      icon: const Icon(Icons.volume_up_outlined),
                      onPressed: () => onSpeak(result.correctedText),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                SelectableText(
                  result.correctedText,
                  style: textTheme.bodyLarge,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (result.errors.isNotEmpty) ...[
          const SectionHeader(title: 'Chi tiết lỗi cần sửa'),
          const SizedBox(height: AppSpacing.xs),
          for (final item in result.errors) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.original,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.error,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '→ ${item.correction}',
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (item.explanation.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      item.explanation,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
        if (result.upgradedVocabulary.isNotEmpty) ...[
          const SectionHeader(title: 'Từ vựng nâng cao gợi ý'),
          const SizedBox(height: AppSpacing.xs),
          for (final vocab in result.upgradedVocabulary) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          vocab.pinyin.isEmpty
                              ? vocab.word
                              : '${vocab.word} (${vocab.pinyin})',
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Đọc từ vựng',
                        icon: const Icon(Icons.volume_up_outlined, size: 20),
                        onPressed: () => onSpeak(vocab.word),
                      ),
                    ],
                  ),
                  if (vocab.meaning.isNotEmpty)
                    Text(vocab.meaning, style: textTheme.bodyMedium),
                  if (vocab.usage.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Cách dùng: ${vocab.usage}',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ],
    );
  }
}

class _ScoreBar extends StatelessWidget {
  const _ScoreBar({required this.label, required this.score});

  final String label;
  final int score;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: textTheme.bodyMedium)),
            Text(
              '$score/100',
              style: textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: LinearProgressIndicator(
            value: (score / 100).clamp(0.0, 1.0),
            minHeight: 8,
          ),
        ),
      ],
    );
  }
}
