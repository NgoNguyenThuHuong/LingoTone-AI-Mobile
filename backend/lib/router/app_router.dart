import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../config/server_config.dart';
import '../core/database/pg_connection.dart';
import '../core/http/json_response.dart';
import '../core/middleware/auth_middleware.dart';
import '../core/middleware/cors_middleware.dart';
import '../core/middleware/error_middleware.dart';
import '../core/middleware/logging_middleware.dart';
import '../core/middleware/rate_limit_middleware.dart';
import '../core/middleware/request_size_middleware.dart';
import '../core/security/jwt_service.dart';
import '../modules/ai/ai_handler.dart';
import '../modules/ai/ai_repository.dart';
import '../modules/ai/ai_service.dart';
import '../modules/ai/gemini_service.dart';
import '../modules/auth/auth_handler.dart';
import '../modules/character/character_handler.dart';
import '../modules/character/character_repository.dart';
import '../modules/character/character_service.dart';
import '../modules/gamification/gamification_handler.dart';
import '../modules/gamification/gamification_repository.dart';
import '../modules/gamification/gamification_service.dart';
import '../modules/home/home_handler.dart';
import '../modules/home/home_repository.dart';
import '../modules/home/home_service.dart';
import '../modules/lessons/lessons_handler.dart';
import '../modules/lessons/lessons_repository.dart';
import '../modules/lessons/lessons_service.dart';
import '../modules/progress/progress_handler.dart';
import '../modules/progress/progress_repository.dart';
import '../modules/progress/progress_service.dart';
import '../modules/quiz/quiz_handler.dart';
import '../modules/quiz/quiz_repository.dart';
import '../modules/quiz/quiz_service.dart';
import '../modules/srs/srs_handler.dart';
import '../modules/srs/srs_repository.dart';
import '../modules/srs/srs_service.dart';

