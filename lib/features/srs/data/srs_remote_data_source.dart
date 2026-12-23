import 'package:dio/dio.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/dio_api_client.dart';
import 'srs_models.dart';

/// Online-first remote data source for SRS flashcards (`/api/v1/srs/*`).
class SrsRemoteDataSource {
  SrsRemoteDataSource({required this.apiClient});

  final DioApiClient apiClient;

  Future<SrsDueResponse> fetchDueCards({CancelToken? cancelToken}) async {
    final envelope = await apiClient.requestTyped<SrsDueResponse>(
      'GET',
      ApiEndpoints.srsDue,
      cancelToken: cancelToken,
      parser: (data) => SrsDueResponse.fromJson(_expectMap(data)),
    );
    return envelope.data;
  }

  /// Sends `POST /api/v1/srs/review` and returns PostgreSQL-confirmed schedule & XP.
  Future<SrsReviewResult> reviewCard({
    required int cardId,
    required int rating,
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<SrsReviewResult>(
      'POST',
      ApiEndpoints.srsReview,
      body: {'cardId': cardId, 'rating': rating},
      cancelToken: cancelToken,
      parser: (data) => SrsReviewResult.fromJson(_expectMap(data)),
    );
    return envelope.data;
  }

  static Map<String, dynamic> _expectMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((key, value) => MapEntry(key.toString(), value));
    }
    throw const AppException(
      'Dữ liệu SRS từ máy chủ không đúng định dạng.',
      type: AppErrorType.invalidResponse,
    );
  }
}
