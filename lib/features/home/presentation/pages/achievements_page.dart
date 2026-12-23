import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_radius.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../providers/gamification_providers.dart';

/// Displays unlocked and locked achievement badges from `/api/v1/achievements`.
class AchievementsPage extends ConsumerWidget {
  const AchievementsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final achievementsAsync = ref.watch(achievementsProvider);
    final theme = Theme.of(context);

    return AppScaffold(
      title: 'Thành tựu',
      body: achievementsAsync.when(
        loading: () => const AppLoading(message: 'Đang tải thành tựu...'),
        error: (error, _) => AppErrorState(
          message: error is AppException
              ? error.message
              : 'Không thể tải danh sách thành tựu.',
          onRetry: () => ref.invalidate(achievementsProvider),
        ),
        data: (achievements) {
          if (achievements.isEmpty) {
            return const AppEmptyState(
              title: 'Chưa có thành tựu',
              subtitle: 'Hoàn thành bài học và nhiệm vụ để mở khóa huy hiệu.',
              icon: Icons.emoji_events_outlined,
            );
          }

          return GridView.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220,
              mainAxisSpacing: AppSpacing.md,
              crossAxisSpacing: AppSpacing.md,
              childAspectRatio: 0.85,
            ),
            itemCount: achievements.length,
            itemBuilder: (context, index) {
              final item = achievements[index];
              final unlocked = item.unlocked;
              final accent = unlocked
                  ? AppColors.goldAccent
                  : theme.colorScheme.onSurfaceVariant;

              return AppCard(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(AppRadius.full),
                      ),
                      child: Icon(
                        unlocked
                            ? Icons.emoji_events_rounded
                            : Icons.lock_outline,
                        color: accent,
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      item.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      item.description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const Spacer(),
                    Text(
                      unlocked ? 'Đã mở khóa' : 'Cần ${item.requiredXp} XP',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: unlocked ? AppColors.success : accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
