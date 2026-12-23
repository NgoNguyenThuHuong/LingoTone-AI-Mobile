import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_radius.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/progress_models.dart';
import '../providers/progress_providers.dart';

/// Displays learning statistics and a 7-day XP [BarChart] powered by `/api/v1/progress`.
class ProgressPage extends ConsumerWidget {
  const ProgressPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progressAsync = ref.watch(progressProvider);
    final theme = Theme.of(context);

    return AppScaffold(
      title: 'Tiến độ học tập',
      actions: [
        IconButton(
          tooltip: 'Hồ sơ cá nhân',
          icon: const Icon(Icons.person_outline),
          onPressed: () => context.push(AppRoutes.profile),
        ),
        IconButton(
          tooltip: 'Cài đặt',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => context.push(AppRoutes.settings),
        ),
      ],
      body: progressAsync.when(
        loading: () =>
            const AppLoading(message: 'Đang tải thống kê tiến độ...'),
        error: (error, _) => AppErrorState(
          message: error is AppException
              ? error.message
              : 'Không thể tải thống kê tiến độ.',
          onRetry: () => ref.invalidate(progressProvider),
        ),
        data: (progress) {
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _SummaryMetricCard(
                        label: 'Bài học',
                        value:
                            '${progress.completedLessons}/${progress.totalLessons}',
                        icon: Icons.menu_book_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: _SummaryMetricCard(
                        label: 'Từ đã học',
                        value: '${progress.wordsLearned}',
                        icon: Icons.translate_rounded,
                        color: AppColors.secondary,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: _SummaryMetricCard(
                        label: 'Streak',
                        value: '${progress.streak} ngày',
                        icon: Icons.local_fire_department_rounded,
                        color: AppColors.goldAccent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'XP 7 ngày gần nhất',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (progress.weeklyXp.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: AppSpacing.lg,
                          ),
                          child: Center(
                            child: Text('Chưa có dữ liệu XP tuần này.'),
                          ),
                        )
                      else
                        SizedBox(
                          height: 210,
                          child: _WeeklyXpChart(points: progress.weeklyXp),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Kỹ năng tiếng Trung',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _SkillBar(
                        label: 'Từ vựng',
                        score: progress.skillRadar.vocab,
                      ),
                      _SkillBar(
                        label: 'Ngữ pháp',
                        score: progress.skillRadar.grammar,
                      ),
                      _SkillBar(
                        label: 'Đọc hiểu',
                        score: progress.skillRadar.reading,
                      ),
                      _SkillBar(
                        label: 'Nghe',
                        score: progress.skillRadar.listening,
                      ),
                      _SkillBar(
                        label: 'Nói',
                        score: progress.skillRadar.speaking,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _WeeklyXpChart extends StatelessWidget {
  const _WeeklyXpChart({required this.points});

  final List<DailyXpPoint> points;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxXp = points.fold<int>(
      10,
      (prev, item) => item.xp > prev ? item.xp : prev,
    );
    final maxY = (maxXp * 1.25).ceilToDouble();

    return BarChart(
      BarChartData(
        maxY: maxY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxY / 4,
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              getTitlesWidget: (value, meta) => Text(
                value.toInt().toString(),
                style: theme.textTheme.labelSmall,
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                final idx = value.toInt();
                if (idx < 0 || idx >= points.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    points[idx].shortLabel,
                    style: theme.textTheme.labelSmall,
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: List.generate(points.length, (index) {
          return BarChartGroupData(
            x: index,
            barRods: [
              BarChartRodData(
                toY: points[index].xp.toDouble(),
                color: AppColors.primary,
                width: 16,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(6),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _SummaryMetricCard extends StatelessWidget {
  const _SummaryMetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: AppSpacing.xs),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _SkillBar extends StatelessWidget {
  const _SkillBar({required this.label, required this.score});

  final String label;
  final int score;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final clamped = score.clamp(0, 100);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: theme.textTheme.bodyMedium),
              Text('$clamped%', style: theme.textTheme.labelMedium),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.full),
            child: LinearProgressIndicator(
              value: clamped / 100.0,
              minHeight: 7,
            ),
          ),
        ],
      ),
    );
  }
}
