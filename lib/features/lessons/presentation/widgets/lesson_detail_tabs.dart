import 'package:material_ui/material_ui.dart';

import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/lesson_models.dart';

/// Vocabulary tab displaying Hanzi, Pinyin, Vietnamese meaning, and TTS button (`ISS-16`).
class VocabularyTab extends StatelessWidget {
  const VocabularyTab({
    super.key,
    required this.vocabularies,
    required this.onSpeak,
  });

  final List<VocabularyItem> vocabularies;
  final ValueChanged<String> onSpeak;

  @override
  Widget build(BuildContext context) {
    if (vocabularies.isEmpty) {
      return const AppEmptyState(
        title: 'Chưa có từ vựng',
        subtitle: 'Bài học này chưa có danh sách từ vựng.',
        icon: Icons.translate_outlined,
      );
    }

    final theme = Theme.of(context);
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: vocabularies.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final item = vocabularies[index];
        return AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.chinese,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                    if (item.pinyin.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.pinyin,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.secondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    if (item.vietnamese.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(item.vietnamese, style: theme.textTheme.bodyMedium),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Phát âm ${item.chinese}',
                icon: const Icon(Icons.volume_up_outlined),
                color: AppColors.primary,
                onPressed: () => onSpeak(item.chinese),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Grammar tab displaying patterns, explanations, and examples (`ISS-16`).
class GrammarTab extends StatelessWidget {
  const GrammarTab({
    super.key,
    required this.grammarPoints,
    required this.onSpeak,
  });

  final List<GrammarPointItem> grammarPoints;
  final ValueChanged<String> onSpeak;

  @override
  Widget build(BuildContext context) {
    if (grammarPoints.isEmpty) {
      return const AppEmptyState(
        title: 'Chưa có điểm ngữ pháp',
        subtitle: 'Bài học này chưa có nội dung ngữ pháp.',
        icon: Icons.rule_outlined,
      );
    }

    final theme = Theme.of(context);
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: grammarPoints.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final item = grammarPoints[index];
        return AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (item.pattern.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    item.pattern,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              if (item.explanation.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(item.explanation, style: theme.textTheme.bodyMedium),
              ],
              if (item.example.isNotEmpty) ...[
                const Divider(height: AppSpacing.lg),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.example,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (item.examplePinyin.isNotEmpty)
                            Text(
                              item.examplePinyin,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.secondary,
                              ),
                            ),
                          if (item.exampleMeaning.isNotEmpty)
                            Text(
                              item.exampleMeaning,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Phát âm ví dụ',
                      icon: const Icon(Icons.volume_up_outlined),
                      onPressed: () => onSpeak(item.example),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Dialogue tab displaying conversational lines and TTS playback (`ISS-16`).
class DialogueTab extends StatelessWidget {
  const DialogueTab({
    super.key,
    required this.dialogues,
    required this.onSpeak,
  });

  final List<DialogueItem> dialogues;
  final ValueChanged<String> onSpeak;

  @override
  Widget build(BuildContext context) {
    if (dialogues.isEmpty) {
      return const AppEmptyState(
        title: 'Chưa có hội thoại',
        subtitle: 'Bài học này chưa có đoạn hội thoại mẫu.',
        icon: Icons.forum_outlined,
      );
    }

    final theme = Theme.of(context);
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: dialogues.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (context, index) {
        final dialogue = dialogues[index];
        return AppCard(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dialogue.title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final line in dialogue.lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (line.speaker.isNotEmpty)
                              Text(
                                line.speaker,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            Text(
                              line.hanzi,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (line.pinyin.isNotEmpty)
                              Text(
                                line.pinyin,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppColors.secondary,
                                ),
                              ),
                            if (line.meaningVi.isNotEmpty)
                              Text(
                                line.meaningVi,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Phát âm câu hội thoại',
                        icon: const Icon(Icons.volume_up_outlined),
                        onPressed: () => onSpeak(line.hanzi),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
