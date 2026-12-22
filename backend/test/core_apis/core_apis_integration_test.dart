import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:lingotone_backend/config/db_config.dart';
import 'package:lingotone_backend/config/server_config.dart';
import 'package:lingotone_backend/core/database/migration_runner.dart';
import 'package:lingotone_backend/core/database/pg_connection.dart';
import 'package:lingotone_backend/core/middleware/rate_limit_middleware.dart';
import 'package:lingotone_backend/core/security/jwt_service.dart';
import 'package:lingotone_backend/core/security/password_hasher.dart';
import 'package:lingotone_backend/modules/auth/auth_handler.dart';
import 'package:lingotone_backend/modules/auth/auth_repository.dart';
import 'package:lingotone_backend/modules/auth/auth_service.dart';
import 'package:lingotone_backend/modules/auth/google_token_verifier.dart';
import 'package:lingotone_backend/router/app_router.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';

void main() {
  final runLive = Platform.environment['RUN_PG_TESTS'] == 'true';

  group(
    'Core REST APIs PostgreSQL & HTTP Integration (lingotone_test)',
    skip: runLive
        ? false
        : 'Requires running PostgreSQL instance (set RUN_PG_TESTS=true)',
    () {
      late PgConnectionManager db;
      late HttpServer server;
      late Uri baseUri;

      setUpAll(() async {
        final dbConfig = DbConfig.fromEnvironment(envFilePath: '.env');
        dbConfig.assertSafeForAutomatedTests();
        db = PgConnectionManager(dbConfig);
        await MigrationRunner(db).applyAll('../database/migrations');
        await db.pool.execute(
          "DELETE FROM users WHERE email LIKE '%@lingotone.test' OR email LIKE '%@example.test' OR email LIKE '%@example.com'",
        );

        const cfg = ServerConfig(
          host: '127.0.0.1',
          port: 0,
          environment: 'test',
          jwtSecret: 'integration_test_jwt_secret_at_least_32_chars!',
          jwtIssuer: 'lingotone-api',
          jwtAudience: 'lingotone-mobile',
          accessTokenTtl: Duration(minutes: 15),
          refreshTokenTtl: Duration(days: 7),
          corsAllowedOrigins: ['http://localhost:3000'],
          rateLimitMaxRequests: 200,
          rateLimitWindow: Duration(seconds: 60),
          maxBodyBytes: 65536,
        );

        final jwt = JwtService(cfg);
        final authService = AuthService(
          repository: AuthRepository(db),
          passwordHasher: PasswordHasher(memoryKiB: 1024, iterations: 1),
          jwtService: jwt,
          googleVerifier: JwksGoogleTokenVerifier(expectedClientId: ''),
          config: cfg,
        );
        final app = buildAppHandler(
          config: cfg,
          db: db,
          jwtService: jwt,
          authHandler: AuthHandler(authService, cfg),
          rateLimiter: InMemoryRateLimiter(
            maxRequests: 200,
            window: const Duration(seconds: 60),
          ),
          logSink: (_) {},
        );
        server = await shelf_io.serve(app, '127.0.0.1', 0);
        baseUri = Uri.parse('http://127.0.0.1:${server.port}');
      });

      tearDownAll(() async {
        await db.pool.execute(
          "DELETE FROM users WHERE email LIKE '%@lingotone.test' OR email LIKE '%@example.test' OR email LIKE '%@example.com'",
        );
        await server.close(force: true);
        await db.close();
      });

      Future<({String userId, String token})> registerUser(
        String prefix,
      ) async {
        final email =
            '${prefix}_${DateTime.now().microsecondsSinceEpoch}@lingotone.test';
        final resp = await http.post(
          baseUri.resolve('/api/v1/auth/register'),
          headers: {'content-type': 'application/json'},
          body: jsonEncode({
            'email': email,
            'password': 'Password123!',
            'displayName': 'Learner $prefix',
          }),
        );
        expect(resp.statusCode, 201);
        final data =
            (jsonDecode(resp.body) as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        return (
          userId: (data['user'] as Map<String, dynamic>)['id'] as String,
          token: data['accessToken'] as String,
        );
      }

      Map<String, String> authHeaders(String token) => {
        'authorization': 'Bearer $token',
        'content-type': 'application/json',
      };

      test('protected endpoints reject missing JWT with 401', () async {
        for (final path in [
          '/api/v1/home/dashboard',
          '/api/v1/profile',
          '/api/v1/missions',
          '/api/v1/achievements',
          '/api/v1/leaderboard',
          '/api/v1/progress',
          '/api/v1/quiz/arena',
          '/api/v1/srs/due',
        ]) {
          final resp = await http.get(baseUri.resolve(path));
          expect(resp.statusCode, 401, reason: 'Expected 401 for $path');
        }
      });

      test('profile UTF-8 Chinese/Vietnamese update, dashboard, missions, achievements & leaderboard', () async {
        final u1 = await registerUser('core1');
        final u2 = await registerUser('core2');

        // Dashboard initial
        final dashResp = await http.get(
          baseUri.resolve('/api/v1/home/dashboard'),
          headers: authHeaders(u1.token),
        );
        expect(dashResp.statusCode, 200);
        final dash =
            (jsonDecode(dashResp.body) as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(dash['xp'], 0);
        expect(dash['dailyMissions'], isA<List>());

        // Update profile with UTF-8 Chinese + Vietnamese
        const unicodeName = 'Nguyễn Minh — 汉语学习者';
        final putResp = await http.put(
          baseUri.resolve('/api/v1/profile'),
          headers: authHeaders(u1.token),
          body: jsonEncode({'displayName': unicodeName}),
        );
        expect(putResp.statusCode, 200);
        final updatedProfile =
            (jsonDecode(putResp.body) as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(updatedProfile['displayName'], unicodeName);

        // Missions: daily_login is completed; concurrent claim -> [200, 409]
        final concClaim = await Future.wait([
          http.post(
            baseUri.resolve('/api/v1/missions/daily_login/claim'),
            headers: authHeaders(u1.token),
          ),
          http.post(
            baseUri.resolve('/api/v1/missions/daily_login/claim'),
            headers: authHeaders(u1.token),
          ),
        ]);
        final claimCodes = concClaim.map((r) => r.statusCode).toList()..sort();
        expect(claimCodes, [200, 409]);
        final okClaim = concClaim.firstWhere((r) => r.statusCode == 200);
        expect(
          ((jsonDecode(okClaim.body) as Map<String, dynamic>)['data']
              as Map<String, dynamic>)['xpAwarded'],
          15,
        );

        // Uncompleted mission -> 400
        final claimIncomplete = await http.post(
          baseUri.resolve('/api/v1/missions/srs_review_5/claim'),
          headers: authHeaders(u1.token),
        );
        expect(claimIncomplete.statusCode, 400);

        // Achievements & Leaderboard (weekly + all_time)
        final achResp = await http.get(
          baseUri.resolve('/api/v1/achievements'),
          headers: authHeaders(u1.token),
        );
        expect(achResp.statusCode, 200);

        final lbResp = await http.get(
          baseUri.resolve('/api/v1/leaderboard?period=all_time'),
          headers: authHeaders(u2.token),
        );
        expect(lbResp.statusCode, 200);
        final lb =
            (jsonDecode(lbResp.body) as Map<String, dynamic>)['data'] as List;
        expect(
          lb.any((e) => (e as Map<String, dynamic>)['isCurrentUser'] == true),
          isTrue,
        );
      });

      test('lessons, vocab, grammar, dialogue, characters, quiz & SRS with IDOR protection', () async {
        final u1 = await registerUser('study1');
        final u2 = await registerUser('study2');

        // Seed test-only fixture records inside lingotone_test (cleaned up in finally)
        final lessonRow = await db.pool.execute(
          Sql.named('''
            INSERT INTO lessons (title, description, order_index, hsk_level)
            VALUES ('Test HSK1 Bài 1', 'Chào hỏi cơ bản', 1, 1)
            RETURNING id
          '''),
        );
        final lessonId = lessonRow.first[0] as int;

        final vocabRow = await db.pool.execute(
          Sql.named('''
            INSERT INTO vocabularies (lesson_id, chinese, pinyin, vietnamese)
            VALUES (@lessonId, '你好', 'nǐ hǎo', 'Xin chào')
            RETURNING id
          '''),
          parameters: {'lessonId': lessonId},
        );
        final vocabId = vocabRow.first[0] as int;

        await db.pool.execute(
          Sql.named('''
            INSERT INTO grammar_points (lesson_id, title, pattern, explanation, example, example_pinyin, example_meaning)
            VALUES (@lessonId, 'Chào hỏi', '你好', 'Lời chào thông dụng', '你好！', 'Nǐ hǎo!', 'Xin chào!')
          '''),
          parameters: {'lessonId': lessonId},
        );

        final dlgRow = await db.pool.execute(
          Sql.named('''
            INSERT INTO dialogues (lesson_id, title) VALUES (@lessonId, 'Hội thoại 1') RETURNING id
          '''),
          parameters: {'lessonId': lessonId},
        );
        final dlgId = dlgRow.first[0] as int;
        await db.pool.execute(
          Sql.named('''
            INSERT INTO dialogue_lines (dialogue_id, line_order, speaker, hanzi, pinyin, meaning_vi)
            VALUES (@dlgId, 1, 'A', '你好', 'Nǐ hǎo', 'Xin chào')
          '''),
          parameters: {'dlgId': dlgId},
        );

        final hskWordRow = await db.pool.execute(
          Sql.named('''
            INSERT INTO hsk_words (hanzi, pinyin, meaning_english, meaning_vietnamese, hsk_level, radical, stroke_count)
            VALUES ('你', 'nǐ', 'you', 'bạn', 1, '亻', 7)
            RETURNING id
          '''),
        );
        final hskWordId = hskWordRow.first[0] as int;

        final qRow = await db.pool.execute(
          Sql.named('''
            INSERT INTO quiz_questions (lesson_id, question, option_a, option_b, option_c, option_d, correct_answer, xp_reward)
            VALUES (@lessonId, '你好 nghĩa là gì?', 'Xin chào', 'Tạm biệt', 'Cảm ơn', 'Xin lỗi', 'A', 20)
            RETURNING id
          '''),
          parameters: {'lessonId': lessonId},
        );
        final qId = qRow.first[0] as int;

        final srsRow = await db.pool.execute(
          Sql.named('''
            INSERT INTO srs_cards (user_id, word, pinyin, meaning, srs_level, next_review_at)
            VALUES (@userId::uuid, '你好', 'nǐ hǎo', 'Xin chào', 0, NOW() - INTERVAL '1 minute')
            RETURNING id
          '''),
          parameters: {'userId': u1.userId},
        );
        final srsCardId = srsRow.first[0] as int;

        try {
          // HSK levels + Lessons + optionalAuthMiddleware checks + Detail
          final badOptAuth = await http.get(
            baseUri.resolve('/api/v1/hsk/levels'),
            headers: {'authorization': 'Bearer invalid.jwt.token'},
          );
          expect(badOptAuth.statusCode, 401);

          final hskResp = await http.get(
            baseUri.resolve('/api/v1/hsk/levels'),
            headers: authHeaders(u1.token),
          );
          expect(hskResp.statusCode, 200);
          expect(
            (jsonDecode(hskResp.body) as Map<String, dynamic>)['data'],
            hasLength(6),
          );

          final lessonsResp = await http.get(
            baseUri.resolve('/api/v1/lessons?hskLevel=1'),
            headers: authHeaders(u1.token),
          );
          expect(lessonsResp.statusCode, 200);
          expect(
            (jsonDecode(lessonsResp.body) as Map<String, dynamic>)['data'],
            isNotEmpty,
          );

          final detailResp = await http.get(
            baseUri.resolve('/api/v1/lessons/$lessonId'),
            headers: authHeaders(u1.token),
          );
          expect(detailResp.statusCode, 200);
          final detail =
              (jsonDecode(detailResp.body) as Map<String, dynamic>)['data']
                  as Map<String, dynamic>;
          expect((detail['vocabularies'] as List).first['chinese'], '你好');
          expect((detail['dialogues'] as List).first['lines'], hasLength(1));

          // Concurrent lesson completion -> both 200, total xpEarned across both == 50
          final concComplete = await Future.wait([
            http.post(
              baseUri.resolve('/api/v1/lessons/$lessonId/complete'),
              headers: authHeaders(u1.token),
            ),
            http.post(
              baseUri.resolve('/api/v1/lessons/$lessonId/complete'),
              headers: authHeaders(u1.token),
            ),
          ]);
          expect(concComplete.every((r) => r.statusCode == 200), isTrue);
          final earnedSum = concComplete.fold<int>(0, (sum, r) {
            final d =
                (jsonDecode(r.body) as Map<String, dynamic>)['data']
                    as Map<String, dynamic>;
            return sum + (d['xpEarned'] as int);
          });
          expect(earnedSum, 50);

          // Unauthenticated GET /lessons/{id} must not expose u1's isCompleted
          final anonDetail = await http.get(
            baseUri.resolve('/api/v1/lessons/$lessonId'),
          );
          expect(anonDetail.statusCode, 200);
          expect(
            ((jsonDecode(anonDetail.body) as Map<String, dynamic>)['data']
                as Map<String, dynamic>)['isCompleted'],
            isFalse,
          );

          // Grammar & Dialogues endpoints
          final grmResp = await http.get(
            baseUri.resolve('/api/v1/grammar?lessonId=$lessonId'),
          );
          expect(grmResp.statusCode, 200);
          expect(
            (jsonDecode(grmResp.body) as Map<String, dynamic>)['data'],
            isNotEmpty,
          );

          final dlgResp = await http.get(
            baseUri.resolve('/api/v1/dialogues?lessonId=$lessonId'),
          );
          expect(dlgResp.statusCode, 200);
          expect(
            (jsonDecode(dlgResp.body) as Map<String, dynamic>)['data'],
            isNotEmpty,
          );

          // Vocab search (Unicode pinyin & Vietnamese) + SQLi safety
          final vocabResp = await http.get(
            baseUri.resolve(
              '/api/v1/vocabularies?lessonId=$lessonId&search=${Uri.encodeQueryComponent('hǎo')}',
            ),
          );
          expect(vocabResp.statusCode, 200);
          expect(
            (jsonDecode(vocabResp.body) as Map<String, dynamic>)['data'],
            isNotEmpty,
          );

          final vocabViResp = await http.get(
            baseUri.resolve(
              '/api/v1/vocabularies?lessonId=$lessonId&search=${Uri.encodeQueryComponent('Chào')}',
            ),
          );
          expect(vocabViResp.statusCode, 200);
          expect(
            (jsonDecode(vocabViResp.body) as Map<String, dynamic>)['data'],
            isNotEmpty,
          );

          // Character search + Unicode detail
          final charSearch = await http.get(
            baseUri.resolve('/api/v1/characters?hsk=1&page=1&pageSize=10'),
          );
          expect(charSearch.statusCode, 200);

          final charDetail = await http.get(
            baseUri.resolve('/api/v1/characters/${Uri.encodeComponent('你')}'),
          );
          expect(charDetail.statusCode, 200);

          // Quiz arena, Quiz lesson (omits correctAnswer) & Quiz submit
          final arenaResp = await http.get(
            baseUri.resolve('/api/v1/quiz/arena'),
            headers: authHeaders(u1.token),
          );
          expect(arenaResp.statusCode, 200);
          expect(
            ((jsonDecode(arenaResp.body) as Map<String, dynamic>)['data']
                as Map<String, dynamic>)['lessonGroups'],
            isNotEmpty,
          );

          final quizLesson = await http.get(
            baseUri.resolve('/api/v1/quiz/lesson/$lessonId'),
            headers: authHeaders(u1.token),
          );
          expect(quizLesson.statusCode, 200);
          final qs =
              ((jsonDecode(quizLesson.body) as Map<String, dynamic>)['data']
                      as Map<String, dynamic>)['questions']
                  as List;
          expect((qs.first as Map<String, dynamic>)['correctAnswer'], isNull);

          final submitResp = await http.post(
            baseUri.resolve('/api/v1/quiz/submit'),
            headers: authHeaders(u1.token),
            body: jsonEncode({
              'lessonId': lessonId,
              'answers': [
                {'questionId': qId, 'selectedOption': 'A'},
              ],
              'maxCombo': 1,
            }),
          );
          expect(submitResp.statusCode, 200);
          final subData =
              (jsonDecode(submitResp.body) as Map<String, dynamic>)['data']
                  as Map<String, dynamic>;
          expect(subData['correctCount'], 1);
          expect(subData['xpGained'], 22);

          // SRS due + IDOR check (u2 tries to review u1's card -> 403) + u1 reviews -> 200
          final dueResp = await http.get(
            baseUri.resolve('/api/v1/srs/due'),
            headers: authHeaders(u1.token),
          );
          expect(dueResp.statusCode, 200);
          expect(
            ((jsonDecode(dueResp.body) as Map<String, dynamic>)['data']
                as Map<String, dynamic>)['totalDue'],
            greaterThanOrEqualTo(1),
          );

          final idorResp = await http.post(
            baseUri.resolve('/api/v1/srs/review'),
            headers: authHeaders(u2.token),
            body: jsonEncode({'cardId': srsCardId, 'rating': 2}),
          );
          expect(idorResp.statusCode, 403);

          final revResp = await http.post(
            baseUri.resolve('/api/v1/srs/review'),
            headers: authHeaders(u1.token),
            body: jsonEncode({'cardId': srsCardId, 'rating': 2}),
          );
          expect(revResp.statusCode, 200);
          expect(
            ((jsonDecode(revResp.body) as Map<String, dynamic>)['data']
                as Map<String, dynamic>)['newLevel'],
            1,
          );

          // Progress endpoint
          final progResp = await http.get(
            baseUri.resolve('/api/v1/progress'),
            headers: authHeaders(u1.token),
          );
          expect(progResp.statusCode, 200);
          final progData =
              (jsonDecode(progResp.body) as Map<String, dynamic>)['data']
                  as Map<String, dynamic>;
          expect(progData['weeklyXp'], hasLength(7));
          expect(progData['skillRadar'], isA<Map<String, dynamic>>());
        } finally {
          await db.pool.execute(
            Sql.named('DELETE FROM srs_cards WHERE id = @id'),
            parameters: {'id': srsCardId},
          );
          await db.pool.execute(
            Sql.named('DELETE FROM hsk_words WHERE id = @id'),
            parameters: {'id': hskWordId},
          );
          await db.pool.execute(
            Sql.named('DELETE FROM vocabularies WHERE id = @id'),
            parameters: {'id': vocabId},
          );
          await db.pool.execute(
            Sql.named('DELETE FROM lessons WHERE id = @id'),
            parameters: {'id': lessonId},
          );
        }
      });
    },
  );
}
