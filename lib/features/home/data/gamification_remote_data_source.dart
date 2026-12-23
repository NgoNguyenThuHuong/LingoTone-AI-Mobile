import '../../../core/constants/api_endpoints.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/dio_api_client.dart';
import 'gamification_models.dart';

/// Remote data source for Profile, Missions, Achievements, and Leaderboard.
class GamificationRemoteDataSource {
  GamificationRemoteDataSource({required this.apiClient});

  final DioApiClient apiClient;

  Future<ProfileModel> fetchProfile() async {
    final envelope = await apiClient.requestTyped<ProfileModel>(
      'GET',
      ApiEndpoints.profile,
      parser: (data) => ProfileModel.fromJson(_expectMap(data)),
    );
    return envelope.data;
  }

  Future<ProfileModel> updateDisplayName(String displayName) async {
    final envelope = await apiClient.requestTyped<ProfileModel>(
      'PUT',
      ApiEndpoints.profile,
      body: {'displayName': displayName},
      parser: (data) => ProfileModel.fromJson(_expectMap(data)),
    );
    return envelope.data;
  }

  Future<List<DailyMissionModel>> fetchMissions() async {
    final envelope = await apiClient.requestTyped<List<DailyMissionModel>>(
      'GET',
      ApiEndpoints.missions,
      parser: (data) => _parseList(data, DailyMissionModel.fromJson),
    );
    return envelope.data;
  }

  Future<void> claimMission(String missionKey) async {
    await apiClient.requestTyped<Map<String, dynamic>>(
      'POST',
      ApiEndpoints.claimMission(missionKey),
      parser: (data) =>
          data is Map<String, dynamic> ? data : <String, dynamic>{},
    );
  }

  Future<List<AchievementModel>> fetchAchievements() async {
    final envelope = await apiClient.requestTyped<List<AchievementModel>>(
      'GET',
      ApiEndpoints.achievements,
      parser: (data) => _parseList(data, AchievementModel.fromJson),
    );
    return envelope.data;
  }

  Future<List<LeaderboardEntryModel>> fetchLeaderboard({
    String period = 'weekly',
  }) async {
    final envelope = await apiClient.requestTyped<List<LeaderboardEntryModel>>(
      'GET',
      ApiEndpoints.leaderboard,
      queryParameters: {'period': period},
      parser: (data) => _parseList(data, LeaderboardEntryModel.fromJson),
    );
    return envelope.data;
  }

  Map<String, dynamic> _expectMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    throw const AppException(
      'Dữ liệu phản hồi từ máy chủ không đúng định dạng.',
      type: AppErrorType.unknown,
    );
  }

  List<T> _parseList<T>(
    dynamic data,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (data is! List) {
      throw const AppException(
        'Danh sách dữ liệu từ máy chủ không đúng định dạng.',
        type: AppErrorType.unknown,
      );
    }
    return data
        .whereType<Map<String, dynamic>>()
        .map(fromJson)
        .toList(growable: false);
  }
}
