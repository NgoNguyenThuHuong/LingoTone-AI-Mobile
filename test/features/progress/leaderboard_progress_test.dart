import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/features/home/data/gamification_models.dart';
import 'package:lingotone_mobile/features/home/presentation/pages/leaderboard_page.dart';
import 'package:lingotone_mobile/features/home/presentation/providers/gamification_providers.dart';
import 'package:lingotone_mobile/features/progress/data/progress_models.dart';
import 'package:lingotone_mobile/features/progress/presentation/pages/progress_page.dart';
import 'package:lingotone_mobile/features/progress/presentation/providers/progress_providers.dart';

void main() {
  group('Issue #23 — LeaderboardPage & ProgressPage', () {
    testWidgets('LeaderboardPage renders entries and highlights current user', (
      tester,
    ) async {
      const entries = [
        LeaderboardEntryModel(
          rank: 1,
          displayName: 'Thu Hương',
          xp: 480,
          level: 5,
          isCurrentUser: false,
        ),
        LeaderboardEntryModel(
          rank: 2,
          displayName: 'Cẩm Nhung',
          xp: 350,
          level: 4,
          isCurrentUser: true,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            leaderboardProvider('weekly').overrideWith((ref) async => entries),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const LeaderboardPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Thu Hương'), findsOneWidget);
      expect(find.text('Cẩm Nhung'), findsOneWidget);
      expect(find.text('Bạn'), findsOneWidget);
      expect(
        find.byKey(const Key('leaderboard_current_user_row')),
        findsOneWidget,
      );
    });

    testWidgets('ProgressPage renders BarChart and stats from API fixture', (
      tester,
    ) async {
      const fixture = ProgressSummaryModel(
        completedLessons: 4,
        totalLessons: 20,
        wordsLearned: 45,
        streak: 6,
        weeklyXp: [
          DailyXpPoint(date: '2026-12-17', xp: 20),
          DailyXpPoint(date: '2026-12-18', xp: 35),
          DailyXpPoint(date: '2026-12-19', xp: 50),
          DailyXpPoint(date: '2026-12-20', xp: 10),
          DailyXpPoint(date: '2026-12-21', xp: 60),
          DailyXpPoint(date: '2026-12-22', xp: 40),
          DailyXpPoint(date: '2026-12-23', xp: 80),
        ],
        skillRadar: SkillRadarModel(
          vocab: 70,
          grammar: 55,
          reading: 20,
          listening: 40,
          speaking: 30,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [progressProvider.overrideWith((ref) async => fixture)],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ProgressPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('4/20'), findsOneWidget);
      expect(find.text('45'), findsOneWidget);
      expect(find.text('6 ngày'), findsOneWidget);
      expect(find.text('XP 7 ngày gần nhất'), findsOneWidget);
      expect(find.byType(BarChart), findsOneWidget);
      expect(find.text('70%'), findsOneWidget);
    });
  });
}
