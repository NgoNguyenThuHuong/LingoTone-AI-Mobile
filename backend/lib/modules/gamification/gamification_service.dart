import '../../core/errors/api_exception.dart';
import '../auth/auth_dtos.dart';
import 'gamification_dtos.dart';
import 'gamification_repository.dart';

class GamificationService {
  GamificationService(this._repo);

  final GamificationRepository _repo;

  static const Set<String> _allowedPeriods = {'weekly', 'all_time'};

  Future<ProfileDto> getProfile(String userId) => _repo.getProfile(userId);

  Future<ProfileDto> updateProfile(
    String userId,
    Map<String, dynamic> body,
  ) async {
    final displayName = AuthValidators.validateDisplayName(body['displayName']);
    return _repo.updateProfile(userId: userId, displayName: displayName);
  }

  Future<List<DailyMissionDto>> getMissions(String userId) =>
      _repo.getDailyMissions(userId);

  Future<Map<String, dynamic>> claimMission(
    String userId,
    String missionKey,
  ) async {
    final key = missionKey.trim();
    final match = GamificationRepository.missionDefinitions.where(
      (m) => m.key == key,
    );
    if (match.isEmpty) {
      throw ApiException.notFound(
        'Daily mission not found.',
        code: 'MISSION_NOT_FOUND',
      );
    }
    return _repo.claimMission(userId: userId, mission: match.first);
  }

  Future<List<AchievementDto>> getAchievements(String userId) =>
      _repo.getAchievements(userId);

  Future<List<LeaderboardEntryDto>> getLeaderboard(
    String userId, {
    String? period,
  }) async {
    final normalized = (period ?? 'weekly').trim().toLowerCase();
    if (!_allowedPeriods.contains(normalized)) {
      throw ApiException.badRequest(
        'period must be weekly or all_time.',
        code: 'INVALID_PERIOD',
      );
    }
    return _repo.getLeaderboard(currentUserId: userId, period: normalized);
  }
}
