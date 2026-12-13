import 'package:postgres/postgres.dart';

import '../../core/database/pg_connection.dart';
import '../../core/errors/api_exception.dart';

class QuizAnswerInput {
  const QuizAnswerInput({
    required this.questionId,
    required this.selectedOption,
  });

  final int questionId;
  final String selectedOption;
}

class QuizRepository {
  QuizRepository(this._db);

  final PgConnectionManager _db;

  Future<Map<String, dynamic>> getArena(String userId) async {
    final statsRows = await _db.pool.execute(
      Sql.named('''
        SELECT COUNT(*)::int AS total_quizzes,
               COALESCE(SUM(xp_gained), 0)::int AS total_xp
        FROM quiz_results
        WHERE user_id = @userId::uuid
      '''),
      parameters: {'userId': userId},
    );

    final completedRows = await _db.pool.execute(
      Sql.named('''
        SELECT DISTINCT lesson_id
        FROM quiz_results
        WHERE user_id = @userId::uuid
        ORDER BY lesson_id ASC
      '''),
      parameters: {'userId': userId},
    );

    final lessonRows = await _db.pool.execute(
      Sql.named('''
        SELECT l.id, l.title, l.hsk_level, COUNT(q.id)::int AS question_count
        FROM lessons l
        LEFT JOIN quiz_questions q ON q.lesson_id = l.id
        GROUP BY l.id, l.title, l.hsk_level, l.order_index
        HAVING COUNT(q.id) > 0
        ORDER BY l.hsk_level ASC, l.order_index ASC, l.id ASC
      '''),
    );

    final groups = <int, List<Map<String, dynamic>>>{};
    for (final r in lessonRows) {
      final hsk = r[2] as int;
      groups.putIfAbsent(hsk, () => []).add({
        'lessonId': r[0] as int,
        'title': r[1].toString(),
        'hskLevel': hsk,
        'questionCount': r[3] as int,
      });
    }

    final lessonGroups = groups.entries
        .map((e) => {'hskLevel': e.key, 'lessons': e.value})
        .toList();

    return {
      'totalQuizzesTaken': statsRows.first[0] as int,
      'totalXpEarned': statsRows.first[1] as int,
      'completedLessonIds': completedRows.map((r) => r[0] as int).toList(),
      'lessonGroups': lessonGroups,
    };
  }

  Future<Map<String, dynamic>> getLessonQuiz(int lessonId) async {
    final lessonRows = await _db.pool.execute(
      Sql.named('''
        SELECT id, title, hsk_level
        FROM lessons
        WHERE id = @lessonId
        LIMIT 1
      '''),
      parameters: {'lessonId': lessonId},
    );

    if (lessonRows.isEmpty) {
      throw ApiException.notFound(
        'Lesson $lessonId not found.',
        code: 'LESSON_NOT_FOUND',
      );
    }

    final qRows = await _db.pool.execute(
      Sql.named('''
        SELECT id, question, option_a, option_b, option_c, option_d,
               xp_reward, question_type
        FROM quiz_questions
        WHERE lesson_id = @lessonId
        ORDER BY id ASC
      '''),
      parameters: {'lessonId': lessonId},
    );

    final l = lessonRows.first;
    return {
      'lessonId': l[0] as int,
      'lessonTitle': l[1].toString(),
      'hskLevel': l[2] as int,
      'questions': qRows
          .map(
            (r) => {
              'id': r[0] as int,
              'question': r[1].toString(),
              'optionA': r[2].toString(),
              'optionB': r[3].toString(),
              'optionC': r[4].toString(),
              'optionD': r[5].toString(),
              'xpReward': r[6] as int,
              'questionType': r[7].toString(),
            },
          )
          .toList(),
    };
  }

  Future<Map<String, dynamic>> submitQuiz({
    required String userId,
    required int lessonId,
    required List<QuizAnswerInput> answers,
    required int maxCombo,
  }) async {
    return _db.pool.runTx((TxSession tx) async {
      final lessonRows = await tx.execute(
        Sql.named('SELECT id FROM lessons WHERE id = @lessonId LIMIT 1'),
        parameters: {'lessonId': lessonId},
      );
      if (lessonRows.isEmpty) {
        throw ApiException.notFound(
          'Lesson $lessonId not found.',
          code: 'LESSON_NOT_FOUND',
        );
      }

      final qRows = await tx.execute(
        Sql.named('''
          SELECT id, correct_answer, xp_reward
          FROM quiz_questions
          WHERE lesson_id = @lessonId
        '''),
        parameters: {'lessonId': lessonId},
      );

      if (qRows.isEmpty) {
        throw ApiException.badRequest(
          'Lesson $lessonId has no quiz questions.',
          code: 'NO_QUIZ_QUESTIONS',
        );
      }

      final keyById = <int, ({String correct, int xp})>{};
      for (final r in qRows) {
        keyById[r[0] as int] = (
          correct: r[1].toString().trim().toUpperCase(),
          xp: r[2] as int,
        );
      }

      var correctCount = 0;
      var xpGained = 0;
      final seenQuestionIds = <int>{};

      for (final ans in answers) {
        if (!seenQuestionIds.add(ans.questionId)) {
          throw ApiException.badRequest(
            'Duplicate answer for question ${ans.questionId}.',
            code: 'DUPLICATE_QUESTION_ANSWER',
          );
        }
        final q = keyById[ans.questionId];
        if (q == null) {
          throw ApiException.badRequest(
            'Question ${ans.questionId} does not belong to lesson $lessonId.',
            code: 'INVALID_QUESTION_ID',
          );
        }

        final isCorrect = ans.selectedOption == q.correct;
        if (isCorrect) {
          correctCount++;
          xpGained += q.xp;
        }

        await tx.execute(
          Sql.named('''
            INSERT INTO user_quiz_attempts (user_id, quiz_question_id, is_correct)
            VALUES (@userId::uuid, @questionId, @isCorrect)
          '''),
          parameters: {
            'userId': userId,
            'questionId': ans.questionId,
            'isCorrect': isCorrect,
          },
        );
      }

      final effectiveCombo = maxCombo.clamp(0, correctCount);
      xpGained += effectiveCombo * 2;

      await tx.execute(
        Sql.named('''
          INSERT INTO quiz_results (
            user_id, lesson_id, correct_answers, total_questions,
            max_combo, xp_gained
          )
          VALUES (@userId::uuid, @lessonId, @correctCount, @totalQuestions, @maxCombo, @xpGained)
        '''),
        parameters: {
          'userId': userId,
          'lessonId': lessonId,
          'correctCount': correctCount,
          'totalQuestions': qRows.length,
          'maxCombo': effectiveCombo,
          'xpGained': xpGained,
        },
      );

      final userRows = await tx.execute(
        Sql.named('''
          UPDATE users
          SET xp = xp + @xpGained,
              level = ((xp + @xpGained) / 100) + 1,
              updated_at = NOW()
          WHERE id = @userId::uuid
          RETURNING xp, level
        '''),
        parameters: {'userId': userId, 'xpGained': xpGained},
      );

      return {
        'correctCount': correctCount,
        'totalQuestions': qRows.length,
        'xpGained': xpGained,
        'totalXp': userRows.first[0] as int,
        'level': userRows.first[1] as int,
      };
    });
  }
}
