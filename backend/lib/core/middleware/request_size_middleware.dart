import 'package:shelf/shelf.dart';

import '../errors/api_exception.dart';

/// Rejects requests whose declared `Content-Length` exceeds [maxBodyBytes].
Middleware requestSizeMiddleware({required int maxBodyBytes}) {
  return (Handler innerHandler) {
    return (Request request) async {
      final length = request.contentLength;
      if (length != null && length > maxBodyBytes) {
        throw ApiException.payloadTooLarge();
      }
      return innerHandler(request);
    };
  };
}
