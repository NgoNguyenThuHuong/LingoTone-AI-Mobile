import 'dart:convert';

import 'package:shelf/shelf.dart';

/// Standard JSON response builders matching the API contract envelope.
class JsonResponse {
  const JsonResponse._();

  static const Map<String, String> _jsonHeaders = {
    'content-type': 'application/json; charset=utf-8',
  };

  static Response ok(
    Object? data, {
    String message = 'OK',
    int statusCode = 200,
    bool isFallback = false,
  }) {
    return Response(
      statusCode,
      headers: _jsonHeaders,
      body: jsonEncode({
        'success': true,
        'data': data,
        'message': message,
        'isFallback': isFallback,
      }),
    );
  }

  static Response error({
    required int statusCode,
    required String code,
    required String message,
    Map<String, String>? extraHeaders,
  }) {
    return Response(
      statusCode,
      headers: {..._jsonHeaders, if (extraHeaders != null) ...extraHeaders},
      body: jsonEncode({
        'success': false,
        'data': null,
        'message': message,
        'code': code,
      }),
    );
  }

  /// Safely parses a JSON object body with a hard [maxBytes] limit.
  static Future<Map<String, dynamic>> readJsonObject(
    Request request, {
    int maxBytes = 65536,
  }) async {
    final contentLength = request.contentLength;
    if (contentLength != null && contentLength > maxBytes) {
      throw const FormatException('PAYLOAD_TOO_LARGE');
    }

    final bytes = <int>[];
    await for (final chunk in request.read()) {
      bytes.addAll(chunk);
      if (bytes.length > maxBytes) {
        throw const FormatException('PAYLOAD_TOO_LARGE');
      }
    }
    if (bytes.isEmpty) {
      throw const FormatException('EMPTY_BODY');
    }

    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('INVALID_JSON_OBJECT');
    }
    return decoded;
  }
}
