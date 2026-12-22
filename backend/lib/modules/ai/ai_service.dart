import '../../core/errors/api_exception.dart';
import '../../core/http/request_validators.dart';
import 'ai_cache.dart';
import 'ai_dtos.dart';
import 'ai_prompts.dart';
import 'ai_repository.dart';
import 'gemini_service.dart';

/// Business logic for all 8 `/api/v1/ai/*` endpoints.
class AiService {
  AiService({
    required GeminiService geminiService,
    required AiRoleplayStore repository,
    AiResponseCache? cache,
    this.roleplayXpCooldown = const Duration(seconds: 10),
    this.maxRoleplayAwardsPerHour = 10,
    DateTime Function()? nowProvider,
  }) : _gemini = geminiService,
       _repo = repository,
       _cache = cache ?? AiResponseCache(),
       _now = nowProvider ?? (() => DateTime.now().toUtc());

  final GeminiService _gemini;
  final AiRoleplayStore _repo;
  final AiResponseCache _cache;
  final Duration roleplayXpCooldown;
  final int maxRoleplayAwardsPerHour;
  final DateTime Function() _now;

  static const int xpPerRoleplayTurn = 10;
  static const int maxRoleplayXpPerCompletion = 50;
  static const int maxTextLength = 4000;
  static const int maxHistoryTurns = 20;

  final Map<String, List<DateTime>> _xpAwardTimestampsByUser = {};

  /// 1. GET /api/v1/ai/roleplay/scenarios?hskLevel=1..6
  Future<AiServiceResult> getRoleplayScenarios({String? hskLevelRaw}) async {
    final hskLevel = RequestValidators.parseOptionalHskLevel(hskLevelRaw);
    final hasDbScenarios = await _repo.hasAnyRoleplayScenarios();

    if (hasDbScenarios) {
      final scenarios = await _repo.listRoleplayScenarios(hskLevel: hskLevel);
      return AiServiceResult(
        data: scenarios.map((s) => s.toJson()).toList(),
        isFallback: false,
      );
    }

    final defaults = AiPrompts.defaultRoleplayScenarios
        .where((s) => hskLevel == null || s.hskLevel == hskLevel)
        .map((s) => s.toJson())
        .toList();
    return AiServiceResult(
      data: defaults,
      isFallback: true,
      message: 'Default roleplay scenarios returned (database table is empty).',
    );
  }

  /// 2. POST /api/v1/ai/roleplay/chat (intentionally NOT cached)
  Future<AiServiceResult> roleplayChat({
    required String userId,
    required Map<String, dynamic> body,
  }) async {
    final scenarioId = _requirePositiveInt(
      body['scenarioId'],
      field: 'scenarioId',
      code: 'INVALID_SCENARIO_ID',
    );
    final message = _requireText(
      body['message'],
      field: 'message',
      code: 'INVALID_MESSAGE',
      maxLength: 1000,
    );
    final scenario = await _resolveScenario(scenarioId);
    final hskLevel =
        _parseOptionalBodyHskLevel(body['hskLevel']) ?? scenario.hskLevel;
    final history = _parseHistory(body['history']);

    final aiResult = await _gemini.generateJson(
      systemPrompt: AiPrompts.roleplaySystemPrompt,
      userPrompt: AiPrompts.roleplayUserPrompt(
        scenario: scenario,
        message: message,
        history: history,
        hskLevel: hskLevel,
      ),
      temperature: 0.6,
    );

    if (aiResult.isFallback || aiResult.data == null) {
      return AiServiceResult(
        data: AiResponseNormalizer.fallbackRoleplayChat(
          scenario: scenario,
          reason: aiResult.fallbackReason ?? 'UPSTREAM_UNAVAILABLE',
        ),
        isFallback: true,
        message: AiResponseNormalizer.fallbackMessage,
      );
    }

    try {
      final normalized = AiResponseNormalizer.normalizeRoleplayChat(
        aiResult.data!,
      );
      return AiServiceResult(data: normalized, isFallback: false);
    } on FormatException {
      return AiServiceResult(
        data: AiResponseNormalizer.fallbackRoleplayChat(
          scenario: scenario,
          reason: 'INVALID_AI_JSON',
        ),
        isFallback: true,
        message: AiResponseNormalizer.fallbackMessage,
      );
    }
  }

