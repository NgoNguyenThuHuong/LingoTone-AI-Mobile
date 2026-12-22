import 'package:postgres/postgres.dart';

import '../../core/database/pg_connection.dart';
import '../../core/errors/api_exception.dart';
import 'auth_dtos.dart';

/// Internal user record including `passwordHash` for verification only.
class AuthUserRecord {
  const AuthUserRecord({
    required this.user,
    required this.passwordHash,
    required this.googleSub,
  });

  final UserDto user;
  final String? passwordHash;
  final String? googleSub;
}

/// PostgreSQL persistence for `users` and `refresh_tokens`.
class AuthRepository {
  AuthRepository(this._db);

  final PgConnectionManager _db;

  Future<AuthUserRecord?> findByEmail(String normalizedEmail) async {
    final rows = await _db.pool.execute(
      Sql.named('''
        SELECT id::text, email, display_name, password_hash, auth_provider,
               google_sub, xp, level, streak
        FROM users
        WHERE email = @email
        LIMIT 1
      '''),
      parameters: {'email': normalizedEmail},
    );
    if (rows.isEmpty) return null;
    return _mapUserRow(rows.first);
  }

  Future<AuthUserRecord?> findByGoogleSub(String googleSub) async {
    final rows = await _db.pool.execute(
      Sql.named('''
        SELECT id::text, email, display_name, password_hash, auth_provider,
               google_sub, xp, level, streak
        FROM users
        WHERE google_sub = @sub
        LIMIT 1
      '''),
      parameters: {'sub': googleSub},
    );
    if (rows.isEmpty) return null;
    return _mapUserRow(rows.first);
  }

  Future<UserDto> createLocalUser({
    required String email,
    required String displayName,
    required String passwordHash,
  }) async {
    try {
      final rows = await _db.pool.execute(
        Sql.named('''
          INSERT INTO users (email, display_name, password_hash, auth_provider)
          VALUES (@email, @displayName, @passwordHash, 'local')
          RETURNING id::text, email, display_name, auth_provider, xp, level, streak
        '''),
        parameters: {
          'email': email,
          'displayName': displayName,
          'passwordHash': passwordHash,
        },
      );
      return _mapPublicUserRow(rows.first);
    } on ServerException catch (e) {
      if (e.code == '23505') {
        throw ApiException.conflict(
          'Email is already registered.',
          code: 'EMAIL_ALREADY_EXISTS',
        );
      }
      rethrow;
    }
  }

  Future<UserDto> createGoogleUser({
    required String email,
    required String displayName,
    required String googleSub,
  }) async {
    try {
      final rows = await _db.pool.execute(
        Sql.named('''
          INSERT INTO users (email, display_name, auth_provider, google_sub)
          VALUES (@email, @displayName, 'google', @googleSub)
          RETURNING id::text, email, display_name, auth_provider, xp, level, streak
        '''),
        parameters: {
          'email': email,
          'displayName': displayName,
          'googleSub': googleSub,
        },
      );
      return _mapPublicUserRow(rows.first);
    } on ServerException catch (e) {
      if (e.code == '23505') {
        throw ApiException.conflict(
          'An account with this email already exists.',
          code: 'EMAIL_COLLISION',
        );
      }
      rethrow;
    }
  }

  /// Conditionally upgrades a legacy/weaker password hash only if [expectedOldHash]
  /// still matches the stored value (prevents concurrent login or password-change races).
  Future<bool> upgradePasswordHashIfUnchanged({
    required String userId,
    required String expectedOldHash,
    required String newHash,
  }) async {
    final result = await _db.pool.execute(
      Sql.named('''
        UPDATE users
        SET password_hash = @newHash, updated_at = NOW()
        WHERE id = @userId::uuid AND password_hash = @oldHash
      '''),
      parameters: {
        'userId': userId,
        'oldHash': expectedOldHash,
        'newHash': newHash,
      },
    );
    return result.affectedRows > 0;
  }

  Future<void> saveRefreshToken({
    required String userId,
    required String tokenHash,
    required DateTime expiresAt,
  }) async {
    await _db.pool.execute(
      Sql.named('''
        INSERT INTO refresh_tokens (user_id, token_hash, expires_at)
        VALUES (@userId::uuid, @tokenHash, @expiresAt)
      '''),
      parameters: {
        'userId': userId,
        'tokenHash': tokenHash,
        'expiresAt': expiresAt.toUtc(),
      },
    );
  }

