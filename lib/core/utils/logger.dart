import 'package:flutter/foundation.dart';

/// Lightweight debug logger (no-op in release builds).
class AppLogger {
  const AppLogger._();

  static void info(String message) {
    if (kDebugMode) {
      debugPrint('[INFO] $message');
    }
  }

  static void error(String message, [Object? error]) {
    if (kDebugMode) {
      debugPrint('[ERROR] $message${error != null ? ' -> $error' : ''}');
    }
  }
}