  /// 3. POST /api/v1/ai/roleplay/complete (awards real XP in PostgreSQL)
  Future<AiServiceResult> completeRoleplay({
    required String userId,
    required Map<String, dynamic> body,
  }) async {
    final scenarioId = _requirePositiveInt(
      body['scenarioId'],
      field: 'scenarioId',
      code: 'INVALID_SCENARIO_ID',
    );
    final turnsCompleted = _requirePositiveInt(
      body['turnsCompleted'],
      field: 'turnsCompleted',
      code: 'INVALID_TURNS_COMPLETED',
      maxValue: 50,
    );

    // Ensure scenario exists in DB or default catalog (when DB is empty).
    await _resolveScenario(scenarioId);

    _enforceRoleplayXpCooldown(userId);

    final xpEarned = (turnsCompleted * xpPerRoleplayTurn).clamp(
      xpPerRoleplayTurn,
      maxRoleplayXpPerCompletion,
    );

    final updated = await _repo.awardRoleplayXp(
      userId: userId,
      xpEarned: xpEarned,
    );

    return AiServiceResult(
      data: {
        'scenarioId': scenarioId,
        'turnsCompleted': turnsCompleted,
        'xpEarned': xpEarned,
        'totalXp': updated.totalXp,
        'level': updated.level,
      },
      isFallback: false,
      message: 'Roleplay completed and XP awarded.',
    );
  }

  /// 4. POST /api/v1/ai/writing/evaluate (user-scoped cache)
  Future<AiServiceResult> evaluateWriting({
    required String userId,
    required Map<String, dynamic> body,
  }) async {
    final text = _requireText(
      body['text'],
      field: 'text',
      code: 'INVALID_TEXT',
      maxLength: maxTextLength,
    );
    final topic = _optionalText(body['topic'], maxLength: 200);
    final hskLevel = _parseOptionalBodyHskLevel(body['hskLevel']) ?? 3;

    final cacheKey = await AiResponseCache.userScopedKey(
      userId: userId,
      namespace: 'writing_evaluate',
      payload: {'text': text, 'topic': topic ?? '', 'hskLevel': hskLevel},
    );
    final cached = _cache.get(cacheKey);
    if (cached != null) {
      return AiServiceResult(data: cached, isFallback: false);
    }

    final aiResult = await _gemini.generateJson(
      systemPrompt: AiPrompts.writingSystemPrompt,
      userPrompt: AiPrompts.writingUserPrompt(
        text: text,
        topic: topic,
        hskLevel: hskLevel,
      ),
      temperature: 0.3,
    );

    if (aiResult.isFallback || aiResult.data == null) {
      return AiServiceResult(
        data: AiResponseNormalizer.fallbackWritingEvaluation(
          originalText: text,
          reason: aiResult.fallbackReason ?? 'UPSTREAM_UNAVAILABLE',
        ),
        isFallback: true,
        message: AiResponseNormalizer.fallbackMessage,
      );
    }

    try {
      final normalized = AiResponseNormalizer.normalizeWritingEvaluation(
        aiResult.data!,
        text,
      );
      _cache.set(cacheKey, normalized);
      return AiServiceResult(data: normalized, isFallback: false);
    } on FormatException {
      return AiServiceResult(
        data: AiResponseNormalizer.fallbackWritingEvaluation(
          originalText: text,
          reason: 'INVALID_AI_JSON',
        ),
        isFallback: true,
        message: AiResponseNormalizer.fallbackMessage,
      );
    }
  }

  /// 5. POST /api/v1/ai/grammar/check (user-scoped cache, canonical `correction` key)
  Future<AiServiceResult> checkGrammar({
    required String userId,
    required Map<String, dynamic> body,
  }) async {
    final text = _requireText(
      body['text'],
      field: 'text',
      code: 'INVALID_TEXT',
      maxLength: 1000,
    );
    final hskLevel = _parseOptionalBodyHskLevel(body['hskLevel']) ?? 3;

    final cacheKey = await AiResponseCache.userScopedKey(
      userId: userId,
      namespace: 'grammar_check',
      payload: {'text': text, 'hskLevel': hskLevel},
    );
    final cached = _cache.get(cacheKey);
    if (cached != null) {
      return AiServiceResult(data: cached, isFallback: false);
    }

    final aiResult = await _gemini.generateJson(
      systemPrompt: AiPrompts.grammarSystemPrompt,
      userPrompt: AiPrompts.grammarUserPrompt(text: text, hskLevel: hskLevel),
      temperature: 0.2,
    );

    if (aiResult.isFallback || aiResult.data == null) {
      return AiServiceResult(
        data: AiResponseNormalizer.fallbackGrammarCheck(
          originalText: text,
          reason: aiResult.fallbackReason ?? 'UPSTREAM_UNAVAILABLE',
        ),
        isFallback: true,
        message: AiResponseNormalizer.fallbackMessage,
      );
    }

    try {
      final normalized = AiResponseNormalizer.normalizeGrammarCheck(
        aiResult.data!,
        text,
      );
      _cache.set(cacheKey, normalized);
      return AiServiceResult(data: normalized, isFallback: false);
    } on FormatException {
      return AiServiceResult(
        data: AiResponseNormalizer.fallbackGrammarCheck(
          originalText: text,
          reason: 'INVALID_AI_JSON',
        ),
        isFallback: true,
        message: AiResponseNormalizer.fallbackMessage,
      );
    }
  }

