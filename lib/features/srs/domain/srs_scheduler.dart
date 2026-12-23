/// Rating levels sent to `POST /api/v1/srs/review` (`0..3`).
enum SrsRating {
  again(0, 'Quên'),
  hard(1, 'Khó'),
  good(2, 'Nhớ'),
  easy(3, 'Dễ');

  const SrsRating(this.value, this.labelVi);

  final int value;
  final String labelVi;

  static SrsRating fromValue(int raw) {
    return SrsRating.values.firstWhere(
      (r) => r.value == raw,
      orElse: () => throw ArgumentError.value(
        raw,
        'raw',
        'SRS rating must be between 0 and 3.',
      ),
    );
  }
}

/// Preview of the next SRS interval and level for a given card and rating.
class SrsSchedulePreview {
  const SrsSchedulePreview({
    required this.rating,
    required this.newLevel,
    required this.interval,
    required this.nextReviewAt,
    required this.formattedIntervalVi,
  });

  final SrsRating rating;
  final int newLevel;
  final Duration interval;
  final DateTime nextReviewAt;
  final String formattedIntervalVi;
}

/// Pure Dart SRS interval calculator matching Backend `SrsRepository._computeNextSchedule`.
///
/// Interval rules:
/// - `again` (0): level = 0, +10 minutes
/// - `hard`  (1): level = max(1, currentLevel), +1 day
/// - `good`  (2): level = currentLevel + 1, +3 * (currentLevel + 1) days
/// - `easy`  (3): level = currentLevel + 2, +7 * (currentLevel + 1) days
class SrsScheduler {
  const SrsScheduler._();

  static SrsSchedulePreview computeNextSchedule({
    required int currentLevel,
    required SrsRating rating,
    DateTime? now,
  }) {
    final safeLevel = currentLevel < 0 ? 0 : currentLevel;
    final baseTime = (now ?? DateTime.now()).toUtc();

    final ({int newLevel, Duration interval}) calc = switch (rating) {
      SrsRating.again => (newLevel: 0, interval: const Duration(minutes: 10)),
      SrsRating.hard => (
        newLevel: safeLevel < 1 ? 1 : safeLevel,
        interval: const Duration(days: 1),
      ),
      SrsRating.good => (
        newLevel: safeLevel + 1,
        interval: Duration(days: 3 * (safeLevel + 1)),
      ),
      SrsRating.easy => (
        newLevel: safeLevel + 2,
        interval: Duration(days: 7 * (safeLevel + 1)),
      ),
    };

    return SrsSchedulePreview(
      rating: rating,
      newLevel: calc.newLevel,
      interval: calc.interval,
      nextReviewAt: baseTime.add(calc.interval),
      formattedIntervalVi: formatIntervalVi(calc.interval),
    );
  }

  /// Computes interval previews for all 4 rating buttons (`Quên`, `Khó`, `Nhớ`, `Dễ`).
  static Map<SrsRating, SrsSchedulePreview> previewAllRatings({
    required int currentLevel,
    DateTime? now,
  }) {
    final baseTime = (now ?? DateTime.now()).toUtc();
    return {
      for (final rating in SrsRating.values)
        rating: computeNextSchedule(
          currentLevel: currentLevel,
          rating: rating,
          now: baseTime,
        ),
    };
  }

  /// Formats a duration into a compact Vietnamese label for SRS rating buttons.
  static String formatIntervalVi(Duration interval) {
    if (interval.inMinutes < 60) {
      final mins = interval.inMinutes <= 0 ? 1 : interval.inMinutes;
      return '$mins phút';
    }
    if (interval.inHours < 24) {
      return '${interval.inHours} giờ';
    }
    final days = interval.inDays;
    if (days >= 30 && days % 30 == 0) {
      return '${days ~/ 30} tháng';
    }
    return '$days ngày';
  }
}
