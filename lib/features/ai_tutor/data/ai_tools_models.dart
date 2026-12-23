import '../../../core/errors/app_exception.dart';

/// Four component scores returned by `POST /api/v1/ai/writing/evaluate`.
class WritingScores {
  const WritingScores({
    required this.grammar,
    required this.vocabulary,
    required this.coherence,
    required this.naturalness,
  });

  final int grammar;
  final int vocabulary;
  final int coherence;
  final int naturalness;

  factory WritingScores.fromJson(Map<String, dynamic> json) {
    return WritingScores(
      grammar: _readRequiredBoundedInt(json, 'grammar', 0, 100),
      vocabulary: _readRequiredBoundedInt(json, 'vocabulary', 0, 100),
      coherence: _readRequiredBoundedInt(json, 'coherence', 0, 100),
      naturalness: _readRequiredBoundedInt(json, 'naturalness', 0, 100),
    );
  }
}

/// Specific mistake and correction item in Writing Coach output.
class WritingErrorItem {
  const WritingErrorItem({
    required this.original,
    required this.correction,
    required this.explanation,
  });

  final String original;
  final String correction;
  final String explanation;

  factory WritingErrorItem.fromJson(Map<String, dynamic> json) {
    return WritingErrorItem(
      original: _readString(json['original']),
      correction: _readString(json['correction']),
      explanation: _readString(json['explanation']),
    );
  }
}

/// Higher-level vocabulary suggestion returned by Writing Coach.
class UpgradedVocabItem {
  const UpgradedVocabItem({
    required this.word,
    required this.pinyin,
    required this.meaning,
    required this.usage,
  });

  final String word;
  final String pinyin;
  final String meaning;
  final String usage;

  factory UpgradedVocabItem.fromJson(Map<String, dynamic> json) {
    return UpgradedVocabItem(
      word: _readString(json['word']),
      pinyin: _readString(json['pinyin']),
      meaning: _readString(json['meaning']),
      usage: _readString(json['usage']),
    );
  }
}

/// Evaluation result returned by `POST /api/v1/ai/writing/evaluate`.
class WritingEvaluationResult {
  const WritingEvaluationResult({
    this.overallScore,
    this.scores,
    required this.correctedText,
    this.errors = const [],
    this.upgradedVocabulary = const [],
    required this.feedback,
    this.isEvaluated = true,
    this.isFallback = false,
    this.fallbackReason,
  });

  final int? overallScore;
  final WritingScores? scores;
  final String correctedText;
  final List<WritingErrorItem> errors;
  final List<UpgradedVocabItem> upgradedVocabulary;
  final String feedback;
  final bool isEvaluated;
  final bool isFallback;
  final String? fallbackReason;

  factory WritingEvaluationResult.fromJson(
    Map<String, dynamic> json, {
    bool isFallback = false,
  }) {
    final fallbackFlag =
        isFallback ||
        json['isEvaluated'] == false ||
        json['fallbackReason'] != null;

    WritingScores? scores;
    final scoresRaw = json['scores'];
    if (scoresRaw is Map) {
      scores = WritingScores.fromJson(_castMap(scoresRaw));
    }

    final overallScore = _readNullableBoundedInt(json['overallScore'], 0, 100);
    if (!fallbackFlag && (scores == null || overallScore == null)) {
      throw const AppException(
        'Phản hồi chấm bài viết thiếu điểm đánh giá hợp lệ.',
        type: AppErrorType.invalidResponse,
      );
    }

    final errors = <WritingErrorItem>[];
    if (json['errors'] is List) {
      for (final item in json['errors'] as List) {
        if (item is Map) {
          errors.add(WritingErrorItem.fromJson(_castMap(item)));
        }
      }
    }

    final upgraded = <UpgradedVocabItem>[];
    if (json['upgradedVocabulary'] is List) {
      for (final item in json['upgradedVocabulary'] as List) {
        if (item is Map) {
          upgraded.add(UpgradedVocabItem.fromJson(_castMap(item)));
        }
      }
    }

    return WritingEvaluationResult(
      overallScore: fallbackFlag ? null : overallScore,
      scores: fallbackFlag ? null : scores,
      correctedText: _readString(json['correctedText']),
      errors: List.unmodifiable(errors),
      upgradedVocabulary: List.unmodifiable(upgraded),
      feedback: _readString(json['feedback']),
      isEvaluated: !fallbackFlag && json['isEvaluated'] != false,
      isFallback: fallbackFlag,
      fallbackReason: _readNullableString(json['fallbackReason']),
    );
  }
}

