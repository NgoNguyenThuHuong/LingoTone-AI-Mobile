import 'package:postgres/postgres.dart';

import '../../core/database/pg_connection.dart';
import '../../core/errors/api_exception.dart';

class ProgressRepository {
  ProgressRepository(this._db);

  final PgConnectionManager _db;

  Future<Map<String, dynamic>> getProgress(String userId) async {
    final summaryRows = await _db.pool.execute(
      Sql.named('''
        SELECT
          u.streak,
          (SELECT COUNT(*)::int FROM user_progresses WHERE user_id = @userId::uuid AND is_completed = TRUE) AS completed_lessons,
          (SELECT COUNT(*)::int FROM lessons) AS total_lessons,
          (SELECT COUNT(*)::int FROM user_learned_words WHERE user_id = @userId::uuid) AS words_learned,
          (SELECT COALESCE(SUM(xp_gained), 0)::int FROM quiz_results WHERE user_id = @userId::uuid) AS quiz_xp,
          (SELECT COUNT(*)::int FROM user_srs_reviews WHERE user_id = @userId::uuid) AS srs_reviews
        FROM users u
        WHERE u.id = @userId::uuid
        LIMIT 1
      '''),
      parameters: {'userId': userId},
    );

    if (summaryRows.isEmpty) {
      throw ApiException.notFound('User not found.', code: 'USER_NOT_FOUND');
    }

    final row = summaryRows.first;
    final streak = row[0] as int;
    final completedLessons = row[1] as int;
    final totalLessons = row[2] as int;
    final wordsLearned = row[3] as int;
    final quizXp = row[4] as int;
    final srsReviews = row[5] as int;

    // Weekly XP aggregated over the last 7 UTC days from real quiz_results & mission claims.
    final weeklyRows = await _db.pool.execute(
      Sql.named('''
        WITH days AS (
          SELECT generate_series(
            ((NOW() AT TIME ZONE 'UTC')::DATE - INTERVAL '6 days')::DATE,
            (NOW() AT TIME ZONE 'UTC')::DATE,
            INTERVAL '1 day'
          )::DATE AS day
        ),
        daily_xp AS (
          SELECT (created_at AT TIME ZONE 'UTC')::DATE AS day, xp_gained AS xp
          FROM quiz_results
          WHERE user_id = @userId::uuid AND created_at >= NOW() - INTERVAL '7 days'
          UNION ALL
          SELECT claim_date AS day, xp_awarded AS xp
          FROM daily_mission_claims
          WHERE user_id = @userId::uuid AND claim_date >= ((NOW() AT TIME ZONE 'UTC')::DATE - INTERVAL '6 days')::DATE
          UNION ALL
          SELECT (completed_at AT TIME ZONE 'UTC')::DATE AS day, xp_earned AS xp
          FROM user_progresses
          WHERE user_id = @userId::uuid AND is_completed = TRUE AND completed_at >= NOW() - INTERVAL '7 days'
        )
        SELECT to_char(d.day, 'YYYY-MM-DD') AS date_str,
               COALESCE(SUM(dx.xp), 0)::int AS total_xp
        FROM days d
        LEFT JOIN daily_xp dx ON dx.day = d.day
        GROUP BY d.day
        ORDER BY d.day ASC
      '''),
      parameters: {'userId': userId},
    );

    final weeklyXp = weeklyRows
        .map((r) => {'date': r[0].toString(), 'xp': r[1] as int})
        .toList();

    // Skill radar derived strictly from real database metrics (capped 0..100).
    final lessonPct = totalLessons == 0
        ? 0
        : ((completedLessons / totalLessons) * 100).round().clamp(0, 100);
    final vocabScore = (wordsLearned * 5 + srsReviews * 2).clamp(0, 100);
    final grammarScore = (completedLessons * 15 + (quizXp ~/ 10)).clamp(0, 100);
    final readingScore = lessonPct;
    final listeningScore = (completedLessons * 10).clamp(0, 100);
    final speakingScore = (srsReviews * 3).clamp(0, 100);

    return {
      'completedLessons': completedLessons,
      'totalLessons': totalLessons,
      'wordsLearned': wordsLearned,
      'streak': streak,
      'weeklyXp': weeklyXp,
      'skillRadar': {
        'vocab': vocabScore,
        'grammar': grammarScore,
        'reading': readingScore,
        'listening': listeningScore,
        'speaking': speakingScore,
      },
    };
  }
}
