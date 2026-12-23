import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/config/theme/app_theme.dart';
import 'package:lingotone_mobile/core/network/dio_api_client.dart';
import 'package:lingotone_mobile/core/storage/secure_token_storage.dart';
import 'package:lingotone_mobile/features/home/data/gamification_models.dart';
import 'package:lingotone_mobile/features/home/data/gamification_remote_data_source.dart';
import 'package:lingotone_mobile/features/home/presentation/pages/achievements_page.dart';
import 'package:lingotone_mobile/features/home/presentation/pages/missions_page.dart';
import 'package:lingotone_mobile/features/home/presentation/providers/gamification_providers.dart';

class _EmptyTokenStorage implements TokenStorage {
  @override
  Future<void> clearSession() async {}
  @override
  Future<String?> readAccessToken() async => null;
  @override
  Future<String?> readRefreshToken() async => null;
  @override
  Future<AuthSession?> readSession() async => null;
  @override
  Future<void> saveSession(AuthSession session) async {}
}

class _FakeGamificationDataSource extends GamificationRemoteDataSource {
  _FakeGamificationDataSource()
    : super(
        apiClient: DioApiClient(
          tokenStorage: _EmptyTokenStorage(),
          baseUrl: 'http://10.0.2.2:8080',
        ),
      );

  String? claimedMissionKey;

  @override
  Future<void> claimMission(String missionKey) async {
    claimedMissionKey = missionKey;
  }
}

void main() {
  group('Issue #22 — DailyMissionsList & AchievementsPage', () {
    testWidgets('MissionsPage renders missions and claims completed mission', (
      tester,
    ) async {
      final fakeDataSource = _FakeGamificationDataSource();
      const missions = [
        DailyMissionModel(
          missionKey: 'daily_lesson',
          title: 'Hoàn thành 1 bài học',
          description: 'Học xong 1 bài HSK bất kỳ hôm nay',
          targetCount: 1,
          currentCount: 1,
          xpReward: 50,
          isCompleted: true,
          isClaimed: false,
        ),
        DailyMissionModel(
          missionKey: 'daily_srs',
          title: 'Ôn tập 5 thẻ SRS',
          description: 'Ôn lại từ vựng đến hạn',
          targetCount: 5,
          currentCount: 2,
          xpReward: 30,
          isCompleted: false,
          isClaimed: false,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            gamificationRemoteDataSourceProvider.overrideWithValue(
              fakeDataSource,
            ),
            missionsProvider.overrideWith((ref) async => missions),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const MissionsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hoàn thành 1 bài học'), findsOneWidget);
      expect(find.text('+50 XP'), findsOneWidget);
      expect(find.text('1/1'), findsOneWidget);
      expect(find.text('Nhận thưởng'), findsOneWidget);
      expect(find.text('Chưa hoàn thành'), findsOneWidget);

      await tester.tap(find.byKey(const Key('claim_mission_daily_lesson')));
      await tester.pumpAndSettle();

      expect(fakeDataSource.claimedMissionKey, 'daily_lesson');
    });

    testWidgets('AchievementsPage renders unlocked and locked badges', (
      tester,
    ) async {
      const achievements = [
        AchievementModel(
          id: 1,
          name: 'Khởi đầu HSK',
          description: 'Đạt 100 XP đầu tiên',
          requiredXp: 100,
          iconUrl: null,
          unlocked: true,
          unlockedAt: null,
        ),
        AchievementModel(
          id: 2,
          name: 'Chuyên cần',
          description: 'Đạt 500 XP tích lũy',
          requiredXp: 500,
          iconUrl: null,
          unlocked: false,
          unlockedAt: null,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            achievementsProvider.overrideWith((ref) async => achievements),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AchievementsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Khởi đầu HSK'), findsOneWidget);
      expect(find.text('Đã mở khóa'), findsOneWidget);
      expect(find.text('Chuyên cần'), findsOneWidget);
      expect(find.text('Cần 500 XP'), findsOneWidget);
    });
  });
}