  /// 6. POST /api/v1/ai/hsk/estimate (user-scoped cache)
  Future<AiServiceResult> estimateHsk({
    required String userId,
    required Map<String, dynamic> body,
  }) async {
    final sampleText = _requireText(
      body['sampleText'],
      field: 'sampleText',
      code: 'INVALID_SAMPLE_TEXT',
      maxLength: maxTextLength,
    );
    final selfAssessedLevel = _parseOptionalBodyHskLevel(
      body['selfAssessedLevel'],
    );
    final vocabCount = _parseOptionalNonNegativeInt(
      body['vocabCount'],
      field: 'vocabCount',
      code: 'INVALID_VOCAB_COUNT',
      maxValue: 20000,
    );

    final cacheKey = await AiResponseCache.userScopedKey(
      userId: userId,
      namespace: 'hsk_estimate',
      payload: {
        'sampleText': sampleText,
        'selfAssessedLevel': selfAssessedLevel,
        'vocabCount': vocabCount,
      },
    );
    final cached = _cache.get(cacheKey);
    if (cached != null) {
      return AiServiceResult(data: cached, isFallback: false);
    }

    final aiResult = await _gemini.generateJson(
      systemPrompt: AiPrompts.hskEstimateSystemPrompt,
      userPrompt: AiPrompts.hskEstimateUserPrompt(
        sampleText: sampleText,
        selfAssessedLevel: selfAssessedLevel,
        vocabCount: vocabCount,
      ),
      temperature: 0.2,
    );

    if (aiResult.isFallback || aiResult.data == null) {
      return AiServiceResult(
        data: AiResponseNormalizer.fallbackHskEstimate(
          reason: aiResult.fallbackReason ?? 'UPSTREAM_UNAVAILABLE',
        ),
        isFallback: true,
        message: AiResponseNormalizer.fallbackMessage,
      );
    }

    try {
      final normalized = AiResponseNormalizer.normalizeHskEstimate(
        aiResult.data!,
      );
      _cache.set(cacheKey, normalized);
      return AiServiceResult(data: normalized, isFallback: false);
    } on FormatException {
      return AiServiceResult(
        data: AiResponseNormalizer.fallbackHskEstimate(
          reason: 'INVALID_AI_JSON',
        ),
        isFallback: true,
        message: AiResponseNormalizer.fallbackMessage,
      );
    }
  }

  /// 7. POST /api/v1/ai/hanzi/story (shared reference cache by normalized Hanzi)
  Future<AiServiceResult> generateHanziStory({
    required String userId,
    required Map<String, dynamic> body,
  }) async {
    final hanzi = _requireText(
      body['hanzi'],
      field: 'hanzi',
      code: 'INVALID_HANZI',
      maxLength: 10,
    );

    final cacheKey = await AiResponseCache.sharedKey(
      namespace: 'hanzi_story',
      payload: hanzi,
    );
    final cached = _cache.get(cacheKey);
    if (cached != null) {
      return AiServiceResult(data: cached, isFallback: false);
    }

    final aiResult = await _gemini.generateJson(
      systemPrompt: AiPrompts.hanziStorySystemPrompt,
      userPrompt: AiPrompts.hanziStoryUserPrompt(hanzi: hanzi),
      temperature: 0.5,
    );

    if (aiResult.isFallback || aiResult.data == null) {
      return AiServiceResult(
        data: AiResponseNormalizer.fallbackHanziStory(
          hanzi: hanzi,
          reason: aiResult.fallbackReason ?? 'UPSTREAM_UNAVAILABLE',
        ),
        isFallback: true,
        message: AiResponseNormalizer.fallbackMessage,
      );
    }

    try {
      final normalized = AiResponseNormalizer.normalizeHanziStory(
        aiResult.data!,
        hanzi,
      );
      _cache.set(cacheKey, normalized);
      return AiServiceResult(data: normalized, isFallback: false);
    } on FormatException {
      return AiServiceResult(
        data: AiResponseNormalizer.fallbackHanziStory(
          hanzi: hanzi,
          reason: 'INVALID_AI_JSON',
        ),
        isFallback: true,
        message: AiResponseNormalizer.fallbackMessage,
      );
    }
  }