  /// Atomically validates, revokes [oldTokenHash], and inserts [newTokenHash].
  ///
  /// Uses `FOR UPDATE` inside a transaction to prevent concurrent refresh races.
  /// If an already-revoked token is replayed, revokes all active tokens for that user.
  Future<UserDto> rotateRefreshToken({
    required String oldTokenHash,
    required String newTokenHash,
    required DateTime newExpiresAt,
  }) async {
    try {
      final rotatedUser = await _db.pool.runTx<UserDto?>((TxSession tx) async {
        final rows = await tx.execute(
          Sql.named('''
            SELECT rt.id::text, rt.user_id::text, rt.expires_at, rt.revoked_at,
                   u.email, u.display_name, u.auth_provider, u.xp, u.level, u.streak
            FROM refresh_tokens rt
            JOIN users u ON u.id = rt.user_id
            WHERE rt.token_hash = @tokenHash
            FOR UPDATE OF rt
          '''),
          parameters: {'tokenHash': oldTokenHash},
        );

        if (rows.isEmpty) {
          throw ApiException.unauthorized('Invalid refresh token.');
        }

        final row = rows.first;
        final tokenId = row[0].toString();
        final userId = row[1].toString();
        final expiresAt = row[2] as DateTime;
        final revokedAt = row[3] as DateTime?;

        if (revokedAt != null) {
          // Token reuse detected: revoke all active sessions and commit before throwing.
          await tx.execute(
            Sql.named('''
              UPDATE refresh_tokens
              SET revoked_at = NOW()
              WHERE user_id = @userId::uuid AND revoked_at IS NULL
            '''),
            parameters: {'userId': userId},
          );
          return null;
        }

        if (!expiresAt.toUtc().isAfter(DateTime.now().toUtc())) {
          throw ApiException.unauthorizedCode(
            'Refresh token has expired.',
            code: 'REFRESH_TOKEN_EXPIRED',
          );
        }

        await tx.execute(
          Sql.named('''
            UPDATE refresh_tokens
            SET revoked_at = NOW()
            WHERE id = @id::uuid
          '''),
          parameters: {'id': tokenId},
        );

        await tx.execute(
          Sql.named('''
            INSERT INTO refresh_tokens (user_id, token_hash, expires_at)
            VALUES (@userId::uuid, @newTokenHash, @expiresAt)
          '''),
          parameters: {
            'userId': userId,
            'newTokenHash': newTokenHash,
            'expiresAt': newExpiresAt.toUtc(),
          },
        );

        return UserDto(
          id: userId,
          email: row[4].toString(),
          displayName: row[5].toString(),
          authProvider: row[6].toString(),
          xp: row[7] as int,
          level: row[8] as int,
          streak: row[9] as int,
        );
      });

      if (rotatedUser == null) {
        throw ApiException.unauthorizedCode(
          'Refresh token has been revoked.',
          code: 'REFRESH_TOKEN_REUSED',
        );
      }
      return rotatedUser;
    } on ApiException {
      rethrow;
    }
  }

  /// Marks the refresh token identified by [tokenHash] as revoked.
  Future<bool> revokeRefreshToken(String tokenHash) async {
    final result = await _db.pool.execute(
      Sql.named('''
        UPDATE refresh_tokens
        SET revoked_at = NOW()
        WHERE token_hash = @tokenHash AND revoked_at IS NULL
      '''),
      parameters: {'tokenHash': tokenHash},
    );
    return result.affectedRows > 0;
  }

  AuthUserRecord _mapUserRow(ResultRow r) {
    return AuthUserRecord(
      user: UserDto(
        id: r[0].toString(),
        email: r[1].toString(),
        displayName: r[2].toString(),
        authProvider: r[4].toString(),
        xp: r[6] as int,
        level: r[7] as int,
        streak: r[8] as int,
      ),
      passwordHash: r[3]?.toString(),
      googleSub: r[5]?.toString(),
    );
  }

  UserDto _mapPublicUserRow(ResultRow r) {
    return UserDto(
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
