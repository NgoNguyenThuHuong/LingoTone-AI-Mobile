import 'package:postgres/postgres.dart';

import '../../core/database/pg_connection.dart';
import '../../core/errors/api_exception.dart';

class CharacterRepository {
  CharacterRepository(this._db);

  final PgConnectionManager _db;

  Future<Map<String, dynamic>> searchCharacters({
    String? search,
    int? hskLevel,
    required int page,
    required int pageSize,
    required int offset,
  }) async {
    final trimmed = search?.trim();
    final pattern = (trimmed == null || trimmed.isEmpty) ? null : '%$trimmed%';

    final countRows = await _db.pool.execute(
      Sql.named('''
        SELECT COUNT(*)::int
        FROM hsk_words
        WHERE (@hskLevel::int IS NULL OR hsk_level = @hskLevel::int)
          AND (
            @pattern::text IS NULL
            OR hanzi ILIKE @pattern::text
            OR pinyin ILIKE @pattern::text
            OR meaning_vietnamese ILIKE @pattern::text
            OR meaning_english ILIKE @pattern::text
          )
      '''),
      parameters: {'hskLevel': hskLevel, 'pattern': pattern},
    );
    final totalItems = countRows.first[0] as int;
    final totalPages = totalItems == 0
        ? 0
        : ((totalItems + pageSize - 1) ~/ pageSize);

    final rows = await _db.pool.execute(
      Sql.named('''
        SELECT id, hanzi, pinyin, meaning_english, meaning_vietnamese,
               hsk_level, radical, stroke_count, example_chinese,
               example_pinyin, example_vietnamese
        FROM hsk_words
        WHERE (@hskLevel::int IS NULL OR hsk_level = @hskLevel::int)
          AND (
            @pattern::text IS NULL
            OR hanzi ILIKE @pattern::text
            OR pinyin ILIKE @pattern::text
            OR meaning_vietnamese ILIKE @pattern::text
            OR meaning_english ILIKE @pattern::text
          )
        ORDER BY hsk_level ASC, id ASC
        LIMIT @limit OFFSET @offset
      '''),
      parameters: {
        'hskLevel': hskLevel,
        'pattern': pattern,
        'limit': pageSize,
        'offset': offset,
      },
    );

    final items = rows
        .map(
          (r) => {
            'id': r[0] as int,
            'hanzi': r[1].toString(),
            'pinyin': r[2].toString(),
            'meaningEnglish': r[3].toString(),
            'meaningVietnamese': r[4].toString(),
            'hskLevel': r[5] as int,
            'radical': r[6].toString(),
            'strokeCount': r[7] as int,
            'exampleChinese': r[8].toString(),
            'examplePinyin': r[9].toString(),
            'exampleVietnamese': r[10].toString(),
          },
        )
        .toList();

    return {
      'items': items,
      'page': page,
      'pageSize': pageSize,
      'totalPages': totalPages,
      'totalItems': totalItems,
    };
  }

  Future<Map<String, dynamic>> getCharacterDetail(String hanzi) async {
    final charRows = await _db.pool.execute(
      Sql.named('''
        SELECT id, character, pinyin, han_viet, meaning, radical,
               stroke_count, hsk_level
        FROM chinese_characters
        WHERE character = @hanzi
        LIMIT 1
      '''),
      parameters: {'hanzi': hanzi},
    );

    final compoundRows = await _db.pool.execute(
      Sql.named('''
        SELECT id, hanzi, pinyin, meaning_english, meaning_vietnamese, hsk_level
        FROM hsk_words
        WHERE hanzi ILIKE @pattern
        ORDER BY hsk_level ASC, length(hanzi) ASC, id ASC
        LIMIT 20
      '''),
      parameters: {'pattern': '%$hanzi%'},
    );

    if (charRows.isEmpty && compoundRows.isEmpty) {
      throw ApiException.notFound(
        'Character "$hanzi" not found.',
        code: 'CHARACTER_NOT_FOUND',
      );
    }

    Map<String, dynamic>? word;
    if (charRows.isNotEmpty) {
      final r = charRows.first;
      word = {
        'id': r[0] as int,
        'character': r[1].toString(),
        'pinyin': r[2].toString(),
        'hanViet': r[3].toString(),
        'meaning': r[4].toString(),
        'radical': r[5].toString(),
        'strokeCount': r[6] as int,
        'hskLevel': r[7] as int,
      };
    }

    final compounds = compoundRows
        .map(
          (r) => {
            'id': r[0] as int,
            'hanzi': r[1].toString(),
            'pinyin': r[2].toString(),
            'meaningEnglish': r[3].toString(),
            'meaningVietnamese': r[4].toString(),
            'hskLevel': r[5] as int,
          },
        )
        .toList();

    return {'word': word, 'compounds': compounds};
  }
}
