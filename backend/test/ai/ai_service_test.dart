import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingotone_backend/core/errors/api_exception.dart';
import 'package:lingotone_backend/modules/ai/ai_cache.dart';
import 'package:lingotone_backend/modules/ai/ai_dtos.dart';
import 'package:lingotone_backend/modules/ai/ai_repository.dart';
import 'package:lingotone_backend/modules/ai/ai_service.dart';
import 'package:lingotone_backend/modules/ai/gemini_service.dart';
import 'package:test/test.dart';

class _FakeRoleplayStore implements AiRoleplayStore {
  final List<RoleplayScenarioDto> scenarios = const [];
  final Map<String, int> userXp = {};

  @override
  Future<bool> hasAnyRoleplayScenarios() async => scenarios.isNotEmpty;

  @override
  Future<List<RoleplayScenarioDto>> listRoleplayScenarios({
    int? hskLevel,
  }) async {
    return scenarios
        .where((s) => hskLevel == null || s.hskLevel == hskLevel)
        .toList();
  }

  @override
  Future<RoleplayScenarioDto?> findRoleplayScenarioById(int scenarioId) async {
    for (final s in scenarios) {
      if (s.id == scenarioId) return s;
    }
    return null;
  }

  @override
  Future<({int totalXp, int level})> awardRoleplayXp({
    required String userId,
    required int xpEarned,
  }) async {
    final total = (userXp[userId] ?? 0) + xpEarned;
    userXp[userId] = total;
    return (totalXp: total, level: (total ~/ 100) + 1);
  }
}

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
  group('AiService & AiResponseCache', () {
    test(
      'normalizes grammar check aliases into canonical "correction" key',
      () async {
        var callCount = 0;
        final client = MockClient((_) async {
          callCount++;
          return _geminiOkResponse({
            'isCorrect': false,
            'originalText': '我昨天去商店买了很多东西了。',
            'correctedSentence': '我昨天去商店买了很多东西。',
            'explanation': 'Không cần thêm 了 ở cuối câu khi đã có 买了.',
            'issues': [
              {
                'original': '买了很多东西了',
                'correctedText': '买了很多东西',
                'rule': 'Trợ từ động thái 了',
                'explanation': 'Tránh lặp 了 không cần thiết.',
              },
            ],
          });
        });

        final service = AiService(
          geminiService: GeminiService(
            apiKey: 'test-key',
            httpClient: client,
            delayFn: (_) async {},
          ),
          repository: _FakeRoleplayStore(),
        );

        final res = await service.checkGrammar(
          userId: 'user-1',
          body: {'text': '我昨天去商店买了很多东西了。', 'hskLevel': 2},
        );

        expect(callCount, 1);
        expect(res.isFallback, isFalse);
        final data = res.data as Map<String, dynamic>;
        expect(data['isCorrect'], isFalse);
        expect(data['correction'], '我昨天去商店买了很多东西。');
        expect(data.containsKey('correctedSentence'), isFalse);
        expect(data.containsKey('correctedText'), isFalse);
        final issues = data['issues'] as List<dynamic>;
        expect((issues.first as Map<String, dynamic>)['correction'], '买了很多东西');
      },
    );

    test(
      'isolates personal AI cache strictly per userId across endpoints',
      () async {
        var callCount = 0;
        final client = MockClient((_) async {
          callCount++;
          return _geminiOkResponse({
            'isCorrect': true,
            'originalText': '我很喜欢学习中文。',
            'correction': '我很喜欢学习中文。',
            'explanation': 'Call #$callCount',
            'issues': const [],
          });
        });

        final service = AiService(
          geminiService: GeminiService(
            apiKey: 'test-key',
            httpClient: client,
            delayFn: (_) async {},
          ),
          repository: _FakeRoleplayStore(),
        );

        final u1First = await service.checkGrammar(
          userId: 'user-a',
          body: {'text': '我很喜欢学习中文。', 'hskLevel': 2},
        );
        final u1Second = await service.checkGrammar(
          userId: 'user-a',
          body: {'text': '我很喜欢学习中文。', 'hskLevel': 2},
        );
        final u2First = await service.checkGrammar(
          userId: 'user-b',
          body: {'text': '我很喜欢学习中文。', 'hskLevel': 2},
        );

        expect(callCount, 2);
        expect((u1First.data as Map)['explanation'], 'Call #1');
        expect((u1Second.data as Map)['explanation'], 'Call #1');
        expect((u2First.data as Map)['explanation'], 'Call #2');
      },
    );

    test('shares non-personal hanzi story cache across users', () async {
      var callCount = 0;
      final client = MockClient((_) async {
        callCount++;
        return _geminiOkResponse({
          'hanzi': '好',
          'pinyin': 'hǎo',
          'meaning': 'tốt, đẹp',
          'components': [
            {'radical': '女', 'meaning': 'người phụ nữ'},
            {'radical': '子', 'meaning': 'đứa con'},
          ],
          'story': 'Người mẹ bên con tạo nên điều tốt đẹp.',
          'memoryTip': 'Nữ + Tử = Hảo.',
        });
      });

      final service = AiService(
        geminiService: GeminiService(
          apiKey: 'test-key',
          httpClient: client,
          delayFn: (_) async {},
        ),
        repository: _FakeRoleplayStore(),
      );

      await service.generateHanziStory(userId: 'user-a', body: {'hanzi': '好'});
      await service.generateHanziStory(userId: 'user-b', body: {'hanzi': '好'});

      expect(callCount, 1);
    });

    test('does not cache fallback responses or roleplay chat turns', () async {
      var callCount = 0;
      final client = MockClient((_) async {
        callCount++;
        if (callCount == 1) {
          return http.Response('invalid json', 200);
        }
        return _geminiOkResponse({
          'replyHanzi': '你好！你想喝什么？',
          'replyPinyin': 'Nǐ hǎo! Nǐ xiǎng hē shénme?',
          'replyVietnamese': 'Xin chào! Bạn muốn uống gì?',
          'correction': null,
          'suggestion': '我要一杯咖啡。',
          'isCompleted': false,
        });
      });

      final service = AiService(
        geminiService: GeminiService(
          apiKey: 'test-key',
          httpClient: client,
          delayFn: (_) async {},
        ),
        repository: _FakeRoleplayStore(),
      );

      final first = await service.roleplayChat(
        userId: 'user-a',
        body: {'scenarioId': 1, 'message': '你好'},
      );
      final second = await service.roleplayChat(
        userId: 'user-a',
        body: {'scenarioId': 1, 'message': '你好'},
      );
      final third = await service.roleplayChat(
        userId: 'user-a',
        body: {'scenarioId': 1, 'message': '你好'},
      );

      expect(first.isFallback, isTrue);
      expect((first.data as Map)['fallbackReason'], 'INVALID_AI_JSON');
      expect(second.isFallback, isFalse);
      expect(third.isFallback, isFalse);
      expect(callCount, 3);
    });

    test(
      'computes roleplay XP server-side (capped at 50) and enforces cooldown',
      () async {
        var now = DateTime.utc(2026, 12, 22, 12, 0, 0);
        final store = _FakeRoleplayStore();
        final service = AiService(
          geminiService: GeminiService(apiKey: ''),
          repository: store,
          roleplayXpCooldown: const Duration(seconds: 10),
          nowProvider: () => now,
        );

        final first = await service.completeRoleplay(
          userId: 'user-1',
          body: {'scenarioId': 1, 'turnsCompleted': 12},
        );
        final firstData = first.data as Map<String, dynamic>;
        expect(first.isFallback, isFalse);
        expect(firstData['xpEarned'], 50);
        expect(firstData['totalXp'], 50);
        expect(firstData['level'], 1);

        // Immediate second call hits cooldown (429).
        await expectLater(
          () => service.completeRoleplay(
            userId: 'user-1',
            body: {'scenarioId': 1, 'turnsCompleted': 3},
          ),
          throwsA(
            isA<ApiException>().having((e) => e.statusCode, 'statusCode', 429),
          ),
        );

        // After cooldown expires, second award succeeds and levels up.
        now = now.add(const Duration(seconds: 15));
        final second = await service.completeRoleplay(
          userId: 'user-1',
          body: {'scenarioId': 1, 'turnsCompleted': 5},
        );
        final secondData = second.data as Map<String, dynamic>;
        expect(secondData['xpEarned'], 50);
        expect(secondData['totalXp'], 100);
        expect(secondData['level'], 2);
      },
    );

    test('validates malformed inputs with 400 ApiException', () async {
      final service = AiService(
        geminiService: GeminiService(apiKey: ''),
        repository: _FakeRoleplayStore(),
      );

      await expectLater(
        () => service.checkGrammar(userId: 'u', body: {'text': '   '}),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'INVALID_TEXT'),
        ),
      );
      await expectLater(
        () => service.completeRoleplay(
          userId: 'u',
          body: {'scenarioId': 1, 'turnsCompleted': 0},
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'INVALID_TURNS_COMPLETED',
          ),
        ),
      );
      await expectLater(
        () => service.generateCareerRoadmap(
          userId: 'u',
          body: {'targetRole': 'Translator', 'currentHskLevel': 9},
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'INVALID_HSK_LEVEL',
          ),
        ),
      );
    });

    test(
      'AiResponseCache expires entries after TTL and enforces maxEntries',
      () {
        var now = DateTime.utc(2026, 12, 22, 12, 0, 0);
        final cache = AiResponseCache(
          ttl: const Duration(minutes: 5),
          maxEntries: 2,
          nowProvider: () => now,
        );

        cache.set('k1', {'v': 1});
        cache.set('k2', {'v': 2});
        expect(cache.get('k1'), {'v': 1}); // touches k1 -> k2 is oldest
        cache.set('k3', {'v': 3}); // evicts k2

        expect(cache.get('k2'), isNull);
        expect(cache.get('k1'), {'v': 1});
        expect(cache.get('k3'), {'v': 3});

        now = now.add(const Duration(minutes: 6));
        expect(cache.get('k1'), isNull);
      },
    );
  });
}
