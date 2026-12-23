import '../../../core/errors/app_exception.dart';

/// Word/character item returned by `GET /api/v1/characters`.
class CharacterPracticeItem {
  const CharacterPracticeItem({
    required this.id,
    required this.hanzi,
    required this.pinyin,
    required this.meaningEnglish,
    required this.meaningVietnamese,
    required this.hskLevel,
    required this.radical,
    required this.strokeCount,
    required this.exampleChinese,
    required this.examplePinyin,
    required this.exampleVietnamese,
  });

  final int id;
  final String hanzi;
  final String pinyin;
  final String meaningEnglish;
  final String meaningVietnamese;
  final int hskLevel;
  final String radical;
  final int strokeCount;
  final String exampleChinese;
  final String examplePinyin;
  final String exampleVietnamese;

  /// First single Hanzi rune for handwriting canvas practice.
  String get primaryCharacter =>
      hanzi.runes.isEmpty ? '' : String.fromCharCode(hanzi.runes.first);

  factory CharacterPracticeItem.fromJson(Map<String, dynamic> json) {
    final hanzi = _readRequiredString(json, 'hanzi');
    return CharacterPracticeItem(
      id: _readInt(json['id'], defaultValue: 0),
      hanzi: hanzi,
      pinyin: _readString(json['pinyin']),
      meaningEnglish: _readString(json['meaningEnglish']),
      meaningVietnamese: _readString(json['meaningVietnamese']),
      hskLevel: _readInt(json['hskLevel'], defaultValue: 1),
      radical: _readString(json['radical']),
      strokeCount: _readInt(json['strokeCount'], defaultValue: 0),
      exampleChinese: _readString(json['exampleChinese']),
      examplePinyin: _readString(json['examplePinyin']),
      exampleVietnamese: _readString(json['exampleVietnamese']),
    );
  }
}

/// Paginated response returned by `GET /api/v1/characters`.
class CharacterPageResult {
  const CharacterPageResult({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.totalPages,
    required this.totalItems,
  });

  final List<CharacterPracticeItem> items;
  final int page;
  final int pageSize;
  final int totalPages;
  final int totalItems;

  factory CharacterPageResult.fromJson(Map<String, dynamic> json) {
    final itemsRaw = json['items'];
    if (itemsRaw is! List) {
      throw const AppException(
        'Danh sách chữ Hán từ máy chủ không đúng định dạng.',
        type: AppErrorType.invalidResponse,
      );
    }
    return CharacterPageResult(
      items: List.unmodifiable(
        itemsRaw.map((e) => CharacterPracticeItem.fromJson(_expectMap(e))),
      ),
      page: _readInt(json['page'], defaultValue: 1),
      pageSize: _readInt(json['pageSize'], defaultValue: 20),
      totalPages: _readInt(json['totalPages'], defaultValue: 0),
      totalItems: _readInt(json['totalItems'], defaultValue: 0),
    );
  }
}

/// Detailed single-character metadata from `GET /api/v1/characters/:hanzi`.
class CharacterWordInfo {
  const CharacterWordInfo({
    required this.id,
    required this.character,
    required this.pinyin,
    required this.hanViet,
    required this.meaning,
    required this.radical,
    required this.strokeCount,
    required this.hskLevel,
  });

  final int id;
  final String character;
  final String pinyin;
  final String hanViet;
  final String meaning;
  final String radical;
  final int strokeCount;
  final int hskLevel;

  factory CharacterWordInfo.fromJson(Map<String, dynamic> json) {
    return CharacterWordInfo(
      id: _readInt(json['id'], defaultValue: 0),
      character: _readRequiredString(json, 'character'),
      pinyin: _readString(json['pinyin']),
      hanViet: _readString(json['hanViet']),
      meaning: _readString(json['meaning']),
      radical: _readString(json['radical']),
      strokeCount: _readInt(json['strokeCount'], defaultValue: 0),
      hskLevel: _readInt(json['hskLevel'], defaultValue: 1),
    );
  }
}

/// Compound HSK word entry from `GET /api/v1/characters/:hanzi`.
class CharacterCompoundItem {
  const CharacterCompoundItem({
    required this.id,
    required this.hanzi,
    required this.pinyin,
    required this.meaningEnglish,
    required this.meaningVietnamese,
    required this.hskLevel,
  });

  final int id;
  final String hanzi;
  final String pinyin;
  final String meaningEnglish;
  final String meaningVietnamese;
  final int hskLevel;

  factory CharacterCompoundItem.fromJson(Map<String, dynamic> json) {
    return CharacterCompoundItem(
      id: _readInt(json['id'], defaultValue: 0),
      hanzi: _readRequiredString(json, 'hanzi'),
      pinyin: _readString(json['pinyin']),
      meaningEnglish: _readString(json['meaningEnglish']),
      meaningVietnamese: _readString(json['meaningVietnamese']),
      hskLevel: _readInt(json['hskLevel'], defaultValue: 1),
    );
  }
}

/// Detail envelope data returned by `GET /api/v1/characters/:hanzi`.
class CharacterDetailResult {
  const CharacterDetailResult({this.word, this.compounds = const []});

  final CharacterWordInfo? word;
  final List<CharacterCompoundItem> compounds;

  factory CharacterDetailResult.fromJson(Map<String, dynamic> json) {
    final wordRaw = json['word'];
    final word = wordRaw is Map
        ? CharacterWordInfo.fromJson(_expectMap(wordRaw))
        : null;

    final compounds = <CharacterCompoundItem>[];
    if (json['compounds'] is List) {
      for (final item in json['compounds'] as List) {
        if (item is Map) {
          compounds.add(CharacterCompoundItem.fromJson(_expectMap(item)));
        }
      }
    }

    return CharacterDetailResult(
      word: word,
      compounds: List.unmodifiable(compounds),
    );
  }
}

Map<String, dynamic> _expectMap(dynamic raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) {
    return raw.map((key, value) => MapEntry(key.toString(), value));
  }
  throw const AppException(
    'Dữ liệu chữ Hán không đúng định dạng.',
    type: AppErrorType.invalidResponse,
  );
}

String _readRequiredString(Map<String, dynamic> json, String key) {
  final value = _readString(json[key]);
  if (value.isEmpty) {
    throw AppException(
      'Thiếu trường "$key" trong phản hồi chữ Hán.',
      type: AppErrorType.invalidResponse,
    );
  }
  return value;
}

String _readString(Object? raw) => raw == null ? '' : raw.toString().trim();

int _readInt(Object? raw, {required int defaultValue}) {
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  return int.tryParse('${raw ?? ''}') ?? defaultValue;
}
