import 'package:postgres/postgres.dart';

import '../../core/database/pg_connection.dart';
import '../../core/errors/api_exception.dart';
import 'gamification_dtos.dart';

class MissionDefinition {
  const MissionDefinition({
    required this.key,
    required this.title,
    required this.description,
    required this.targetCount,
    required this.xpReward,
  });

  final String key;
  final String title;
  final String description;
  final int targetCount;
  final int xpReward;
}

class GamificationRepository {
  GamificationRepository(this._db);

  final PgConnectionManager _db;

  static const List<MissionDefinition> missionDefinitions = [
    MissionDefinition(
      key: 'daily_login',
      title: 'Điểm danh mỗi ngày',
      description: 'Đăng nhập và học tập trong ngày hôm nay',
      targetCount: 1,
      xpReward: 15,
    ),
    MissionDefinition(
      key: 'complete_lesson',
      title: 'Hoàn thành 1 bài học',
      description: 'Hoàn thành ít nhất 1 bài học HSK hôm nay',
      targetCount: 1,
      xpReward: 30,
    ),
    MissionDefinition(
      key: 'srs_review_5',
      title: 'Ôn tập 5 thẻ SRS',
      description: 'Ôn tập ít nhất 5 thẻ từ vựng SRS hôm nay',
      targetCount: 5,
      xpReward: 25,
    ),
  ];

  Future<ProfileDto> getProfile(String userId) async {
    final rows = await _db.pool.execute(
      Sql.named('''
        SELECT id::text, email, display_name, auth_provider, xp, level, streak
        FROM users
        WHERE id = @userId::uuid
        LIMIT 1
      '''),
      parameters: {'userId': userId},
    );
    if (rows.isEmpty) {
      throw ApiException.notFound('User not found.', code: 'USER_NOT_FOUND');
    }
    return _mapProfile(rows.first);
  }

  Future<ProfileDto> updateProfile({
    required String userId,
    required String displayName,
  }) async {
    final rows = await _db.pool.execute(
      Sql.named('''
        UPDATE users
        SET display_name = @displayName, updated_at = NOW()
        WHERE id = @userId::uuid
        RETURNING id::text, email, display_name, auth_provider, xp, level, streak
      '''),
      parameters: {'userId': userId, 'displayName': displayName},
    );
    if (rows.isEmpty) {
      throw ApiException.notFound('User not found.', code: 'USER_NOT_FOUND');
    }
    return _mapProfile(rows.first);
  }

  Future<List<DailyMissionDto>> getDailyMissions(String userId) async {
    // Ensure today's login record exists when user checks missions/dashboard.
    await _db.pool.execute(
      Sql.named('''
        INSERT INTO user_daily_logins (user_id)
        VALUES (@userId::uuid)
        ON CONFLICT (user_id, login_date) DO NOTHING
      '''),
      parameters: {'userId': userId},
    );

    final countsRows = await _db.pool.execute(
      Sql.named('''
        SELECT
          (SELECT COUNT(*)::int FROM user_daily_logins
            WHERE user_id = @userId::uuid AND login_date = (NOW() AT TIME ZONE 'UTC')::DATE) AS login_count,
          (SELECT COUNT(*)::int FROM user_progresses
            WHERE user_id = @userId::uuid AND is_completed = TRUE
              AND (completed_at AT TIME ZONE 'UTC')::DATE = (NOW() AT TIME ZONE 'UTC')::DATE) AS lesson_count,
          (SELECT COUNT(*)::int FROM user_srs_reviews
            WHERE user_id = @userId::uuid
              AND (reviewed_at AT TIME ZONE 'UTC')::DATE = (NOW() AT TIME ZONE 'UTC')::DATE) AS srs_count
      '''),
      parameters: {'userId': userId},
    );

    final claimedRows = await _db.pool.execute(
      Sql.named('''
        SELECT mission_key
        FROM daily_mission_claims
        WHERE user_id = @userId::uuid
          AND claim_date = (NOW() AT TIME ZONE 'UTC')::DATE
      '''),
      parameters: {'userId': userId},
    );
    final claimedKeys = claimedRows.map((r) => r[0].toString()).toSet();

    final row = countsRows.first;
    final progressByKey = <String, int>{
      'daily_login': row[0] as int,
      'complete_lesson': row[1] as int,
      'srs_review_5': row[2] as int,
    };

    return missionDefinitions.map((m) {
      final current = progressByKey[m.key] ?? 0;
      return DailyMissionDto(
        missionKey: m.key,
        title: m.title,
        description: m.description,
        targetCount: m.targetCount,
        currentCount: current > m.targetCount ? m.targetCount : current,
        xpReward: m.xpReward,
        isCompleted: current >= m.targetCount,
        isClaimed: claimedKeys.contains(m.key),
      );
    }).toList();
  }

