import 'package:dio/dio.dart';

import '../../../core/errors/app_exception.dart';
import 'character_practice_remote_data_source.dart';
import 'pronunciation_models.dart';

/// Repository contract for `/api/v1/characters/*` shared by Pronunciation & Handwriting (`ISS-12`).
abstract interface class CharacterPracticeRepository {
  Future<CharacterPageResult> searchCharacters({
    String? search,
    int? hskLevel,
    int page = 1,
    int pageSize = 20,
    CancelToken? cancelToken,
  });

  Future<CharacterDetailResult> getCharacterDetail(
    String hanzi, {
    CancelToken? cancelToken,
  });
}

/// Online-first [CharacterPracticeRepository] backed by Dart Shelf Backend.
class OnlineCharacterPracticeRepository implements CharacterPracticeRepository {
  OnlineCharacterPracticeRepository({required this.remoteDataSource});

  final CharacterPracticeRemoteDataSource remoteDataSource;

  @override
  Future<CharacterPageResult> searchCharacters({
    String? search,
    int? hskLevel,
    int page = 1,
    int pageSize = 20,
    CancelToken? cancelToken,
  }) {
    if (hskLevel != null && (hskLevel < 1 || hskLevel > 6)) {
      throw const AppException(
        'Cấp độ HSK phải nằm trong khoảng 1 đến 6.',
        type: AppErrorType.badRequest,
        code: 'INVALID_HSK_LEVEL',
      );
    }
    if (page < 1) {
      throw const AppException(
        'Số trang phải lớn hơn hoặc bằng 1.',
        type: AppErrorType.badRequest,
        code: 'INVALID_PAGE',
      );
    }
    if (pageSize < 1 || pageSize > 100) {
      throw const AppException(
        'Kích thước trang phải trong khoảng 1 đến 100.',
        type: AppErrorType.badRequest,
        code: 'INVALID_PAGE_SIZE',
      );
    }

    final cleanedSearch = search?.trim();
    return remoteDataSource.searchCharacters(
      search: (cleanedSearch == null || cleanedSearch.isEmpty)
          ? null
          : cleanedSearch,
      hskLevel: hskLevel,
      page: page,
      pageSize: pageSize,
      cancelToken: cancelToken,
    );
  }

  @override
  Future<CharacterDetailResult> getCharacterDetail(
    String hanzi, {
    CancelToken? cancelToken,
  }) {
    final cleaned = hanzi.trim();
    if (cleaned.isEmpty || cleaned.length > 32) {
      throw const AppException(
        'Chữ Hán tra cứu không hợp lệ.',
        type: AppErrorType.badRequest,
        code: 'INVALID_HANZI',
      );
    }
    return remoteDataSource.getCharacterDetail(
      cleaned,
      cancelToken: cancelToken,
    );
  }
}
