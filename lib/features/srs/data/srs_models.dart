import '../../../core/errors/app_exception.dart';

/// SRS flashcard item returned by `GET /api/v1/srs/due` and `POST /api/v1/srs/review`.
class SrsCard {
  const SrsCard({
    required this.id,
    required this.word,
    required this.pinyin,
    required this.meaning,
    required this.srsLevel,
    required this.nextReviewAt,
  });

  final int id;
  final String word;
  final String pinyin;
  final String meaning;
  final int srsLevel;
  final DateTime nextReviewAt;

  factory SrsCard.fromJson(Map<String, dynamic> json) {
    final nextReviewRaw = json['nextReviewAt']?.toString() ?? '';
    final parsedDate = DateTime.tryParse(nextReviewRaw);
    if (parsedDate == null) {
      throw const AppException(
        'Trường "nextReviewAt" của thẻ SRS không hợp lệ.',
        type: AppErrorType.invalidResponse,
      );
    }

    return SrsCard(
      id: _readInt(json, 'id'),
      word: _readString(json, 'word'),
      pinyin: _readString(json, 'pinyin', defaultValue: ''),
      meaning: _readString(json, 'meaning', defaultValue: ''),
      srsLevel: _readInt(json, 'srsLevel', defaultValue: 0),
      nextReviewAt: parsedDate.toUtc(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SrsCard &&
          id == other.id &&
          word == other.word &&
          pinyin == other.pinyin &&
          meaning == other.meaning &&
          srsLevel == other.srsLevel &&
          nextReviewAt == other.nextReviewAt;

  @override
  int get hashCode =>
      Object.hash(id, word, pinyin, meaning, srsLevel, nextReviewAt);
}

/// Payload returned by `GET /api/v1/srs/due`.
class SrsDueResponse {
  const SrsDueResponse({required this.totalDue, required this.cards});

  final int totalDue;
  final List<SrsCard> cards;

  bool get isEmpty => cards.isEmpty;

  factory SrsDueResponse.fromJson(Map<String, dynamic> json) {
    final rawCards = json['cards'];
    if (rawCards is! List) {
      throw const AppException(
        'Danh sách thẻ SRS từ máy chủ không hợp lệ.',
        type: AppErrorType.invalidResponse,
      );
    }

    return SrsDueResponse(
      totalDue: _readInt(json, 'totalDue', defaultValue: rawCards.length),
      cards: rawCards
          .map((item) => SrsCard.fromJson(_expectMap(item)))
          .toList(),
    );
  }
}

/// Server-confirmed SRS review result returned by `POST /api/v1/srs/review`.
class SrsReviewResult {
  const SrsReviewResult({
    required this.newLevel,
    required this.nextReviewAt,
    required this.xpGained,
    required this.nextCard,
  });

  final int newLevel;
  final DateTime nextReviewAt;
  final int xpGained;
  final SrsCard? nextCard;

  factory SrsReviewResult.fromJson(Map<String, dynamic> json) {
    final nextReviewRaw = json['nextReviewAt']?.toString() ?? '';
    final parsedDate = DateTime.tryParse(nextReviewRaw);
    if (parsedDate == null) {
      throw const AppException(
        'Phản hồi "nextReviewAt" sau khi đánh giá SRS không hợp lệ.',
        type: AppErrorType.invalidResponse,
      );
    }

    final rawNextCard = json['nextCard'];
    return SrsReviewResult(
      newLevel: _readInt(json, 'newLevel'),
      nextReviewAt: parsedDate.toUtc(),
      xpGained: _readInt(json, 'xpGained', defaultValue: 0),
      nextCard: rawNextCard == null
          ? null
          : SrsCard.fromJson(_expectMap(rawNextCard)),
    );
  }
}

Map<String, dynamic> _expectMap(Object? raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) {
    return raw.map((key, value) => MapEntry(key.toString(), value));
  }
  throw const AppException(
    'Dữ liệu SRS từ máy chủ không đúng định dạng.',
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
    'Thiếu trường "$key" trong dữ liệu SRS.',
    type: AppErrorType.invalidResponse,
  );
}
