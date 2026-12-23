import '../../../core/constants/api_endpoints.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/dio_api_client.dart';
import 'home_dashboard_models.dart';

/// Remote data source for `GET /api/v1/home/dashboard` (`ISS-14`).
class HomeDashboardRemoteDataSource {
  HomeDashboardRemoteDataSource({required DioApiClient apiClient})
    : _client = apiClient;

  final DioApiClient _client;

  Future<DashboardSummaryModel> fetchDashboard() async {
    final env = await _client.requestTyped<DashboardSummaryModel>(
      'GET',
      ApiEndpoints.homeDashboard,
      parser: (data) {
        if (data is! Map<String, dynamic>) {
          throw const AppException(
            'Dữ liệu trang chủ không hợp lệ.',
            type: AppErrorType.invalidResponse,
          );
        }
        return DashboardSummaryModel.fromJson(data);
      },
    );
    return env.data;
  }
}
