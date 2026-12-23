import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/home_dashboard_models.dart';
import '../../data/home_dashboard_remote_data_source.dart';

final homeDashboardRemoteDataSourceProvider =
    Provider<HomeDashboardRemoteDataSource>((ref) {
      return HomeDashboardRemoteDataSource(
        apiClient: ref.watch(dioApiClientProvider),
      );
    });

/// User-scoped in-memory provider for `GET /api/v1/home/dashboard` (`ISS-14`).
class HomeDashboardNotifier extends AsyncNotifier<DashboardSummaryModel> {
  @override
  Future<DashboardSummaryModel> build() async {
    // Rebuilds automatically when logged-in user changes or logs out.
    final userId = ref.watch(
      authControllerProvider.select(
        (state) => state.isAuthenticated ? state.user?.id : null,
      ),
    );
    if (userId == null) {
      throw StateError('User not authenticated');
    }
    return ref.read(homeDashboardRemoteDataSourceProvider).fetchDashboard();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(homeDashboardRemoteDataSourceProvider).fetchDashboard(),
    );
  }
}

final homeDashboardProvider =
    AsyncNotifierProvider<HomeDashboardNotifier, DashboardSummaryModel>(
      HomeDashboardNotifier.new,
      retry: (_, _) => null,
    );
