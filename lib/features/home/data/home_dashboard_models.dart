import '../../../core/errors/app_exception.dart';
import 'gamification_models.dart';

/// Next recommended lesson returned inside `GET /api/v1/home/dashboard`.
class CurrentLessonSummary {
  const CurrentLessonSummary({
    required this.id,
    required this.title,
    required this.description,
    required this.hskLevel,
    required this.orderIndex,
  });

  final int id;
  final String title;
  final String description;
  final int hskLevel;
  final int orderIndex;

  factory CurrentLessonSummary.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as num?)?.toInt() ?? 0;
    if (id <= 0) {
      throw const AppException(
        'Thông tin bài học hiện tại không hợp lệ.',
        type: AppErrorType.invalidResponse,
      );
    }
    return CurrentLessonSummary(
      id: id,
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      hskLevel: (json['hskLevel'] as num?)?.toInt() ?? 1,
      orderIndex: (json['orderIndex'] as num?)?.toInt() ?? 1,
    );
  }
}

/// Real dashboard payload returned by `GET /api/v1/home/dashboard`.
class DashboardSummaryModel {
  const DashboardSummaryModel({
    required this.displayName,
    required this.xp,
    required this.level,
    required this.streak,
    required this.wordsLearned,
    required this.lessonsCompleted,
    required this.totalLessons,
    required this.courseProgressPercent,
    this.currentLesson,
    this.dailyMissions = const [],
  });

  final String displayName;
  final int xp;
  final int level;
  final int streak;
  final int wordsLearned;
  final int lessonsCompleted;
  final int totalLessons;
  final double courseProgressPercent;
  final CurrentLessonSummary? currentLesson;
  final List<DailyMissionModel> dailyMissions;

  factory DashboardSummaryModel.fromJson(Map<String, dynamic> json) {
    final rawLesson = json['currentLesson'];
    final rawMissions = json['dailyMissions'];

    return DashboardSummaryModel(
      displayName: json['displayName']?.toString().trim().isNotEmpty == true
          ? json['displayName'].toString().trim()
          : 'Học viên',
      xp: (json['xp'] as num?)?.toInt() ?? 0,
      level: (json['level'] as num?)?.toInt() ?? 1,
      streak: (json['streak'] as num?)?.toInt() ?? 0,
      wordsLearned: (json['wordsLearned'] as num?)?.toInt() ?? 0,
      lessonsCompleted: (json['lessonsCompleted'] as num?)?.toInt() ?? 0,
      totalLessons: (json['totalLessons'] as num?)?.toInt() ?? 0,
      courseProgressPercent:
          (json['courseProgressPercent'] as num?)?.toDouble() ?? 0.0,
      currentLesson: rawLesson is Map<String, dynamic>
          ? CurrentLessonSummary.fromJson(rawLesson)
          : null,
      dailyMissions: rawMissions is List
          ? rawMissions
                .whereType<Map<String, dynamic>>()
                .map(DailyMissionModel.fromJson)
                .toList()
          : const [],
    );
  }
}
