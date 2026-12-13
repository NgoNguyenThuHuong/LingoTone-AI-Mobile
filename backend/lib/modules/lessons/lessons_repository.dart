import 'package:postgres/postgres.dart';

import '../../core/database/pg_connection.dart';
import '../../core/errors/api_exception.dart';
import 'lessons_dtos.dart';

class LessonsRepository {
  LessonsRepository(this._db);

  final PgConnectionManager _db;
  static const int lessonCompletionXp = 50;

  Future<List<HskLevelSummaryDto>> getHskLevels({String? userId}) async {
    final lessonRows = await _db.pool.execute(
      Sql.named('''
        SELECT l.hsk_level,
               COUNT(*)::int AS total_lessons,
               COALESCE(SUM(CASE WHEN up.is_completed THEN 1 ELSE 0 END), 0)::int AS completed_lessons
        FROM lessons l
        LEFT JOIN user_progresses up
          ON up.lesson_id = l.id AND up.user_id = @userId::uuid
        GROUP BY l.hsk_level
      '''),
      parameters: {'userId': userId},
    );

    final wordRows = await _db.pool.execute(
      Sql.named('''
        SELECT hsk_level, COUNT(*)::int AS total_words
        FROM hsk_words
        GROUP BY hsk_level
      '''),
    );

    final lessonsByLevel = <int, ({int total, int completed})>{};
    for (final r in lessonRows) {
      lessonsByLevel[r[0] as int] = (
        total: r[1] as int,
        completed: r[2] as int,
      );
    }

    final wordsByLevel = <int, int>{};
    for (final r in wordRows) {
      wordsByLevel[r[0] as int] = r[1] as int;
    }

    return List.generate(6, (idx) {
      final lvl = idx + 1;
      final lStats = lessonsByLevel[lvl];
      return HskLevelSummaryDto(
        level: lvl,
        totalLessons: lStats?.total ?? 0,
        completedLessons: lStats?.completed ?? 0,
        totalWords: wordsByLevel[lvl] ?? 0,
      );
    });
  }

  Future<List<LessonDto>> getLessons({int? hskLevel, String? userId}) async {
    final rows = await _db.pool.execute(
      Sql.named('''
        SELECT l.id, l.title, l.description, l.order_index, l.hsk_level, l.image_url,
               COALESCE(up.is_completed, FALSE) AS is_completed,
               COALESCE(up.completion_percent, 0)::double precision AS completion_percent
        FROM lessons l
        LEFT JOIN user_progresses up
          ON up.lesson_id = l.id AND up.user_id = @userId::uuid
        WHERE (@hskLevel::int IS NULL OR l.hsk_level = @hskLevel::int)
        ORDER BY l.hsk_level ASC, l.order_index ASC, l.id ASC
      '''),
      parameters: {'hskLevel': hskLevel, 'userId': userId},
    );

    return rows.map(_mapLesson).toList();
  }

  Future<Map<String, dynamic>> getLessonDetail(
    int lessonId, {
    String? userId,
  }) async {
    final lessonRows = await _db.pool.execute(
      Sql.named('''
        SELECT l.id, l.title, l.description, l.order_index, l.hsk_level, l.image_url,
               COALESCE(up.is_completed, FALSE) AS is_completed,
               COALESCE(up.completion_percent, 0)::double precision AS completion_percent
        FROM lessons l
        LEFT JOIN user_progresses up
          ON up.lesson_id = l.id AND up.user_id = @userId::uuid
        WHERE l.id = @lessonId
        LIMIT 1
      '''),
      parameters: {'lessonId': lessonId, 'userId': userId},
    );

    if (lessonRows.isEmpty) {
      throw ApiException.notFound(
        'Lesson $lessonId not found.',
        code: 'LESSON_NOT_FOUND',
      );
    }

    final lesson = _mapLesson(lessonRows.first);
    final vocabs = await getVocabularies(lessonId: lessonId, limit: 200);
    final grammar = await getGrammar(lessonId: lessonId);
    final dialogues = await getDialogues(lessonId: lessonId);

    return {
      'lesson': lesson.toJson(),
      'isCompleted': lesson.isCompleted,
      'vocabularies': vocabs.map((v) => v.toJson()).toList(),
      'grammarPoints': grammar.map((g) => g.toJson()).toList(),
      'dialogues': dialogues.map((d) => d.toJson()).toList(),
    };
  }

