import 'dart:convert';
import 'dart:io';

import 'package:postgres/postgres.dart';

import 'pg_connection.dart';

/// Sample/test-only HSK word entry parsed from a fixture JSON file.
class HskWordRecord {
  const HskWordRecord({
    required this.hanzi,
    required this.pinyin,
    required this.meaningEnglish,
    required this.meaningVietnamese,
    required this.hskLevel,
    required this.radical,
    required this.strokeCount,
  });

  final String hanzi;
  final String pinyin;
  final String meaningEnglish;
  final String meaningVietnamese;
  final int hskLevel;
  final String radical;
  final int strokeCount;

  factory HskWordRecord.fromJson(Map<String, dynamic> json) {
    final translations = json['translations'] as Map<String, dynamic>?;
    final engList = (translations?['eng'] as List<dynamic>?) ?? const [];
    return HskWordRecord(
      hanzi: (json['hanzi'] ?? '').toString(),
      pinyin: (json['pinyin'] ?? '').toString(),
      meaningEnglish: engList.map((e) => e.toString()).join('; '),
      meaningVietnamese: (json['vi'] ?? '').toString(),
      hskLevel: (json['level'] as num?)?.toInt() ?? 1,
      radical: (json['radicals'] ?? '').toString(),
      strokeCount: (json['strokes'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Imports HSK records strictly from an explicitly marked test fixture.
///
/// Production HSK data import remains disabled until data licensing is verified.
class HskFixtureImporter {
  HskFixtureImporter(this._db);

  final PgConnectionManager _db;

  /// Parses JSON records from [fixturePath], requiring `isTestFixture: true` metadata.
  static List<HskWordRecord> parseTestFixture(String fixturePath) {
    final raw = File(fixturePath).readAsStringSync();
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic> || decoded['isTestFixture'] != true) {
      throw const DatabaseException(
        'Refusing to import: fixture must explicitly declare "isTestFixture": true.',
      );
    }
    final items = decoded['items'] as List<dynamic>? ?? const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map(HskWordRecord.fromJson)
        .where((w) => w.hanzi.isNotEmpty)
        .toList();
  }

  /// Inserts parsed fixture records into `hsk_words` inside a transaction.
  Future<int> importFixture(String fixturePath) async {
    final records = parseTestFixture(fixturePath);
    if (records.isEmpty) return 0;

    return _db.runTransaction((TxSession tx) async {
      var inserted = 0;
      for (final w in records) {
        await tx.execute(
          Sql.named('''
            INSERT INTO hsk_words (
              hanzi, pinyin, meaning_english, meaning_vietnamese,
              hsk_level, radical, stroke_count
            ) VALUES (
              @hanzi, @pinyin, @eng, @vi, @level, @radical, @strokes
            )
          '''),
          parameters: {
            'hanzi': w.hanzi,
            'pinyin': w.pinyin,
            'eng': w.meaningEnglish,
            'vi': w.meaningVietnamese,
            'level': w.hskLevel,
            'radical': w.radical,
            'strokes': w.strokeCount,
          },
        );
        inserted++;
      }
      return inserted;
    });
  }
}