  /// 8. POST /api/v1/ai/career/roadmap (user-scoped cache)
  Future<AiServiceResult> generateCareerRoadmap({
    required String userId,
    required Map<String, dynamic> body,
  }) async {
    final targetRole = _requireText(
      body['targetRole'],
      field: 'targetRole',
      code: 'INVALID_TARGET_ROLE',
      maxLength: 150,
    );
    final currentHskLevel = _parseRequiredBodyHskLevel(body['currentHskLevel']);
    final weeklyHours =
        _parseOptionalPositiveInt(
          body['weeklyHours'],
          field: 'weeklyHours',
          code: 'INVALID_WEEKLY_HOURS',
          maxValue: 80,
        ) ??
        5;
    final goalTimelineMonths =
        _parseOptionalPositiveInt(
          body['goalTimelineMonths'],
          field: 'goalTimelineMonths',
          code: 'INVALID_GOAL_TIMELINE_MONTHS',
          maxValue: 60,
        ) ??
        6;

    final cacheKey = await AiResponseCache.userScopedKey(
      userId: userId,
      namespace: 'career_roadmap',
      payload: {
        'targetRole': targetRole,
        'currentHskLevel': currentHskLevel,
        'weeklyHours': weeklyHours,
        'goalTimelineMonths': goalTimelineMonths,
      },
    );
    final cached = _cache.get(cacheKey);
    if (cached != null) {
      return AiServiceResult(data: cached, isFallback: false);
    }

    final aiResult = await _gemini.generateJson(
      systemPrompt: AiPrompts.careerRoadmapSystemPrompt,
      userPrompt: AiPrompts.careerRoadmapUserPrompt(
        targetRole: targetRole,
        currentHskLevel: currentHskLevel,
        weeklyHours: weeklyHours,
        goalTimelineMonths: goalTimelineMonths,
      ),
      temperature: 0.4,
    );

    if (aiResult.isFallback || aiResult.data == null) {
      return AiServiceResult(
        data: AiResponseNormalizer.fallbackCareerRoadmap(
          targetRole: targetRole,
          currentHskLevel: currentHskLevel,
          reason: aiResult.fallbackReason ?? 'UPSTREAM_UNAVAILABLE',
        ),
        isFallback: true,
        message: AiResponseNormalizer.fallbackMessage,
      );
    }

    try {
      final normalized = AiResponseNormalizer.normalizeCareerRoadmap(
        aiResult.data!,
        targetRole: targetRole,
        currentHskLevel: currentHskLevel,
      );
      _cache.set(cacheKey, normalized);
      return AiServiceResult(data: normalized, isFallback: false);
    } on FormatException {
      return AiServiceResult(
        data: AiResponseNormalizer.fallbackCareerRoadmap(
          targetRole: targetRole,
          currentHskLevel: currentHskLevel,
          reason: 'INVALID_AI_JSON',
        ),
        isFallback: true,
        message: AiResponseNormalizer.fallbackMessage,
      );
    }
  }

  Future<RoleplayScenarioDto> _resolveScenario(int scenarioId) async {
    final hasDbScenarios = await _repo.hasAnyRoleplayScenarios();
    if (hasDbScenarios) {
      final found = await _repo.findRoleplayScenarioById(scenarioId);
      if (found == null) {
        throw ApiException.notFound(
          'Roleplay scenario $scenarioId not found.',
          code: 'SCENARIO_NOT_FOUND',
        );
      }
      return found;
    }

    for (final s in AiPrompts.defaultRoleplayScenarios) {
      if (s.id == scenarioId) return s;
    }
    throw ApiException.notFound(
      'Roleplay scenario $scenarioId not found.',
      code: 'SCENARIO_NOT_FOUND',
    );
  }

  void _enforceRoleplayXpCooldown(String userId) {
    final now = _now();
    final oneHourAgo = now.subtract(const Duration(hours: 1));
    final timestamps = _xpAwardTimestampsByUser.putIfAbsent(userId, () => []);
    timestamps.removeWhere((t) => t.isBefore(oneHourAgo));

    if (timestamps.isNotEmpty &&
        now.difference(timestamps.last) < roleplayXpCooldown) {
      throw const ApiException(
        statusCode: 429,
        code: 'ROLEPLAY_XP_COOLDOWN',
        message: 'Please wait before claiming roleplay XP again.',
      );
    }
    if (timestamps.length >= maxRoleplayAwardsPerHour) {
      throw const ApiException(
        statusCode: 429,
        code: 'ROLEPLAY_XP_RATE_LIMITED',
        message:
            'Hourly roleplay XP claim limit reached. Please try again later.',
      );
    }
    timestamps.add(now);
  }

