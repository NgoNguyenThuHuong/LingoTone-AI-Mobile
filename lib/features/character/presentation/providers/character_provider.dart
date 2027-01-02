import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/providers/core_providers.dart';

/// Character dictionary item returned by `/api/v1/characters` (`ISS-17`).
class CharacterEntry {
  const CharacterEntry({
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

  factory CharacterEntry.fromJson(Map<String, dynamic> json) {
    return CharacterEntry(
      id: (json['id'] as num?)?.toInt() ?? 0,
      hanzi: json['hanzi']?.toString() ?? '',
      pinyin: json['pinyin']?.toString() ?? '',
      meaningEnglish: json['meaningEnglish']?.toString() ?? '',
      meaningVietnamese: json['meaningVietnamese']?.toString() ?? '',
      hskLevel: (json['hskLevel'] as num?)?.toInt() ?? 1,
      radical: json['radical']?.toString() ?? '',
      strokeCount: (json['strokeCount'] as num?)?.toInt() ?? 0,
      exampleChinese: json['exampleChinese']?.toString() ?? '',
      examplePinyin: json['examplePinyin']?.toString() ?? '',
      exampleVietnamese: json['exampleVietnamese']?.toString() ?? '',
    );
  }
}

/// Repository/service wrapper reusing [dioApiClientProvider] for Character UI (`ISS-17`).
class CharacterDictionaryClient {
  CharacterDictionaryClient(this._ref);

  final Ref _ref;

  Future<List<CharacterEntry>> searchCharacters(String query) async {
    final trimmed = query.trim();
    final env = await _ref
        .read(dioApiClientProvider)
        .requestTyped<List<CharacterEntry>>(
          'GET',
          ApiEndpoints.characters,
          queryParameters: {
            if (trimmed.isNotEmpty) 'search': trimmed,
            'page': 1,
            'pageSize': 30,
          },
          parser: (data) {
            if (data is Map<String, dynamic> && data['items'] is List) {
              return (data['items'] as List)
                  .whereType<Map<String, dynamic>>()
                  .map(CharacterEntry.fromJson)
                  .toList();
            }
            if (data is List) {
              return data
                  .whereType<Map<String, dynamic>>()
                  .map(CharacterEntry.fromJson)
                  .toList();
            }
            throw const AppException(
              'Dữ liệu từ điển Hán tự không hợp lệ.',
              type: AppErrorType.invalidResponse,
            );
          },
        );
    return env.data;
  }

  Future<String> generateHanziStory(String hanzi) async {
    final env = await _ref
        .read(dioApiClientProvider)
        .requestTyped<String>(
          'POST',
          ApiEndpoints.aiHanziStory,
          body: {'hanzi': hanzi},
          parser: (data) {
            if (data is Map<String, dynamic>) {
              return data['story']?.toString() ??
                  data['mnemonic']?.toString() ??
                  data['content']?.toString() ??
                  'Chưa có câu chuyện ghi nhớ cho chữ này.';
            }
            return data?.toString() ??
                'Chưa có câu chuyện ghi nhớ cho chữ này.';
          },
        );
    return env.data;
  }
}

final characterDictionaryClientProvider = Provider<CharacterDictionaryClient>(
  (ref) => CharacterDictionaryClient(ref),
);

final characterSearchProvider =
    FutureProvider.family<List<CharacterEntry>, String>((ref, query) async {
      return ref
          .read(characterDictionaryClientProvider)
          .searchCharacters(query);
    }, retry: (_, _) => null);
