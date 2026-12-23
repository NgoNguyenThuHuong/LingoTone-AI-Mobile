import '../../../core/constants/api_endpoints.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/dio_api_client.dart';
import 'progress_models.dart';

/// Remote data source for `GET /api/v1/progress`.
class ProgressRemoteDataSource {
  ProgressRemoteDataSource({required this.apiClient});

  final DioApiClient apiClient;

  Future<ProgressSummaryModel> fetchProgress() async {
    final envelope = await apiClient.requestTyped<ProgressSummaryModel>(
      'GET',
      ApiEndpoints.progress,
      parser: (data) {
        if (data is! Map<String, dynamic>) {
          throw const AppException(
            'Dữ liệu tiến độ không đúng định dạng.',
            type: AppErrorType.unknown,
          );
        }
        return ProgressSummaryModel.fromJson(data);
      },
    );
    return envelope.data;
  }
}
