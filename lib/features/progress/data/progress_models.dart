/// Single day XP data point from `GET /api/v1/progress`.
class DailyXpPoint {
  const DailyXpPoint({required this.date, required this.xp});

  final String date;
  final int xp;

  factory DailyXpPoint.fromJson(Map<String, dynamic> json) {
    return DailyXpPoint(
      date: json['date']?.toString() ?? '',
      xp: (json['xp'] as num?)?.toInt() ?? 0,
    );
  }

  /// Short `dd/MM` label for chart X-axis.
  String get shortLabel {
    final parts = date.split('-');
    if (parts.length == 3) {
      return '${parts[2]}/${parts[1]}';
    }
    return date;
  }
}

/// Skill radar breakdown (0..100) from `GET /api/v1/progress`.
class SkillRadarModel {
  const SkillRadarModel({
    required this.vocab,
    required this.grammar,
    required this.reading,
    required this.listening,
    required this.speaking,
  });

  final int vocab;
  final int grammar;
  final int reading;
  final int listening;
  final int speaking;

  factory SkillRadarModel.fromJson(Map<String, dynamic> json) {
    return SkillRadarModel(
      vocab: (json['vocab'] as num?)?.toInt() ?? 0,
      grammar: (json['grammar'] as num?)?.toInt() ?? 0,
      reading: (json['reading'] as num?)?.toInt() ?? 0,
      listening: (json['listening'] as num?)?.toInt() ?? 0,
      speaking: (json['speaking'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Learning progress summary returned by `GET /api/v1/progress`.
class ProgressSummaryModel {
  const ProgressSummaryModel({
    required this.completedLessons,
    required this.totalLessons,
    required this.wordsLearned,
    required this.streak,
    required this.weeklyXp,
    required this.skillRadar,
  });

  final int completedLessons;
  final int totalLessons;
  final int wordsLearned;
  final int streak;
  final List<DailyXpPoint> weeklyXp;
  final SkillRadarModel skillRadar;

  factory ProgressSummaryModel.fromJson(Map<String, dynamic> json) {
    final rawWeekly = json['weeklyXp'];
    final weeklyList = rawWeekly is List
        ? rawWeekly
              .whereType<Map<String, dynamic>>()
              .map(DailyXpPoint.fromJson)
              .toList(growable: false)
        : const <DailyXpPoint>[];

    final rawRadar = json['skillRadar'];
    final radar = rawRadar is Map<String, dynamic>
        ? SkillRadarModel.fromJson(rawRadar)
        : const SkillRadarModel(
            vocab: 0,
            grammar: 0,
            reading: 0,
            listening: 0,
            speaking: 0,
          );

    return ProgressSummaryModel(
      completedLessons: (json['completedLessons'] as num?)?.toInt() ?? 0,
      totalLessons: (json['totalLessons'] as num?)?.toInt() ?? 0,
      wordsLearned: (json['wordsLearned'] as num?)?.toInt() ?? 0,
      streak: (json['streak'] as num?)?.toInt() ?? 0,
      weeklyXp: weeklyList,
      skillRadar: radar,
    );
  }
}
