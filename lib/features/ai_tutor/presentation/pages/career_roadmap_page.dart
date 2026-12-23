import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/theme/app_radius.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/ai_tools_models.dart';
import '../../data/ai_tools_providers.dart';
import '../widgets/ai_tool_banners.dart';

/// AI Career Roadmap page backed by `POST /api/v1/ai/career/roadmap` (`ISS-11`).
class CareerRoadmapPage extends ConsumerStatefulWidget {
  const CareerRoadmapPage({super.key});

  @override
  ConsumerState<CareerRoadmapPage> createState() => _CareerRoadmapPageState();
}

class _CareerRoadmapPageState extends ConsumerState<CareerRoadmapPage> {
  static const _presetRoles = [
    'Kỹ sư phần mềm',
    'Xuất nhập khẩu',
    'Biên phiên dịch',
    'Du lịch & Khách sạn',
  ];

  final _roleController = TextEditingController();
  final _weeklyHoursController = TextEditingController(text: '5');
  final _timelineMonthsController = TextEditingController(text: '6');
  int _currentHskLevel = 2;

  @override
  void dispose() {
    _roleController.dispose();
    _weeklyHoursController.dispose();
    _timelineMonthsController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    final weeklyRaw = _weeklyHoursController.text.trim();
    int? weeklyHours;
    if (weeklyRaw.isNotEmpty) {
      weeklyHours = int.tryParse(weeklyRaw);
      if (weeklyHours == null) {
        AppSnackBar.showError(
          context,
          'Số giờ học mỗi tuần phải là số nguyên dương.',
        );
        return;
      }
    }

    final monthsRaw = _timelineMonthsController.text.trim();
    int? goalTimelineMonths;
    if (monthsRaw.isNotEmpty) {
      goalTimelineMonths = int.tryParse(monthsRaw);
      if (goalTimelineMonths == null) {
        AppSnackBar.showError(
          context,
          'Thời gian mục tiêu (tháng) phải là số nguyên dương.',
        );
        return;
      }
    }

    try {
      await ref
          .read(careerRoadmapControllerProvider.notifier)
          .generate(
            targetRole: _roleController.text,
            currentHskLevel: _currentHskLevel,
            weeklyHours: weeklyHours,
            goalTimelineMonths: goalTimelineMonths,
          );
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.showError(
        context,
        'Không thể tạo lộ trình nghề nghiệp lúc này. Vui lòng thử lại.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(careerRoadmapControllerProvider);
    final result = state.result;

    return AppScaffold(
      title: 'AI Career Roadmap',
      actions: [
        if (state.hasResult)
          IconButton(
            tooltip: 'Xóa kết quả',
            icon: const Icon(Icons.refresh),
            onPressed: state.isSubmitting
                ? null
                : () => ref
                      .read(careerRoadmapControllerProvider.notifier)
                      .reset(),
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
                    'Cá nhân hóa lộ trình học tiếng Trung theo nghề nghiệp',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppTextField(
                    label: 'Nghề nghiệp / vị trí mục tiêu',
                    controller: _roleController,
                    hintText: 'Ví dụ: Chuyên viên xuất nhập khẩu',
                    enabled: !state.isSubmitting,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final role in _presetRoles)
                        ActionChip(
                          label: Text(role),
                          onPressed: state.isSubmitting
                              ? null
                              : () {
                                  _roleController.text = role;
                                },
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AiHskLevelSelector(
                    label: 'Trình độ HSK hiện tại',
                    selectedLevel: _currentHskLevel,
                    enabled: !state.isSubmitting,
                    onChanged: (level) {
                      if (level != null) {
                        setState(() => _currentHskLevel = level);
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: AppTextField(
                          label: 'Giờ học / tuần',
                          controller: _weeklyHoursController,
                          keyboardType: TextInputType.number,
                          enabled: !state.isSubmitting,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: AppTextField(
                          label: 'Mục tiêu (tháng)',
                          controller: _timelineMonthsController,
                          keyboardType: TextInputType.number,
                          enabled: !state.isSubmitting,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppButton(
                    label: 'Tạo lộ trình nghề nghiệp',
                    icon: Icons.route_outlined,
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
              _CareerRoadmapResultView(result: result),
            ],
          ],
        ),
      ),
    );
  }
}

class _CareerRoadmapResultView extends StatelessWidget {
  const _CareerRoadmapResultView({required this.result});

  final CareerRoadmapResult result;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                result.targetRole,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  Chip(label: Text('Hiện tại: HSK ${result.currentHskLevel}')),
                  if (result.isEvaluated && result.targetHskLevel != null)
                    Chip(
                      label: Text('Mục tiêu: HSK ${result.targetHskLevel}'),
                      backgroundColor: colorScheme.primaryContainer,
                    ),
                ],
              ),
              if (result.summary.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(result.summary, style: textTheme.bodyMedium),
              ],
            ],
          ),
        ),
        if (result.milestones.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          const SectionHeader(title: 'Các chặng lộ trình'),
          const SizedBox(height: AppSpacing.xs),
          for (var i = 0; i < result.milestones.length; i++) ...[
            _MilestoneCard(index: i + 1, milestone: result.milestones[i]),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ],
    );
  }
}

class _MilestoneCard extends StatelessWidget {
  const _MilestoneCard({required this.index, required this.milestone});

  final int index;
  final CareerMilestone milestone;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: colorScheme.primaryContainer,
                child: Text(
                  '$index',
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  milestone.phase.isEmpty
                      ? 'Giai đoạn $index'
                      : milestone.phase,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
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
                  '${milestone.durationWeeks} tuần',
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSecondaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (milestone.focus.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              milestone.focus,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (milestone.topics.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Chủ đề trọng tâm',
              style: textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final topic in milestone.topics)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text('• $topic', style: textTheme.bodySmall),
              ),
          ],
          if (milestone.keyVocabulary.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Từ vựng chuyên ngành',
              style: textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final word in milestone.keyVocabulary)
                  Chip(
                    label: Text(word, style: textTheme.labelSmall),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
