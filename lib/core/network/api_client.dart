import 'package:dio/dio.dart';

/// Abstract HTTP client contract for data sources and repositories.
abstract class ApiClient {
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
  });

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
  });

  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
    CancelToken? cancelToken,
  });

  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? body,
    CancelToken? cancelToken,
  });

  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? body,
    CancelToken? cancelToken,
  });
}
