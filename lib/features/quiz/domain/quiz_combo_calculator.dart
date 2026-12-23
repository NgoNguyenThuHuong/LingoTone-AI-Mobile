/// Immutable state produced by [QuizComboCalculator] for dynamic combo XP tracking.
class QuizComboState {
  const QuizComboState({
    this.currentCombo = 0,
    this.maxCombo = 0,
    this.correctCount = 0,
    this.answeredCount = 0,
    this.baseXp = 0,
  });

  final int currentCombo;
  final int maxCombo;
  final int correctCount;
  final int answeredCount;
  final int baseXp;

  /// Effective combo capped by [correctCount] (matches Backend `quiz_repository.dart`).
  int get effectiveCombo => maxCombo.clamp(0, correctCount);

  /// Bonus XP awarded for combo streak (`effectiveCombo * 2`, matching Backend).
  int get comboBonusXp => effectiveCombo * QuizComboCalculator.xpPerCombo;

  int get totalXp => baseXp + comboBonusXp;
}

/// Pure Dart Combo XP calculator matching Backend `QuizRepository.submitQuiz`.
///
/// Rules:
/// - Correct answer: `currentCombo + 1`, `maxCombo = max(maxCombo, currentCombo)`, `baseXp += questionXp`
/// - Incorrect answer: `currentCombo = 0`
/// - Bonus XP: `maxCombo.clamp(0, correctCount) * 2`
class QuizComboCalculator {
  const QuizComboCalculator._();

  static const int defaultQuestionXp = 20;
  static const int xpPerCombo = 2;

  static QuizComboState recordAnswer(
    QuizComboState previous, {
    required bool isCorrect,
    int questionXp = defaultQuestionXp,
  }) {
    final safeQuestionXp = questionXp < 0 ? 0 : questionXp;
    if (!isCorrect) {
      return QuizComboState(
        currentCombo: 0,
        maxCombo: previous.maxCombo,
        correctCount: previous.correctCount,
        answeredCount: previous.answeredCount + 1,
        baseXp: previous.baseXp,
      );
    }

    final nextCombo = previous.currentCombo + 1;
    final nextMax = nextCombo > previous.maxCombo
        ? nextCombo
        : previous.maxCombo;
    return QuizComboState(
      currentCombo: nextCombo,
      maxCombo: nextMax,
      correctCount: previous.correctCount + 1,
      answeredCount: previous.answeredCount + 1,
      baseXp: previous.baseXp + safeQuestionXp,
    );
  }

  static int calculateComboBonusXp({
    required int maxCombo,
    required int correctCount,
  }) {
    if (correctCount <= 0 || maxCombo <= 0) return 0;
    return maxCombo.clamp(0, correctCount) * xpPerCombo;
  }

  static int calculateTotalXp({
    required int baseXp,
    required int maxCombo,
    required int correctCount,
  }) {
    final safeBase = baseXp < 0 ? 0 : baseXp;
    return safeBase +
        calculateComboBonusXp(maxCombo: maxCombo, correctCount: correctCount);
  }

  /// Evaluates a sequence of answer outcomes (e.g. practice preview or unit tests).
  static QuizComboState evaluateSequence(
    List<({bool isCorrect, int xpReward})> outcomes,
  ) {
    var state = const QuizComboState();
    for (final item in outcomes) {
      state = recordAnswer(
        state,
        isCorrect: item.isCorrect,
        questionXp: item.xpReward,
      );
    }
    return state;
  }
}
