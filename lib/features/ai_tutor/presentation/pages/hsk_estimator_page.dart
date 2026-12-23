import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/theme/app_radius.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/ai_tools_models.dart';
import '../../data/ai_tools_providers.dart';
import '../widgets/ai_tool_banners.dart';

/// AI HSK Estimator page backed by `POST /api/v1/ai/hsk/estimate` (`ISS-11`).
class HskEstimatorPage extends ConsumerStatefulWidget {
  const HskEstimatorPage({super.key});

  @override
  ConsumerState<HskEstimatorPage> createState() => _HskEstimatorPageState();
}

class _HskEstimatorPageState extends ConsumerState<HskEstimatorPage> {
  final _sampleController = TextEditingController();
  final _vocabCountController = TextEditingController();
  int? _selfAssessedLevel;

  @override
  void dispose() {
    _sampleController.dispose();
    _vocabCountController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final vocabRaw = _vocabCountController.text.trim();
    int? vocabCount;
    if (vocabRaw.isNotEmpty) {
      vocabCount = int.tryParse(vocabRaw);
      if (vocabCount == null) {
        AppSnackBar.showError(
          context,
          'Số lượng từ vựng phải là số nguyên không âm.',
        );
        return;
      }
    }

    try {
      await ref
          .read(hskEstimatorControllerProvider.notifier)
          .estimate(
            sampleText: _sampleController.text,
            selfAssessedLevel: _selfAssessedLevel,
            vocabCount: vocabCount,
          );
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.showError(
        context,
        'Không thể ước lượng trình độ HSK lúc này. Vui lòng thử lại.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(hskEstimatorControllerProvider);
    final result = state.result;

    return AppScaffold(
      title: 'AI HSK Estimator',
      actions: [
        if (state.hasResult)
          IconButton(
            tooltip: 'Xóa kết quả',
            icon: const Icon(Icons.refresh),
            onPressed: state.isSubmitting
                ? null
                : () =>
                      ref.read(hskEstimatorControllerProvider.notifier).reset(),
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
                    'Đánh giá trình độ HSK từ đoạn văn mẫu tiếng Trung',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _sampleController,
                    enabled: !state.isSubmitting,
                    minLines: 4,
                    maxLines: 8,
                    maxLength: 4000,
                    decoration: const InputDecoration(
                      labelText: 'Đoạn văn mẫu tiếng Trung',
                      hintText: 'Viết vài câu giới thiệu bản thân hoặc chủ đề bạn quen thuộc...',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  AiHskLevelSelector(
                    label: 'Mức HSK tự đánh giá (tùy chọn)',
                    selectedLevel: _selfAssessedLevel,
                    allowNull: true,
                    enabled: !state.isSubmitting,
                    onChanged: (level) =>
                        setState(() => _selfAssessedLevel = level),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextField(
                    label: 'Số từ vựng ước tính đã biết (tùy chọn)',
                    controller: _vocabCountController,
                    hintText: 'Ví dụ: 600',
                    keyboardType: TextInputType.number,
                    enabled: !state.isSubmitting,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppButton(
                    label: 'Ước lượng trình độ HSK',
                    icon: Icons.analytics_outlined,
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
              _HskEstimateResultView(result: result),
            ],
          ],
        ),
      ),
    );
  }
}

class _HskEstimateResultView extends StatelessWidget {
  const _HskEstimateResultView({required this.result});

  final HskEstimateResult result;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final confidencePct = result.confidence == null
        ? null
        : (result.confidence! * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (result.isEvaluated && result.estimatedLevel != null) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Text(
                        'HSK ${result.estimatedLevel}',
                        style: textTheme.headlineSmall?.copyWith(
                          color: colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Trình độ ước lượng',
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (confidencePct != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Độ tin cậy: $confidencePct%',
                              style: textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (result.confidence != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    child: LinearProgressIndicator(
                      value: result.confidence!.clamp(0.0, 1.0),
                      minHeight: 8,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (result.summary.isNotEmpty) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(title: 'Tổng quan đánh giá'),
                const SizedBox(height: AppSpacing.xs),
                Text(result.summary, style: textTheme.bodyMedium),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (result.strengths.isNotEmpty) ...[
          _BulletCard(
            title: 'Điểm mạnh',
            icon: Icons.check_circle_outline,
            iconColor: colorScheme.primary,
            items: result.strengths,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (result.weaknesses.isNotEmpty) ...[
          _BulletCard(
            title: 'Điểm cần cải thiện',
            icon: Icons.flag_outlined,
            iconColor: colorScheme.error,
            items: result.weaknesses,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (result.nextSteps.isNotEmpty)
          _BulletCard(
            title: 'Gợi ý bước tiếp theo',
            icon: Icons.directions_outlined,
            iconColor: colorScheme.secondary,
            items: result.nextSteps,
          ),
      ],
    );
  }
}

class _BulletCard extends StatelessWidget {
  const _BulletCard({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.items,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title: title),
          const SizedBox(height: AppSpacing.xs),
          for (final item in items) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 18, color: iconColor),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Text(item, style: textTheme.bodyMedium)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
