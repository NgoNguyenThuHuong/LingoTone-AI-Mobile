import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/services/notification_service.dart';
import '../../lessons/data/lessons_providers.dart';
import '../domain/srs_scheduler.dart';
import 'srs_models.dart';
import 'srs_remote_data_source.dart';
import 'srs_repository.dart';

final srsRemoteDataSourceProvider = Provider<SrsRemoteDataSource>((ref) {
  return SrsRemoteDataSource(apiClient: ref.watch(dioApiClientProvider));
});

final srsRepositoryProvider = Provider<SrsRepository>((ref) {
  return OnlineSrsRepository(
    remoteDataSource: ref.watch(srsRemoteDataSourceProvider),
  );
});

/// In-memory cached list of SRS cards currently due for review (user-isolated).
class SrsDueNotifier extends AsyncNotifier<SrsDueResponse> {
  @override
  Future<SrsDueResponse> build() async {
    ref.watch(authCacheScopeProvider);
    final repo = ref.watch(srsRepositoryProvider);
    return repo.getDueCards();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(srsRepositoryProvider);
      return repo.getDueCards();
    });
  }
}

final srsDueProvider = AsyncNotifierProvider<SrsDueNotifier, SrsDueResponse>(
  SrsDueNotifier.new,
  retry: (_, _) => null,
);

/// Active SRS flashcard review session state consumed by `SrsFlashcardPage` (`ISS-23`).
class SrsSessionState {
  const SrsSessionState({
    required this.currentCard,
    required this.remainingDue,
    required this.initialTotalDue,
    this.reviewedCount = 0,
    this.totalXpGained = 0,
    this.isSubmitting = false,
    this.lastReviewResult,
    this.lastNotificationResult,
  });

  final SrsCard? currentCard;
  final int remainingDue;
  final int initialTotalDue;
  final int reviewedCount;
  final int totalXpGained;
  final bool isSubmitting;
  final SrsReviewResult? lastReviewResult;
  final NotificationActionResult? lastNotificationResult;

  bool get isAllDone => currentCard == null;

  double get progress {
    if (initialTotalDue <= 0) return isAllDone ? 1.0 : 0.0;
    return (reviewedCount / initialTotalDue).clamp(0.0, 1.0);
  }

  SrsSessionState copyWith({
    SrsCard? currentCard,
    bool clearCurrentCard = false,
    int? remainingDue,
    int? initialTotalDue,
    int? reviewedCount,
    int? totalXpGained,
    bool? isSubmitting,
    SrsReviewResult? lastReviewResult,
    NotificationActionResult? lastNotificationResult,
  }) {
    return SrsSessionState(
      currentCard: clearCurrentCard ? null : (currentCard ?? this.currentCard),
      remainingDue: remainingDue ?? this.remainingDue,
      initialTotalDue: initialTotalDue ?? this.initialTotalDue,
      reviewedCount: reviewedCount ?? this.reviewedCount,
      totalXpGained: totalXpGained ?? this.totalXpGained,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      lastReviewResult: lastReviewResult ?? this.lastReviewResult,
      lastNotificationResult:
          lastNotificationResult ?? this.lastNotificationResult,
    );
  }
}

/// Manages active SRS flashcard review flow, Backend sync, and Local Notification scheduling.
class SrsReviewSessionNotifier extends AsyncNotifier<SrsSessionState> {
  @override
  Future<SrsSessionState> build() async {
    ref.watch(authCacheScopeProvider);
    final repo = ref.watch(srsRepositoryProvider);
    final due = await repo.getDueCards();
    return SrsSessionState(
      currentCard: due.cards.isEmpty ? null : due.cards.first,
      remainingDue: due.totalDue,
      initialTotalDue: due.totalDue,
    );
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(srsRepositoryProvider);
      final due = await repo.getDueCards();
      return SrsSessionState(
        currentCard: due.cards.isEmpty ? null : due.cards.first,
        remainingDue: due.totalDue,
        initialTotalDue: due.totalDue,
      );
    });
  }

  /// Submits [rating] for the current card to PostgreSQL (`POST /api/v1/srs/review`),
  /// schedules the next SRS reminder notification, and advances to `nextCard`.
  ///
  /// Never fakes review success or XP when the server call fails.
  Future<SrsReviewResult> reviewCurrentCard(SrsRating rating) async {
    final current = state.value;
    if (current == null || current.currentCard == null) {
      throw const AppException(
        'Không có thẻ SRS nào đang chờ ôn tập.',
        type: AppErrorType.badRequest,
        code: 'NO_DUE_CARD',
      );
    }
    if (current.isSubmitting) {
      throw const AppException(
        'Đang gửi kết quả ôn tập, vui lòng đợi.',
        type: AppErrorType.conflict,
        code: 'REVIEW_IN_PROGRESS',
      );
    }

    final card = current.currentCard!;
    state = AsyncData(current.copyWith(isSubmitting: true));

    try {
      final repo = ref.read(srsRepositoryProvider);
      final result = await repo.reviewCard(cardId: card.id, rating: rating);

      final nextRemaining = result.nextCard == null
          ? 0
          : (current.remainingDue > 1 ? current.remainingDue - 1 : 1);

      // Schedule next review reminder using PostgreSQL-confirmed nextReviewAt.
      final notifResult = await ref
          .read(notificationServiceProvider)
          .scheduleSrsReviewReminder(
            nextReviewAt: result.nextReviewAt,
            dueCount: nextRemaining > 0 ? nextRemaining : 1,
          );

      state = AsyncData(
        current.copyWith(
          currentCard: result.nextCard,
          clearCurrentCard: result.nextCard == null,
          remainingDue: nextRemaining,
          reviewedCount: current.reviewedCount + 1,
          totalXpGained: current.totalXpGained + result.xpGained,
          isSubmitting: false,
          lastReviewResult: result,
          lastNotificationResult: notifResult,
        ),
      );

      ref.invalidate(srsDueProvider);
      return result;
    } catch (_) {
      // Restore non-submitting state without mutating card queue or XP.
      state = AsyncData(current.copyWith(isSubmitting: false));
      rethrow;
    }
  }
}

final srsReviewSessionProvider =
    AsyncNotifierProvider<SrsReviewSessionNotifier, SrsSessionState>(
      SrsReviewSessionNotifier.new,
      retry: (_, _) => null,
    );
