/// DTOs, JSON normalizers, and transparent fallback builders for AI Tutor APIs.
class RoleplayScenarioDto {
  const RoleplayScenarioDto({
    required this.id,
    required this.title,
    required this.description,
    required this.hskLevel,
    required this.context,
    required this.expectedDialogue,
  });

  final int id;
  final String title;
  final String description;
  final int hskLevel;
  final String context;
  final String expectedDialogue;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'hskLevel': hskLevel,
    'context': context,
    'expectedDialogue': expectedDialogue,
  };
}

class AiServiceResult {
  const AiServiceResult({
    required this.data,
    this.isFallback = false,
    this.message = 'OK',
  });

  final Object? data;
  final bool isFallback;
  final String message;
}

class AiResponseNormalizer {
  const AiResponseNormalizer._();

  static const String fallbackMessage =
      'AI service unavailable; fallback response returned.';

  static Map<String, dynamic> normalizeRoleplayChat(Map<String, dynamic> raw) {
    final replyHanzi = _readNonEmptyString(raw['replyHanzi']);
    if (replyHanzi == null) {
      throw const FormatException('Missing replyHanzi');
    }
    return {
      'replyHanzi': replyHanzi,
      'replyPinyin': _readString(raw['replyPinyin']),
      'replyVietnamese': _readString(raw['replyVietnamese']),
      'correction': _readNullableString(
        raw['correction'] ?? raw['correctedSentence'] ?? raw['correctedText'],
      ),
      'suggestion': _readString(raw['suggestion']),
      'isCompleted': raw['isCompleted'] == true,
    };
  }

  static Map<String, dynamic> fallbackRoleplayChat({
    required RoleplayScenarioDto scenario,
    required String reason,
  }) => {
    'replyHanzi': '不好意思，AI 导师暂时无法连接，请稍后再试。',
    'replyPinyin':
        'Bù hǎoyìsi, AI dǎoshī zànshí wúfǎ liánjiē, qǐng shāohòu zài shì.',
    'replyVietnamese': 'Xin lỗi, trợ lý AI hiện tạm thời không khả dụng. Vui lòng thử lại sau.',
    'correction': null,
    'suggestion': scenario.expectedDialogue,
    'isCompleted': false,
    'fallbackReason': reason,
  };

  static Map<String, dynamic> normalizeWritingEvaluation(
    Map<String, dynamic> raw,
    String originalText,
  ) {
    final scoresRaw = raw['scores'];
    if (scoresRaw is! Map) {
      throw const FormatException('Missing scores object');
    }

    final grammar = _readBoundedScore(scoresRaw['grammar']);
    final vocabulary = _readBoundedScore(scoresRaw['vocabulary']);
    final coherence = _readBoundedScore(scoresRaw['coherence']);
    final naturalness = _readBoundedScore(scoresRaw['naturalness']);
    if (grammar == null ||
        vocabulary == null ||
        coherence == null ||
        naturalness == null) {
      throw const FormatException('Invalid writing component scores');
    }

    final overall =
        _readBoundedScore(raw['overallScore']) ??
        ((grammar + vocabulary + coherence + naturalness) / 4).round();

    final errors = <Map<String, dynamic>>[];
    if (raw['errors'] is List) {
      for (final item in raw['errors'] as List) {
        if (item is Map) {
          errors.add({
            'original': _readString(item['original']),
            'correction': _readString(
              item['correction'] ?? item['corrected'] ?? item['suggestion'],
            ),
            'explanation': _readString(item['explanation']),
          });
        }
      }
    }

    final upgraded = <Map<String, dynamic>>[];
    if (raw['upgradedVocabulary'] is List) {
      for (final item in raw['upgradedVocabulary'] as List) {
        if (item is Map) {
          upgraded.add({
            'word': _readString(item['word']),
            'pinyin': _readString(item['pinyin']),
            'meaning': _readString(item['meaning']),
            'usage': _readString(item['usage']),
          });
        }
      }
    }

    return {
      'overallScore': overall,
      'scores': {
        'grammar': grammar,
        'vocabulary': vocabulary,
        'coherence': coherence,
        'naturalness': naturalness,
      },
      'correctedText':
          _readNonEmptyString(raw['correctedText'] ?? raw['correction']) ??
          originalText,
      'errors': errors,
      'upgradedVocabulary': upgraded,
      'feedback': _readString(raw['feedback']),
    };
  }

