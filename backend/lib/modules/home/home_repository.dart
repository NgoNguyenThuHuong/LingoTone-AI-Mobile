import 'package:postgres/postgres.dart';

import '../../core/database/pg_connection.dart';
import '../../core/errors/api_exception.dart';
import '../gamification/gamification_repository.dart';

class HomeRepository {
  HomeRepository(this._db, this._gamificationRepo);

  final PgConnectionManager _db;
  final GamificationRepository _gamificationRepo;

  Future<Map<String, dynamic>> getDashboard(String userId) async {
    final summaryRows = await _db.pool.execute(
      Sql.named('''
        SELECT
          u.display_name, u.xp, u.level, u.streak,
          (SELECT COUNT(*)::int FROM user_learned_words WHERE user_id = @userId::uuid) AS words_learned,
          (SELECT COUNT(*)::int FROM user_progresses WHERE user_id = @userId::uuid AND is_completed = TRUE) AS lessons_completed,
          (SELECT COUNT(*)::int FROM lessons) AS total_lessons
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
    final lessonsCompleted = row[5] as int;
    final totalLessons = row[6] as int;
    final progressPercent = totalLessons == 0
        ? 0.0
        : double.parse(
            ((lessonsCompleted / totalLessons) * 100).toStringAsFixed(1),
          );

    // Find next uncompleted lesson (or first lesson if all/none started)
    final nextLessonRows = await _db.pool.execute(
      Sql.named('''
        SELECT l.id, l.title, l.description, l.hsk_level, l.order_index
        FROM lessons l
        LEFT JOIN user_progresses up
          ON up.lesson_id = l.id AND up.user_id = @userId::uuid
        WHERE COALESCE(up.is_completed, FALSE) = FALSE
        ORDER BY l.hsk_level ASC, l.order_index ASC, l.id ASC
        LIMIT 1
      '''),
      parameters: {'userId': userId},
    );

    Map<String, dynamic>? currentLesson;
    if (nextLessonRows.isNotEmpty) {
      final l = nextLessonRows.first;
      currentLesson = {
        'id': l[0] as int,
        'title': l[1].toString(),
        'description': l[2].toString(),
        'hskLevel': l[3] as int,
        'orderIndex': l[4] as int,
      };
    }

    final missions = await _gamificationRepo.getDailyMissions(userId);

    return {
      'displayName': row[0].toString(),
      'xp': row[1] as int,
      'level': row[2] as int,
      'streak': row[3] as int,
      'wordsLearned': row[4] as int,
      'lessonsCompleted': lessonsCompleted,
      'totalLessons': totalLessons,
      'courseProgressPercent': progressPercent,
      'currentLesson': currentLesson,
      'dailyMissions': missions.map((m) => m.toJson()).toList(),
    };
  }
}
