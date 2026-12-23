import 'package:dio/dio.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/dio_api_client.dart';
import 'ai_tools_models.dart';
import 'roleplay_models.dart';

/// Online-first remote data source for AI Tutor endpoints (`/api/v1/ai/*`).
///
/// Never calls Google Gemini directly from Flutter; always communicates with
/// the Dart Shelf Backend and preserves `isFallback` transparently.
class AiTutorRemoteDataSource {
  AiTutorRemoteDataSource({required this.apiClient});

  final DioApiClient apiClient;

  Future<AiEnvelopeResult<List<RoleplayScenario>>> fetchRoleplayScenarios({
    int? hskLevel,
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<List<RoleplayScenario>>(
      'GET',
      ApiEndpoints.aiRoleplayScenarios,
      queryParameters: hskLevel == null ? null : {'hskLevel': hskLevel},
      cancelToken: cancelToken,
      parser: (data) {
        if (data is! List) {
          throw const AppException(
            'Danh sách kịch bản Roleplay không đúng định dạng.',
            type: AppErrorType.invalidResponse,
          );
        }
        return data
            .map((item) => RoleplayScenario.fromJson(_expectMap(item)))
            .toList();
      },
    );

    return AiEnvelopeResult<List<RoleplayScenario>>(
      data: envelope.data,
      isFallback: envelope.isFallback,
      message: envelope.message,
    );
  }

  Future<AiEnvelopeResult<RoleplayAiReply>> sendRoleplayChat({
    required int scenarioId,
    required String message,
    required List<RoleplayHistoryTurn> history,
    int? hskLevel,
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<Map<String, dynamic>>(
      'POST',
      ApiEndpoints.aiRoleplayChat,
      body: {
        'scenarioId': scenarioId,
        'message': message,
        'history': history.map((h) => h.toJson()).toList(),
        'hskLevel': ?hskLevel,
      },
      cancelToken: cancelToken,
      parser: _expectMap,
    );

    final reply = RoleplayAiReply.fromJson(
      envelope.data,
      isFallback: envelope.isFallback,
    );
    return AiEnvelopeResult<RoleplayAiReply>(
      data: reply,
      isFallback: envelope.isFallback || reply.isFallback,
      message: envelope.message,
    );
  }

  /// Sends `POST /api/v1/ai/roleplay/complete` to persist real XP to PostgreSQL.
  Future<RoleplayCompletionResult> completeRoleplay({
    required int scenarioId,
    required int turnsCompleted,
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<RoleplayCompletionResult>(
      'POST',
      ApiEndpoints.aiRoleplayComplete,
      body: {'scenarioId': scenarioId, 'turnsCompleted': turnsCompleted},
      cancelToken: cancelToken,
      parser: (data) => RoleplayCompletionResult.fromJson(_expectMap(data)),
    );
    return envelope.data;
  }

  /// Calls `POST /api/v1/ai/writing/evaluate` and preserves `isFallback`.
  Future<AiEnvelopeResult<WritingEvaluationResult>> evaluateWriting({
    required String text,
    String? topic,
    int? hskLevel,
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<Map<String, dynamic>>(
      'POST',
      ApiEndpoints.aiWritingEvaluate,
      body: {'text': text, 'topic': ?topic, 'hskLevel': ?hskLevel},
      cancelToken: cancelToken,
      parser: _expectMap,
    );

    final result = WritingEvaluationResult.fromJson(
      envelope.data,
      isFallback: envelope.isFallback,
    );
    return AiEnvelopeResult<WritingEvaluationResult>(
      data: result,
      isFallback: envelope.isFallback || result.isFallback,
      message: envelope.message,
    );
  }

  /// Calls `POST /api/v1/ai/grammar/check` and preserves `isFallback`.
  Future<AiEnvelopeResult<GrammarCheckResult>> checkGrammar({
    required String text,
    int? hskLevel,
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<Map<String, dynamic>>(
      'POST',
      ApiEndpoints.aiGrammarCheck,
      body: {'text': text, 'hskLevel': ?hskLevel},
      cancelToken: cancelToken,
      parser: _expectMap,
    );

    final result = GrammarCheckResult.fromJson(
      envelope.data,
      isFallback: envelope.isFallback,
    );
    return AiEnvelopeResult<GrammarCheckResult>(
      data: result,
      isFallback: envelope.isFallback || result.isFallback,
      message: envelope.message,
    );
  }

  /// Calls `POST /api/v1/ai/hsk/estimate` and preserves `isFallback`.
  Future<AiEnvelopeResult<HskEstimateResult>> estimateHsk({
    required String sampleText,
    int? selfAssessedLevel,
    int? vocabCount,
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<Map<String, dynamic>>(
      'POST',
      ApiEndpoints.aiHskEstimate,
      body: {
        'sampleText': sampleText,
        'selfAssessedLevel': ?selfAssessedLevel,
        'vocabCount': ?vocabCount,
      },
      cancelToken: cancelToken,
      parser: _expectMap,
    );

    final result = HskEstimateResult.fromJson(
      envelope.data,
      isFallback: envelope.isFallback,
    );
    return AiEnvelopeResult<HskEstimateResult>(
      data: result,
      isFallback: envelope.isFallback || result.isFallback,
      message: envelope.message,
    );
  }

  /// Calls `POST /api/v1/ai/career/roadmap` and preserves `isFallback`.
  Future<AiEnvelopeResult<CareerRoadmapResult>> generateCareerRoadmap({
    required String targetRole,
    required int currentHskLevel,
    int? weeklyHours,
    int? goalTimelineMonths,
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<Map<String, dynamic>>(
      'POST',
      ApiEndpoints.aiCareerRoadmap,
      body: {
        'targetRole': targetRole,
        'currentHskLevel': currentHskLevel,
        'weeklyHours': ?weeklyHours,
        'goalTimelineMonths': ?goalTimelineMonths,
      },
      cancelToken: cancelToken,
      parser: _expectMap,
    );

    final result = CareerRoadmapResult.fromJson(
      envelope.data,
      isFallback: envelope.isFallback,
    );
    return AiEnvelopeResult<CareerRoadmapResult>(
      data: result,
      isFallback: envelope.isFallback || result.isFallback,
      message: envelope.message,
    );
  }

  static Map<String, dynamic> _expectMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((key, value) => MapEntry(key.toString(), value));
    }
    throw const AppException(
      'Dữ liệu AI từ máy chủ không đúng định dạng.',
      type: AppErrorType.invalidResponse,
    );
  }
}
