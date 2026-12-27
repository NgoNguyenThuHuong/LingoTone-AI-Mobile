import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/lesson_models.dart';
import '../../data/lessons_providers.dart';

/// HSK 1–6 roadmap overview screen (`ISS-15`) consuming [hskLevelsProvider].
class HskLevelsPage extends ConsumerWidget {
  const HskLevelsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncLevels = ref.watch(hskLevelsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Lộ trình HSK 1–6')),
      body: SafeArea(
        child: asyncLevels.when(
          loading: () => const AppLoading(message: 'Đang tải lộ trình HSK...'),
          error: (error, _) => AppErrorState(
            title: 'Không thể tải lộ trình HSK',
            message: error.toString(),
            onRetry: () => ref.read(hskLevelsProvider.notifier).refresh(),
          ),
          data: (levels) {
            if (levels.isEmpty) {
              return AppEmptyState(
                title: 'Chưa có dữ liệu cấp độ HSK',
                subtitle: 'Kéo xuống hoặc thử lại sau khi hệ thống cập nhật.',
                actionLabel: 'Thử lại',
                onAction: () => ref.read(hskLevelsProvider.notifier).refresh(),
              );
            }

            return RefreshIndicator(
              onRefresh: () => ref.read(hskLevelsProvider.notifier).refresh(),
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(AppSpacing.md),
                itemCount: levels.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.sm),
                itemBuilder: (context, index) =>
                    _HskLevelCard(summary: levels[index]),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HskLevelCard extends StatelessWidget {
  const _HskLevelCard({required this.summary});

  final HskLevelSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = (summary.progressPercent * 100).round();

    return AppCard(
      onTap: () => context.push('${AppRoutes.lessons}?level=${summary.level}'),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'HSK ${summary.level}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '${summary.completedLessons}/${summary.totalLessons} bài • ${summary.totalWords} từ vựng',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '$percent%',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: AppColors.secondary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              const Icon(Icons.chevron_right),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: summary.progressPercent,
              minHeight: 7,
            ),
          ),
        ],
      ),
    );
  }
}