  static String _requireText(
    Object? raw, {
    required String field,
    required String code,
    required int maxLength,
  }) {
    if (raw is! String) {
      throw ApiException.badRequest('$field must be a string.', code: code);
    }
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw ApiException.badRequest('$field must not be empty.', code: code);
    }
    if (trimmed.length > maxLength) {
      throw ApiException.badRequest(
        '$field must not exceed $maxLength characters.',
        code: code,
      );
    }
    return trimmed;
  }

  static String? _optionalText(Object? raw, {required int maxLength}) {
    if (raw == null) return null;
    if (raw is! String) {
      throw ApiException.badRequest(
        'Optional text field must be a string.',
        code: 'INVALID_TEXT',
      );
    }
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.length > maxLength) {
      throw ApiException.badRequest(
        'Optional text field must not exceed $maxLength characters.',
        code: 'INVALID_TEXT',
      );
    }
    return trimmed;
  }

  static int _requirePositiveInt(
    Object? raw, {
    required String field,
    required String code,
    int? maxValue,
  }) {
    final parsed = raw is int ? raw : int.tryParse('${raw ?? ''}');
    if (parsed == null || parsed <= 0) {
      throw ApiException.badRequest(
        '$field must be a positive integer.',
        code: code,
      );
    }
    if (maxValue != null && parsed > maxValue) {
      throw ApiException.badRequest(
        '$field must not exceed $maxValue.',
        code: code,
      );
    }
    return parsed;
  }

  static int? _parseOptionalPositiveInt(
    Object? raw, {
    required String field,
    required String code,
    int? maxValue,
  }) {
    if (raw == null) return null;
    return _requirePositiveInt(
      raw,
      field: field,
      code: code,
      maxValue: maxValue,
    );
  }

  static int? _parseOptionalNonNegativeInt(
    Object? raw, {
    required String field,
    required String code,
    int? maxValue,
  }) {
    if (raw == null) return null;
    final parsed = raw is int ? raw : int.tryParse('$raw');
    if (parsed == null || parsed < 0) {
      throw ApiException.badRequest(
        '$field must be a non-negative integer.',
        code: code,
      );
    }
    if (maxValue != null && parsed > maxValue) {
      throw ApiException.badRequest(
        '$field must not exceed $maxValue.',
        code: code,
      );
    }
    return parsed;
  }

  static int _parseRequiredBodyHskLevel(Object? raw) {
    final parsed = _parseOptionalBodyHskLevel(raw);
    if (parsed == null) {
      throw ApiException.badRequest(
        'currentHskLevel must be between 1 and 6.',
        code: 'INVALID_HSK_LEVEL',
      );
    }
    return parsed;
  }

  static int? _parseOptionalBodyHskLevel(Object? raw) {
    if (raw == null) return null;
    final parsed = raw is int ? raw : int.tryParse('$raw');
    if (parsed == null || parsed < 1 || parsed > 6) {
      throw ApiException.badRequest(
        'hskLevel must be between 1 and 6.',
        code: 'INVALID_HSK_LEVEL',
      );
    }
    return parsed;
  }

  static List<Map<String, String>> _parseHistory(Object? raw) {
    if (raw == null) return const [];
    if (raw is! List) {
      throw ApiException.badRequest(
        'history must be a list of messages.',
        code: 'INVALID_HISTORY',
      );
    }
    if (raw.length > maxHistoryTurns) {
      throw ApiException.badRequest(
        'history must not exceed $maxHistoryTurns messages.',
        code: 'INVALID_HISTORY',
      );
    }

    final result = <Map<String, String>>[];
    for (final item in raw) {
      if (item is! Map) {
        throw ApiException.badRequest(
          'Each history item must be an object with role and content.',
          code: 'INVALID_HISTORY',
        );
      }
      final role = (item['role'] ?? '').toString().trim().toLowerCase();
      final content = (item['content'] ?? '').toString().trim();
      if ((role != 'user' && role != 'assistant') || content.isEmpty) {
        throw ApiException.badRequest(
          'History item must have role "user" or "assistant" and non-empty content.',
          code: 'INVALID_HISTORY',
        );
      }
      result.add({'role': role, 'content': content});
    }
    return result;
  }
}
