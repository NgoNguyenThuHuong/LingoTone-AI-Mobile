import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_radius.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/srs_models.dart';
import '../widgets/flashcard_widget.dart';

/// Placeholder provider until Phát's `SrsProvider` (`ISS-09` / `#10`) is merged.
final srsDueCardsProvider = Provider<List<SrsCardModel>>((ref) => const []);

/// SRS Flashcard review page with progress bar, flip card, 4 rating buttons, and AllDone view.
class SrsFlashcardPage extends ConsumerStatefulWidget {
  const SrsFlashcardPage({super.key, this.onReviewCard});

  final Future<void> Function(int cardId, SrsReviewRating rating)? onReviewCard;

  @override
  ConsumerState<SrsFlashcardPage> createState() => _SrsFlashcardPageState();
}

class _SrsFlashcardPageState extends ConsumerState<SrsFlashcardPage> {
  int _currentIndex = 0;
  bool _isFlipped = false;
  bool _isSubmitting = false;

  Future<void> _submitRating(
    List<SrsCardModel> cards,
    SrsReviewRating rating,
  ) async {
    if (_isSubmitting || _currentIndex >= cards.length) return;
    final card = cards[_currentIndex];
    setState(() => _isSubmitting = true);
    try {
      if (widget.onReviewCard != null) {
        await widget.onReviewCard!(card.cardId, rating);
      }
      if (mounted) {
        setState(() {
          _currentIndex += 1;
          _isFlipped = false;
        });
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cards = ref.watch(srsDueCardsProvider);
    final theme = Theme.of(context);

    if (cards.isEmpty) {
      return const AppScaffold(
        title: 'Ôn tập SRS Flashcards',
        body: AppEmptyState(
          title: 'Chưa có thẻ SRS cần ôn tập',
          subtitle: 'Đang chờ dữ liệu từ SrsProvider (ISS-09 / #10) hoặc không có thẻ đến hạn.',
          icon: Icons.style_outlined,
        ),
      );
    }

    if (_currentIndex >= cards.length) {
      return AppScaffold(
        title: 'Ôn tập SRS Flashcards',
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.celebration_rounded,
                size: 64,
                color: AppColors.goldAccent,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Hoàn thành phiên ôn tập!',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Bạn đã ôn xong ${cards.length} thẻ SRS hôm nay.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              AppButton(
                key: const Key('srs_restart_button'),
                label: 'Ôn lại từ đầu',
                fullWidth: false,
                onPressed: () {
                  setState(() {
                    _currentIndex = 0;
                    _isFlipped = false;
                  });
                },
              ),
            ],
          ),
        ),
      );
    }

    final currentCard = cards[_currentIndex];
    final progress = (_currentIndex + 1) / cards.length;

    return AppScaffold(
      title: 'Ôn tập SRS Flashcards',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.full),
                  child: LinearProgressIndicator(value: progress, minHeight: 8),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                '${_currentIndex + 1}/${cards.length}',
                style: theme.textTheme.labelLarge,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: FlashcardWidget(
                  card: currentCard,
                  isFlipped: _isFlipped,
                  onTap: () => setState(() => _isFlipped = !_isFlipped),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (!_isFlipped)
            AppButton(
              key: const Key('srs_reveal_button'),
              label: 'Hiện đáp án',
              onPressed: () => setState(() => _isFlipped = true),
            )
          else
            Row(
              children: SrsReviewRating.values.map((rating) {
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ElevatedButton(
                      key: Key('srs_rate_${rating.name}'),
                      onPressed: _isSubmitting
                          ? null
                          : () => _submitRating(cards, rating),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 12,
                        ),
                      ),
                      child: Text(
                        rating.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}
