/// Structured HTTP exception mapped to a consistent JSON error response.
class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
  });

  final int statusCode;
  final String code;
  final String message;

  factory ApiException.badRequest(
    String message, {
    String code = 'BAD_REQUEST',
  }) => ApiException(statusCode: 400, code: code, message: message);

  factory ApiException.unauthorized([
    String message = 'Invalid or expired credentials.',
    String code = 'UNAUTHORIZED',
  ]) => ApiException(statusCode: 401, code: code, message: message);

  factory ApiException.unauthorizedCode(
    String message, {
    required String code,
  }) => ApiException(statusCode: 401, code: code, message: message);

  factory ApiException.forbidden([String message = 'Forbidden.']) =>
      ApiException(statusCode: 403, code: 'FORBIDDEN', message: message);

  factory ApiException.forbiddenCode(String message, {required String code}) =>
      ApiException(statusCode: 403, code: code, message: message);

  factory ApiException.notFound(String message, {String code = 'NOT_FOUND'}) =>
      ApiException(statusCode: 404, code: code, message: message);

  factory ApiException.conflict(String message, {String code = 'CONFLICT'}) =>
      ApiException(statusCode: 409, code: code, message: message);

  factory ApiException.payloadTooLarge([
    String message = 'Request payload exceeds maximum allowed size.',
  ]) => ApiException(
    statusCode: 413,
    code: 'PAYLOAD_TOO_LARGE',
    message: message,
  );

  factory ApiException.tooManyRequests([
    String message = 'Too many requests. Please try again later.',
  ]) => ApiException(
    statusCode: 429,
    code: 'RATE_LIMIT_EXCEEDED',
    message: message,
  );

  factory ApiException.notImplemented(
    String message, {
    String code = 'NOT_IMPLEMENTED',
  }) => ApiException(statusCode: 501, code: code, message: message);

  factory ApiException.serviceUnavailable(
    String message, {
    String code = 'SERVICE_UNAVAILABLE',
  }) => ApiException(statusCode: 503, code: code, message: message);

  @override
  String toString() => 'ApiException($statusCode, $code): $message';
}
