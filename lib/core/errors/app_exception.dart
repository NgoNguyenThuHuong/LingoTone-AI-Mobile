import 'package:dio/dio.dart';

/// Categorized application error types for UI & repository handling.
enum AppErrorType {
  network,
  timeout,
  badRequest,
  unauthorized,
  sessionExpired,
  forbidden,
  notFound,
  conflict,
  unprocessableEntity,
  rateLimited,
  server,
  notImplemented,
  invalidResponse,
  storageFailure,
  cancelled,
  unknown,
}

/// Standardized exception across network, storage, and domain layers.
class AppException implements Exception {
  const AppException(
    this.message, {
    this.type = AppErrorType.unknown,
    this.statusCode,
    this.code,
  });

  final String message;
  final AppErrorType type;
  final int? statusCode;
  final String? code;

  factory AppException.fromHttpStatus(int statusCode, dynamic data) {
    String? serverCode;
    String? serverMessage;
    if (data is Map<String, dynamic>) {
      serverCode = data['code']?.toString();
      serverMessage = data['message']?.toString();
    }

    final fallbackMsg = switch (statusCode) {
      400 => 'Dữ liệu yêu cầu không hợp lệ.',
      401 => 'Phiên đăng nhập không hợp lệ hoặc đã hết hạn.',
      403 => 'Bạn không có quyền thực hiện thao tác này.',
      404 => 'Không tìm thấy tài nguyên yêu cầu.',
      409 => 'Dữ liệu bị xung đột hoặc đã tồn tại.',
      422 => 'Dữ liệu không thể xử lý.',
      429 => 'Bạn thao tác quá nhanh. Vui lòng thử lại sau.',
      501 => 'Tính năng này chưa được hỗ trợ.',
      503 => 'Hệ thống tạm thời gián đoạn. Vui lòng thử lại sau.',
      _ => 'Đã xảy ra lỗi máy chủ ($statusCode).',
    };

    final type = switch (statusCode) {
      400 => AppErrorType.badRequest,
      401 => AppErrorType.unauthorized,
      403 => AppErrorType.forbidden,
      404 => AppErrorType.notFound,
      409 => AppErrorType.conflict,
      422 => AppErrorType.unprocessableEntity,
      429 => AppErrorType.rateLimited,
      501 => AppErrorType.notImplemented,
      >= 500 => AppErrorType.server,
      _ => AppErrorType.unknown,
    };

    return AppException(
      (serverMessage != null && serverMessage.trim().isNotEmpty)
          ? serverMessage
          : fallbackMsg,
      type: type,
      statusCode: statusCode,
      code: serverCode,
    );
  }

  factory AppException.fromDioException(DioException error) {
    final inner = error.error;
    if (inner is AppException) return inner;

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const AppException(
          'Kết nối quá thời gian chờ. Vui lòng kiểm tra mạng và thử lại.',
          type: AppErrorType.timeout,
        );
      case DioExceptionType.connectionError:
        return const AppException(
          'Không thể kết nối tới máy chủ. Vui lòng kiểm tra mạng.',
          type: AppErrorType.network,
        );
      case DioExceptionType.cancel:
        return const AppException(
          'Yêu cầu đã bị hủy.',
          type: AppErrorType.cancelled,
        );
      case DioExceptionType.badCertificate:
        return const AppException(
          'Chứng chỉ bảo mật không hợp lệ.',
          type: AppErrorType.network,
        );
      case DioExceptionType.badResponse:
        final status = error.response?.statusCode;
        if (status != null) {
          return AppException.fromHttpStatus(status, error.response?.data);
        }
        return const AppException(
          'Phản hồi máy chủ không hợp lệ.',
          type: AppErrorType.invalidResponse,
        );
      case DioExceptionType.unknown:
        return const AppException(
          'Lỗi kết nối không xác định.',
          type: AppErrorType.network,
        );
    }
  }

  @override
  String toString() =>
      'AppException(type: $type, statusCode: $statusCode, code: $code, message: $message)';
}
