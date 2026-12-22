import 'package:postgres/postgres.dart';

import '../../core/database/pg_connection.dart';
import '../../core/errors/api_exception.dart';
import 'ai_dtos.dart';

/// Persistence contract for AI Roleplay scenarios and real XP awards.
abstract interface class AiRoleplayStore {
  Future<List<RoleplayScenarioDto>> listRoleplayScenarios({int? hskLevel});

  Future<RoleplayScenarioDto?> findRoleplayScenarioById(int scenarioId);

  Future<bool> hasAnyRoleplayScenarios();

  Future<({int totalXp, int level})> awardRoleplayXp({
    required String userId,
    required int xpEarned,
  });
}

/// PostgreSQL implementation backed by `roleplay_scenarios` and `users`.
class AiRepository implements AiRoleplayStore {
  AiRepository(this._db);

  final PgConnectionManager _db;

  @override
  Future<List<RoleplayScenarioDto>> listRoleplayScenarios({
    int? hskLevel,
  }) async {
    final rows = await _db.pool.execute(
      Sql.named('''
        SELECT id, title, description, hsk_level, context, expected_dialogue
        FROM roleplay_scenarios
        WHERE (@hskLevel::int IS NULL OR hsk_level = @hskLevel::int)
        ORDER BY hsk_level ASC, id ASC
      '''),
      parameters: {'hskLevel': hskLevel},
    );

    return rows.map(_mapScenario).toList();
  }

  @override
  Future<RoleplayScenarioDto?> findRoleplayScenarioById(int scenarioId) async {
    final rows = await _db.pool.execute(
      Sql.named('''
        SELECT id, title, description, hsk_level, context, expected_dialogue
        FROM roleplay_scenarios
        WHERE id = @scenarioId
        LIMIT 1
      '''),
      parameters: {'scenarioId': scenarioId},
    );
    if (rows.isEmpty) return null;
    return _mapScenario(rows.first);
  }

  @override
  Future<bool> hasAnyRoleplayScenarios() async {
    final rows = await _db.pool.execute(
      'SELECT EXISTS(SELECT 1 FROM roleplay_scenarios)',
    );
    return rows.isNotEmpty && rows.first[0] == true;
  }

  @override
  Future<({int totalXp, int level})> awardRoleplayXp({
    required String userId,
    required int xpEarned,
  }) async {
    return _db.pool.runTx((TxSession tx) async {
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

      if (userRows.isEmpty) {
        throw ApiException.notFound('User not found.', code: 'USER_NOT_FOUND');
      }

      return (
        totalXp: userRows.first[0] as int,
        level: userRows.first[1] as int,
      );
    });
  }

  RoleplayScenarioDto _mapScenario(ResultRow r) {
    return RoleplayScenarioDto(
      id: r[0] as int,
      title: r[1].toString(),
      description: r[2].toString(),
      hskLevel: r[3] as int,
      context: r[4].toString(),
      expectedDialogue: r[5].toString(),
    );
  }
}