  static Map<String, dynamic> fallbackWritingEvaluation({
    required String originalText,
    required String reason,
  }) => {
    'overallScore': null,
    'scores': null,
    'correctedText': originalText,
    'errors': const <Map<String, dynamic>>[],
    'upgradedVocabulary': const <Map<String, dynamic>>[],
    'feedback': 'Hệ thống AI tạm thời không khả dụng nên chưa thể chấm điểm bài viết của bạn. Vui lòng thử lại sau.',
    'isEvaluated': false,
    'fallbackReason': reason,
  };

  /// Normalizes Grammar Check JSON and fixes legacy `correction` key mismatches
  /// (e.g., `correctedSentence`, `correctedText`, `corrected` -> `correction`).
  static Map<String, dynamic> normalizeGrammarCheck(
    Map<String, dynamic> raw,
    String originalText,
  ) {
    final isCorrectRaw = raw['isCorrect'];
    if (isCorrectRaw is! bool) {
      throw const FormatException('Missing boolean isCorrect');
    }

    final resolvedCorrection =
        _readNonEmptyString(
          raw['correction'] ??
              raw['correctedSentence'] ??
              raw['correctedText'] ??
              raw['corrected'],
        ) ??
        originalText;

    final issues = <Map<String, dynamic>>[];
    if (raw['issues'] is List) {
      for (final item in raw['issues'] as List) {
        if (item is Map) {
          issues.add({
            'segment': _readString(item['segment'] ?? item['original']),
            'correction': _readString(
              item['correction'] ??
                  item['corrected'] ??
                  item['correctedText'] ??
                  item['suggestion'],
            ),
            'rule': _readString(item['rule']),
            'explanation': _readString(item['explanation']),
          });
        }
      }
    }

    return {
      'isCorrect': isCorrectRaw,
      'originalText': _readNonEmptyString(raw['originalText']) ?? originalText,
      'correction': resolvedCorrection,
      'explanation': _readString(raw['explanation']),
      'issues': issues,
    };
  }

  static Map<String, dynamic> fallbackGrammarCheck({
    required String originalText,
    required String reason,
  }) => {
    'isCorrect': null,
    'originalText': originalText,
    'correction': null,
    'explanation': 'Hệ thống AI tạm thời không khả dụng nên chưa thể kiểm tra ngữ pháp câu này. Vui lòng thử lại sau.',
    'issues': const <Map<String, dynamic>>[],
    'isEvaluated': false,
    'fallbackReason': reason,
  };

  static Map<String, dynamic> normalizeHskEstimate(Map<String, dynamic> raw) {
    final levelNum = raw['estimatedLevel'];
    final level = levelNum is num
        ? levelNum.round()
        : int.tryParse('$levelNum');
    if (level == null || level < 1 || level > 6) {
      throw const FormatException('Invalid estimatedLevel');
    }

    final confRaw = raw['confidence'];
    final confidence = confRaw is num
        ? confRaw.toDouble().clamp(0.0, 1.0)
        : 0.5;

    return {
      'estimatedLevel': level,
      'confidence': confidence,
      'strengths': _readStringList(raw['strengths']),
      'weaknesses': _readStringList(raw['weaknesses']),
      'nextSteps': _readStringList(raw['nextSteps']),
      'summary': _readString(raw['summary']),
    };
  }

  static Map<String, dynamic> fallbackHskEstimate({required String reason}) => {
    'estimatedLevel': null,
    'confidence': null,
    'strengths': const <String>[],
    'weaknesses': const <String>[],
    'nextSteps': const <String>[
      'Thử gửi lại bài đánh giá khi dịch vụ AI sẵn sàng.',
    ],
    'summary': 'Chưa thể ước lượng trình độ HSK do dịch vụ AI tạm thời không khả dụng.',
    'isEvaluated': false,
    'fallbackReason': reason,
  };

