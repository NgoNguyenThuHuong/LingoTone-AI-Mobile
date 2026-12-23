import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/progress_models.dart';
import '../../data/progress_remote_data_source.dart';

final progressRemoteDataSourceProvider = Provider<ProgressRemoteDataSource>((
  ref,
) {
  return ProgressRemoteDataSource(apiClient: ref.watch(dioApiClientProvider));
});

final progressProvider = FutureProvider<ProgressSummaryModel>((ref) async {
  final auth = ref.watch(authControllerProvider);
  if (!auth.isAuthenticated) {
    throw StateError('User not authenticated');
  }
  return ref.read(progressRemoteDataSourceProvider).fetchProgress();
});
