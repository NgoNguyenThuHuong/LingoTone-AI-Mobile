import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_radius.dart';
import '../../../../config/theme/app_spacing.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../shared/widgets/shared_widgets.dart';
import '../../data/srs_models.dart';
import '../../data/srs_providers.dart';
import '../../domain/srs_scheduler.dart';
import '../widgets/flashcard_widget.dart';

/// SRS Flashcard review page connected to [srsReviewSessionProvider] (`ISS-09` & `ISS-23`).
class SrsFlashcardPage extends ConsumerStatefulWidget {
  const SrsFlashcardPage({super.key, this.onReviewCard});

  final Future<void> Function(int cardId, SrsReviewRating rating)? onReviewCard;

  @override
  ConsumerState<SrsFlashcardPage> createState() => _SrsFlashcardPageState();
}

class _SrsFlashcardPageState extends ConsumerState<SrsFlashcardPage> {
  bool _isFlipped = false;

  Future<void> _submitRating(SrsCard card, SrsReviewRating rating) async {
    try {
      if (widget.onReviewCard != null) {
        await widget.onReviewCard!(card.id, rating);
      } else {
        await ref
            .read(srsReviewSessionProvider.notifier)
            .reviewCurrentCard(SrsRating.fromValue(rating.value));
      }
      if (mounted) {
        setState(() => _isFlipped = false);
      }
    } on AppException catch (e) {
      if (mounted) AppSnackBar.showError(context, e.message);
    } catch (_) {
      if (mounted) {
        AppSnackBar.showError(context, 'Không thể gửi đánh giá SRS lúc này.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionAsync = ref.watch(srsReviewSessionProvider);
    final theme = Theme.of(context);

    return AppScaffold(
      title: 'Ôn tập SRS Flashcards',
      body: sessionAsync.when(
        loading: () => const AppLoading(message: 'Đang tải thẻ SRS...'),
        error: (error, _) => AppErrorState(
          message: error is AppException
              ? error.message
              : 'Không thể tải danh sách thẻ SRS.',
          onRetry: () => ref.read(srsDueProvider.notifier).refresh(),
        ),
        data: (session) {
          if (session.initialTotalDue == 0 && session.reviewedCount == 0) {
            return AppEmptyState(
              title: 'Chưa có thẻ SRS cần ôn tập',
              subtitle: 'Hãy hoàn thành bài học hoặc làm Quiz để thêm từ vựng vào hàng đợi SRS.',
              icon: Icons.style_outlined,
              actionLabel: 'Tải lại',
              onAction: () => ref.read(srsDueProvider.notifier).refresh(),
            );
          }

          if (session.isAllDone) {
            return Center(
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
                    'Bạn đã ôn xong ${session.reviewedCount} thẻ (+${session.totalXpGained} XP).',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppButton(
                    key: const Key('srs_restart_button'),
                    label: 'Kiểm tra thẻ mới',
                    fullWidth: false,
                    onPressed: () {
                      setState(() => _isFlipped = false);
                      ref.read(srsDueProvider.notifier).refresh();
                    },
                  ),
                ],
              ),
            );
          }

          final currentCard = session.currentCard!;
          final uiCard = SrsCardModel(
            cardId: currentCard.id,
            hanzi: currentCard.word,
            pinyin: currentCard.pinyin,
            meaningVi: currentCard.meaning,
          );
          final total = session.initialTotalDue > 0
              ? session.initialTotalDue
              : session.reviewedCount + session.remainingDue;
          final currentStep = (session.reviewedCount + 1).clamp(1, total);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.full),
                      child: LinearProgressIndicator(
                        value: session.progress,
                        minHeight: 8,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    '$currentStep/$total',
                    style: theme.textTheme.labelLarge,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: FlashcardWidget(
                      card: uiCard,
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
                          onPressed: session.isSubmitting
                              ? null
                              : () => _submitRating(currentCard, rating),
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
          );
        },
      ),
    );
  }
}
