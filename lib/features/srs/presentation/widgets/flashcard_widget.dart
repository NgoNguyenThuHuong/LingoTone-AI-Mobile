import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../config/theme/app_colors.dart';
import '../../../../config/theme/app_radius.dart';
import '../../../../config/theme/app_spacing.dart';

/// Rating options matching Backend `/api/v1/srs/review` (`rating` 0..3).
enum SrsReviewRating {
  again(0, 'Quên'),
  hard(1, 'Khó'),
  good(2, 'Nhớ'),
  easy(3, 'Dễ');

  const SrsReviewRating(this.value, this.label);
  final int value;
  final String label;
}

/// UI flashcard model for [FlashcardWidget] and [SrsFlashcardPage].
class SrsCardModel {
  const SrsCardModel({
    required this.cardId,
    required this.hanzi,
    required this.pinyin,
    required this.meaningVi,
    this.exampleSentence,
  });

  final int cardId;
  final String hanzi;
  final String pinyin;
  final String meaningVi;
  final String? exampleSentence;
}

/// Animated 3D flip flashcard showing Hanzi on front and Pinyin + Vietnamese meaning on back.
class FlashcardWidget extends StatefulWidget {
  const FlashcardWidget({
    super.key,
    required this.card,
    required this.isFlipped,
    required this.onTap,
  });

  final SrsCardModel card;
  final bool isFlipped;
  final VoidCallback onTap;

  @override
  State<FlashcardWidget> createState() => _FlashcardWidgetState();
}

class _FlashcardWidgetState extends State<FlashcardWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      value: widget.isFlipped ? 1.0 : 0.0,
    );
  }

  @override
  void didUpdateWidget(covariant FlashcardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isFlipped != oldWidget.isFlipped) {
      if (widget.isFlipped) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      key: const Key('srs_flashcard_tap_area'),
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final angle = _controller.value * math.pi;
          final showBack = angle > math.pi / 2;

          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.001)
              ..rotateY(angle),
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 260),
              padding: const EdgeInsets.all(AppSpacing.xl),
              decoration: BoxDecoration(
                color: theme.cardTheme.color,
                borderRadius: AppRadius.lgAll,
                border: Border.all(
                  color: showBack
                      ? AppColors.secondary
                      : theme.colorScheme.outlineVariant,
                  width: 1.5,
                ),
              ),
              child: showBack
                  ? Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()..rotateY(math.pi),
                      child: _BackFace(card: widget.card, theme: theme),
                    )
                  : _FrontFace(card: widget.card, theme: theme),
            ),
          );
        },
      ),
    );
  }
}

class _FrontFace extends StatelessWidget {
  const _FrontFace({required this.card, required this.theme});

  final SrsCardModel card;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          card.hanzi,
          style: theme.textTheme.displayMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Chạm vào thẻ để xem Pinyin & nghĩa',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _BackFace extends StatelessWidget {
  const _BackFace({required this.card, required this.theme});

  final SrsCardModel card;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          card.hanzi,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          card.pinyin,
          style: theme.textTheme.titleLarge?.copyWith(
            color: AppColors.secondary,
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          card.meaningVi,
          style: theme.textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        if (card.exampleSentence != null &&
            card.exampleSentence!.trim().isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            card.exampleSentence!,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}
