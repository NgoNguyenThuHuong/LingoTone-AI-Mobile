import 'package:dio/dio.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/network/dio_api_client.dart';
import 'pronunciation_models.dart';

/// Online-first remote data source for `/api/v1/characters/*` endpoints.
class CharacterPracticeRemoteDataSource {
  CharacterPracticeRemoteDataSource({required this.apiClient});

  final DioApiClient apiClient;

  Future<CharacterPageResult> searchCharacters({
    String? search,
    int? hskLevel,
    int page = 1,
    int pageSize = 20,
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<CharacterPageResult>(
      'GET',
      ApiEndpoints.characters,
      queryParameters: {
        'page': page,
        'pageSize': pageSize,
        'search': ?search,
        'hsk': ?hskLevel,
      },
      cancelToken: cancelToken,
      parser: (data) => CharacterPageResult.fromJson(_expectMap(data)),
    );
    return envelope.data;
  }

  Future<CharacterDetailResult> getCharacterDetail(
    String hanzi, {
    CancelToken? cancelToken,
  }) async {
    final envelope = await apiClient.requestTyped<CharacterDetailResult>(
      'GET',
      ApiEndpoints.characterDetail(hanzi),
      cancelToken: cancelToken,
      parser: (data) => CharacterDetailResult.fromJson(_expectMap(data)),
    );
    return envelope.data;
  }

  static Map<String, dynamic> _expectMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((key, value) => MapEntry(key.toString(), value));
    }
    throw const AppException(
      'Dữ liệu từ máy chủ không đúng định dạng.',
      type: AppErrorType.invalidResponse,
    );
  }
}
