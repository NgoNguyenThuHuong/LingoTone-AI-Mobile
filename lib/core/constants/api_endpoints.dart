/// Dart Shelf Backend REST API endpoints (`/api/v1/*`).
class ApiEndpoints {
  const ApiEndpoints._();

  static const String health = '/health';

  // Authentication
  static const String authRegister = '/api/v1/auth/register';
  static const String authLogin = '/api/v1/auth/login';
  static const String authGoogle = '/api/v1/auth/google';
  static const String authRefresh = '/api/v1/auth/refresh';
  static const String authLogout = '/api/v1/auth/logout';
  static const String authMe = '/api/v1/auth/me';
  static const String authForgotPassword = '/api/v1/auth/forgot-password';

  // Home, Profile, Progress & Gamification
  static const String homeDashboard = '/api/v1/home/dashboard';
  static const String profile = '/api/v1/profile';
  static const String missions = '/api/v1/missions';
  static String claimMission(String missionKey) =>
      '/api/v1/missions/$missionKey/claim';
  static const String achievements = '/api/v1/achievements';
  static const String leaderboard = '/api/v1/leaderboard';
  static const String progress = '/api/v1/progress';

  // HSK, Lessons, Vocab, Grammar, Dialogue & Character
  static const String hskLevels = '/api/v1/hsk/levels';
  static const String lessons = '/api/v1/lessons';
  static String lessonDetail(int id) => '/api/v1/lessons/$id';
  static String completeLesson(int id) => '/api/v1/lessons/$id/complete';
  static const String vocabularies = '/api/v1/vocabularies';
  static const String grammar = '/api/v1/grammar';
  static const String dialogues = '/api/v1/dialogues';
  static const String characters = '/api/v1/characters';
  static String characterDetail(String hanzi) =>
      '/api/v1/characters/${Uri.encodeComponent(hanzi)}';

  // Quiz & SRS
  static const String quizArena = '/api/v1/quiz/arena';
  static String quizLesson(int lessonId) => '/api/v1/quiz/lesson/$lessonId';
  static const String quizSubmit = '/api/v1/quiz/submit';
  static const String srsDue = '/api/v1/srs/due';
  static const String srsReview = '/api/v1/srs/review';

  // AI Tutor & Gemini REST APIs (JWT Required)
  static const String aiRoleplayScenarios = '/api/v1/ai/roleplay/scenarios';
  static const String aiRoleplayChat = '/api/v1/ai/roleplay/chat';
  static const String aiRoleplayComplete = '/api/v1/ai/roleplay/complete';
  static const String aiWritingEvaluate = '/api/v1/ai/writing/evaluate';
  static const String aiGrammarCheck = '/api/v1/ai/grammar/check';
  static const String aiHskEstimate = '/api/v1/ai/hsk/estimate';
  static const String aiHanziStory = '/api/v1/ai/hanzi/story';
  static const String aiCareerRoadmap = '/api/v1/ai/career/roadmap';

  /// Endpoints that must never receive an `Authorization: Bearer` header.
  static const Set<String> unauthenticatedPaths = {
    health,
    authRegister,
    authLogin,
    authGoogle,
    authRefresh,
    authForgotPassword,
    vocabularies,
    grammar,
    dialogues,
    characters,
  };

  static bool isUnauthenticatedPath(String path) {
    if (unauthenticatedPaths.contains(path)) return true;
    if (path.startsWith('$characters/')) return true;
    return false;
  }
}
