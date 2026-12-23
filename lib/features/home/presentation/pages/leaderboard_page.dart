import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_radius.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/gamification_models.dart';
import '../providers/gamification_providers.dart';

/// Displays weekly and all-time XP leaderboard highlighting the current user.
class LeaderboardPage extends ConsumerStatefulWidget {
  const LeaderboardPage({super.key});

  @override
  ConsumerState<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LeaderboardPageState extends ConsumerState<LeaderboardPage> {
  String _period = 'weekly';

  @override
  Widget build(BuildContext context) {
    final leaderboardAsync = ref.watch(leaderboardProvider(_period));
    final theme = Theme.of(context);

    return AppScaffold(
      title: 'Bảng xếp hạng',
      body: Column(
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              ChoiceChip(
                key: const Key('leaderboard_weekly_chip'),
                label: const Text('Tuần này'),
                selected: _period == 'weekly',
                onSelected: (_) => setState(() => _period = 'weekly'),
              ),
              ChoiceChip(
                key: const Key('leaderboard_all_time_chip'),
                label: const Text('Mọi thời đại'),
                selected: _period == 'all_time',
                onSelected: (_) => setState(() => _period = 'all_time'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: leaderboardAsync.when(
              loading: () =>
                  const AppLoading(message: 'Đang tải bảng xếp hạng...'),
              error: (error, _) => AppErrorState(
                message: error is AppException
                    ? error.message
                    : 'Không thể tải bảng xếp hạng.',
                onRetry: () => ref.invalidate(leaderboardProvider(_period)),
              ),
              data: (entries) {
                if (entries.isEmpty) {
                  return const AppEmptyState(
                    title: 'Chưa có dữ liệu xếp hạng',
                    subtitle: 'Hoàn thành bài học để ghi danh lên bảng.',
                    icon: Icons.leaderboard_outlined,
                  );
                }

                return ListView.separated(
                  itemCount: entries.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    return _LeaderboardRow(entry: entry, theme: theme);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _LeaderboardRow extends StatelessWidget {
  const _LeaderboardRow({required this.entry, required this.theme});

  final LeaderboardEntryModel entry;
  final ThemeData theme;

  Color _rankColor() {
    return switch (entry.rank) {
      1 => AppColors.goldAccent,
      2 => const Color(0xFF90A4AE),
      3 => const Color(0xFFCD7F32),
      _ => theme.colorScheme.onSurfaceVariant,
    };
  }

  @override
  Widget build(BuildContext context) {
    final highlight = entry.isCurrentUser;
    return Container(
      key: highlight ? const Key('leaderboard_current_user_row') : null,
      decoration: BoxDecoration(
        color: highlight
            ? AppColors.primary.withValues(alpha: 0.08)
            : theme.cardTheme.color,
        borderRadius: AppRadius.mdAll,
        border: Border.all(
          color: highlight
              ? AppColors.primary
              : theme.colorScheme.outlineVariant,
          width: highlight ? 1.5 : 1,
        ),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: entry.rank <= 3
                ? Icon(Icons.workspace_premium_rounded, color: _rankColor())
                : Text(
                    '#${entry.rank}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: _rankColor(),
                    ),
                  ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        entry.displayName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (highlight) ...[
                      const SizedBox(width: AppSpacing.xs),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(AppRadius.full),
                        ),
                        child: Text(
                          'Bạn',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  'Level ${entry.level}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '${entry.xp} XP',
            style: theme.textTheme.titleSmall?.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
