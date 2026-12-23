import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/theme/app_spacing.dart';
import '../../../../core/services/tts_service.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/lessons_providers.dart';
import '../widgets/lesson_detail_tabs.dart';

/// 3-tab Lesson Detail screen (Vocabulary, Grammar, Dialogue) with TTS and completion (`ISS-16`).
class LessonDetailPage extends ConsumerWidget {
  const LessonDetailPage({super.key, required this.lessonId});

  final int lessonId;

  Future<void> _speakText(
    BuildContext context,
    WidgetRef ref,
    String text,
  ) async {
    final result = await ref.read(ttsServiceProvider).speakChinese(text);
    if (!context.mounted) return;
    if (!result.spoken && result.message != null) {
      AppSnackBar.showInfo(context, result.message!);
    }
  }

  Future<void> _completeLesson(BuildContext context, WidgetRef ref) async {
    try {
      final result = await ref
          .read(lessonCompletionControllerProvider.notifier)
          .completeLesson(lessonId);
      if (!context.mounted) return;
      AppSnackBar.showInfo(
        context,
        'Hoàn thành bài học! +${result.xpEarned} XP (Tổng: ${result.totalXp} XP)',
      );
    } catch (error) {
      if (!context.mounted) return;
      AppSnackBar.showError(context, error.toString());
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncDetail = ref.watch(lessonDetailProvider(lessonId));
    final completionState = ref.watch(lessonCompletionControllerProvider);

    return asyncDetail.when(
      loading: () => Scaffold(
        appBar: AppBar(title: Text('Bài học #$lessonId')),
        body: const AppLoading(message: 'Đang tải chi tiết bài học...'),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: Text('Bài học #$lessonId')),
        body: AppErrorState(
          title: 'Không thể tải bài học',
          message: error.toString(),
          onRetry: () =>
              ref.read(lessonDetailProvider(lessonId).notifier).refresh(),
        ),
      ),
      data: (detail) {
        final isCompleted = detail.isCompleted;
        return DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              title: Text(detail.lesson.title),
              bottom: const TabBar(
                tabs: [
                  Tab(text: 'Từ vựng'),
                  Tab(text: 'Ngữ pháp'),
                  Tab(text: 'Hội thoại'),
                ],
              ),
            ),
            body: SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: TabBarView(
                      children: [
                        VocabularyTab(
                          vocabularies: detail.vocabularies,
                          onSpeak: (text) => _speakText(context, ref, text),
                        ),
                        GrammarTab(
                          grammarPoints: detail.grammarPoints,
                          onSpeak: (text) => _speakText(context, ref, text),
                        ),
                        DialogueTab(
                          dialogues: detail.dialogues,
                          onSpeak: (text) => _speakText(context, ref, text),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      border: Border(
                        top: BorderSide(color: Theme.of(context).dividerColor),
                      ),
                    ),
                    child: AppButton(
                      label: isCompleted
                          ? 'Đã hoàn thành bài học'
                          : 'Hoàn thành bài học (+100 XP)',
                      icon: isCompleted
                          ? Icons.check_circle_outline
                          : Icons.workspace_premium_outlined,
                      isLoading: completionState.isLoading,
                      isDisabled: isCompleted,
                      variant: isCompleted
                          ? AppButtonVariant.outlined
                          : AppButtonVariant.primary,
                      onPressed: isCompleted
                          ? null
                          : () => _completeLesson(context, ref),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
