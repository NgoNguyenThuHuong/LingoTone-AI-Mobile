import 'package:dio/dio.dart';

import '../../../core/errors/app_exception.dart';
import 'ai_tools_models.dart';
import 'ai_tutor_remote_data_source.dart';
import 'roleplay_models.dart';

/// Repository contract for the 4 AI Tutor tools (`ISS-11`):
/// Writing Coach, Grammar Check, HSK Estimator, and Career Roadmap.
abstract interface class AiToolsRepository {
  Future<AiEnvelopeResult<WritingEvaluationResult>> evaluateWriting({
    required String text,
    String? topic,
    int? hskLevel,
    CancelToken? cancelToken,
  });

  Future<AiEnvelopeResult<GrammarCheckResult>> checkGrammar({
    required String text,
    int? hskLevel,
    CancelToken? cancelToken,
  });

  Future<AiEnvelopeResult<HskEstimateResult>> estimateHsk({
    required String sampleText,
    int? selfAssessedLevel,
    int? vocabCount,
    CancelToken? cancelToken,
  });

  Future<AiEnvelopeResult<CareerRoadmapResult>> generateCareerRoadmap({
    required String targetRole,
    required int currentHskLevel,
    int? weeklyHours,
    int? goalTimelineMonths,
    CancelToken? cancelToken,
  });
}

/// Online-first [AiToolsRepository] backed by Dart Shelf Backend (`/api/v1/ai/*`).
class OnlineAiToolsRepository implements AiToolsRepository {
  OnlineAiToolsRepository({required this.remoteDataSource});

  final AiTutorRemoteDataSource remoteDataSource;

  static const int maxWritingTextLength = 4000;
  static const int maxWritingTopicLength = 200;
  static const int maxGrammarTextLength = 1000;
  static const int maxSampleTextLength = 4000;
  static const int maxVocabCount = 20000;
  static const int maxTargetRoleLength = 150;
  static const int maxWeeklyHours = 80;
  static const int maxTimelineMonths = 60;

  @override
  Future<AiEnvelopeResult<WritingEvaluationResult>> evaluateWriting({
    required String text,
    String? topic,
    int? hskLevel,
    CancelToken? cancelToken,
  }) {
    final cleanedText = text.trim();
    if (cleanedText.isEmpty) {
      throw const AppException(
        'Vui lòng nhập đoạn văn tiếng Trung cần chấm điểm.',
        type: AppErrorType.badRequest,
        code: 'INVALID_TEXT',
      );
    }
    if (cleanedText.length > maxWritingTextLength) {
      throw const AppException(
        'Bài viết không được vượt quá $maxWritingTextLength ký tự.',
        type: AppErrorType.badRequest,
        code: 'INVALID_TEXT',
      );
    }

    final cleanedTopic = topic?.trim();
    if (cleanedTopic != null && cleanedTopic.length > maxWritingTopicLength) {
      throw const AppException(
        'Chủ đề không được vượt quá $maxWritingTopicLength ký tự.',
        type: AppErrorType.badRequest,
        code: 'INVALID_TEXT',
      );
    }

    _validateOptionalHskLevel(hskLevel);

    return remoteDataSource.evaluateWriting(
      text: cleanedText,
      topic: (cleanedTopic == null || cleanedTopic.isEmpty)
          ? null
          : cleanedTopic,
      hskLevel: hskLevel,
      cancelToken: cancelToken,
    );
  }

  @override
  Future<AiEnvelopeResult<GrammarCheckResult>> checkGrammar({
    required String text,
    int? hskLevel,
    CancelToken? cancelToken,
  }) {
    final cleanedText = text.trim();
    if (cleanedText.isEmpty) {
      throw const AppException(
        'Vui lòng nhập câu tiếng Trung cần kiểm tra ngữ pháp.',
        type: AppErrorType.badRequest,
        code: 'INVALID_TEXT',
      );
    }
    if (cleanedText.length > maxGrammarTextLength) {
      throw const AppException(
        'Câu cần kiểm tra không được vượt quá $maxGrammarTextLength ký tự.',
        type: AppErrorType.badRequest,
        code: 'INVALID_TEXT',
      );
    }

    _validateOptionalHskLevel(hskLevel);

    return remoteDataSource.checkGrammar(
      text: cleanedText,
      hskLevel: hskLevel,
      cancelToken: cancelToken,
    );
  }

