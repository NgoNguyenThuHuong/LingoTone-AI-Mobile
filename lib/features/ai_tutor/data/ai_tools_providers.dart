import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../lessons/data/lessons_providers.dart';
import 'ai_tools_models.dart';
import 'ai_tools_repository.dart';
import 'roleplay_providers.dart';

final aiToolsRepositoryProvider = Provider<AiToolsRepository>((ref) {
  return OnlineAiToolsRepository(
    remoteDataSource: ref.watch(aiTutorRemoteDataSourceProvider),
  );
});

/// Shared immutable state for each AI Tutor analysis tool (`ISS-11`).
class AiToolState<T> {
  const AiToolState({
    this.result,
    this.isSubmitting = false,
    this.isFallback = false,
    this.fallbackBannerMessage,
    this.errorMessage,
  });

  final T? result;
  final bool isSubmitting;
  final bool isFallback;
  final String? fallbackBannerMessage;
  final String? errorMessage;

  bool get hasResult => result != null;

  AiToolState<T> copyWith({
    T? result,
    bool clearResult = false,
    bool? isSubmitting,
    bool? isFallback,
    String? fallbackBannerMessage,
    bool clearFallbackBanner = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AiToolState<T>(
      result: clearResult ? null : (result ?? this.result),
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isFallback: isFallback ?? this.isFallback,
      fallbackBannerMessage: clearFallbackBanner
          ? null
          : (fallbackBannerMessage ?? this.fallbackBannerMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Converts Backend `fallbackReason` into a clear Vietnamese user notice.
String friendlyAiFallbackNotice(String? reason, {required String toolName}) {
  return switch (reason) {
    'API_KEY_NOT_CONFIGURED' =>
      'Chế độ dự phòng (Fallback): Backend chưa cấu hình GEMINI_API_KEY nên $toolName chưa thể đánh giá bằng AI thật.',
    'UPSTREAM_RATE_LIMITED' => 'Chế độ dự phòng (Fallback): Dịch vụ Gemini AI đang quá tải (429). Vui lòng thử lại sau giây lát.',
    'UPSTREAM_TIMEOUT' => 'Chế độ dự phòng (Fallback): Kết nối tới Gemini AI quá thời gian chờ nên kết quả chưa được AI chấm.',
    'INVALID_AI_JSON' => 'Chế độ dự phòng (Fallback): Phản hồi AI chưa đúng định dạng chuẩn. Vui lòng thử gửi lại.',
    _ =>
      'Chế độ dự phòng (Fallback): Dịch vụ Gemini AI tạm thời không khả dụng — $toolName chưa thể trả kết quả đánh giá thật.',
  };
}

/// Controller for `WritingCoachPage` (`POST /api/v1/ai/writing/evaluate`).
class WritingCoachController
    extends Notifier<AiToolState<WritingEvaluationResult>> {
  @override
  AiToolState<WritingEvaluationResult> build() {
    ref.watch(authCacheScopeProvider);
    return const AiToolState<WritingEvaluationResult>();
  }

  Future<WritingEvaluationResult> evaluate({
    required String text,
    String? topic,
    int? hskLevel,
  }) async {
    if (state.isSubmitting) {
      throw const AppException(
        'AI đang chấm bài viết, vui lòng đợi.',
        type: AppErrorType.conflict,
        code: 'REQUEST_IN_PROGRESS',
      );
    }

    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final repo = ref.read(aiToolsRepositoryProvider);
      final envelope = await repo.evaluateWriting(
        text: text,
        topic: topic,
        hskLevel: hskLevel,
      );
      final data = envelope.data;
      final isFallback = envelope.isFallback || data.isFallback;

      state = AiToolState<WritingEvaluationResult>(
        result: data,
        isSubmitting: false,
        isFallback: isFallback,
        fallbackBannerMessage: isFallback
            ? friendlyAiFallbackNotice(
                data.fallbackReason,
                toolName: 'Writing Coach',
              )
            : null,
      );
      return data;
    } on AppException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      rethrow;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Không thể kết nối tới Writing Coach. Vui lòng thử lại.',
      );
      rethrow;
    }
  }

  void reset() {
    state = const AiToolState<WritingEvaluationResult>();
  }
}

final writingCoachControllerProvider =
    NotifierProvider<
      WritingCoachController,
      AiToolState<WritingEvaluationResult>
    >(WritingCoachController.new);

/// Controller for `GrammarCheckPage` (`POST /api/v1/ai/grammar/check`).
class GrammarCheckController extends Notifier<AiToolState<GrammarCheckResult>> {
  @override
  AiToolState<GrammarCheckResult> build() {
    ref.watch(authCacheScopeProvider);
    return const AiToolState<GrammarCheckResult>();
  }

  Future<GrammarCheckResult> check({
    required String text,
    int? hskLevel,
  }) async {
    if (state.isSubmitting) {
      throw const AppException(
        'AI đang kiểm tra ngữ pháp, vui lòng đợi.',
        type: AppErrorType.conflict,
        code: 'REQUEST_IN_PROGRESS',
      );
    }

    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final repo = ref.read(aiToolsRepositoryProvider);
      final envelope = await repo.checkGrammar(text: text, hskLevel: hskLevel);
      final data = envelope.data;
      final isFallback = envelope.isFallback || data.isFallback;

      state = AiToolState<GrammarCheckResult>(
        result: data,
        isSubmitting: false,
        isFallback: isFallback,
        fallbackBannerMessage: isFallback
            ? friendlyAiFallbackNotice(
                data.fallbackReason,
                toolName: 'Grammar Check',
              )
            : null,
      );
      return data;
    } on AppException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      rethrow;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Không thể kết nối tới Grammar Check. Vui lòng thử lại.',
      );
      rethrow;
    }
  }

  void reset() {
    state = const AiToolState<GrammarCheckResult>();
  }
}

