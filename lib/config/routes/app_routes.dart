import 'package:flutter/foundation.dart';

/// Centralized route paths for LingoTone AI Mobile.
class AppRoutes {
  const AppRoutes._();

  // Public routes
  static const String splash = '/splash';
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';
  static const String debugAuth = '/debug/auth';

  // Protected routes
  static const String dashboard = '/';
  static const String home = dashboard;
  static const String hskLevels = '/hsk';
  static const String lessons = '/lessons';
  static const String lessonDetail = '/lessons/:id';
  static String lessonDetailPath(int id) => '/lessons/$id';
  static const String quiz = '/quiz';
  static const String quizLesson = '/quiz/lesson/:lessonId';
  static String quizLessonPath(int lessonId) => '/quiz/lesson/$lessonId';
  static const String character = '/character';
  static const String srs = '/srs';
  static const String aiTutor = '/ai-tutor';
  static const String aiRoleplayChat = '/ai-tutor/roleplay/:scenarioId';
  static String aiRoleplayChatPath(int scenarioId) =>
      '/ai-tutor/roleplay/$scenarioId';
  static const String aiWritingCoach = '/ai-tutor/writing';
  static const String aiGrammarCheck = '/ai-tutor/grammar';
  static const String aiHskEstimator = '/ai-tutor/hsk-estimator';
  static const String aiCareerRoadmap = '/ai-tutor/career-roadmap';
  static const String pronunciation = '/ai-tutor/pronunciation';
  static const String handwriting = '/ai-tutor/handwriting';
  static const String progress = '/progress';
  static const String missions = '/missions';
  static const String achievements = '/achievements';
  static const String leaderboard = '/leaderboard';
  static const String profile = '/profile';
  static const String settings = '/settings';

  static const Set<String> publicPaths = {
    splash,
    onboarding,
    login,
    register,
    forgotPassword,
  };

  static bool isPublicPath(String path) {
    if (publicPaths.contains(path)) return true;
    if (kDebugMode && path == debugAuth) return true;
    return false;
  }

  /// Validates that an intended redirect target is a safe internal protected path.
  static String? sanitizeRedirectTarget(String? rawTarget) {
    if (rawTarget == null || rawTarget.isEmpty) return null;
    if (!rawTarget.startsWith('/') || rawTarget.startsWith('//')) return null;
    final uri = Uri.tryParse(rawTarget);
    if (uri == null || uri.hasScheme || uri.host.isNotEmpty) return null;
    if (isPublicPath(uri.path)) return null;
    return rawTarget;
  }
}
