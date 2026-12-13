class HskLevelSummaryDto {
  const HskLevelSummaryDto({
    required this.level,
    required this.totalLessons,
    required this.completedLessons,
    required this.totalWords,
  });

  final int level;
  final int totalLessons;
  final int completedLessons;
  final int totalWords;

  Map<String, dynamic> toJson() => {
    'level': level,
    'totalLessons': totalLessons,
    'completedLessons': completedLessons,
    'totalWords': totalWords,
  };
}

class LessonDto {
  const LessonDto({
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

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'orderIndex': orderIndex,
    'hskLevel': hskLevel,
    'imageUrl': imageUrl,
    'isCompleted': isCompleted,
    'completionPercent': completionPercent,
  };
}

class VocabularyDto {
  const VocabularyDto({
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

  Map<String, dynamic> toJson() => {
    'id': id,
    'lessonId': lessonId,
    'chinese': chinese,
    'pinyin': pinyin,
    'vietnamese': vietnamese,
  };
}

class GrammarPointDto {
  const GrammarPointDto({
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

  Map<String, dynamic> toJson() => {
    'id': id,
    'lessonId': lessonId,
    'title': title,
    'pattern': pattern,
    'explanation': explanation,
    'example': example,
    'examplePinyin': examplePinyin,
    'exampleMeaning': exampleMeaning,
  };
}

class DialogueLineDto {
  const DialogueLineDto({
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

  Map<String, dynamic> toJson() => {
    'id': id,
    'lineOrder': lineOrder,
    'speaker': speaker,
    'hanzi': hanzi,
    'pinyin': pinyin,
    'meaningVi': meaningVi,
  };
}

class DialogueDto {
  const DialogueDto({
    required this.id,
    required this.lessonId,
    required this.title,
    required this.lines,
  });

  final int id;
  final int lessonId;
  final String title;
  final List<DialogueLineDto> lines;

  Map<String, dynamic> toJson() => {
    'id': id,
    'lessonId': lessonId,
    'title': title,
    'lines': lines.map((l) => l.toJson()).toList(),
  };
}
