import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Structured result returned by [GeminiService.generateJson].
class GeminiJsonResult {
  const GeminiJsonResult._({
    required this.data,
    required this.isFallback,
    required this.fallbackReason,
    required this.attempts,
  });

  factory GeminiJsonResult.success(
    Map<String, dynamic> data, {
    int attempts = 1,
  }) => GeminiJsonResult._(
    data: data,
    isFallback: false,
    fallbackReason: null,
    attempts: attempts,
  );

  factory GeminiJsonResult.fallback(String reason, {int attempts = 0}) =>
      GeminiJsonResult._(
        data: null,
        isFallback: true,
        fallbackReason: reason,
        attempts: attempts,
      );

  final Map<String, dynamic>? data;
  final bool isFallback;
  final String? fallbackReason;
  final int attempts;
}

/// Pure Dart HTTP client for Google Gemini REST API (`generateContent`).
///
/// Security & reliability guarantees:
/// - Sends `GEMINI_API_KEY` only via `x-goog-api-key` HTTP header (never in URL).
/// - Enforces a per-request timeout (default 15 seconds).
/// - Retries transient `429` / `503` / timeout / network errors with backoff.
/// - Never fakes success when the key is missing or the upstream JSON is invalid.
class GeminiService {
  GeminiService({
    required String apiKey,
    String model = 'gemini-3.5-flash-lite',
    String baseUrl = 'https://generativelanguage.googleapis.com',
    this.timeout = const Duration(seconds: 15),
    int maxRetries = 2,
    http.Client? httpClient,
    Future<void> Function(Duration duration)? delayFn,
  }) : _apiKey = apiKey.trim(),
       _model = model.trim().isEmpty ? 'gemini-3.5-flash-lite' : model.trim(),
       _baseUrl = _stripTrailingSlash(
         baseUrl.trim().isEmpty
             ? 'https://generativelanguage.googleapis.com'
             : baseUrl.trim(),
       ),
       _maxRetries = maxRetries < 0 ? 0 : maxRetries,
       _client = httpClient ?? http.Client(),
       _ownsClient = httpClient == null,
       _delay = delayFn ?? Future<void>.delayed;

  final String _apiKey;
  final String _model;
  final String _baseUrl;
  final Duration timeout;
  final int _maxRetries;
  final http.Client _client;
  final bool _ownsClient;
  final Future<void> Function(Duration duration) _delay;

  bool get isConfigured => _apiKey.isNotEmpty;

  String get model => _model;

  Future<GeminiJsonResult> generateJson({
    required String systemPrompt,
    required String userPrompt,
    double temperature = 0.4,
  }) async {
    if (!isConfigured) {
      return GeminiJsonResult.fallback('API_KEY_NOT_CONFIGURED', attempts: 0);
    }

    final uri = Uri.parse(
      '$_baseUrl/v1beta/models/${Uri.encodeComponent(_model)}:generateContent',
    );
    final payload = jsonEncode({
      'systemInstruction': {
        'parts': [
          {'text': systemPrompt},
        ],
      },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': userPrompt},
          ],
        },
      ],
      'generationConfig': {
        'temperature': temperature,
        'responseMimeType': 'application/json',
      },
    });

    final totalAttempts = _maxRetries + 1;
    for (var attempt = 1; attempt <= totalAttempts; attempt++) {
      try {
        final response = await _client
            .post(
              uri,
              headers: {
                'content-type': 'application/json; charset=utf-8',
                'x-goog-api-key': _apiKey,
              },
              body: payload,
            )
            .timeout(timeout);

        if (response.statusCode == 200) {
          final parsed = _parseGeminiEnvelope(utf8.decode(response.bodyBytes));
          if (parsed == null) {
            return GeminiJsonResult.fallback(
              'INVALID_AI_JSON',
              attempts: attempt,
            );
          }
          return GeminiJsonResult.success(parsed, attempts: attempt);
        }

        if (response.statusCode == 429 || response.statusCode == 503) {
          if (attempt < totalAttempts) {
            await _delay(_retryDelay(attempt, response.headers['retry-after']));
            continue;
          }
          return GeminiJsonResult.fallback(
            response.statusCode == 429
                ? 'UPSTREAM_RATE_LIMITED'
                : 'UPSTREAM_UNAVAILABLE',
            attempts: attempt,
          );
        }

        return GeminiJsonResult.fallback(
          'UPSTREAM_HTTP_${response.statusCode}',
          attempts: attempt,
        );
      } on TimeoutException {
        if (attempt < totalAttempts) {
          await _delay(_retryDelay(attempt, null));
          continue;
        }
        return GeminiJsonResult.fallback('UPSTREAM_TIMEOUT', attempts: attempt);
      } on http.ClientException {
        if (attempt < totalAttempts) {
          await _delay(_retryDelay(attempt, null));
          continue;
        }
        return GeminiJsonResult.fallback(
          'UPSTREAM_NETWORK_ERROR',
          attempts: attempt,
        );
      } on SocketException {
        if (attempt < totalAttempts) {
          await _delay(_retryDelay(attempt, null));
          continue;
        }
        return GeminiJsonResult.fallback(
          'UPSTREAM_NETWORK_ERROR',
          attempts: attempt,
        );
      } on FormatException {
        return GeminiJsonResult.fallback('INVALID_AI_JSON', attempts: attempt);
      }
    }

    return GeminiJsonResult.fallback(
      'UPSTREAM_UNAVAILABLE',
      attempts: totalAttempts,
    );
  }

  /// Extracts a JSON object from a Gemini `generateContent` HTTP response body.
  static Map<String, dynamic>? _parseGeminiEnvelope(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) return null;

    final candidates = decoded['candidates'];
    if (candidates is! List || candidates.isEmpty) return null;

    final first = candidates.first;
    if (first is! Map<String, dynamic>) return null;

    final content = first['content'];
    if (content is! Map<String, dynamic>) return null;

    final parts = content['parts'];
    if (parts is! List || parts.isEmpty) return null;

    final buffer = StringBuffer();
    for (final part in parts) {
      if (part is Map<String, dynamic> && part['text'] is String) {
        buffer.write(part['text'] as String);
      }
    }
    return extractJsonObject(buffer.toString());
  }

  /// Parses raw model output into a JSON object, stripping markdown fences if present.
  static Map<String, dynamic>? extractJsonObject(String rawText) {
    var cleaned = rawText.trim();
    if (cleaned.isEmpty) return null;

    if (cleaned.startsWith('```')) {
      final firstNewline = cleaned.indexOf('\n');
      if (firstNewline != -1) {
        cleaned = cleaned.substring(firstNewline + 1);
      }
      if (cleaned.endsWith('```')) {
        cleaned = cleaned.substring(0, cleaned.length - 3);
      }
      cleaned = cleaned.trim();
    }

    final direct = _tryDecodeMap(cleaned);
    if (direct != null) return direct;

    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start != -1 && end > start) {
      return _tryDecodeMap(cleaned.substring(start, end + 1));
    }
    return null;
  }

  static Map<String, dynamic>? _tryDecodeMap(String text) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      return null;
    }
    return null;
  }

  Duration _retryDelay(int attempt, String? retryAfterHeader) {
    if (retryAfterHeader != null) {
      final seconds = int.tryParse(retryAfterHeader.trim());
      if (seconds != null && seconds >= 1 && seconds <= 5) {
        return Duration(seconds: seconds);
      }
    }
    final ms = 500 * (1 << (attempt - 1));
    return Duration(milliseconds: ms > 5000 ? 5000 : ms);
  }

  static String _stripTrailingSlash(String value) {
    var result = value;
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
