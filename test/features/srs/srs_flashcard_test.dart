import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/features/srs/presentation/pages/srs_flashcard_page.dart';
import 'package:lingotone_mobile/features/srs/presentation/widgets/flashcard_widget.dart';

void main() {
  group('Issue #24 — FlashcardWidget & SrsFlashcardPage', () {
    testWidgets(
      'Tapping flashcard reveals Pinyin & meaning; rating advances to AllDone',
      (tester) async {
        final recorded = <(int, SrsReviewRating)>[];
        const cards = [
          SrsCardModel(
            cardId: 101,
            hanzi: '你好',
            pinyin: 'nǐ hǎo',
            meaningVi: 'Xin chào',
            exampleSentence: '你好，请问你叫什么名字？',
          ),
          SrsCardModel(
            cardId: 102,
            hanzi: '谢谢',
            pinyin: 'xièxie',
            meaningVi: 'Cảm ơn',
          ),
        ];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [srsDueCardsProvider.overrideWithValue(cards)],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: SrsFlashcardPage(
                onReviewCard: (cardId, rating) async {
                  recorded.add((cardId, rating));
                },
              ),
            ),
          ),
        );

        expect(find.text('1/2'), findsOneWidget);
        expect(find.text('你好'), findsOneWidget);
        expect(find.text('nǐ hǎo'), findsNothing);

        // Tap card to flip
        await tester.tap(find.byKey(const Key('srs_flashcard_tap_area')));
        await tester.pumpAndSettle();

        expect(find.text('nǐ hǎo'), findsOneWidget);
        expect(find.text('Xin chào'), findsOneWidget);

        // Rate 'Nhớ' (good) -> moves to card 2/2
        await tester.tap(find.byKey(const Key('srs_rate_good')));
        await tester.pumpAndSettle();

        expect(find.text('2/2'), findsOneWidget);
        expect(find.text('谢谢'), findsOneWidget);

        // Reveal & rate 'Dễ' (easy) -> AllDone screen
        await tester.tap(find.byKey(const Key('srs_reveal_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('srs_rate_easy')));
        await tester.pumpAndSettle();

        expect(find.text('Hoàn thành phiên ôn tập!'), findsOneWidget);
        expect(recorded, [
          (101, SrsReviewRating.good),
          (102, SrsReviewRating.easy),
        ]);
      },
    );
  });
}
