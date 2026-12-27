import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/core/services/notification_service.dart';
import 'package:lingotone_mobile/features/auth/data/auth_models.dart';
import 'package:lingotone_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:lingotone_mobile/features/srs/data/srs_models.dart';
import 'package:lingotone_mobile/features/srs/data/srs_providers.dart';
import 'package:lingotone_mobile/features/srs/data/srs_repository.dart';
import 'package:lingotone_mobile/features/srs/domain/srs_scheduler.dart';
import 'package:lingotone_mobile/features/srs/presentation/pages/srs_flashcard_page.dart';

class _TestAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(
    status: AuthStatus.authenticated,
    user: AuthUserModel(
      id: 'u-srs',
      email: 'srs@lingotone.vn',
      displayName: 'Học viên SRS',
      authProvider: 'local',
      xp: 0,
      level: 1,
      streak: 0,
    ),
  );
}

class _FakeNotificationAdapter implements LocalNotificationPluginAdapter {
  @override
  dynamic noSuchMethod(Invocation invocation) async => true;
}

class _FakeSrsRepo implements SrsRepository {
  final List<(int, SrsRating)> recorded = [];

  final _cards = [
    SrsCard(
      id: 101,
      word: '你好',
      pinyin: 'nǐ hǎo',
      meaning: 'Xin chào',
      srsLevel: 0,
      nextReviewAt: DateTime.utc(2026, 12, 23, 8, 0),
    ),
    SrsCard(
      id: 102,
      word: '谢谢',
      pinyin: 'xièxie',
      meaning: 'Cảm ơn',
      srsLevel: 1,
      nextReviewAt: DateTime.utc(2026, 12, 23, 8, 5),
    ),
  ];

  @override
  Future<SrsDueResponse> getDueCards({CancelToken? cancelToken}) async =>
      SrsDueResponse(totalDue: _cards.length, cards: _cards);

  @override
  Future<SrsReviewResult> reviewCard({
    required int cardId,
    required SrsRating rating,
    CancelToken? cancelToken,
  }) async {
    recorded.add((cardId, rating));
    final nextCard = cardId == 101 ? _cards[1] : null;
    return SrsReviewResult(
      newLevel: 1,
      nextReviewAt: DateTime.now().toUtc().add(const Duration(days: 1)),
      xpGained: 5,
      nextCard: nextCard,
    );
  }
}

void main() {
  group('Issue #24 — FlashcardWidget & SrsFlashcardPage + SrsProvider', () {
    testWidgets(
      'Tapping flashcard reveals Pinyin & meaning; rating via SrsProvider advances to AllDone',
      (tester) async {
        final fakeRepo = _FakeSrsRepo();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_TestAuthController.new),
              srsRepositoryProvider.overrideWithValue(fakeRepo),
              localNotificationAdapterProvider.overrideWithValue(
                _FakeNotificationAdapter(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const SrsFlashcardPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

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
        expect(find.text('Bạn đã ôn xong 2 thẻ (+10 XP).'), findsOneWidget);
        expect(fakeRepo.recorded, [
          (101, SrsRating.good),
          (102, SrsRating.easy),
        ]);
      },
    );
  });
}
