import 'package:material_ui/material_ui.dart';

/// Design tokens for LingoTone AI Mobile (minimal proposed palette).
class AppColors {
  const AppColors._();

  // Brand primary: Vermilion / Crimson Red (Chinese learning identity)
  static const Color primary = Color(0xFFD32F2F);
  static const Color primaryDark = Color(0xFFB71C1C);
  static const Color secondary = Color(0xFF00796B); // Jade accent
  static const Color goldAccent = Color(0xFFF9A825); // XP / Streak highlight

  // Light surfaces & text
  static const Color lightBackground = Color(0xFFFAFAFA);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightTextPrimary = Color(0xFF1A1C1E);
  static const Color lightTextSecondary = Color(0xFF5F6368);

  // Dark surfaces & text
  static const Color darkBackground = Color(0xFF121316);
  static const Color darkSurface = Color(0xFF1E2025);
  static const Color darkTextPrimary = Color(0xFFE8EAED);
  static const Color darkTextSecondary = Color(0xFF9AA0A6);

  // Semantic colors
  static const Color success = Color(0xFF2E7D32);
  static const Color warning = Color(0xFFED6C02);
  static const Color error = Color(0xFFC62828);
  static const Color info = Color(0xFF0277BD);
}
