import 'dart:io';

import 'package:shelf/shelf.dart';

import '../http/json_response.dart';

class _WindowCounter {
  _WindowCounter(this.windowStart, this.count);
  DateTime windowStart;
  int count;
}

/// In-memory fixed-window rate limiter keyed by client IP.
///
/// Note: Intended for single-instance deployment only; does not synchronize
/// across multiple server instances (not a distributed rate limiter).
class InMemoryRateLimiter {
  InMemoryRateLimiter({
    required this.maxRequests,
    required this.window,
    DateTime Function()? nowProvider,
  }) : _now = nowProvider ?? (() => DateTime.now().toUtc());

  final int maxRequests;
  final Duration window;
  final DateTime Function() _now;
  final Map<String, _WindowCounter> _buckets = {};

  /// Returns `0` if allowed, or remaining seconds before window reset if blocked.
  int checkAndRecord(String key) {
    final now = _now();
    final existing = _buckets[key];
    if (existing == null || now.difference(existing.windowStart) >= window) {
      _buckets[key] = _WindowCounter(now, 1);
      return 0;
    }

    if (existing.count >= maxRequests) {
      final elapsed = now.difference(existing.windowStart);
      final remaining = (window - elapsed).inSeconds;
      return remaining > 0 ? remaining : 1;
    }

    existing.count += 1;
    return 0;
  }

  void clear() => _buckets.clear();
}

/// Applies [limiter] to requests whose path starts with [pathPrefix].
Middleware rateLimitMiddleware({
  required InMemoryRateLimiter limiter,
  String pathPrefix = 'api/v1/auth/',
}) {
  return (Handler innerHandler) {
    return (Request request) async {
      final normalizedPath = request.url.path;
      if (!normalizedPath.startsWith(pathPrefix)) {
        return innerHandler(request);
      }

      final clientIp = _extractClientIp(request);
      final retryAfter = limiter.checkAndRecord(clientIp);
      if (retryAfter > 0) {
        return JsonResponse.error(
          statusCode: 429,
          code: 'RATE_LIMIT_EXCEEDED',
          message: 'Too many authentication requests. Please retry later.',
          extraHeaders: {'retry-after': '$retryAfter'},
        );
      }
      return innerHandler(request);
    };
  };
}

String _extractClientIp(Request request) {
  final connInfo =
      request.context['shelf.io.connection_info'] as HttpConnectionInfo?;
  if (connInfo != null) {
    return connInfo.remoteAddress.address;
  }
  return request.headers['x-forwarded-for']?.split(',').first.trim() ??
      'local-unknown';
}
