/// Base application exception for data and domain layers.
class AppException implements Exception {
  const AppException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() =>
      'AppException(statusCode: $statusCode, message: $message)';
}
