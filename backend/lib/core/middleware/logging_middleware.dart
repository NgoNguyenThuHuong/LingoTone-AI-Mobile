import 'package:shelf/shelf.dart';

/// Request/response logger that never records headers, tokens, or payloads.
Middleware loggingMiddleware({void Function(String line)? logSink}) {
  final sink = logSink ?? print;
  return (Handler innerHandler) {
    return (Request request) async {
      final sw = Stopwatch()..start();
      try {
        final response = await innerHandler(request);
        sw.stop();
        sink(
          '[HTTP] ${request.method} /${request.url.path} '
          '-> ${response.statusCode} (${sw.elapsedMilliseconds}ms)',
        );
        return response;
      } catch (e) {
        sw.stop();
        sink(
          '[HTTP] ${request.method} /${request.url.path} '
          '-> ERROR (${sw.elapsedMilliseconds}ms)',
        );
        rethrow;
      }
    };
  };
}
