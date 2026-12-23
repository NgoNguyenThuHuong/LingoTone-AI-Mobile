import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/home_dashboard_models.dart';
import '../providers/home_dashboard_provider.dart';
import '../widgets/stats_header.dart';

/// Main Dashboard screen (`ISS-14`) displaying real learner progress and quick actions.
class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncDashboard = ref.watch(homeDashboardProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Trang chủ Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Hồ sơ',
            icon: const Icon(Icons.person_outline),
            onPressed: () => context.push(AppRoutes.profile),
          ),
          IconButton(
            tooltip: 'Cài đặt',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(AppRoutes.settings),
          ),
          IconButton(
            tooltip: 'Đăng xuất',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
          ),
        ],
      ),
      body: SafeArea(
        child: asyncDashboard.when(
          loading: () =>
              const AppLoading(message: 'Đang tải bảng điều khiển...'),
          error: (error, _) => AppErrorState(
            title: 'Không thể tải Dashboard',
            message: error.toString(),
            onRetry: () => ref.read(homeDashboardProvider.notifier).refresh(),
          ),
          data: (dashboard) => RefreshIndicator(
            onRefresh: () => ref.read(homeDashboardProvider.notifier).refresh(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                _GreetingBanner(displayName: dashboard.displayName),
                const SizedBox(height: AppSpacing.md),
                StatsHeader(
                  level: dashboard.level,
                  xp: dashboard.xp,
                  streak: dashboard.streak,
                  wordsLearned: dashboard.wordsLearned,
                ),
                const SizedBox(height: AppSpacing.lg),
                const SectionHeader(title: 'Tiến độ học tập'),
                const SizedBox(height: AppSpacing.sm),
                _CourseProgressCard(dashboard: dashboard),
                const SizedBox(height: AppSpacing.lg),
                const SectionHeader(title: 'Truy cập nhanh'),
                const SizedBox(height: AppSpacing.sm),
                const _QuickActionsGrid(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GreetingBanner extends StatelessWidget {
  const _GreetingBanner({required this.displayName});

  final String displayName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: const Text(
              '好',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Xin chào, $displayName!',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Hôm nay bạn muốn chinh phục bài HSK nào?',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CourseProgressCard extends StatelessWidget {
  const _CourseProgressCard({required this.dashboard});

  final DashboardSummaryModel dashboard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progressValue = (dashboard.courseProgressPercent / 100).clamp(
      0.0,
      1.0,
    );
    final currentLesson = dashboard.currentLesson;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Đã hoàn thành ${dashboard.lessonsCompleted}/${dashboard.totalLessons} bài',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '${dashboard.courseProgressPercent.toStringAsFixed(1)}%',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(value: progressValue, minHeight: 8),
          ),
          const SizedBox(height: AppSpacing.md),
          if (currentLesson != null) ...[
            Text(
              'HSK ${currentLesson.hskLevel} • ${currentLesson.title}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            if (currentLesson.description.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                currentLesson.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            AppButton(
              label: 'Học tiếp',
              icon: Icons.play_arrow_rounded,
              onPressed: () =>
                  context.push(AppRoutes.lessonDetailPath(currentLesson.id)),
            ),
          ] else
            const AppEmptyState(
              title: 'Bạn đã hoàn thành tất cả bài học hiện có!',
              subtitle: 'Hãy ôn tập SRS hoặc luyện Quiz Arena để giữ phong độ.',
              icon: Icons.emoji_events_outlined,
            ),
        ],
      ),
    );
  }
}

class _QuickActionsGrid extends StatelessWidget {
  const _QuickActionsGrid();

  @override
  Widget build(BuildContext context) {
    final actions = [
      (
        icon: Icons.route_outlined,
        label: 'Lộ trình HSK',
        color: AppColors.primary,
        route: AppRoutes.hskLevels,
      ),
      (
        icon: Icons.quiz_outlined,
        label: 'Quiz Arena',
        color: AppColors.secondary,
        route: AppRoutes.quiz,
      ),
      (
        icon: Icons.style_outlined,
        label: 'Ôn tập SRS',
        color: AppColors.warning,
        route: AppRoutes.srs,
      ),
      (
        icon: Icons.psychology_outlined,
        label: 'AI Tutor',
        color: AppColors.info,
        route: AppRoutes.aiTutor,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = (constraints.maxWidth - AppSpacing.sm) / 2;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: actions
              .map(
                (action) => SizedBox(
                  width: itemWidth,
                  child: AppCard(
                    onTap: () => context.push(action.route),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(action.icon, color: action.color, size: 28),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          action.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}
