import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/features/home/data/gamification_models.dart';
import 'package:lingotone_mobile/features/home/presentation/pages/achievements_page.dart';
import 'package:lingotone_mobile/features/home/presentation/pages/leaderboard_page.dart';
import 'package:lingotone_mobile/features/home/presentation/pages/missions_page.dart';
import 'package:lingotone_mobile/features/home/presentation/pages/profile_page.dart';
import 'package:lingotone_mobile/features/home/presentation/pages/settings_page.dart';
import 'package:lingotone_mobile/features/home/presentation/providers/gamification_providers.dart';
import 'package:lingotone_mobile/features/onboarding/presentation/pages/onboarding_page.dart';
import 'package:lingotone_mobile/features/progress/data/progress_models.dart';
import 'package:lingotone_mobile/features/progress/presentation/pages/progress_page.dart';
import 'package:lingotone_mobile/features/progress/presentation/providers/progress_providers.dart';
import 'package:lingotone_mobile/features/srs/data/srs_providers.dart';
import 'package:lingotone_mobile/features/srs/presentation/pages/srs_flashcard_page.dart';

class _EmptySrsSessionNotifier extends SrsReviewSessionNotifier {
  @override
  Future<SrsSessionState> build() async => const SrsSessionState(
    currentCard: null,
    remainingDue: 0,
    initialTotalDue: 0,
  );
}

Widget _smallScreenWrap(Widget child, {List<dynamic> overrides = const []}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: overrides.cast(),
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 568),
          textScaler: TextScaler.linear(1.5),
        ),
        child: child,
      ),
    ),
  );
}

void main() {
  group('Issue #25 — Responsive & QA Widget Tests (320x568 @ 1.5x)', () {
    testWidgets('OnboardingPage renders without overflow on 320x568 @ 1.5x', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(_smallScreenWrap(const OnboardingPage()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'ProfilePage & SettingsPage render without overflow on 320x568 @ 1.5x',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const profile = ProfileModel(
          id: 'u1',
          email: 'nhung.qa@lingotone.vn',
          displayName: 'Ngô Cẩm Nhung QA',
          authProvider: 'local',
          xp: 120,
          level: 2,
          streak: 4,
        );

        await tester.pumpWidget(
          _smallScreenWrap(
            const ProfilePage(),
            overrides: [profileProvider.overrideWith((ref) async => profile)],
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(_smallScreenWrap(const SettingsPage()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'MissionsPage & AchievementsPage handle empty states without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          _smallScreenWrap(
            const MissionsPage(),
            overrides: [missionsProvider.overrideWith((ref) async => const [])],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Chưa có nhiệm vụ hôm nay'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          _smallScreenWrap(
            const AchievementsPage(),
            overrides: [
              achievementsProvider.overrideWith((ref) async => const []),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Chưa có thành tựu'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'LeaderboardPage & ProgressPage render without overflow on 320x568 @ 1.5x',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        const progress = ProgressSummaryModel(
          completedLessons: 1,
          totalLessons: 10,
          wordsLearned: 12,
          streak: 2,
          weeklyXp: [DailyXpPoint(date: '2026-12-23', xp: 30)],
          skillRadar: SkillRadarModel(
            vocab: 20,
            grammar: 15,
            reading: 10,
            listening: 10,
            speaking: 5,
          ),
        );

        await tester.pumpWidget(
          _smallScreenWrap(
            const LeaderboardPage(),
            overrides: [
              leaderboardProvider('weekly')
                  .overrideWith((ref) async => const []),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Chưa có dữ liệu xếp hạng'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          _smallScreenWrap(
            const ProgressPage(),
            overrides: [progressProvider.overrideWith((ref) async => progress)],
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('SrsFlashcardPage renders empty state cleanly', (tester) async {
      await tester.pumpWidget(
        _smallScreenWrap(
          const SrsFlashcardPage(),
          overrides: [
            srsReviewSessionProvider.overrideWith(_EmptySrsSessionNotifier.new),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chưa có thẻ SRS cần ôn tập'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