final grammarCheckControllerProvider =
    NotifierProvider<GrammarCheckController, AiToolState<GrammarCheckResult>>(
      GrammarCheckController.new,
    );

/// Controller for `HskEstimatorPage` (`POST /api/v1/ai/hsk/estimate`).
class HskEstimatorController extends Notifier<AiToolState<HskEstimateResult>> {
  @override
  AiToolState<HskEstimateResult> build() {
    ref.watch(authCacheScopeProvider);
    return const AiToolState<HskEstimateResult>();
  }

  Future<HskEstimateResult> estimate({
    required String sampleText,
    int? selfAssessedLevel,
    int? vocabCount,
  }) async {
    if (state.isSubmitting) {
      throw const AppException(
        'AI đang ước lượng trình độ HSK, vui lòng đợi.',
        type: AppErrorType.conflict,
        code: 'REQUEST_IN_PROGRESS',
      );
    }

    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final repo = ref.read(aiToolsRepositoryProvider);
      final envelope = await repo.estimateHsk(
        sampleText: sampleText,
        selfAssessedLevel: selfAssessedLevel,
        vocabCount: vocabCount,
      );
      final data = envelope.data;
      final isFallback = envelope.isFallback || data.isFallback;

      state = AiToolState<HskEstimateResult>(
        result: data,
        isSubmitting: false,
        isFallback: isFallback,
        fallbackBannerMessage: isFallback
            ? friendlyAiFallbackNotice(
                data.fallbackReason,
                toolName: 'HSK Estimator',
              )
            : null,
      );
      return data;
    } on AppException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      rethrow;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Không thể kết nối tới HSK Estimator. Vui lòng thử lại.',
      );
      rethrow;
    }
  }

  void reset() {
    state = const AiToolState<HskEstimateResult>();
  }
}

final hskEstimatorControllerProvider =
    NotifierProvider<HskEstimatorController, AiToolState<HskEstimateResult>>(
      HskEstimatorController.new,
    );

/// Controller for `CareerRoadmapPage` (`POST /api/v1/ai/career/roadmap`).
class CareerRoadmapController
    extends Notifier<AiToolState<CareerRoadmapResult>> {
  @override
  AiToolState<CareerRoadmapResult> build() {
    ref.watch(authCacheScopeProvider);
    return const AiToolState<CareerRoadmapResult>();
  }

  Future<CareerRoadmapResult> generate({
    required String targetRole,
    required int currentHskLevel,
    int? weeklyHours,
    int? goalTimelineMonths,
  }) async {
    if (state.isSubmitting) {
      throw const AppException(
        'AI đang xây dựng lộ trình nghề nghiệp, vui lòng đợi.',
        type: AppErrorType.conflict,
        code: 'REQUEST_IN_PROGRESS',
      );
    }

    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final repo = ref.read(aiToolsRepositoryProvider);
      final envelope = await repo.generateCareerRoadmap(
        targetRole: targetRole,
        currentHskLevel: currentHskLevel,
        weeklyHours: weeklyHours,
        goalTimelineMonths: goalTimelineMonths,
      );
      final data = envelope.data;
      final isFallback = envelope.isFallback || data.isFallback;

      state = AiToolState<CareerRoadmapResult>(
        result: data,
        isSubmitting: false,
        isFallback: isFallback,
        fallbackBannerMessage: isFallback
            ? friendlyAiFallbackNotice(
                data.fallbackReason,
                toolName: 'Career Roadmap',
              )
            : null,
      );
      return data;
    } on AppException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      rethrow;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Không thể kết nối tới Career Roadmap. Vui lòng thử lại.',
      );
      rethrow;
    }
  }

  void reset() {
    state = const AiToolState<CareerRoadmapResult>();
  }
}

final careerRoadmapControllerProvider =
    NotifierProvider<CareerRoadmapController, AiToolState<CareerRoadmapResult>>(
      CareerRoadmapController.new,
    );
