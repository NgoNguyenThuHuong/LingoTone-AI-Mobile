import '../../../core/errors/app_exception.dart';

/// Lesson entry inside a [QuizArenaHskGroup].
class QuizArenaLessonItem {
  const QuizArenaLessonItem({
    required this.lessonId,
    required this.title,
    required this.hskLevel,
    required this.questionCount,
  });

  final int lessonId;
  final String title;
  final int hskLevel;
  final int questionCount;

  factory QuizArenaLessonItem.fromJson(Map<String, dynamic> json) {
    return QuizArenaLessonItem(
      lessonId: _readInt(json, 'lessonId'),
      title: _readString(json, 'title'),
      hskLevel: _readInt(json, 'hskLevel'),
      questionCount: _readInt(json, 'questionCount', defaultValue: 0),
    );
  }
}

/// Group of quiz-enabled lessons for a single HSK level (1–6).
class QuizArenaHskGroup {
  const QuizArenaHskGroup({required this.hskLevel, required this.lessons});

  final int hskLevel;
  final List<QuizArenaLessonItem> lessons;

  factory QuizArenaHskGroup.fromJson(Map<String, dynamic> json) {
    final rawLessons = json['lessons'];
    final lessons = rawLessons is List
        ? rawLessons
              .map((item) => QuizArenaLessonItem.fromJson(_expectMap(item)))
              .toList()
        : const <QuizArenaLessonItem>[];
    return QuizArenaHskGroup(
      hskLevel: _readInt(json, 'hskLevel'),
      lessons: lessons,
    );
  }
}

/// Payload returned by `GET /api/v1/quiz/arena`.
class QuizArenaSummary {
  const QuizArenaSummary({
    required this.totalQuizzesTaken,
    required this.totalXpEarned,
    required this.completedLessonIds,
    required this.lessonGroups,
  });

  final int totalQuizzesTaken;
  final int totalXpEarned;
  final List<int> completedLessonIds;
  final List<QuizArenaHskGroup> lessonGroups;

  bool get isEmpty => lessonGroups.isEmpty;

  bool isLessonCompleted(int lessonId) => completedLessonIds.contains(lessonId);

  factory QuizArenaSummary.fromJson(Map<String, dynamic> json) {
    final completedRaw = json['completedLessonIds'];
    final groupsRaw = json['lessonGroups'];

    return QuizArenaSummary(
      totalQuizzesTaken: _readInt(json, 'totalQuizzesTaken', defaultValue: 0),
      totalXpEarned: _readInt(json, 'totalXpEarned', defaultValue: 0),
      completedLessonIds: completedRaw is List
          ? completedRaw
                .map((e) => e is int ? e : int.tryParse(e.toString()) ?? 0)
                .where((id) => id > 0)
                .toList()
          : const <int>[],
      lessonGroups: groupsRaw is List
          ? groupsRaw
                .map((item) => QuizArenaHskGroup.fromJson(_expectMap(item)))
                .toList()
          : const <QuizArenaHskGroup>[],
    );
  }
}

/// Single quiz question returned by `GET /api/v1/quiz/lesson/{lessonId}`.
///
/// Note: The backend intentionally omits `correctAnswer` for anti-cheat integrity.
class QuizQuestionItem {
  const QuizQuestionItem({
    required this.id,
    required this.question,
    required this.optionA,
    required this.optionB,
    required this.optionC,
    required this.optionD,
    required this.xpReward,
    required this.questionType,
  });

  final int id;
  final String question;
  final String optionA;
  final String optionB;
  final String optionC;
  final String optionD;
  final int xpReward;
  final String questionType;

  Map<String, String> get options => {
    'A': optionA,
    'B': optionB,
    'C': optionC,
    'D': optionD,
  };

  factory QuizQuestionItem.fromJson(Map<String, dynamic> json) {
    return QuizQuestionItem(
      id: _readInt(json, 'id'),
      question: _readString(json, 'question'),
      optionA: _readString(json, 'optionA'),
      optionB: _readString(json, 'optionB'),
      optionC: _readString(json, 'optionC'),
      optionD: _readString(json, 'optionD'),
      xpReward: _readInt(json, 'xpReward', defaultValue: 20),
      questionType: _readString(
        json,
        'questionType',
        defaultValue: 'multiple_choice',
      ),
    );
  }
}