  Future<Map<String, dynamic>> completeLesson({
    required String userId,
    required int lessonId,
  }) async {
    return _db.pool.runTx((TxSession tx) async {
      final lessonCheck = await tx.execute(
        Sql.named('SELECT id FROM lessons WHERE id = @lessonId LIMIT 1'),
        parameters: {'lessonId': lessonId},
      );
      if (lessonCheck.isEmpty) {
        throw ApiException.notFound(
          'Lesson $lessonId not found.',
          code: 'LESSON_NOT_FOUND',
        );
      }

      // Atomic insert-or-ignore: only the first concurrent completion returns a row.
      final inserted = await tx.execute(
        Sql.named('''
          INSERT INTO user_progresses (
            user_id, lesson_id, is_completed, completed_at, xp_earned,
            completion_percent, last_study_date
          )
          VALUES (@userId::uuid, @lessonId, TRUE, NOW(), @xpEarned, 100, NOW())
          ON CONFLICT (user_id, lesson_id) DO NOTHING
          RETURNING id
        '''),
        parameters: {
          'userId': userId,
          'lessonId': lessonId,
          'xpEarned': lessonCompletionXp,
        },
      );

      final xpEarned = inserted.isNotEmpty ? lessonCompletionXp : 0;
      if (inserted.isEmpty) {
        await tx.execute(
          Sql.named('''
            UPDATE user_progresses
            SET is_completed = TRUE,
                completed_at = COALESCE(completed_at, NOW()),
                completion_percent = 100,
                last_study_date = NOW()
            WHERE user_id = @userId::uuid AND lesson_id = @lessonId
          '''),
          parameters: {'userId': userId, 'lessonId': lessonId},
        );
      }

      // Mark lesson vocabularies as learned for this user.
      await tx.execute(
        Sql.named('''
          INSERT INTO user_learned_words (user_id, word)
          SELECT @userId::uuid, v.chinese
          FROM vocabularies v
          WHERE v.lesson_id = @lessonId
          ON CONFLICT (user_id, word) DO NOTHING
        '''),
        parameters: {'userId': userId, 'lessonId': lessonId},
      );

      final userRows = await tx.execute(
        Sql.named('''
          UPDATE users
          SET xp = xp + @xpEarned,
              level = ((xp + @xpEarned) / 100) + 1,
              updated_at = NOW()
          WHERE id = @userId::uuid
          RETURNING xp, level
        '''),
        parameters: {'userId': userId, 'xpEarned': xpEarned},
      );

      return {
        'xpEarned': xpEarned,
        'totalXp': userRows.first[0] as int,
        'level': userRows.first[1] as int,
      };
    });
  }

  Future<List<VocabularyDto>> getVocabularies({
    int? lessonId,
    String? search,
    int limit = 50,
    int offset = 0,
  }) async {
    final trimmed = search?.trim();
    final pattern = (trimmed == null || trimmed.isEmpty) ? null : '%$trimmed%';

    final rows = await _db.pool.execute(
      Sql.named('''
        SELECT id, lesson_id, chinese, pinyin, vietnamese
        FROM vocabularies
        WHERE (@lessonId::int IS NULL OR lesson_id = @lessonId::int)
          AND (
            @pattern::text IS NULL
            OR chinese ILIKE @pattern::text
            OR pinyin ILIKE @pattern::text
            OR vietnamese ILIKE @pattern::text
          )
        ORDER BY lesson_id ASC, id ASC
        LIMIT @limit OFFSET @offset
      '''),
      parameters: {
        'lessonId': lessonId,
        'pattern': pattern,
        'limit': limit,
        'offset': offset,
      },
    );

    return rows
        .map(
          (r) => VocabularyDto(
            id: r[0] as int,
            lessonId: r[1] as int,
            chinese: r[2].toString(),
            pinyin: r[3].toString(),
            vietnamese: r[4].toString(),
          ),
        )
        .toList();
  }

  Future<List<GrammarPointDto>> getGrammar({int? lessonId}) async {
    final rows = await _db.pool.execute(
      Sql.named('''
        SELECT id, lesson_id, title, pattern, explanation, example,
               example_pinyin, example_meaning
        FROM grammar_points
        WHERE (@lessonId::int IS NULL OR lesson_id = @lessonId::int)
        ORDER BY lesson_id ASC, id ASC
      '''),
      parameters: {'lessonId': lessonId},
    );

    return rows
        .map(
          (r) => GrammarPointDto(
            id: r[0] as int,
            lessonId: r[1] as int,
            title: r[2].toString(),
            pattern: r[3].toString(),
            explanation: r[4].toString(),
            example: r[5].toString(),
            examplePinyin: r[6].toString(),
            exampleMeaning: r[7].toString(),
          ),
        )
        .toList();
  }

  Future<List<DialogueDto>> getDialogues({int? lessonId}) async {
    final dialogueRows = await _db.pool.execute(
      Sql.named('''
        SELECT id, lesson_id, title
        FROM dialogues
        WHERE (@lessonId::int IS NULL OR lesson_id = @lessonId::int)
        ORDER BY lesson_id ASC, id ASC
      '''),
      parameters: {'lessonId': lessonId},
    );

    if (dialogueRows.isEmpty) return [];

    final dialogueIds = dialogueRows.map((r) => r[0] as int).toList();
    final lineRows = await _db.pool.execute(
      Sql.named('''
        SELECT id, dialogue_id, line_order, speaker, hanzi, pinyin, meaning_vi
        FROM dialogue_lines
        WHERE dialogue_id = ANY(@dialogueIds)
        ORDER BY dialogue_id ASC, line_order ASC, id ASC
      '''),
      parameters: {'dialogueIds': TypedValue(Type.integerArray, dialogueIds)},
    );

    final linesByDialogue = <int, List<DialogueLineDto>>{};
    for (final r in lineRows) {
      final dId = r[1] as int;
      linesByDialogue
          .putIfAbsent(dId, () => [])
          .add(
            DialogueLineDto(
              id: r[0] as int,
              lineOrder: r[2] as int,
              speaker: r[3].toString(),
              hanzi: r[4].toString(),
              pinyin: r[5].toString(),
              meaningVi: r[6].toString(),
            ),
          );
    }

    return dialogueRows.map((r) {
      final id = r[0] as int;
      return DialogueDto(
        id: id,
        lessonId: r[1] as int,
        title: r[2].toString(),
        lines: linesByDialogue[id] ?? const [],
      );
    }).toList();
  }

  LessonDto _mapLesson(ResultRow r) {
    return LessonDto(
      id: r[0] as int,
      title: r[1].toString(),
      description: r[2].toString(),
      orderIndex: r[3] as int,
      hskLevel: r[4] as int,
      imageUrl: r[5]?.toString(),
      isCompleted: r[6] as bool,
      completionPercent: (r[7] as num).toDouble(),
    );
  }
}
