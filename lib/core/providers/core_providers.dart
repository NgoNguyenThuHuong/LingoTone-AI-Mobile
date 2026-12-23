import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/app_config.dart';
import '../../features/auth/data/auth_remote_data_source.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../network/api_client.dart';
import '../network/dio_api_client.dart';
import '../storage/local_storage.dart';
import '../storage/secure_token_storage.dart';

/// Base URL provider (overridable in unit/widget tests).
final apiBaseUrlProvider = Provider<String>((ref) => AppConfig.apiBaseUrl);

/// Environment name provider (`dev` / `production`).
final appEnvironmentProvider = Provider<String>((ref) => AppConfig.environment);

/// Single shared [LocalStorage] instance for UI preferences.
final localStorageProvider = Provider<LocalStorage>(
  (ref) => SecureLocalStorage(),
);

/// Single shared [TokenStorage] instance backed by Android Keystore.
final tokenStorageProvider = Provider<TokenStorage>(
  (ref) => SecureTokenStorage(),
);

/// Single shared [DioApiClient] wired to [tokenStorageProvider] and session expiration.
final dioApiClientProvider = Provider<DioApiClient>((ref) {
  final storage = ref.watch(tokenStorageProvider);
  final baseUrl = ref.watch(apiBaseUrlProvider);
  final env = ref.watch(appEnvironmentProvider);
  return DioApiClient(
    tokenStorage: storage,
    baseUrl: baseUrl,
    environment: env,
    onSessionExpired: () {
      ref.read(authControllerProvider.notifier).handleSessionExpired();
    },
  );
});

/// Abstract [ApiClient] alias backed by the single shared [dioApiClientProvider].
final apiClientProvider = Provider<ApiClient>(
  (ref) => ref.watch(dioApiClientProvider),
);

/// Single shared [AuthRemoteDataSource] instance.
final authRemoteDataSourceProvider = Provider<AuthRemoteDataSource>((ref) {
  return AuthRemoteDataSource(
    apiClient: ref.watch(dioApiClientProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
  );
});

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;

  void setThemeMode(ThemeMode mode) => state = mode;
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);
