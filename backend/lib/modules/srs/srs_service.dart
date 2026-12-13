import '../../core/errors/api_exception.dart';
import 'srs_repository.dart';

class SrsService {
  SrsService(this._repo);

  final SrsRepository _repo;

  Future<Map<String, dynamic>> getDueCards(String userId) =>
      _repo.getDueCards(userId);

  Future<Map<String, dynamic>> reviewCard({
    required String userId,
    required Map<String, dynamic> body,
  }) async {
    final cardIdRaw = body['cardId'];
    final ratingRaw = body['rating'];

    final cardId = cardIdRaw is int ? cardIdRaw : int.tryParse('$cardIdRaw');
    if (cardId == null || cardId <= 0) {
      throw ApiException.badRequest(
        'cardId must be a positive integer.',
        code: 'INVALID_CARD_ID',
      );
    }

    final rating = ratingRaw is int ? ratingRaw : int.tryParse('$ratingRaw');
    if (rating == null || rating < 0 || rating > 3) {
      throw ApiException.badRequest(
        'rating must be an integer between 0 and 3.',
        code: 'INVALID_RATING',
      );
    }

    return _repo.reviewCard(userId: userId, cardId: cardId, rating: rating);
  }
}
