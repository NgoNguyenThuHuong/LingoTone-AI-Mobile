import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/quiz_models.dart';
import '../../data/quiz_providers.dart';

/// Quiz Arena landing screen (`ISS-17`) consuming [quizArenaProvider].
class QuizArenaPage extends ConsumerWidget {
  const QuizArenaPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncArena = ref.watch(quizArenaProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Quiz Arena')),
      body: SafeArea(
        child: asyncArena.when(
          loading: () => const AppLoading(message: 'Đang tải Quiz Arena...'),
          error: (error, _) => AppErrorState(
            title: 'Không thể tải Quiz Arena',
            message: error.toString(),
            onRetry: () => ref.read(quizArenaProvider.notifier).refresh(),
          ),
          data: (arena) {
            if (arena.isEmpty) {
              return AppEmptyState(
                title: 'Chưa có bài Quiz nào',
                subtitle:
                    'Hệ thống sẽ hiển thị bài trắc nghiệm khi có bài học.',
                actionLabel: 'Tải lại',
                onAction: () => ref.read(quizArenaProvider.notifier).refresh(),
              );
            }

            return RefreshIndicator(
              onRefresh: () => ref.read(quizArenaProvider.notifier).refresh(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                  _ArenaSummaryBanner(arena: arena),
                  const SizedBox(height: AppSpacing.lg),
                  for (final group in arena.lessonGroups) ...[
                    SectionHeader(title: 'HSK ${group.hskLevel}'),
                    const SizedBox(height: AppSpacing.xs),
                    for (final lesson in group.lessons)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: _QuizLessonCard(
                          lesson: lesson,
                          completed: arena.isLessonCompleted(lesson.lessonId),
                          onTap: () => context.push(
                            AppRoutes.quizLessonPath(lesson.lessonId),
                          ),
                        ),
                      ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ArenaSummaryBanner extends StatelessWidget {
  const _ArenaSummaryBanner({required this.arena});

  final QuizArenaSummary arena;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${arena.totalQuizzesTaken} lượt thi',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
                Text(
                  'Đã hoàn thành',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${arena.totalXpEarned} XP',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.goldAccent,
                  ),
                ),
                Text(
                  'Tổng điểm Quiz',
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

class _QuizLessonCard extends StatelessWidget {
  const _QuizLessonCard({
    required this.lesson,
    required this.completed,
    required this.onTap,
  });

  final QuizArenaLessonItem lesson;
  final bool completed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Icon(
            completed ? Icons.check_circle : Icons.quiz_outlined,
            color: completed ? AppColors.success : AppColors.primary,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lesson.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '${lesson.questionCount} câu hỏi',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}