  static Map<String, dynamic> normalizeHanziStory(
    Map<String, dynamic> raw,
    String hanzi,
  ) {
    final story = _readNonEmptyString(raw['story']);
    if (story == null) {
      throw const FormatException('Missing hanzi story');
    }

    final components = <Map<String, dynamic>>[];
    if (raw['components'] is List) {
      for (final item in raw['components'] as List) {
        if (item is Map) {
          components.add({
            'radical': _readString(item['radical']),
            'meaning': _readString(item['meaning']),
          });
        }
      }
    }

    return {
      'hanzi': _readNonEmptyString(raw['hanzi']) ?? hanzi,
      'pinyin': _readString(raw['pinyin']),
      'meaning': _readString(raw['meaning']),
      'components': components,
      'story': story,
      'memoryTip': _readString(raw['memoryTip']),
    };
  }

  static Map<String, dynamic> fallbackHanziStory({
    required String hanzi,
    required String reason,
  }) => {
    'hanzi': hanzi,
    'pinyin': '',
    'meaning': '',
    'components': const <Map<String, dynamic>>[],
    'story':
        'Chưa thể tạo câu chuyện chiết tự cho chữ "$hanzi" do dịch vụ AI tạm thời không khả dụng.',
    'memoryTip': 'Bạn có thể tra cứu bộ thủ cơ bản trong Từ điển Hán tự.',
    'isEvaluated': false,
    'fallbackReason': reason,
  };

  static Map<String, dynamic> normalizeCareerRoadmap(
    Map<String, dynamic> raw, {
    required String targetRole,
    required int currentHskLevel,
  }) {
    final milestonesRaw = raw['milestones'];
    if (milestonesRaw is! List || milestonesRaw.isEmpty) {
      throw const FormatException('Missing career milestones');
    }

    final milestones = <Map<String, dynamic>>[];
    for (final item in milestonesRaw) {
      if (item is Map) {
        final durationNum = item['durationWeeks'];
        final durationWeeks = durationNum is num
            ? durationNum.round().clamp(1, 104)
            : 4;
        milestones.add({
          'phase': _readString(item['phase']),
          'durationWeeks': durationWeeks,
          'focus': _readString(item['focus']),
          'topics': _readStringList(item['topics']),
          'keyVocabulary': _readStringList(item['keyVocabulary']),
        });
      }
    }
    if (milestones.isEmpty) {
      throw const FormatException('Empty career milestones');
    }

    final targetRaw = raw['targetHskLevel'];
    final targetLevel = targetRaw is num
        ? targetRaw.round().clamp(currentHskLevel, 6)
        : (currentHskLevel < 6 ? currentHskLevel + 1 : 6);

    return {
      'targetRole': _readNonEmptyString(raw['targetRole']) ?? targetRole,
      'currentHskLevel': currentHskLevel,
      'targetHskLevel': targetLevel,
      'summary': _readString(raw['summary']),
      'milestones': milestones,
    };
  }

  static Map<String, dynamic> fallbackCareerRoadmap({
    required String targetRole,
    required int currentHskLevel,
    required String reason,
  }) => {
    'targetRole': targetRole,
    'currentHskLevel': currentHskLevel,
    'targetHskLevel': null,
    'summary':
        'Chưa thể cá nhân hóa lộ trình nghề nghiệp cho "$targetRole" do dịch vụ AI tạm thời không khả dụng.',
    'milestones': const <Map<String, dynamic>>[],
    'isEvaluated': false,
    'fallbackReason': reason,
  };

  static String _readString(Object? value) =>
      value == null ? '' : value.toString().trim();

  static String? _readNonEmptyString(Object? value) {
    final s = _readString(value);
    return s.isEmpty ? null : s;
  }

  static String? _readNullableString(Object? value) {
    if (value == null) return null;
    final s = value.toString().trim();
    return s.isEmpty ? null : s;
  }

  static int? _readBoundedScore(Object? value) {
    if (value is num) {
      return value.round().clamp(0, 100);
    }
    final parsed = int.tryParse('$value');
    return parsed?.clamp(0, 100);
  }

  static List<String> _readStringList(Object? value) {
    if (value is! List) return const [];
    return value
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
}
