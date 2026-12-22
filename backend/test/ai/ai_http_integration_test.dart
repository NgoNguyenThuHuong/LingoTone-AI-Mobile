import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingotone_backend/config/db_config.dart';
import 'package:lingotone_backend/config/server_config.dart';
import 'package:lingotone_backend/core/database/migration_runner.dart';
import 'package:lingotone_backend/core/database/pg_connection.dart';
import 'package:lingotone_backend/core/middleware/rate_limit_middleware.dart';
import 'package:lingotone_backend/core/security/jwt_service.dart';
import 'package:lingotone_backend/core/security/password_hasher.dart';
import 'package:lingotone_backend/modules/ai/ai_handler.dart';
import 'package:lingotone_backend/modules/ai/ai_repository.dart';
import 'package:lingotone_backend/modules/ai/ai_service.dart';
import 'package:lingotone_backend/modules/ai/gemini_service.dart';
import 'package:lingotone_backend/modules/auth/auth_handler.dart';
import 'package:lingotone_backend/modules/auth/auth_repository.dart';
import 'package:lingotone_backend/modules/auth/auth_service.dart';
import 'package:lingotone_backend/modules/auth/google_token_verifier.dart';
import 'package:lingotone_backend/router/app_router.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';

http.Response _geminiOkResponse(Map<String, dynamic> payload) =>
    http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': jsonEncode(payload)},
                ],
              },
            },
          ],
        }),
      ),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  final runLive = Platform.environment['RUN_PG_TESTS'] == 'true';

  group(
    'AI Tutor HTTP & PostgreSQL Integration (lingotone_test)',
    skip: runLive
        ? false
        : 'Requires running PostgreSQL instance (set RUN_PG_TESTS=true)',
    () {
      late PgConnectionManager db;
      late HttpServer server;
      late Uri baseUri;
      var failNextGeminiCall = false;

      setUpAll(() async {
        final dbConfig = DbConfig.fromEnvironment(envFilePath: '.env');
        dbConfig.assertSafeForAutomatedTests();
        db = PgConnectionManager(dbConfig);
        await MigrationRunner(db).applyAll('../database/migrations');
        await db.pool.execute(
          "DELETE FROM users WHERE email LIKE 'ai_test_%@ai-suite.test'",
        );
        await db.pool.execute(
          "DELETE FROM roleplay_scenarios WHERE title LIKE '[AI_TEST]%'",
        );

        const cfg = ServerConfig(
          host: '127.0.0.1',
          port: 0,
          environment: 'test',
          jwtSecret: 'ai_integration_test_jwt_secret_at_least_32_chars!',
          jwtIssuer: 'lingotone-api',
          jwtAudience: 'lingotone-mobile',
          accessTokenTtl: Duration(minutes: 15),
          refreshTokenTtl: Duration(days: 7),
          corsAllowedOrigins: ['http://localhost:3000'],
          rateLimitMaxRequests: 200,
          rateLimitWindow: Duration(seconds: 60),
          maxBodyBytes: 65536,
          geminiApiKey: 'mock-gemini-key',
          aiRateLimitMaxRequests: 200,
          aiRateLimitWindow: Duration(seconds: 60),
        );

        final mockGeminiClient = MockClient((request) async {
          if (failNextGeminiCall) {
            return http.Response('Service Unavailable', 503);
          }

          final bodyStr = request.body;
          if (bodyStr.contains('Kịch bản:')) {
            return _geminiOkResponse({
              'replyHanzi': '你好！欢迎光临，请问你想喝点什么？',
              'replyPinyin':
                  'Nǐ hǎo! Huānyíng guānglín, qǐngwèn nǐ xiǎng hē diǎn shénme?',
              'replyVietnamese':
                  'Xin chào! Chào mừng quý khách, bạn muốn uống gì?',
              'correction': null,
              'suggestion': '我要一杯冰美式咖啡。',
              'isCompleted': false,
            });
          }
          if (bodyStr.contains('Bài viết tiếng Trung')) {
            return _geminiOkResponse({
              'overallScore': 86,
              'scores': {
                'grammar': 85,
                'vocabulary': 84,
                'coherence': 88,
                'naturalness': 87,
              },
              'correctedText': '我每天早上都练习说中文。',
              'errors': [
                {
                  'original': '天天早上',
                  'correction': '每天早上',
                  'explanation': '每天早上 tự nhiên hơn trong văn viết.',
                },
              ],
              'upgradedVocabulary': [
                {
                  'word': '坚持',
                  'pinyin': 'jiānchí',
                  'meaning': 'kiên trì',
                  'usage': '我坚持每天练习中文。',
                },
              ],
              'feedback': 'Bài viết rõ ràng, đúng trọng tâm.',
            });
          }
          if (bodyStr.contains('Câu cần kiểm tra ngữ pháp:')) {
            return _geminiOkResponse({
              'isCorrect': false,
              'originalText': '我昨天去商店买东西了。',
              'correctedSentence': '我昨天去商店买了东西。',
              'explanation': 'Nên đặt 了 ngay sau động từ 买.',
              'issues': [
                {
                  'segment': '买东西了',
                  'corrected': '买了东西',
                  'rule': 'Vị trí của 了',
                  'explanation':
                      'Diễn tả hành động đã hoàn thành trong quá khứ.',
                },
              ],
            });
          }
          if (bodyStr.contains('Đoạn viết / mẫu diễn đạt')) {
            return _geminiOkResponse({
              'estimatedLevel': 3,
              'confidence': 0.85,
              'strengths': ['Cấu trúc câu cơ bản chắc chắn'],
              'weaknesses': ['Cần mở rộng từ nối phức tạp hơn'],
              'nextSteps': ['Luyện đọc đoạn văn ngắn HSK 3-4'],
              'summary': 'Trình độ tương đương HSK 3 vững.',
            });
          }
          if (bodyStr.contains('câu chuyện ghi nhớ cho chữ Hán')) {
            return _geminiOkResponse({
              'hanzi': '明',
              'pinyin': 'míng',
              'meaning': 'sáng, rõ ràng',
              'components': [
                {'radical': '日', 'meaning': 'mặt trời'},
                {'radical': '月', 'meaning': 'mặt trăng'},
              ],
              'story': 'Mặt trời và mặt trăng cùng tỏa sáng tạo nên chữ Minh.',
              'memoryTip': 'Nhật + Nguyệt = Minh (sáng).',
            });
          }
          return _geminiOkResponse({
            'targetRole': 'Biên phiên dịch thương mại',
            'currentHskLevel': 2,
            'targetHskLevel': 5,
            'summary': 'Lộ trình 6 tháng nâng cao tiếng Trung thương mại.',
            'milestones': [
              {
                'phase': 'Giai đoạn 1: Nền tảng HSK 3-4',
                'durationWeeks': 12,
                'focus': 'Từ vựng văn phòng và giao tiếp email',
                'topics': ['Đặt lịch họp', 'Báo cáo tiến độ'],
                'keyVocabulary': ['合同 (hétong - hợp đồng)'],
              },
            ],
          });
        });

        final jwt = JwtService(cfg);
        final authService = AuthService(
          repository: AuthRepository(db),
          passwordHasher: PasswordHasher(memoryKiB: 1024, iterations: 1),
          jwtService: jwt,
          googleVerifier: JwksGoogleTokenVerifier(expectedClientId: ''),
          config: cfg,
        );
        final aiHandler = AiHandler(
          AiService(
            geminiService: GeminiService(
              apiKey: cfg.geminiApiKey,
              model: cfg.geminiModel,
              httpClient: mockGeminiClient,
              delayFn: (_) async {},
            ),
            repository: AiRepository(db),
          ),
          cfg,
        );

        final app = buildAppHandler(
          config: cfg,
          db: db,
          jwtService: jwt,
          authHandler: AuthHandler(authService, cfg),
          aiHandler: aiHandler,
          rateLimiter: InMemoryRateLimiter(
            maxRequests: 200,
            window: const Duration(seconds: 60),
          ),
          aiRateLimiter: InMemoryRateLimiter(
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
          "DELETE FROM users WHERE email LIKE 'ai_test_%@ai-suite.test'",
        );
        await db.pool.execute(
          "DELETE FROM roleplay_scenarios WHERE title LIKE '[AI_TEST]%'",
        );
        await server.close(force: true);
        await db.close();
      });

      Future<({String userId, String token})> registerUser(String tag) async {
        final email =
            'ai_test_${tag}_${DateTime.now().microsecondsSinceEpoch}@ai-suite.test';
        final resp = await http.post(
          baseUri.resolve('/api/v1/auth/register'),
          headers: {'content-type': 'application/json'},
          body: jsonEncode({
            'email': email,
            'password': 'Password123!',
            'displayName': 'AI Learner $tag',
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

      test(
        'all 8 /api/v1/ai/* endpoints reject missing JWT with 401',
        () async {
          final getRes = await http.get(
            baseUri.resolve('/api/v1/ai/roleplay/scenarios'),
          );
          expect(getRes.statusCode, 401);

          for (final path in [
            '/api/v1/ai/roleplay/chat',
            '/api/v1/ai/roleplay/complete',
            '/api/v1/ai/writing/evaluate',
            '/api/v1/ai/grammar/check',
            '/api/v1/ai/hsk/estimate',
            '/api/v1/ai/hanzi/story',
            '/api/v1/ai/career/roadmap',
          ]) {
            final resp = await http.post(
              baseUri.resolve(path),
              headers: {'content-type': 'application/json'},
              body: '{}',
            );
            expect(resp.statusCode, 401, reason: 'Expected 401 for $path');
          }
        },
      );

      test('roleplay scenarios returns defaults when DB empty and DB rows when seeded', () async {
        final user = await registerUser('scenarios');
        await db.pool.execute('DELETE FROM roleplay_scenarios');

        final fallbackRes = await http.get(
          baseUri.resolve('/api/v1/ai/roleplay/scenarios?hskLevel=1'),
          headers: authHeaders(user.token),
        );
        expect(fallbackRes.statusCode, 200);
        final fallbackJson =
            jsonDecode(fallbackRes.body) as Map<String, dynamic>;
        expect(fallbackJson['success'], isTrue);
        expect(fallbackJson['isFallback'], isTrue);
        expect((fallbackJson['data'] as List).length, 1);

        final inserted = await db.pool.execute(
          Sql.named('''
              INSERT INTO roleplay_scenarios (title, description, hsk_level, context, expected_dialogue)
              VALUES (@title, @desc, 2, @ctx, @dlg)
              RETURNING id
            '''),
          parameters: {
            'title': '[AI_TEST] Đặt phòng khách sạn',
            'desc': 'Luyện hội thoại nhận phòng',
            'ctx': 'Bạn là lễ tân khách sạn.',
            'dlg': '请问您有预订吗？',
          },
        );
        final scenarioId = inserted.first[0] as int;

        final dbRes = await http.get(
          baseUri.resolve('/api/v1/ai/roleplay/scenarios?hskLevel=2'),
          headers: authHeaders(user.token),
        );
        expect(dbRes.statusCode, 200);
        final dbJson = jsonDecode(dbRes.body) as Map<String, dynamic>;
        expect(dbJson['isFallback'], isFalse);
        final items = dbJson['data'] as List<dynamic>;
        expect(
          items.any((e) => (e as Map<String, dynamic>)['id'] == scenarioId),
          isTrue,
        );
      });

      test(
        'roleplay/complete persists real XP & level in PostgreSQL users table',
        () async {
          final user = await registerUser('xp');
          final scenariosRes = await http.get(
            baseUri.resolve('/api/v1/ai/roleplay/scenarios'),
            headers: authHeaders(user.token),
          );
          final firstScenarioId =
              ((jsonDecode(scenariosRes.body)['data'] as List).first
                      as Map<String, dynamic>)['id']
                  as int;

          final completeRes = await http.post(
            baseUri.resolve('/api/v1/ai/roleplay/complete'),
            headers: authHeaders(user.token),
            body: jsonEncode({
              'scenarioId': firstScenarioId,
              'turnsCompleted': 4,
            }),
          );
          expect(completeRes.statusCode, 200);
          final completeJson =
              jsonDecode(completeRes.body) as Map<String, dynamic>;
          expect(completeJson['isFallback'], isFalse);
          expect(completeJson['data']['xpEarned'], 40);
          expect(completeJson['data']['totalXp'], 40);
          expect(completeJson['data']['level'], 1);

          // Verify real persistence via PostgreSQL and /api/v1/profile.
          final profileRes = await http.get(
            baseUri.resolve('/api/v1/profile'),
            headers: authHeaders(user.token),
          );
          expect(profileRes.statusCode, 200);
          final profileData =
              jsonDecode(profileRes.body)['data'] as Map<String, dynamic>;
          expect(profileData['xp'], 40);

          // Immediate duplicate submit is blocked by cooldown (429).
          final spamRes = await http.post(
            baseUri.resolve('/api/v1/ai/roleplay/complete'),
            headers: authHeaders(user.token),
            body: jsonEncode({
              'scenarioId': firstScenarioId,
              'turnsCompleted': 2,
            }),
          );
          expect(spamRes.statusCode, 429);
        },
      );

      test('all 6 Gemini-backed endpoints return structured JSON (live & fallback)', () async {
        final user = await registerUser('tools');
        final scenariosRes = await http.get(
          baseUri.resolve('/api/v1/ai/roleplay/scenarios'),
          headers: authHeaders(user.token),
        );
        final scenarioId =
            ((jsonDecode(scenariosRes.body)['data'] as List).first
                    as Map<String, dynamic>)['id']
                as int;

        failNextGeminiCall = false;

        final chatRes = await http.post(
          baseUri.resolve('/api/v1/ai/roleplay/chat'),
          headers: authHeaders(user.token),
          body: jsonEncode({'scenarioId': scenarioId, 'message': '你好'}),
        );
        expect(chatRes.statusCode, 200);
        expect(jsonDecode(chatRes.body)['isFallback'], isFalse);

        final writingRes = await http.post(
          baseUri.resolve('/api/v1/ai/writing/evaluate'),
          headers: authHeaders(user.token),
          body: jsonEncode({'text': '我天天早上都练习说中文。', 'hskLevel': 3}),
        );
        expect(writingRes.statusCode, 200);
        final writingJson = jsonDecode(writingRes.body) as Map<String, dynamic>;
        expect(writingJson['isFallback'], isFalse);
        expect(writingJson['data']['overallScore'], 86);
        expect(writingJson['data']['scores']['grammar'], 85);

        final grammarRes = await http.post(
          baseUri.resolve('/api/v1/ai/grammar/check'),
          headers: authHeaders(user.token),
          body: jsonEncode({'text': '我昨天去商店买东西了。', 'hskLevel': 2}),
        );
        expect(grammarRes.statusCode, 200);
        final grammarJson = jsonDecode(grammarRes.body) as Map<String, dynamic>;
        expect(grammarJson['isFallback'], isFalse);
        expect(grammarJson['data']['correction'], '我昨天去商店买了东西。');
        expect(
          (grammarJson['data'] as Map<String, dynamic>).containsKey(
            'correctedSentence',
          ),
          isFalse,
        );

        final hskRes = await http.post(
          baseUri.resolve('/api/v1/ai/hsk/estimate'),
          headers: authHeaders(user.token),
          body: jsonEncode({'sampleText': '虽然今天下雨，但是我还是去图书馆学习。'}),
        );
        expect(hskRes.statusCode, 200);
        expect(jsonDecode(hskRes.body)['data']['estimatedLevel'], 3);

        final hanziRes = await http.post(
          baseUri.resolve('/api/v1/ai/hanzi/story'),
          headers: authHeaders(user.token),
          body: jsonEncode({'hanzi': '明'}),
        );
        expect(hanziRes.statusCode, 200);
        expect(jsonDecode(hanziRes.body)['data']['pinyin'], 'míng');

        final careerRes = await http.post(
          baseUri.resolve('/api/v1/ai/career/roadmap'),
          headers: authHeaders(user.token),
          body: jsonEncode({
            'targetRole': 'Biên phiên dịch thương mại',
            'currentHskLevel': 2,
          }),
        );
        expect(careerRes.statusCode, 200);
        expect(jsonDecode(careerRes.body)['data']['targetHskLevel'], 5);

        // Now simulate upstream 503 failure on an uncached input -> transparent fallback.
        failNextGeminiCall = true;
        final fallbackGrammar = await http.post(
          baseUri.resolve('/api/v1/ai/grammar/check'),
          headers: authHeaders(user.token),
          body: jsonEncode({'text': '今天天气非常好。', 'hskLevel': 1}),
        );
        expect(fallbackGrammar.statusCode, 200);
        final fbJson = jsonDecode(fallbackGrammar.body) as Map<String, dynamic>;
        expect(fbJson['isFallback'], isTrue);
        expect(fbJson['data']['isCorrect'], isNull);
        expect(fbJson['data']['fallbackReason'], 'UPSTREAM_UNAVAILABLE');
        failNextGeminiCall = false;
      });
    },
  );
}