/// Payload returned by `GET /api/v1/quiz/lesson/{lessonId}`.
class LessonQuizPayload {
  const LessonQuizPayload({
    required this.lessonId,
    required this.lessonTitle,
    required this.hskLevel,
    required this.questions,
  });

  final int lessonId;
  final String lessonTitle;
  final int hskLevel;
  final List<QuizQuestionItem> questions;

  bool get isEmpty => questions.isEmpty;

  factory LessonQuizPayload.fromJson(Map<String, dynamic> json) {
    final rawQuestions = json['questions'];
    if (rawQuestions is! List) {
      throw const AppException(
        'Danh sách câu hỏi Quiz từ máy chủ không hợp lệ.',
        type: AppErrorType.invalidResponse,
      );
    }

    return LessonQuizPayload(
      lessonId: _readInt(json, 'lessonId'),
      lessonTitle: _readString(json, 'lessonTitle'),
      hskLevel: _readInt(json, 'hskLevel'),
      questions: rawQuestions
          .map((item) => QuizQuestionItem.fromJson(_expectMap(item)))
          .toList(),
    );
  }
}

/// Answer entry submitted to `POST /api/v1/quiz/submit`.
class QuizAnswerSubmission {
  const QuizAnswerSubmission({
    required this.questionId,
    required this.selectedOption,
  });

  final int questionId;
  final String selectedOption;

  Map<String, dynamic> toJson() => {
    'questionId': questionId,
    'selectedOption': selectedOption.trim().toUpperCase(),
  };
}

/// Server-confirmed score & XP result returned by `POST /api/v1/quiz/submit`.
class QuizSubmitResult {
  const QuizSubmitResult({
    required this.correctCount,
    required this.totalQuestions,
    required this.xpGained,
    required this.totalXp,
    required this.level,
  });

  final int correctCount;
  final int totalQuestions;
  final int xpGained;
  final int totalXp;
  final int level;

  double get accuracyPercent {
    if (totalQuestions <= 0) return 0;
    return (correctCount / totalQuestions).clamp(0.0, 1.0);
  }

  factory QuizSubmitResult.fromJson(Map<String, dynamic> json) {
    return QuizSubmitResult(
      correctCount: _readInt(json, 'correctCount'),
      totalQuestions: _readInt(json, 'totalQuestions'),
      xpGained: _readInt(json, 'xpGained'),
      totalXp: _readInt(json, 'totalXp'),
      level: _readInt(json, 'level'),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuizSubmitResult &&
          correctCount == other.correctCount &&
          totalQuestions == other.totalQuestions &&
          xpGained == other.xpGained &&
          totalXp == other.totalXp &&
          level == other.level;

  @override
  int get hashCode =>
      Object.hash(correctCount, totalQuestions, xpGained, totalXp, level);
}

Map<String, dynamic> _expectMap(Object? raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) {
    return raw.map((key, value) => MapEntry(key.toString(), value));
  }
  throw const AppException(
    'Dữ liệu Quiz từ máy chủ không đúng định dạng.',
    type: AppErrorType.invalidResponse,
  );
}

int _readInt(Map<String, dynamic> json, String key, {int? defaultValue}) {
  final raw = json[key];
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  final parsed = raw == null ? null : int.tryParse(raw.toString());
  if (parsed != null) return parsed;
  if (defaultValue != null) return defaultValue;
  throw AppException(
    'Thiếu hoặc sai định dạng trường "$key".',
    type: AppErrorType.invalidResponse,
  );
}

String _readString(
  Map<String, dynamic> json,
  String key, {
  String? defaultValue,
}) {
  final raw = json[key];
  if (raw != null) return raw.toString();
  if (defaultValue != null) return defaultValue;
  throw AppException(
    'Thiếu trường "$key" trong dữ liệu Quiz.',
    type: AppErrorType.invalidResponse,
  );
}
