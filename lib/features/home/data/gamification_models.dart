/// User profile returned by `GET /api/v1/profile` and `PUT /api/v1/profile`.
class ProfileModel {
  const ProfileModel({
    required this.id,
    required this.email,
    required this.displayName,
    required this.authProvider,
    required this.xp,
    required this.level,
    required this.streak,
  });

  final String id;
  final String email;
  final String displayName;
  final String authProvider;
  final int xp;
  final int level;
  final int streak;

  factory ProfileModel.fromJson(Map<String, dynamic> json) {
    return ProfileModel(
      id: json['id']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      displayName: json['displayName']?.toString() ?? 'Học viên',
      authProvider: json['authProvider']?.toString() ?? 'local',
      xp: (json['xp'] as num?)?.toInt() ?? 0,
      level: (json['level'] as num?)?.toInt() ?? 1,
      streak: (json['streak'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Daily mission returned by `GET /api/v1/missions`.
class DailyMissionModel {
  const DailyMissionModel({
    required this.missionKey,
    required this.title,
    required this.description,
    required this.targetCount,
    required this.currentCount,
    required this.xpReward,
    required this.isCompleted,
    required this.isClaimed,
  });

  final String missionKey;
  final String title;
  final String description;
  final int targetCount;
  final int currentCount;
  final int xpReward;
  final bool isCompleted;
  final bool isClaimed;

  factory DailyMissionModel.fromJson(Map<String, dynamic> json) {
    return DailyMissionModel(
      missionKey: json['missionKey']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      targetCount: (json['targetCount'] as num?)?.toInt() ?? 1,
      currentCount: (json['currentCount'] as num?)?.toInt() ?? 0,
      xpReward: (json['xpReward'] as num?)?.toInt() ?? 0,
      isCompleted: json['isCompleted'] == true,
      isClaimed: json['isClaimed'] == true,
    );
  }
}

/// Achievement badge returned by `GET /api/v1/achievements`.
class AchievementModel {
  const AchievementModel({
    required this.id,
    required this.name,
    required this.description,
    required this.requiredXp,
    required this.iconUrl,
    required this.unlocked,
    required this.unlockedAt,
  });

  final int id;
  final String name;
  final String description;
  final int requiredXp;
  final String? iconUrl;
  final bool unlocked;
  final DateTime? unlockedAt;

  factory AchievementModel.fromJson(Map<String, dynamic> json) {
    final rawDate = json['unlockedAt']?.toString();
    return AchievementModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      requiredXp: (json['requiredXp'] as num?)?.toInt() ?? 0,
      iconUrl: json['iconUrl']?.toString(),
      unlocked: json['unlocked'] == true,
      unlockedAt: rawDate == null ? null : DateTime.tryParse(rawDate),
    );
  }
}

/// Leaderboard entry returned by `GET /api/v1/leaderboard`.
class LeaderboardEntryModel {
  const LeaderboardEntryModel({
    required this.rank,
    required this.displayName,
    required this.xp,
    required this.level,
    required this.isCurrentUser,
  });

  final int rank;
  final String displayName;
  final int xp;
  final int level;
  final bool isCurrentUser;

  factory LeaderboardEntryModel.fromJson(Map<String, dynamic> json) {
    return LeaderboardEntryModel(
      rank: (json['rank'] as num?)?.toInt() ?? 0,
      displayName: json['displayName']?.toString() ?? 'Học viên',
      xp: (json['xp'] as num?)?.toInt() ?? 0,
      level: (json['level'] as num?)?.toInt() ?? 1,
      isCurrentUser: json['isCurrentUser'] == true,
    );
  }
}
