import 'package:postgres/postgres.dart';

import '../../core/database/pg_connection.dart';
import '../../core/errors/api_exception.dart';

class SrsRepository {
  SrsRepository(this._db);

  final PgConnectionManager _db;
  static const int srsReviewXp = 5;

  Future<Map<String, dynamic>> getDueCards(
    String userId, {
    int limit = 50,
  }) async {
    final countRows = await _db.pool.execute(
      Sql.named('''
        SELECT COUNT(*)::int
        FROM srs_cards
        WHERE user_id = @userId::uuid AND next_review_at <= NOW()
      '''),
      parameters: {'userId': userId},
    );
    final totalDue = countRows.first[0] as int;

    final rows = await _db.pool.execute(
      Sql.named('''
        SELECT id, word, pinyin, meaning, srs_level, next_review_at
        FROM srs_cards
        WHERE user_id = @userId::uuid AND next_review_at <= NOW()
        ORDER BY next_review_at ASC, id ASC
        LIMIT @limit
      '''),
      parameters: {'userId': userId, 'limit': limit},
    );

    return {'totalDue': totalDue, 'cards': rows.map(_mapCard).toList()};
  }

  Future<Map<String, dynamic>> reviewCard({
    required String userId,
    required int cardId,
    required int rating,
  }) async {
    return _db.pool.runTx((TxSession tx) async {
      final rows = await tx.execute(
        Sql.named('''
          SELECT id, user_id::text, srs_level
          FROM srs_cards
          WHERE id = @cardId
          FOR UPDATE
        '''),
        parameters: {'cardId': cardId},
      );

      if (rows.isEmpty) {
        throw ApiException.notFound(
          'SRS card $cardId not found.',
          code: 'SRS_CARD_NOT_FOUND',
        );
      }

      final ownerId = rows.first[1].toString();
      if (ownerId != userId) {
        throw ApiException.forbiddenCode(
          'You do not have permission to review this SRS card.',
          code: 'FORBIDDEN',
        );
      }

      final currentLevel = rows.first[2] as int;
      final schedule = _computeNextSchedule(currentLevel, rating);

      await tx.execute(
        Sql.named('''
          UPDATE srs_cards
          SET srs_level = @newLevel,
              next_review_at = @nextReviewAt
          WHERE id = @cardId
        '''),
        parameters: {
          'cardId': cardId,
          'newLevel': schedule.newLevel,
          'nextReviewAt': schedule.nextReviewAt,
        },
      );

      await tx.execute(
        Sql.named('''
          INSERT INTO user_srs_reviews (user_id, srs_card_id, rating)
          VALUES (@userId::uuid, @cardId, @rating)
        '''),
        parameters: {'userId': userId, 'cardId': cardId, 'rating': rating},
      );

      await tx.execute(
        Sql.named('''
          UPDATE users
          SET xp = xp + @xpGained,
              level = ((xp + @xpGained) / 100) + 1,
              updated_at = NOW()
          WHERE id = @userId::uuid
        '''),
        parameters: {'userId': userId, 'xpGained': srsReviewXp},
      );

      final nextRows = await tx.execute(
        Sql.named('''
          SELECT id, word, pinyin, meaning, srs_level, next_review_at
          FROM srs_cards
          WHERE user_id = @userId::uuid AND next_review_at <= NOW()
          ORDER BY next_review_at ASC, id ASC
          LIMIT 1
        '''),
        parameters: {'userId': userId},
      );

      return {
        'newLevel': schedule.newLevel,
        'nextReviewAt': schedule.nextReviewAt.toIso8601String(),
        'xpGained': srsReviewXp,
        'nextCard': nextRows.isEmpty ? null : _mapCard(nextRows.first),
      };
    });
  }

  static ({int newLevel, DateTime nextReviewAt}) _computeNextSchedule(
    int currentLevel,
    int rating,
  ) {
    final now = DateTime.now().toUtc();
    return switch (rating) {
      0 => (newLevel: 0, nextReviewAt: now.add(const Duration(minutes: 10))),
      1 => (
        newLevel: currentLevel < 1 ? 1 : currentLevel,
        nextReviewAt: now.add(const Duration(days: 1)),
      ),
      2 => (
        newLevel: currentLevel + 1,
        nextReviewAt: now.add(Duration(days: 3 * (currentLevel + 1))),
      ),
      _ => (
        newLevel: currentLevel + 2,
        nextReviewAt: now.add(Duration(days: 7 * (currentLevel + 1))),
      ),
    };
  }

  Map<String, dynamic> _mapCard(ResultRow r) {
    return {
      'id': r[0] as int,
      'word': r[1].toString(),
      'pinyin': r[2].toString(),
      'meaning': r[3].toString(),
      'srsLevel': r[4] as int,
      'nextReviewAt': (r[5] as DateTime).toUtc().toIso8601String(),
    };
  }
}
