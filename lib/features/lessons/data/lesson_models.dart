import '../../../core/errors/app_exception.dart';

/// Summary of an HSK level (1–6) returned by `GET /api/v1/hsk/levels`.
class HskLevelSummary {
  const HskLevelSummary({
    required this.level,
    required this.totalLessons,
    required this.completedLessons,
    required this.totalWords,
  });

  final int level;
  final int totalLessons;
  final int completedLessons;
  final int totalWords;

  double get progressPercent {
    if (totalLessons <= 0) return 0;
    return (completedLessons / totalLessons).clamp(0.0, 1.0);
  }

  factory HskLevelSummary.fromJson(Map<String, dynamic> json) {
    return HskLevelSummary(
      level: _readInt(json, 'level'),
      totalLessons: _readInt(json, 'totalLessons'),
      completedLessons: _readInt(json, 'completedLessons'),
      totalWords: _readInt(json, 'totalWords'),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HskLevelSummary &&
          level == other.level &&
          totalLessons == other.totalLessons &&
          completedLessons == other.completedLessons &&
          totalWords == other.totalWords;

  @override
  int get hashCode =>
      Object.hash(level, totalLessons, completedLessons, totalWords);
}

/// Lesson summary item returned by `GET /api/v1/lessons` and `GET /api/v1/lessons/{id}`.
class LessonSummary {
  const LessonSummary({
    required this.id,
    required this.title,
    required this.description,
    required this.orderIndex,
    required this.hskLevel,
    required this.imageUrl,
    required this.isCompleted,
    required this.completionPercent,
  });

  final int id;
  final String title;
  final String description;
  final int orderIndex;
  final int hskLevel;
  final String? imageUrl;
  final bool isCompleted;
  final double completionPercent;

  factory LessonSummary.fromJson(Map<String, dynamic> json) {
    return LessonSummary(
      id: _readInt(json, 'id'),
      title: _readString(json, 'title'),
      description: _readString(json, 'description', defaultValue: ''),
      orderIndex: _readInt(json, 'orderIndex', defaultValue: 0),
      hskLevel: _readInt(json, 'hskLevel'),
      imageUrl: _readNullableString(json['imageUrl']),
      isCompleted: json['isCompleted'] == true,
      completionPercent: _readDouble(
        json,
        'completionPercent',
        defaultValue: 0,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LessonSummary &&
          id == other.id &&
          title == other.title &&
          description == other.description &&
          orderIndex == other.orderIndex &&
          hskLevel == other.hskLevel &&
          imageUrl == other.imageUrl &&
          isCompleted == other.isCompleted &&
          completionPercent == other.completionPercent;

  @override
  int get hashCode => Object.hash(
    id,
    title,
    description,
    orderIndex,
    hskLevel,
    imageUrl,
    isCompleted,
    completionPercent,
  );
}

/// Vocabulary entry returned by `GET /api/v1/vocabularies` and lesson detail.
class VocabularyItem {
  const VocabularyItem({
    required this.id,
    required this.lessonId,
    required this.chinese,
    required this.pinyin,
    required this.vietnamese,
  });

  final int id;
  final int lessonId;
  final String chinese;
  final String pinyin;
  final String vietnamese;

  factory VocabularyItem.fromJson(Map<String, dynamic> json) {
    return VocabularyItem(
      id: _readInt(json, 'id'),
      lessonId: _readInt(json, 'lessonId'),
      chinese: _readString(json, 'chinese'),
      pinyin: _readString(json, 'pinyin', defaultValue: ''),
      vietnamese: _readString(json, 'vietnamese', defaultValue: ''),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VocabularyItem &&
          id == other.id &&
          lessonId == other.lessonId &&
          chinese == other.chinese &&
          pinyin == other.pinyin &&
          vietnamese == other.vietnamese;

  @override
  int get hashCode => Object.hash(id, lessonId, chinese, pinyin, vietnamese);
}

/// Grammar point entry returned by `GET /api/v1/grammar` and lesson detail.
class GrammarPointItem {
  const GrammarPointItem({
    required this.id,
    required this.lessonId,
    required this.title,
    required this.pattern,
    required this.explanation,
    required this.example,
    required this.examplePinyin,
    required this.exampleMeaning,
  });

  final int id;
  final int lessonId;
  final String title;
  final String pattern;
  final String explanation;
  final String example;
  final String examplePinyin;
  final String exampleMeaning;

  factory GrammarPointItem.fromJson(Map<String, dynamic> json) {
    return GrammarPointItem(
      id: _readInt(json, 'id'),
      lessonId: _readInt(json, 'lessonId'),
      title: _readString(json, 'title'),
      pattern: _readString(json, 'pattern', defaultValue: ''),
      explanation: _readString(json, 'explanation', defaultValue: ''),
      example: _readString(json, 'example', defaultValue: ''),
      examplePinyin: _readString(json, 'examplePinyin', defaultValue: ''),
      exampleMeaning: _readString(json, 'exampleMeaning', defaultValue: ''),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GrammarPointItem &&
          id == other.id &&
          lessonId == other.lessonId &&
          title == other.title &&
          pattern == other.pattern &&
          explanation == other.explanation &&
          example == other.example &&
          examplePinyin == other.examplePinyin &&
          exampleMeaning == other.exampleMeaning;

  @override
  int get hashCode => Object.hash(
    id,
    lessonId,
    title,
    pattern,
    explanation,
    example,
    examplePinyin,
    exampleMeaning,
  );
}

/// Single dialogue line inside [DialogueItem].
class DialogueLineItem {
  const DialogueLineItem({
    required this.id,
    required this.lineOrder,
    required this.speaker,
    required this.hanzi,
    required this.pinyin,
    required this.meaningVi,
  });

  final int id;
  final int lineOrder;
  final String speaker;
  final String hanzi;
  final String pinyin;
  final String meaningVi;

  factory DialogueLineItem.fromJson(Map<String, dynamic> json) {
    return DialogueLineItem(
      id: _readInt(json, 'id'),
      lineOrder: _readInt(json, 'lineOrder', defaultValue: 0),
      speaker: _readString(json, 'speaker', defaultValue: ''),
      hanzi: _readString(json, 'hanzi', defaultValue: ''),
      pinyin: _readString(json, 'pinyin', defaultValue: ''),
      meaningVi: _readString(json, 'meaningVi', defaultValue: ''),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DialogueLineItem &&
          id == other.id &&
          lineOrder == other.lineOrder &&
          speaker == other.speaker &&
          hanzi == other.hanzi &&
          pinyin == other.pinyin &&
          meaningVi == other.meaningVi;

  @override
  int get hashCode =>
      Object.hash(id, lineOrder, speaker, hanzi, pinyin, meaningVi);
}

/// Dialogue block returned by `GET /api/v1/dialogues` and lesson detail.
class DialogueItem {
  const DialogueItem({
    required this.id,
    required this.lessonId,
    required this.title,
    required this.lines,
  });

  final int id;
  final int lessonId;
  final String title;
  final List<DialogueLineItem> lines;

  factory DialogueItem.fromJson(Map<String, dynamic> json) {
    final rawLines = json['lines'];
    final parsedLines = rawLines is List
        ? rawLines
              .map((item) => DialogueLineItem.fromJson(_expectMap(item)))
              .toList()
        : const <DialogueLineItem>[];

    return DialogueItem(
      id: _readInt(json, 'id'),
      lessonId: _readInt(json, 'lessonId'),
      title: _readString(json, 'title'),
      lines: parsedLines,
    );
  }
}

/// Full lesson detail payload returned by `GET /api/v1/lessons/{id}`.
class LessonDetail {
  const LessonDetail({
    required this.lesson,
    required this.isCompleted,
    required this.vocabularies,
    required this.grammarPoints,
    required this.dialogues,
  });

  final LessonSummary lesson;
  final bool isCompleted;
  final List<VocabularyItem> vocabularies;
  final List<GrammarPointItem> grammarPoints;
  final List<DialogueItem> dialogues;

  bool get isEmptyContent =>
      vocabularies.isEmpty && grammarPoints.isEmpty && dialogues.isEmpty;

  factory LessonDetail.fromJson(Map<String, dynamic> json) {
    final lessonMap = _expectMap(json['lesson']);
    final lesson = LessonSummary.fromJson(lessonMap);

    final vocabsRaw = json['vocabularies'];
    final grammarRaw = json['grammarPoints'];
    final dialoguesRaw = json['dialogues'];

    return LessonDetail(
      lesson: lesson,
      isCompleted: json['isCompleted'] == true || lesson.isCompleted,
      vocabularies: vocabsRaw is List
          ? vocabsRaw
                .map((item) => VocabularyItem.fromJson(_expectMap(item)))
                .toList()
          : const <VocabularyItem>[],
      grammarPoints: grammarRaw is List
          ? grammarRaw
                .map((item) => GrammarPointItem.fromJson(_expectMap(item)))
                .toList()
          : const <GrammarPointItem>[],
      dialogues: dialoguesRaw is List
          ? dialoguesRaw
                .map((item) => DialogueItem.fromJson(_expectMap(item)))
                .toList()
          : const <DialogueItem>[],
    );
  }
}

/// Server-confirmed XP & level result returned by `POST /api/v1/lessons/{id}/complete`.
class LessonCompletionResult {
  const LessonCompletionResult({
    required this.xpEarned,
    required this.totalXp,
    required this.level,
  });

  final int xpEarned;
  final int totalXp;
  final int level;

  factory LessonCompletionResult.fromJson(Map<String, dynamic> json) {
    return LessonCompletionResult(
      xpEarned: _readInt(json, 'xpEarned'),
      totalXp: _readInt(json, 'totalXp'),
      level: _readInt(json, 'level'),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LessonCompletionResult &&
          xpEarned == other.xpEarned &&
          totalXp == other.totalXp &&
          level == other.level;

  @override
  int get hashCode => Object.hash(xpEarned, totalXp, level);
}

Map<String, dynamic> _expectMap(Object? raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) {
    return raw.map((key, value) => MapEntry(key.toString(), value));
  }
  throw const AppException(
    'Dữ liệu bài học từ máy chủ không đúng định dạng.',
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

double _readDouble(
  Map<String, dynamic> json,
  String key, {
  double? defaultValue,
}) {
  final raw = json[key];
  if (raw is num) return raw.toDouble();
  final parsed = raw == null ? null : double.tryParse(raw.toString());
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
    'Thiếu trường "$key" trong phản hồi máy chủ.',
    type: AppErrorType.invalidResponse,
  );
}

String? _readNullableString(Object? raw) {
  if (raw == null) return null;
  final s = raw.toString().trim();
  return s.isEmpty ? null : s;
}