/// Builds the full Shelf [Handler] pipeline with middlewares and routes.
Handler buildAppHandler({
  required ServerConfig config,
  required PgConnectionManager db,
  required JwtService jwtService,
  required AuthHandler authHandler,
  HomeHandler? homeHandler,
  LessonsHandler? lessonsHandler,
  CharacterHandler? characterHandler,
  QuizHandler? quizHandler,
  SrsHandler? srsHandler,
  ProgressHandler? progressHandler,
  GamificationHandler? gamificationHandler,
  AiHandler? aiHandler,
  InMemoryRateLimiter? rateLimiter,
  InMemoryRateLimiter? aiRateLimiter,
  void Function(String line)? logSink,
}) {
  final gamificationRepo = GamificationRepository(db);
  final resolvedGamification =
      gamificationHandler ??
      GamificationHandler(GamificationService(gamificationRepo), config);
  final resolvedHome =
      homeHandler ??
      HomeHandler(HomeService(HomeRepository(db, gamificationRepo)));
  final resolvedLessons =
      lessonsHandler ?? LessonsHandler(LessonsService(LessonsRepository(db)));
  final resolvedCharacter =
      characterHandler ??
      CharacterHandler(CharacterService(CharacterRepository(db)));
  final resolvedQuiz =
      quizHandler ?? QuizHandler(QuizService(QuizRepository(db)), config);
  final resolvedSrs =
      srsHandler ?? SrsHandler(SrsService(SrsRepository(db)), config);
  final resolvedProgress =
      progressHandler ??
      ProgressHandler(ProgressService(ProgressRepository(db)));
  final resolvedAi =
      aiHandler ??
      AiHandler(
        AiService(
          geminiService: GeminiService(
            apiKey: config.geminiApiKey,
            model: config.geminiModel,
            baseUrl: config.geminiBaseUrl,
            timeout: config.geminiTimeout,
          ),
          repository: AiRepository(db),
        ),
        config,
      );
  final limiter =
      rateLimiter ??
      InMemoryRateLimiter(
        maxRequests: config.rateLimitMaxRequests,
        window: config.rateLimitWindow,
      );
  final resolvedAiLimiter =
      aiRateLimiter ??
      InMemoryRateLimiter(
        maxRequests: config.aiRateLimitMaxRequests,
        window: config.aiRateLimitWindow,
      );

  final router = Router();

  // Liveness + Database readiness endpoint
  router.get('/health', (Request request) async {
    try {
      await db.healthCheck();
      return JsonResponse.ok({'status': 'ok', 'db': 'up'});
    } catch (_) {
      return JsonResponse.error(
        statusCode: 503,
        code: 'DATABASE_UNAVAILABLE',
        message: 'Server is alive, but database is unavailable.',
      );
    }
  });

  // Public Auth endpoints
  router.post('/api/v1/auth/register', authHandler.register);
  router.post('/api/v1/auth/login', authHandler.login);
  router.post('/api/v1/auth/google', authHandler.google);
  router.post('/api/v1/auth/refresh', authHandler.refresh);
  router.post('/api/v1/auth/logout', authHandler.logout);
  router.post('/api/v1/auth/forgot-password', authHandler.forgotPassword);

  // Protected Auth check endpoint
  final requireAuth = authMiddleware(jwtService);
  final optionalAuth = optionalAuthMiddleware(jwtService);

  Handler authed(Handler h) =>
      const Pipeline().addMiddleware(requireAuth).addHandler(h);
  Handler maybeAuthed(Handler h) =>
      const Pipeline().addMiddleware(optionalAuth).addHandler(h);

  router.get('/api/v1/auth/me', authed(authHandler.me));

  // Home, Profile, Progress & Gamification (JWT Required)
  router.get('/api/v1/home/dashboard', authed(resolvedHome.getDashboard));
  router.get('/api/v1/profile', authed(resolvedGamification.getProfile));
  router.put('/api/v1/profile', authed(resolvedGamification.updateProfile));
  router.get('/api/v1/missions', authed(resolvedGamification.getMissions));
  router.post(
    '/api/v1/missions/<missionKey>/claim',
    (Request req, String missionKey) =>
        authed((r) => resolvedGamification.claimMission(r, missionKey))(req),
  );
  router.get(
    '/api/v1/achievements',
    authed(resolvedGamification.getAchievements),
  );
  router.get(
    '/api/v1/leaderboard',
    authed(resolvedGamification.getLeaderboard),
  );
  router.get('/api/v1/progress', authed(resolvedProgress.getProgress));

  // HSK, Lessons, Vocab, Grammar, Dialogue & Character
  router.get('/api/v1/hsk/levels', maybeAuthed(resolvedLessons.getHskLevels));
  router.get('/api/v1/lessons', maybeAuthed(resolvedLessons.getLessons));
  router.get(
    '/api/v1/lessons/<id>',
    (Request req, String id) =>
        maybeAuthed((r) => resolvedLessons.getLessonDetail(r, id))(req),
  );
  router.post(
    '/api/v1/lessons/<id>/complete',
    (Request req, String id) =>
        authed((r) => resolvedLessons.completeLesson(r, id))(req),
  );
  router.get('/api/v1/vocabularies', resolvedLessons.getVocabularies);
  router.get('/api/v1/grammar', resolvedLessons.getGrammar);
  router.get('/api/v1/dialogues', resolvedLessons.getDialogues);
  router.get('/api/v1/characters', resolvedCharacter.searchCharacters);
  router.get(
    '/api/v1/characters/<hanzi>',
    resolvedCharacter.getCharacterDetail,
  );

  // Quiz & SRS (JWT Required)
  router.get('/api/v1/quiz/arena', authed(resolvedQuiz.getArena));
  router.get(
    '/api/v1/quiz/lesson/<lessonId>',
    (Request req, String lessonId) =>
        authed((r) => resolvedQuiz.getLessonQuiz(r, lessonId))(req),
  );
  router.post('/api/v1/quiz/submit', authed(resolvedQuiz.submitQuiz));
  router.get('/api/v1/srs/due', authed(resolvedSrs.getDueCards));
  router.post('/api/v1/srs/review', authed(resolvedSrs.reviewCard));

  // AI Tutor & Gemini REST APIs (JWT Required)
  router.get(
    '/api/v1/ai/roleplay/scenarios',
    authed(resolvedAi.getRoleplayScenarios),
  );
  router.post('/api/v1/ai/roleplay/chat', authed(resolvedAi.roleplayChat));
  router.post(
    '/api/v1/ai/roleplay/complete',
    authed(resolvedAi.completeRoleplay),
  );
  router.post(
    '/api/v1/ai/writing/evaluate',
    authed(resolvedAi.evaluateWriting),
  );
  router.post('/api/v1/ai/grammar/check', authed(resolvedAi.checkGrammar));
  router.post('/api/v1/ai/hsk/estimate', authed(resolvedAi.estimateHsk));
  router.post('/api/v1/ai/hanzi/story', authed(resolvedAi.generateHanziStory));
  router.post(
    '/api/v1/ai/career/roadmap',
    authed(resolvedAi.generateCareerRoadmap),
  );

  // Catch-all 404 JSON response
  router.all('/<ignored|.*>', (Request request) {
    return JsonResponse.error(
      statusCode: 404,
      code: 'NOT_FOUND',
      message: 'Endpoint not found.',
    );
  });

  return const Pipeline()
      .addMiddleware(corsMiddleware(allowedOrigins: config.corsAllowedOrigins))
      .addMiddleware(loggingMiddleware(logSink: logSink))
      .addMiddleware(errorMiddleware())
      .addMiddleware(requestSizeMiddleware(maxBodyBytes: config.maxBodyBytes))
      .addMiddleware(rateLimitMiddleware(limiter: limiter))
      .addMiddleware(
        rateLimitMiddleware(
          limiter: resolvedAiLimiter,
          pathPrefix: 'api/v1/ai/',
        ),
      )
      .addHandler(router.call);
}
