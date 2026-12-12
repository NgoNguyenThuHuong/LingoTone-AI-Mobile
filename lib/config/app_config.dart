/// Application environment configuration.
///
/// Pass values at build/run time via `--dart-define`:
/// `flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5000`
class AppConfig {
  const AppConfig._();

  static const String appName = 'LingoTone AI';

  /// Base URL of the ASP.NET Core backend API.
  /// Defaults to Android Emulator host loopback (`10.0.2.2`).
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:5000',
  );

  static const String environment = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'dev',
  );
}
