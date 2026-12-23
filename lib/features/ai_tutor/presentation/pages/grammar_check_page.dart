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

/// AI Grammar Check page backed by `POST /api/v1/ai/grammar/check` (`ISS-11`).
class GrammarCheckPage extends ConsumerStatefulWidget {
  const GrammarCheckPage({super.key});

  @override
  ConsumerState<GrammarCheckPage> createState() => _GrammarCheckPageState();
}

class _GrammarCheckPageState extends ConsumerState<GrammarCheckPage> {
  final _sentenceController = TextEditingController();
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
    _sentenceController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    try {
      await ref
          .read(grammarCheckControllerProvider.notifier)
          .check(text: _sentenceController.text, hskLevel: _selectedHskLevel);
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.showError(
        context,
        'Không thể kiểm tra ngữ pháp lúc này. Vui lòng thử lại.',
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
    final state = ref.watch(grammarCheckControllerProvider);
    final result = state.result;

    return AppScaffold(
      title: 'AI Grammar Check',
      actions: [
        if (state.hasResult)
          IconButton(
            tooltip: 'Xóa kết quả',
            icon: const Icon(Icons.refresh),
            onPressed: state.isSubmitting
                ? null
                : () =>
                      ref.read(grammarCheckControllerProvider.notifier).reset(),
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
                    'Kiểm tra và sửa lỗi ngữ pháp câu tiếng Trung',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _sentenceController,
                    enabled: !state.isSubmitting,
                    minLines: 3,
                    maxLines: 6,
                    maxLength: 1000,
                    decoration: const InputDecoration(
                      labelText: 'Câu tiếng Trung cần kiểm tra',
                      hintText: 'Ví dụ: 我昨天去图书馆看书了。',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  AiHskLevelSelector(
                    label: 'Trình độ HSK tham chiếu',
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
                    label: 'Kiểm tra ngữ pháp',
                    icon: Icons.spellcheck_outlined,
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
              _GrammarResultView(result: result, onSpeak: _speakChinese),
            ],
          ],
        ),
      ),
    );
  }
}

class _GrammarResultView extends StatelessWidget {
  const _GrammarResultView({required this.result, required this.onSpeak});

  final GrammarCheckResult result;
  final ValueChanged<String> onSpeak;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final statusLabel = !result.isEvaluated || result.isCorrect == null
        ? 'Chưa thể đánh giá'
        : (result.isCorrect! ? 'Đúng ngữ pháp' : 'Cần chỉnh sửa');

    final statusBg = !result.isEvaluated || result.isCorrect == null
        ? colorScheme.surfaceContainerHighest
        : (result.isCorrect!
              ? colorScheme.primaryContainer
              : colorScheme.errorContainer);

    final statusFg = !result.isEvaluated || result.isCorrect == null
        ? colorScheme.onSurfaceVariant
        : (result.isCorrect!
              ? colorScheme.onPrimaryContainer
              : colorScheme.onErrorContainer);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Text(
                  statusLabel,
                  style: textTheme.labelLarge?.copyWith(
                    color: statusFg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (result.originalText.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Câu gốc',
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(result.originalText, style: textTheme.bodyLarge),
              ],
              if (result.isEvaluated &&
                  result.correction != null &&
                  result.correction!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Câu đã sửa (correction)',
                        style: textTheme.labelMedium?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đọc câu đã sửa',
                      icon: const Icon(Icons.volume_up_outlined, size: 20),
                      onPressed: () => onSpeak(result.correction!),
                    ),
                  ],
                ),
                SelectableText(
                  result.correction!,
                  style: textTheme.bodyLarge?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (result.explanation.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Giải thích',
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(result.explanation, style: textTheme.bodyMedium),
              ],
            ],
          ),
        ),
        if (result.issues.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          const SectionHeader(title: 'Phân tích từng lỗi ngữ pháp'),
          const SizedBox(height: AppSpacing.xs),
          for (final issue in result.issues) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (issue.rule.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        issue.rule,
                        style: textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSecondaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (issue.segment.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      issue.segment,
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.error,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                  ],
                  if (issue.correction.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      '→ ${issue.correction}',
                      style: textTheme.bodyMedium?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (issue.explanation.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      issue.explanation,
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