  @override
  Future<AiEnvelopeResult<HskEstimateResult>> estimateHsk({
    required String sampleText,
    int? selfAssessedLevel,
    int? vocabCount,
    CancelToken? cancelToken,
  }) {
    final cleanedSample = sampleText.trim();
    if (cleanedSample.isEmpty) {
      throw const AppException(
        'Vui lòng nhập đoạn văn mẫu tiếng Trung để ước lượng HSK.',
        type: AppErrorType.badRequest,
        code: 'INVALID_SAMPLE_TEXT',
      );
    }
    if (cleanedSample.length > maxSampleTextLength) {
      throw const AppException(
        'Đoạn văn mẫu không được vượt quá $maxSampleTextLength ký tự.',
        type: AppErrorType.badRequest,
        code: 'INVALID_SAMPLE_TEXT',
      );
    }

    _validateOptionalHskLevel(selfAssessedLevel);

    if (vocabCount != null && (vocabCount < 0 || vocabCount > maxVocabCount)) {
      throw const AppException(
        'Số từ vựng ước tính phải từ 0 đến $maxVocabCount.',
        type: AppErrorType.badRequest,
        code: 'INVALID_VOCAB_COUNT',
      );
    }

    return remoteDataSource.estimateHsk(
      sampleText: cleanedSample,
      selfAssessedLevel: selfAssessedLevel,
      vocabCount: vocabCount,
      cancelToken: cancelToken,
    );
  }

  @override
  Future<AiEnvelopeResult<CareerRoadmapResult>> generateCareerRoadmap({
    required String targetRole,
    required int currentHskLevel,
    int? weeklyHours,
    int? goalTimelineMonths,
    CancelToken? cancelToken,
  }) {
    final cleanedRole = targetRole.trim();
    if (cleanedRole.isEmpty) {
      throw const AppException(
        'Vui lòng nhập vị trí hoặc ngành nghề mục tiêu.',
        type: AppErrorType.badRequest,
        code: 'INVALID_TARGET_ROLE',
      );
    }
    if (cleanedRole.length > maxTargetRoleLength) {
      throw const AppException(
        'Tên nghề nghiệp mục tiêu không được vượt quá $maxTargetRoleLength ký tự.',
        type: AppErrorType.badRequest,
        code: 'INVALID_TARGET_ROLE',
      );
    }

    if (currentHskLevel < 1 || currentHskLevel > 6) {
      throw const AppException(
        'Cấp độ HSK hiện tại phải nằm trong khoảng 1 đến 6.',
        type: AppErrorType.badRequest,
        code: 'INVALID_HSK_LEVEL',
      );
    }

    if (weeklyHours != null &&
        (weeklyHours < 1 || weeklyHours > maxWeeklyHours)) {
      throw const AppException(
        'Số giờ học mỗi tuần phải từ 1 đến $maxWeeklyHours giờ.',
        type: AppErrorType.badRequest,
        code: 'INVALID_WEEKLY_HOURS',
      );
    }

    if (goalTimelineMonths != null &&
        (goalTimelineMonths < 1 || goalTimelineMonths > maxTimelineMonths)) {
      throw const AppException(
        'Thời gian mục tiêu phải từ 1 đến $maxTimelineMonths tháng.',
        type: AppErrorType.badRequest,
        code: 'INVALID_GOAL_TIMELINE_MONTHS',
      );
    }

    return remoteDataSource.generateCareerRoadmap(
      targetRole: cleanedRole,
      currentHskLevel: currentHskLevel,
      weeklyHours: weeklyHours,
      goalTimelineMonths: goalTimelineMonths,
      cancelToken: cancelToken,
    );
  }

  static void _validateOptionalHskLevel(int? hskLevel) {
    if (hskLevel != null && (hskLevel < 1 || hskLevel > 6)) {
      throw const AppException(
        'Cấp độ HSK phải nằm trong khoảng 1 đến 6.',
        type: AppErrorType.badRequest,
        code: 'INVALID_HSK_LEVEL',
      );
    }
  }
}
