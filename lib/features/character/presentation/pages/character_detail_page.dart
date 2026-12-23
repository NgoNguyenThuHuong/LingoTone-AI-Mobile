import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../config/routes/app_routes.dart';
import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../core/services/tts_service.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../providers/character_provider.dart';

/// Character detail screen showing radical, stroke count, examples, and AI story (`ISS-17`).
class CharacterDetailPage extends ConsumerStatefulWidget {
  const CharacterDetailPage({super.key, required this.entry});

  final CharacterEntry entry;

  @override
  ConsumerState<CharacterDetailPage> createState() =>
      _CharacterDetailPageState();
}

class _CharacterDetailPageState extends ConsumerState<CharacterDetailPage> {
  bool _loadingStory = false;
  String? _story;
  String? _storyError;

  Future<void> _loadAiStory() async {
    setState(() {
      _loadingStory = true;
      _storyError = null;
    });
    try {
      final story = await ref
          .read(characterDictionaryClientProvider)
          .generateHanziStory(widget.entry.hanzi);
      if (!mounted) return;
      setState(() => _story = story);
    } catch (e) {
      if (!mounted) return;
      setState(() => _storyError = e.toString());
    } finally {
      if (mounted) setState(() => _loadingStory = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text('Chữ ${entry.hanzi}')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                children: [
                  Text(
                    entry.hanzi,
                    style: const TextStyle(
                      fontSize: 64,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                  Text(
                    entry.pinyin,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: AppColors.secondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    entry.meaningVietnamese.isNotEmpty
                        ? entry.meaningVietnamese
                        : entry.meaningEnglish,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: AppSpacing.sm,
                    children: [
                      Chip(label: Text('HSK ${entry.hskLevel}')),
                      Chip(label: Text('Bộ: ${entry.radical}')),
                      Chip(label: Text('${entry.strokeCount} nét')),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          label: 'Phát âm',
                          icon: Icons.volume_up_outlined,
                          variant: AppButtonVariant.outlined,
                          onPressed: () => ref
                              .read(ttsServiceProvider)
                              .speakChinese(entry.hanzi),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: AppButton(
                          label: 'Luyện viết',
                          icon: Icons.brush_outlined,
                          onPressed: () => context.push(
                            AppRoutes.handwriting,
                            extra: entry.hanzi,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (entry.exampleChinese.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              const SectionHeader(title: 'Ví dụ minh họa'),
              const SizedBox(height: AppSpacing.xs),
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.exampleChinese,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (entry.examplePinyin.isNotEmpty)
                      Text(
                        entry.examplePinyin,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.secondary,
                        ),
                      ),
                    if (entry.exampleVietnamese.isNotEmpty)
                      Text(
                        entry.exampleVietnamese,
                        style: theme.textTheme.bodyMedium,
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            AppButton(
              label: 'Xem câu chuyện AI',
              icon: Icons.auto_awesome_outlined,
              isLoading: _loadingStory,
              onPressed: _loadAiStory,
            ),
            if (_storyError != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _storyError!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            if (_story != null) ...[
              const SizedBox(height: AppSpacing.sm),
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Text(_story!, style: theme.textTheme.bodyMedium),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