/// Specific grammar issue item returned by `POST /api/v1/ai/grammar/check`.
class GrammarIssueItem {
  const GrammarIssueItem({
    required this.segment,
    required this.correction,
    required this.rule,
    required this.explanation,
  });

  final String segment;
  final String correction;
  final String rule;
  final String explanation;

  factory GrammarIssueItem.fromJson(Map<String, dynamic> json) {
    return GrammarIssueItem(
      segment: _readString(json['segment']),
      correction: _readString(json['correction']),
      rule: _readString(json['rule']),
      explanation: _readString(json['explanation']),
    );
  }
}

/// Grammar analysis returned by `POST /api/v1/ai/grammar/check`.
///
/// Consumes canonical `correction` key normalized by the Dart Backend.
class GrammarCheckResult {
  const GrammarCheckResult({
    this.isCorrect,
    required this.originalText,
    this.correction,
    required this.explanation,
    this.issues = const [],
    this.isEvaluated = true,
    this.isFallback = false,
    this.fallbackReason,
  });

  final bool? isCorrect;
  final String originalText;
  final String? correction;
  final String explanation;
  final List<GrammarIssueItem> issues;
  final bool isEvaluated;
  final bool isFallback;
  final String? fallbackReason;

  factory GrammarCheckResult.fromJson(
    Map<String, dynamic> json, {
    bool isFallback = false,
  }) {
    final fallbackFlag =
        isFallback ||
        json['isEvaluated'] == false ||
        json['fallbackReason'] != null;

    final isCorrectRaw = json['isCorrect'];
    final isCorrect = isCorrectRaw is bool ? isCorrectRaw : null;
    if (!fallbackFlag && isCorrect == null) {
      throw const AppException(
        'Phản hồi kiểm tra ngữ pháp thiếu trạng thái isCorrect.',
        type: AppErrorType.invalidResponse,
      );
    }

    final issues = <GrammarIssueItem>[];
    if (json['issues'] is List) {
      for (final item in json['issues'] as List) {
        if (item is Map) {
          issues.add(GrammarIssueItem.fromJson(_castMap(item)));
        }
      }
    }

    return GrammarCheckResult(
      isCorrect: fallbackFlag ? null : isCorrect,
      originalText: _readString(json['originalText']),
      correction: fallbackFlag ? null : _readNullableString(json['correction']),
      explanation: _readString(json['explanation']),
      issues: List.unmodifiable(issues),
      isEvaluated: !fallbackFlag && json['isEvaluated'] != false,
      isFallback: fallbackFlag,
      fallbackReason: _readNullableString(json['fallbackReason']),
    );
  }
}

/// HSK level estimation returned by `POST /api/v1/ai/hsk/estimate`.
class HskEstimateResult {
  const HskEstimateResult({
    this.estimatedLevel,
    this.confidence,
    this.strengths = const [],
    this.weaknesses = const [],
    this.nextSteps = const [],
    required this.summary,
    this.isEvaluated = true,
    this.isFallback = false,
    this.fallbackReason,
  });

  final int? estimatedLevel;
  final double? confidence;
  final List<String> strengths;
  final List<String> weaknesses;
  final List<String> nextSteps;
  final String summary;
  final bool isEvaluated;
  final bool isFallback;
  final String? fallbackReason;

  factory HskEstimateResult.fromJson(
    Map<String, dynamic> json, {
    bool isFallback = false,
  }) {
    final fallbackFlag =
        isFallback ||
        json['isEvaluated'] == false ||
        json['fallbackReason'] != null;

    final estimatedLevel = _readNullableBoundedInt(
      json['estimatedLevel'],
      1,
      6,
    );
    final confidence = _readNullableConfidence(json['confidence']);
    if (!fallbackFlag && estimatedLevel == null) {
      throw const AppException(
        'Phản hồi ước lượng HSK thiếu cấp độ estimatedLevel hợp lệ.',
        type: AppErrorType.invalidResponse,
      );
    }

    return HskEstimateResult(
      estimatedLevel: fallbackFlag ? null : estimatedLevel,
      confidence: fallbackFlag ? null : confidence,
      strengths: List.unmodifiable(_readStringList(json['strengths'])),
      weaknesses: List.unmodifiable(_readStringList(json['weaknesses'])),
      nextSteps: List.unmodifiable(_readStringList(json['nextSteps'])),
      summary: _readString(json['summary']),
      isEvaluated: !fallbackFlag && json['isEvaluated'] != false,
      isFallback: fallbackFlag,
      fallbackReason: _readNullableString(json['fallbackReason']),
    );
  }
}

