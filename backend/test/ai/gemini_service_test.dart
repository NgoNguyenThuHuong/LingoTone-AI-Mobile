import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingotone_backend/modules/ai/gemini_service.dart';
import 'package:test/test.dart';

String _geminiEnvelope(String text) => jsonEncode({
  'candidates': [
    {
      'content': {
        'parts': [
          {'text': text},
        ],
      },
    },
  ],
});

void main() {
  group('GeminiService', () {
    test('returns fallback immediately when API key is missing', () async {
      var called = false;
      final client = MockClient((_) async {
        called = true;
        return http.Response('{}', 200);
      });

      final service = GeminiService(apiKey: '   ', httpClient: client);
      final result = await service.generateJson(
        systemPrompt: 'sys',
        userPrompt: 'usr',
      );

      expect(called, isFalse);
      expect(result.isFallback, isTrue);
      expect(result.fallbackReason, 'API_KEY_NOT_CONFIGURED');
      expect(result.data, isNull);
      expect(result.attempts, 0);
    });

    test(
      'sends x-goog-api-key header (never in URL) and parses 200 JSON',
      () async {
        late http.Request captured;
        final client = MockClient((request) async {
          captured = request;
          return http.Response(
            _geminiEnvelope(
              '```json\n{"isCorrect": true, "correction": "你好"}\n```',
            ),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });

        final service = GeminiService(
          apiKey: 'secret-gemini-key-123',
          model: 'gemini-2.5-flash',
          httpClient: client,
          delayFn: (_) async {},
        );

        final result = await service.generateJson(
          systemPrompt: 'sys',
          userPrompt: 'usr',
        );

        expect(result.isFallback, isFalse);
        expect(result.attempts, 1);
        expect(result.data, {'isCorrect': true, 'correction': '你好'});
        expect(captured.headers['x-goog-api-key'], 'secret-gemini-key-123');
        expect(captured.url.query, isEmpty);
        expect(
          captured.url.path,
          '/v1beta/models/gemini-2.5-flash:generateContent',
        );
      },
    );

    test(
      'retries on 429 and succeeds when subsequent attempt returns 200',
      () async {
        var calls = 0;
        final delays = <Duration>[];
        final client = MockClient((_) async {
          calls++;
          if (calls == 1) {
            return http.Response(
              '{"error":"rate limited"}',
              429,
              headers: {'retry-after': '2'},
            );
          }
          return http.Response(_geminiEnvelope('{"ok": true}'), 200);
        });

        final service = GeminiService(
          apiKey: 'test-key',
          maxRetries: 2,
          httpClient: client,
          delayFn: (d) async => delays.add(d),
        );

        final result = await service.generateJson(
          systemPrompt: 'sys',
          userPrompt: 'usr',
        );

        expect(calls, 2);
        expect(delays, [const Duration(seconds: 2)]);
        expect(result.isFallback, isFalse);
        expect(result.attempts, 2);
        expect(result.data, {'ok': true});
      },
    );

    test(
      'retries 503 up to maxRetries then returns transparent fallback',
      () async {
        var calls = 0;
        final delays = <Duration>[];
        final client = MockClient((_) async {
          calls++;
          return http.Response('Service Unavailable', 503);
        });

        final service = GeminiService(
          apiKey: 'test-key',
          maxRetries: 2,
          httpClient: client,
          delayFn: (d) async => delays.add(d),
        );

        final result = await service.generateJson(
          systemPrompt: 'sys',
          userPrompt: 'usr',
        );

        expect(calls, 3);
        expect(delays, [
          const Duration(milliseconds: 500),
          const Duration(milliseconds: 1000),
        ]);
        expect(result.isFallback, isTrue);
        expect(result.fallbackReason, 'UPSTREAM_UNAVAILABLE');
        expect(result.attempts, 3);
      },
    );

    test('retries timeouts then returns UPSTREAM_TIMEOUT fallback', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        await Future<void>.delayed(const Duration(milliseconds: 150));
        return http.Response(_geminiEnvelope('{"ok": true}'), 200);
      });

      final service = GeminiService(
        apiKey: 'test-key',
        timeout: const Duration(milliseconds: 20),
        maxRetries: 1,
        httpClient: client,
        delayFn: (_) async {},
      );

      final result = await service.generateJson(
        systemPrompt: 'sys',
        userPrompt: 'usr',
      );

      expect(calls, 2);
      expect(result.isFallback, isTrue);
      expect(result.fallbackReason, 'UPSTREAM_TIMEOUT');
    });

    test(
      'returns INVALID_AI_JSON fallback when model returns invalid JSON',
      () async {
        var calls = 0;
        final client = MockClient((_) async {
          calls++;
          return http.Response(_geminiEnvelope('This is not valid JSON'), 200);
        });

        final service = GeminiService(
          apiKey: 'test-key',
          httpClient: client,
          delayFn: (_) async {},
        );

        final result = await service.generateJson(
          systemPrompt: 'sys',
          userPrompt: 'usr',
        );

        expect(calls, 1);
        expect(result.isFallback, isTrue);
        expect(result.fallbackReason, 'INVALID_AI_JSON');
        expect(result.data, isNull);
      },
    );

    test('does not retry non-transient 400 error', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response('{"error":"bad request"}', 400);
      });

      final service = GeminiService(
        apiKey: 'test-key',
        maxRetries: 2,
        httpClient: client,
        delayFn: (_) async {},
      );

      final result = await service.generateJson(
        systemPrompt: 'sys',
        userPrompt: 'usr',
      );

      expect(calls, 1);
      expect(result.isFallback, isTrue);
      expect(result.fallbackReason, 'UPSTREAM_HTTP_400');
    });
  });
}
