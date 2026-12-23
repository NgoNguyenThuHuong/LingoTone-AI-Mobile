/// Match band derived deterministically from STT text similarity (`0..100%`).
enum PronunciationMatchBand { exact, close, partial, needsRetry, noSpeech }

/// Per-character match status used to highlight matched vs. missed Hanzi.
class PronunciationCharacterMatch {
  const PronunciationCharacterMatch({
    required this.character,
    required this.isMatched,
  });

  final String character;
  final bool isMatched;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PronunciationCharacterMatch &&
          character == other.character &&
          isMatched == other.isMatched;

  @override
  int get hashCode => Object.hash(character, isMatched);
}

/// Deterministic result comparing a target Chinese phrase against STT transcript.
///
/// Never uses random scores and explicitly surfaces [toneLimitationDisclaimer]
/// so users understand this measures speech-to-text character matching rather
/// than acoustic tone grading.
class PronunciationMatchResult {
  const PronunciationMatchResult({
    required this.targetText,
    required this.recognizedText,
    required this.normalizedTarget,
    required this.normalizedRecognized,
    required this.similarityPercent,
    required this.matchedCharacters,
    required this.totalCharacters,
    required this.editDistance,
    required this.isExactMatch,
    required this.band,
    required this.characterMatches,
  });

  final String targetText;
  final String recognizedText;
  final String normalizedTarget;
  final String normalizedRecognized;
  final int similarityPercent;
  final int matchedCharacters;
  final int totalCharacters;
  final int editDistance;
  final bool isExactMatch;
  final PronunciationMatchBand band;
  final List<PronunciationCharacterMatch> characterMatches;
}

/// Pure, deterministic Chinese text comparator for Speech-to-Text practice (`ISS-12`).
class PronunciationMatcher {
  const PronunciationMatcher._();

  static const String toneLimitationDisclaimer =
      'Lưu ý: Kết quả trên đối chiếu mức độ khớp văn bản từ nhận diện giọng nói (STT), '
      'không phải đánh giá ngữ âm học hay chấm chính xác thanh điệu chuyên sâu.';

  static final RegExp _ignoredChars = RegExp(
    r'''[\s\u3000\u200B\uFEFF.,!?;:'"`()\[\]{}<>\/\\|\-_+=~@#$%^&*，。！？、；：“”‘’（）【】《》〈〉「」『』·…—–]''',
  );

  /// Normalizes Chinese text by trimming, lowercasing ASCII, and removing
  /// punctuation and whitespace.
  static String normalize(String raw) {
    return raw.trim().toLowerCase().replaceAll(_ignoredChars, '');
  }

  /// Evaluates [recognizedText] against [targetText] deterministically using
  /// Levenshtein edit distance and LCS character alignment.
  static PronunciationMatchResult evaluate({
    required String targetText,
    required String recognizedText,
  }) {
    final normTarget = normalize(targetText);
    final normRecognized = normalize(recognizedText);

    final targetChars = _toChars(normTarget);
    final recognizedChars = _toChars(normRecognized);

    if (targetChars.isEmpty) {
      return PronunciationMatchResult(
        targetText: targetText,
        recognizedText: recognizedText,
        normalizedTarget: normTarget,
        normalizedRecognized: normRecognized,
        similarityPercent: 0,
        matchedCharacters: 0,
        totalCharacters: 0,
        editDistance: recognizedChars.length,
        isExactMatch: false,
        band: PronunciationMatchBand.noSpeech,
        characterMatches: const [],
      );
    }

    if (recognizedChars.isEmpty) {
      return PronunciationMatchResult(
        targetText: targetText,
        recognizedText: recognizedText,
        normalizedTarget: normTarget,
        normalizedRecognized: normRecognized,
        similarityPercent: 0,
        matchedCharacters: 0,
        totalCharacters: targetChars.length,
        editDistance: targetChars.length,
        isExactMatch: false,
        band: PronunciationMatchBand.noSpeech,
        characterMatches: List.unmodifiable([
          for (final ch in targetChars)
            PronunciationCharacterMatch(character: ch, isMatched: false),
        ]),
      );
    }

    final distance = _levenshtein(targetChars, recognizedChars);
    final maxLen = targetChars.length >= recognizedChars.length
        ? targetChars.length
        : recognizedChars.length;
    final similarity = (((maxLen - distance) / maxLen) * 100).round().clamp(
      0,
      100,
    );

    final matchedIndices = _lcsMatchedTargetIndices(
      targetChars,
      recognizedChars,
    );
    final charMatches = <PronunciationCharacterMatch>[
      for (var i = 0; i < targetChars.length; i++)
        PronunciationCharacterMatch(
          character: targetChars[i],
          isMatched: matchedIndices.contains(i),
        ),
    ];

    final isExact = normTarget == normRecognized;
    final band = isExact
        ? PronunciationMatchBand.exact
        : similarity >= 70
        ? PronunciationMatchBand.close
        : similarity >= 40
        ? PronunciationMatchBand.partial
        : PronunciationMatchBand.needsRetry;

    return PronunciationMatchResult(
      targetText: targetText,
      recognizedText: recognizedText,
      normalizedTarget: normTarget,
      normalizedRecognized: normRecognized,
      similarityPercent: similarity,
      matchedCharacters: matchedIndices.length,
      totalCharacters: targetChars.length,
      editDistance: distance,
      isExactMatch: isExact,
      band: band,
      characterMatches: List.unmodifiable(charMatches),
    );
  }

  static List<String> _toChars(String input) =>
      input.runes.map(String.fromCharCode).toList(growable: false);

  static int _levenshtein(List<String> a, List<String> b) {
    final m = a.length;
    final n = b.length;
    var prev = List<int>.generate(n + 1, (j) => j);
    var curr = List<int>.filled(n + 1, 0);

    for (var i = 1; i <= m; i++) {
      curr[0] = i;
      for (var j = 1; j <= n; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        final del = prev[j] + 1;
        final ins = curr[j - 1] + 1;
        final sub = prev[j - 1] + cost;
        var minVal = del < ins ? del : ins;
        if (sub < minVal) minVal = sub;
        curr[j] = minVal;
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[n];
  }

  static Set<int> _lcsMatchedTargetIndices(
    List<String> target,
    List<String> recognized,
  ) {
    final m = target.length;
    final n = recognized.length;
    final dp = List.generate(m + 1, (_) => List<int>.filled(n + 1, 0));

    for (var i = 1; i <= m; i++) {
      for (var j = 1; j <= n; j++) {
        if (target[i - 1] == recognized[j - 1]) {
          dp[i][j] = dp[i - 1][j - 1] + 1;
        } else {
          dp[i][j] = dp[i - 1][j] >= dp[i][j - 1] ? dp[i - 1][j] : dp[i][j - 1];
        }
      }
    }

    final matched = <int>{};
    var i = m;
    var j = n;
    while (i > 0 && j > 0) {
      if (target[i - 1] == recognized[j - 1]) {
        matched.add(i - 1);
        i--;
        j--;
      } else if (dp[i - 1][j] >= dp[i][j - 1]) {
        i--;
      } else {
        j--;
      }
    }
    return matched;
  }
}
