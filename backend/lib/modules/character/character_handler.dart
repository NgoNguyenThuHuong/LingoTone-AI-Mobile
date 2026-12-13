import 'package:shelf/shelf.dart';

import '../../core/http/json_response.dart';
import 'character_service.dart';

class CharacterHandler {
  CharacterHandler(this._service);

  final CharacterService _service;

  Future<Response> searchCharacters(Request request) async {
    final result = await _service.searchCharacters(request.url.queryParameters);
    return JsonResponse.ok(result);
  }

  Future<Response> getCharacterDetail(Request request, String hanzi) async {
    final result = await _service.getCharacterDetail(hanzi);
    return JsonResponse.ok(result);
  }
}
