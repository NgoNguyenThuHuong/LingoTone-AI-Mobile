import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/quiz_models.dart';
import '../../data/quiz_providers.dart';

/// Interactive multiple-choice Quiz Play screen (`ISS-17`).
class QuizPlayPage extends ConsumerWidget {
  const QuizPlayPage({super.key, required this.lessonId});

  final int lessonId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncQuiz = ref.watch(lessonQuizProvider(lessonId));
    final session = ref.watch(quizSessionProvider(lessonId));

    return Scaffold(
      appBar: AppBar(title: Text('Quiz Bài #$lessonId')),
      body: SafeArea(
        child: asyncQuiz.when(
          loading: () => const AppLoading(message: 'Đang tải câu hỏi Quiz...'),
          error: (error, _) => AppErrorState(
            title: 'Không thể tải bài Quiz',
            message: error.toString(),
            onRetry: () =>
                ref.read(lessonQuizProvider(lessonId).notifier).refresh(),
          ),
          data: (payload) {
            if (payload.questions.isEmpty) {
              return const AppEmptyState(
                title: 'Chưa có câu hỏi Quiz',
                subtitle: 'Bài học này hiện chưa có câu hỏi trắc nghiệm.',
              );
            }

            if (session.submitResult != null) {
              return _QuizResultView(
                result: session.submitResult!,
                onRetry: () =>
                    ref.read(quizSessionProvider(lessonId).notifier).reset(),
              );
            }

            final total = payload.questions.length;
            final currentIndex = session.currentIndex.clamp(0, total - 1);
            final question = payload.questions[currentIndex];
            final selectedOption = session.selectedOptionFor(question.id);

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    0,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Câu ${currentIndex + 1}/$total',
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Combo tối đa: ${session.maxCombo}x',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: AppColors.goldAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: LinearProgressIndicator(
                    value: (currentIndex + 1) / total,
                    minHeight: 6,
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppCard(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Text(
                            question.question,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        for (final entry in question.options.entries)
                          if (entry.value.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.sm,
                              ),
                              child: _OptionTile(
                                optionKey: entry.key,
                                text: entry.value,
                                isSelected: selectedOption == entry.key,
                                onTap: session.isSubmitting
                                    ? null
                                    : () => ref
                                          .read(
                                            quizSessionProvider(lessonId)
                                                .notifier,
                                          )
                                          .selectOption(
                                            questionId: question.id,
                                            option: entry.key,
                                          ),
                              ),
                            ),
                        if (session.errorMessage != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            session.errorMessage!,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    children: [
                      if (currentIndex > 0) ...[
                        Expanded(
                          child: AppButton(
                            label: 'Câu trước',
                            variant: AppButtonVariant.outlined,
                            isDisabled: session.isSubmitting,
                            onPressed: () => ref
                                .read(quizSessionProvider(lessonId).notifier)
                                .previousQuestion(),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                      Expanded(
                        child: currentIndex < total - 1
                            ? AppButton(
                                label: 'Câu tiếp',
                                onPressed: () => ref
                                    .read(
                                      quizSessionProvider(lessonId).notifier,
                                    )
                                    .nextQuestion(total),
                              )
                            : AppButton(
                                label: 'Nộp bài',
                                isLoading: session.isSubmitting,
                                isDisabled: session.answeredCount == 0,
                                onPressed: () async {
                                  try {
                                    await ref
                                        .read(
                                          quizSessionProvider(lessonId)
                                              .notifier,
                                        )
                                        .submit();
                                  } catch (_) {}
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.optionKey,
    required this.text,
    required this.isSelected,
    required this.onTap,
  });

  final String optionKey;
  final String text;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: isSelected
                ? AppColors.primary
                : colorScheme.surfaceContainerHighest,
            child: Text(
              optionKey,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          if (isSelected)
            const Icon(Icons.check_circle, color: AppColors.primary),
        ],
      ),
    );
  }
}

class _QuizResultView extends StatelessWidget {
  const _QuizResultView({required this.result, required this.onRetry});

  final QuizSubmitResult result;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = (result.accuracyPercent * 100).round();

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.emoji_events_outlined,
                size: 56,
                color: AppColors.goldAccent,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Hoàn thành Quiz!',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Đúng ${result.correctCount}/${result.totalQuestions} câu ($percent%)',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '+${result.xpGained} XP • Tổng: ${result.totalXp} XP (Lv.${result.level})',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppButton(label: 'Làm lại', onPressed: onRetry),
            ],
          ),
        ),
      ),
    );
  }
}
