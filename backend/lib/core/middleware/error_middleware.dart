import 'package:shelf/shelf.dart';

import '../errors/api_exception.dart';
import '../http/json_response.dart';

/// Maps thrown [ApiException]s and unexpected errors into JSON without leaking stack traces.
Middleware errorMiddleware() {
  return (Handler innerHandler) {
    return (Request request) async {
      try {
        return await innerHandler(request);
      } on ApiException catch (e) {
        return JsonResponse.error(
          statusCode: e.statusCode,
          code: e.code,
          message: e.message,
        );
      } on FormatException catch (e) {
        if (e.message == 'PAYLOAD_TOO_LARGE') {
          return JsonResponse.error(
            statusCode: 413,
            code: 'PAYLOAD_TOO_LARGE',
            message: 'Request payload exceeds maximum allowed size.',
          );
        }
        return JsonResponse.error(
          statusCode: 400,
          code: 'INVALID_JSON',
          message: 'Malformed or invalid JSON request body.',
        );
      } catch (_) {
        return JsonResponse.error(
          statusCode: 500,
          code: 'INTERNAL_SERVER_ERROR',
          message: 'An unexpected internal error occurred.',
        );
      }
    };
  };
}
