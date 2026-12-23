import 'package:dio/dio.dart';

import '../../../core/errors/app_exception.dart';
import 'ai_tutor_remote_data_source.dart';
import 'roleplay_models.dart';

/// Repository contract for AI Roleplay & AI Tutor endpoints.
abstract interface class AiTutorRepository {
  Future<AiEnvelopeResult<List<RoleplayScenario>>> getRoleplayScenarios({
    int? hskLevel,
    CancelToken? cancelToken,
  });

  Future<AiEnvelopeResult<RoleplayAiReply>> sendRoleplayChat({
    required int scenarioId,
    required String message,
    required List<RoleplayHistoryTurn> history,
    int? hskLevel,
    CancelToken? cancelToken,
  });

  Future<RoleplayCompletionResult> completeRoleplay({
    required int scenarioId,
    required int turnsCompleted,
    CancelToken? cancelToken,
  });
}

/// Online-first [AiTutorRepository] backed by Dart Shelf Backend (`/api/v1/ai/*`).
class OnlineAiTutorRepository implements AiTutorRepository {
  OnlineAiTutorRepository({required this.remoteDataSource});

  final AiTutorRemoteDataSource remoteDataSource;
  static const int maxHistoryTurns = 20;

  @override
  Future<AiEnvelopeResult<List<RoleplayScenario>>> getRoleplayScenarios({
    int? hskLevel,
    CancelToken? cancelToken,
  }) {
    if (hskLevel != null && (hskLevel < 1 || hskLevel > 6)) {
      throw const AppException(
        'Cấp độ HSK phải nằm trong khoảng 1 đến 6.',
        type: AppErrorType.badRequest,
        code: 'INVALID_HSK_LEVEL',
      );
    }
    return remoteDataSource.fetchRoleplayScenarios(
      hskLevel: hskLevel,
      cancelToken: cancelToken,
    );
  }

  @override
  Future<AiEnvelopeResult<RoleplayAiReply>> sendRoleplayChat({
    required int scenarioId,
    required String message,
    required List<RoleplayHistoryTurn> history,
    int? hskLevel,
    CancelToken? cancelToken,
  }) {
    if (scenarioId <= 0) {
      throw const AppException(
        'Mã kịch bản Roleplay không hợp lệ.',
        type: AppErrorType.badRequest,
        code: 'INVALID_SCENARIO_ID',
      );
    }
    final cleaned = message.trim();
    if (cleaned.isEmpty) {
      throw const AppException(
        'Vui lòng nhập hoặc nói câu tiếng Trung trước khi gửi.',
        type: AppErrorType.badRequest,
        code: 'INVALID_MESSAGE',
      );
    }
    if (hskLevel != null && (hskLevel < 1 || hskLevel > 6)) {
      throw const AppException(
        'Cấp độ HSK phải nằm trong khoảng 1 đến 6.',
        type: AppErrorType.badRequest,
        code: 'INVALID_HSK_LEVEL',
      );
    }

    final trimmedHistory = history.length > maxHistoryTurns
        ? history.sublist(history.length - maxHistoryTurns)
        : history;

    return remoteDataSource.sendRoleplayChat(
      scenarioId: scenarioId,
      message: cleaned,
      history: trimmedHistory,
      hskLevel: hskLevel,
      cancelToken: cancelToken,
    );
  }

  @override
  Future<RoleplayCompletionResult> completeRoleplay({
    required int scenarioId,
    required int turnsCompleted,
    CancelToken? cancelToken,
  }) {
    if (scenarioId <= 0) {
      throw const AppException(
        'Mã kịch bản Roleplay không hợp lệ.',
        type: AppErrorType.badRequest,
        code: 'INVALID_SCENARIO_ID',
      );
    }
    if (turnsCompleted < 1 || turnsCompleted > 50) {
      throw const AppException(
        'Cần hoàn thành ít nhất 1 lượt hội thoại trước khi nhận XP.',
        type: AppErrorType.badRequest,
        code: 'INVALID_TURNS_COMPLETED',
      );
    }
    return remoteDataSource.completeRoleplay(
      scenarioId: scenarioId,
      turnsCompleted: turnsCompleted,
      cancelToken: cancelToken,
    );
  }
}