/// Single study phase inside `CareerRoadmapResult`.
class CareerMilestone {
  const CareerMilestone({
    required this.phase,
    required this.durationWeeks,
    required this.focus,
    this.topics = const [],
    this.keyVocabulary = const [],
  });

  final String phase;
  final int durationWeeks;
  final String focus;
  final List<String> topics;
  final List<String> keyVocabulary;

  factory CareerMilestone.fromJson(Map<String, dynamic> json) {
    final duration = _readNullableBoundedInt(json['durationWeeks'], 1, 104);
    return CareerMilestone(
      phase: _readString(json['phase']),
      durationWeeks: duration ?? 4,
      focus: _readString(json['focus']),
      topics: List.unmodifiable(_readStringList(json['topics'])),
      keyVocabulary: List.unmodifiable(_readStringList(json['keyVocabulary'])),
    );
  }
}

/// Career roadmap returned by `POST /api/v1/ai/career/roadmap`.
class CareerRoadmapResult {
  const CareerRoadmapResult({
    required this.targetRole,
    required this.currentHskLevel,
    this.targetHskLevel,
    required this.summary,
    this.milestones = const [],
    this.isEvaluated = true,
    this.isFallback = false,
    this.fallbackReason,
  });

  final String targetRole;
  final int currentHskLevel;
  final int? targetHskLevel;
  final String summary;
  final List<CareerMilestone> milestones;
  final bool isEvaluated;
  final bool isFallback;
  final String? fallbackReason;

  factory CareerRoadmapResult.fromJson(
    Map<String, dynamic> json, {
    bool isFallback = false,
  }) {
    final fallbackFlag =
        isFallback ||
        json['isEvaluated'] == false ||
        json['fallbackReason'] != null;

    final currentLevel =
        _readNullableBoundedInt(json['currentHskLevel'], 1, 6) ?? 1;
    final targetLevel = _readNullableBoundedInt(json['targetHskLevel'], 1, 6);

    final milestones = <CareerMilestone>[];
    if (json['milestones'] is List) {
      for (final item in json['milestones'] as List) {
        if (item is Map) {
          milestones.add(CareerMilestone.fromJson(_castMap(item)));
        }
      }
    }

    if (!fallbackFlag && milestones.isEmpty) {
      throw const AppException(
        'Phản hồi lộ trình nghề nghiệp không có chặng học nào.',
        type: AppErrorType.invalidResponse,
      );
    }

    return CareerRoadmapResult(
      targetRole: _readString(json['targetRole']),
      currentHskLevel: currentLevel,
      targetHskLevel: fallbackFlag ? null : targetLevel,
      summary: _readString(json['summary']),
      milestones: List.unmodifiable(milestones),
      isEvaluated: !fallbackFlag && json['isEvaluated'] != false,
      isFallback: fallbackFlag,
      fallbackReason: _readNullableString(json['fallbackReason']),
    );
  }
}

Map<String, dynamic> _castMap(Map raw) =>
    raw.map((key, value) => MapEntry(key.toString(), value));

String _readString(Object? raw) => raw == null ? '' : raw.toString().trim();

String? _readNullableString(Object? raw) {
  if (raw == null) return null;
  final s = raw.toString().trim();
  return s.isEmpty ? null : s;
}

int _readRequiredBoundedInt(
  Map<String, dynamic> json,
  String key,
  int min,
  int max,
) {
  final parsed = _readNullableBoundedInt(json[key], min, max);
  if (parsed == null) {
    throw AppException(
      'Thiếu hoặc sai định dạng trường "$key".',
      type: AppErrorType.invalidResponse,
    );
  }
  return parsed;
}

int? _readNullableBoundedInt(Object? raw, int min, int max) {
  if (raw == null) return null;
  final int? parsed;
  if (raw is int) {
    parsed = raw;
  } else if (raw is num) {
    parsed = raw.round();
  } else {
    parsed = int.tryParse(raw.toString());
  }
  if (parsed == null) return null;
  return parsed.clamp(min, max);
}

double? _readNullableConfidence(Object? raw) {
  if (raw == null) return null;
  final double? parsed;
  if (raw is num) {
    parsed = raw.toDouble();
  } else {
    parsed = double.tryParse(raw.toString());
  }
  if (parsed == null) return null;
  return parsed.clamp(0.0, 1.0);
}

List<String> _readStringList(Object? raw) {
  if (raw is! List) return const [];
  return raw
      .map((item) => item.toString().trim())
      .where((item) => item.isNotEmpty)
      .toList();
}
