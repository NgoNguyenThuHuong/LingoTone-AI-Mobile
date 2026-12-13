import '../../core/errors/api_exception.dart';
import '../../core/http/request_validators.dart';
import 'character_repository.dart';

class CharacterService {
  CharacterService(this._repo);

  final CharacterRepository _repo;

  Future<Map<String, dynamic>> searchCharacters(
    Map<String, String> queryParams,
  ) async {
    final hskLevel = RequestValidators.parseOptionalHskLevel(
      queryParams['hsk'],
    );
    final paging = RequestValidators.parsePagination(
      queryParams,
      defaultPageSize: 20,
    );
    return _repo.searchCharacters(
      search: queryParams['search'],
      hskLevel: hskLevel,
      page: paging.page,
      pageSize: paging.pageSize,
      offset: paging.offset,
    );
  }

  Future<Map<String, dynamic>> getCharacterDetail(String rawHanzi) async {
    final decoded = Uri.decodeComponent(rawHanzi).trim();
    if (decoded.isEmpty || decoded.length > 32) {
      throw ApiException.badRequest(
        'Invalid hanzi parameter.',
        code: 'INVALID_HANZI',
      );
    }
    return _repo.getCharacterDetail(decoded);
  }
}
