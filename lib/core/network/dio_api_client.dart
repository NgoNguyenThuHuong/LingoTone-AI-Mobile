import 'package:dio/dio.dart';

import '../../config/app_config.dart';
import '../errors/app_exception.dart';
import '../storage/secure_token_storage.dart';
import 'api_client.dart';
import 'auth_interceptor.dart';

/// Parsed standard backend response envelope.
class ApiResponseEnvelope<T> {
  const ApiResponseEnvelope({
    required this.success,
    required this.data,
    required this.message,
    this.isFallback = false,
  });

  final bool success;
  final T data;
  final String message;
  final bool isFallback;
}

/// Paginated payload returned by list endpoints such as `/api/v1/characters`.
class PaginatedResponse<T> {
  const PaginatedResponse({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.totalPages,
    required this.totalItems,
  });

  final List<T> items;
  final int page;
  final int pageSize;
  final int totalPages;
  final int totalItems;
}

/// Dio-backed [ApiClient] configured with timeouts, envelope parsing, and JWT refresh.
class DioApiClient implements ApiClient {
  DioApiClient({
    required TokenStorage tokenStorage,
    String baseUrl = AppConfig.apiBaseUrl,
    String environment = AppConfig.environment,
    HttpClientAdapter? httpClientAdapter,
    void Function()? onSessionExpired,
  }) {
    final baseUri = AppConfig.validateApiBaseUrl(baseUrl, env: environment);
    final options = BaseOptions(
      baseUrl: baseUri.toString(),
      connectTimeout: AppConfig.connectTimeout,
      receiveTimeout: AppConfig.receiveTimeout,
      sendTimeout: AppConfig.sendTimeout,
      headers: const {'Content-Type': 'application/json'},
      responseType: ResponseType.json,
      followRedirects: false,
    );

    _dio = Dio(options);
    _refreshDio = Dio(options);
    _retryDio = Dio(options);

    if (httpClientAdapter != null) {
      _dio.httpClientAdapter = httpClientAdapter;
      _refreshDio.httpClientAdapter = httpClientAdapter;
      _retryDio.httpClientAdapter = httpClientAdapter;
    }

    _authInterceptor = AuthInterceptor(
      tokenStorage: tokenStorage,
      refreshDio: _refreshDio,
      retryDio: _retryDio,
      baseUri: baseUri,
      onSessionExpired: onSessionExpired,
    );
    _dio.interceptors.add(_authInterceptor);
  }

  late final Dio _dio;
  late final Dio _refreshDio;
  late final Dio _retryDio;
  late final AuthInterceptor _authInterceptor;

  AuthInterceptor get authInterceptor => _authInterceptor;

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
  }) => _requestEnvelope(
    'GET',
    path,
    queryParameters: queryParameters,
    cancelToken: cancelToken,
  );

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
  }) => _requestEnvelope(
    'POST',
    path,
    data: body,
    queryParameters: queryParameters,
    cancelToken: cancelToken,
  );

  @override
  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
    CancelToken? cancelToken,
  }) => _requestEnvelope('PUT', path, data: body, cancelToken: cancelToken);

  @override
  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? body,
    CancelToken? cancelToken,
  }) => _requestEnvelope('PATCH', path, data: body, cancelToken: cancelToken);

  @override
  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? body,
    CancelToken? cancelToken,
  }) => _requestEnvelope('DELETE', path, data: body, cancelToken: cancelToken);

  /// Executes a typed GET/POST/PUT request and extracts `data` through [parser].
  Future<ApiResponseEnvelope<T>> requestTyped<T>(
    String method,
    String path, {
    required T Function(dynamic data) parser,
    Map<String, dynamic>? body,
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
  }) async {
    final envelope = await _requestEnvelope(
      method,
      path,
      data: body,
      queryParameters: queryParameters,
      cancelToken: cancelToken,
    );
    try {
      return ApiResponseEnvelope<T>(
        success: envelope['success'] == true,
        data: parser(envelope['data']),
        message: envelope['message']?.toString() ?? 'OK',
        isFallback: envelope['isFallback'] == true,
      );
    } on AppException {
      rethrow;
    } catch (_) {
      throw const AppException(
        'Dữ liệu phản hồi từ máy chủ không đúng định dạng.',
        type: AppErrorType.invalidResponse,
      );
    }
  }

  /// Fetches a paginated endpoint returning `{ items, page, pageSize, totalPages, totalItems }`.
  Future<PaginatedResponse<T>> getPaginated<T>(
    String path, {
    required T Function(Map<String, dynamic> item) itemParser,
    int page = 1,
    int pageSize = 20,
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
  }) async {
    final mergedQuery = <String, dynamic>{
      ...?queryParameters,
      'page': page,
      'pageSize': pageSize,
    };
    final result = await requestTyped<PaginatedResponse<T>>(
      'GET',
      path,
      queryParameters: mergedQuery,
      cancelToken: cancelToken,
      parser: (rawData) {
        if (rawData is! Map<String, dynamic>) {
          throw const AppException(
            'Dữ liệu phân trang không hợp lệ.',
            type: AppErrorType.invalidResponse,
          );
        }
        final rawItems = rawData['items'];
        if (rawItems is! List) {
          throw const AppException(
            'Danh sách phân trang không hợp lệ.',
            type: AppErrorType.invalidResponse,
          );
        }
        return PaginatedResponse<T>(
          items: rawItems.cast<Map<String, dynamic>>().map(itemParser).toList(),
          page: rawData['page'] as int? ?? page,
          pageSize: rawData['pageSize'] as int? ?? pageSize,
          totalPages: rawData['totalPages'] as int? ?? 0,
          totalItems: rawData['totalItems'] as int? ?? 0,
        );
      },
    );
    return result.data;
  }

  Future<Map<String, dynamic>> _requestEnvelope(
    String method,
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.request<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        cancelToken: cancelToken,
        options: Options(method: method),
      );
      final body = response.data;
      if (body is! Map<String, dynamic>) {
        throw const AppException(
          'Phản hồi JSON từ máy chủ không hợp lệ.',
          type: AppErrorType.invalidResponse,
        );
      }
      if (body['success'] != true) {
        throw AppException.fromHttpStatus(response.statusCode ?? 500, body);
      }
      return body;
    } on DioException catch (e) {
      throw AppException.fromDioException(e);
    } on AppException {
      rethrow;
    } catch (_) {
      throw const AppException(
        'Phản hồi JSON từ máy chủ không hợp lệ.',
        type: AppErrorType.invalidResponse,
      );
    }
  }
}