  Future<Map<String, dynamic>> claimMission({
    required String userId,
    required MissionDefinition mission,
  }) async {
    final missions = await getDailyMissions(userId);
    final current = missions.firstWhere((m) => m.missionKey == mission.key);
    if (!current.isCompleted) {
      throw ApiException.badRequest(
        'Mission requirement is not completed yet.',
        code: 'MISSION_NOT_COMPLETED',
      );
    }

    try {
      return await _db.pool.runTx((TxSession tx) async {
        await tx.execute(
          Sql.named('''
            INSERT INTO daily_mission_claims (user_id, mission_key, xp_awarded)
            VALUES (@userId::uuid, @missionKey, @xpAwarded)
          '''),
          parameters: {
            'userId': userId,
            'missionKey': mission.key,
            'xpAwarded': mission.xpReward,
          },
        );

        final userRows = await tx.execute(
          Sql.named('''
            UPDATE users
            SET xp = xp + @xpAwarded,
                level = ((xp + @xpAwarded) / 100) + 1,
                updated_at = NOW()
            WHERE id = @userId::uuid
            RETURNING xp, level
          '''),
          parameters: {'userId': userId, 'xpAwarded': mission.xpReward},
        );

        return {
          'xpAwarded': mission.xpReward,
          'totalXp': userRows.first[0] as int,
          'level': userRows.first[1] as int,
        };
      });
    } on ServerException catch (e) {
      if (e.code == '23505') {
        throw ApiException.conflict(
          'Daily mission has already been claimed today.',
          code: 'MISSION_ALREADY_CLAIMED',
        );
      }
      rethrow;
    }
  }

  Future<List<AchievementDto>> getAchievements(String userId) async {
    final rows = await _db.pool.execute(
      Sql.named('''
        SELECT a.id, a.name, a.description, a.required_xp, a.icon_url,
               ua.unlocked_at
        FROM achievements a
        LEFT JOIN user_achievements ua
          ON ua.achievement_id = a.id AND ua.user_id = @userId::uuid
        ORDER BY a.required_xp ASC, a.id ASC
      '''),
      parameters: {'userId': userId},
    );

    return rows.map((r) {
      final unlockedAt = r[5] as DateTime?;
      return AchievementDto(
        id: r[0] as int,
        name: r[1].toString(),
        description: r[2].toString(),
        requiredXp: r[3] as int,
        iconUrl: r[4]?.toString(),
        unlocked: unlockedAt != null,
        unlockedAt: unlockedAt,
      );
    }).toList();
  }

  Future<List<LeaderboardEntryDto>> getLeaderboard({
    required String currentUserId,
    required String period,
    int limit = 50,
  }) async {
    final Result rows;
    if (period == 'weekly') {
      rows = await _db.pool.execute(
        Sql.named('''
          SELECT u.id::text, u.display_name,
                 COALESCE(SUM(qr.xp_gained), 0)::int AS period_xp,
                 u.level
          FROM users u
          LEFT JOIN quiz_results qr
            ON qr.user_id = u.id
           AND qr.created_at >= NOW() - INTERVAL '7 days'
          GROUP BY u.id, u.display_name, u.level, u.xp
          ORDER BY period_xp DESC, u.xp DESC, u.id ASC
          LIMIT @limit
        '''),
        parameters: {'limit': limit},
      );
    } else {
      rows = await _db.pool.execute(
        Sql.named('''
          SELECT id::text, display_name, xp, level
          FROM users
          ORDER BY xp DESC, level DESC, id ASC
          LIMIT @limit
        '''),
        parameters: {'limit': limit},
      );
    }

    var rank = 1;
    return rows.map((r) {
      return LeaderboardEntryDto(
        rank: rank++,
        displayName: r[1].toString(),
        xp: r[2] as int,
        level: r[3] as int,
        isCurrentUser: r[0].toString() == currentUserId,
      );
    }).toList();
  }

  ProfileDto _mapProfile(ResultRow r) {
    return ProfileDto(
      id: r[0].toString(),
      email: r[1].toString(),
      displayName: r[2].toString(),
      authProvider: r[3].toString(),
      xp: r[4] as int,
      level: r[5] as int,
      streak: r[6] as int,
    );
  }
}
