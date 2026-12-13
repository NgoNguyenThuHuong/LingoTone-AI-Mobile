/// Public user profile projection (never includes `passwordHash` or `googleSub`).
class ProfileDto {
  const ProfileDto({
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

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'displayName': displayName,
    'authProvider': authProvider,
    'xp': xp,
    'level': level,
    'streak': streak,
  };
}

class DailyMissionDto {
  const DailyMissionDto({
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

  Map<String, dynamic> toJson() => {
    'missionKey': missionKey,
    'title': title,
    'description': description,
    'targetCount': targetCount,
    'currentCount': currentCount,
    'xpReward': xpReward,
    'isCompleted': isCompleted,
    'isClaimed': isClaimed,
  };
}

class AchievementDto {
  const AchievementDto({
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

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'requiredXp': requiredXp,
    'iconUrl': iconUrl,
    'unlocked': unlocked,
    'unlockedAt': unlockedAt?.toUtc().toIso8601String(),
  };
}

class LeaderboardEntryDto {
  const LeaderboardEntryDto({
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

  Map<String, dynamic> toJson() => {
    'rank': rank,
    'displayName': displayName,
    'xp': xp,
    'level': level,
    'isCurrentUser': isCurrentUser,
  };
}
