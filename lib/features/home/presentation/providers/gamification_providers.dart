import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/gamification_models.dart';
import '../../data/gamification_remote_data_source.dart';

final gamificationRemoteDataSourceProvider =
    Provider<GamificationRemoteDataSource>((ref) {
      return GamificationRemoteDataSource(
        apiClient: ref.watch(dioApiClientProvider),
      );
    });

/// Fetches user profile from `/api/v1/profile`, scoped to current auth user.
final profileProvider = FutureProvider<ProfileModel>((ref) async {
  final auth = ref.watch(authControllerProvider);
  if (!auth.isAuthenticated) {
    throw StateError('User not authenticated');
  }
  return ref.read(gamificationRemoteDataSourceProvider).fetchProfile();
});

/// Fetches daily missions from `/api/v1/missions`.
final missionsProvider = FutureProvider<List<DailyMissionModel>>((ref) async {
  final auth = ref.watch(authControllerProvider);
  if (!auth.isAuthenticated) return const [];
  return ref.read(gamificationRemoteDataSourceProvider).fetchMissions();
});

/// Fetches achievements from `/api/v1/achievements`.
final achievementsProvider = FutureProvider<List<AchievementModel>>((
  ref,
) async {
  final auth = ref.watch(authControllerProvider);
  if (!auth.isAuthenticated) return const [];
  return ref.read(gamificationRemoteDataSourceProvider).fetchAchievements();
});

/// Fetches weekly/all-time leaderboard from `/api/v1/leaderboard`.
final leaderboardProvider =
    FutureProvider.family<List<LeaderboardEntryModel>, String>((
      ref,
      period,
    ) async {
      final auth = ref.watch(authControllerProvider);
      if (!auth.isAuthenticated) return const [];
      return ref
          .read(gamificationRemoteDataSourceProvider)
          .fetchLeaderboard(period: period);
    });

/// Sound effects toggle state for SettingsPage.
class SoundSettingsController extends Notifier<bool> {
  static const String _soundKey = 'settings_sound_enabled';

  @override
  bool build() => true;

  Future<void> load() async {
    try {
      final raw = await ref.read(localStorageProvider).readString(_soundKey);
      if (raw != null) {
        state = raw != 'false';
      }
    } catch (_) {}
  }

  Future<void> setEnabled(bool value) async {
    state = value;
    try {
      await ref
          .read(localStorageProvider)
          .writeString(_soundKey, value.toString());
    } catch (_) {}
  }
}

final soundSettingsProvider = NotifierProvider<SoundSettingsController, bool>(
  SoundSettingsController.new,
);
