/// Application environment & API configuration.
///
/// Pass values at build/run time via `--dart-define`:
/// `flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080 --dart-define=APP_ENV=dev`
class AppConfig {
  const AppConfig._();

  static const String appName = 'LingoTone AI';

  /// Base URL of the Dart Shelf backend API.
  /// Defaults to Android Emulator host loopback (`10.0.2.2:8080`).
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8080',
  );

  static const String environment = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'dev',
  );

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 15);
  static const Duration sendTimeout = Duration(seconds: 15);

  static bool get isProduction {
    final env = environment.trim().toLowerCase();
    return env == 'production' || env == 'prod';
  }

  /// Validates [rawUrl] and enforces HTTPS in production environments.
  static Uri validateApiBaseUrl(String rawUrl, {String env = environment}) {
    final trimmed = rawUrl.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw ArgumentError.value(
        rawUrl,
        'rawUrl',
        'API_BASE_URL must be a valid HTTP/HTTPS URL with a host.',
      );
    }

    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      throw ArgumentError.value(
        rawUrl,
        'rawUrl',
        'Unsupported API_BASE_URL scheme: $scheme',
      );
    }

    final normalizedEnv = env.trim().toLowerCase();
    final prod = normalizedEnv == 'production' || normalizedEnv == 'prod';
    if (prod && scheme != 'https') {
      throw ArgumentError.value(
        rawUrl,
        'rawUrl',
        'HTTPS is required for API_BASE_URL in production.',
      );
    }

    return uri;
  }
}
