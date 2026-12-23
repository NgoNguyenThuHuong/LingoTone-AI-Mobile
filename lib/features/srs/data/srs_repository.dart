import 'package:dio/dio.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/srs_scheduler.dart';
import 'srs_models.dart';
import 'srs_remote_data_source.dart';

/// Repository contract for online-first SRS flashcard review.
abstract interface class SrsRepository {
  Future<SrsDueResponse> getDueCards({CancelToken? cancelToken});

  Future<SrsReviewResult> reviewCard({
    required int cardId,
    required SrsRating rating,
    CancelToken? cancelToken,
  });
}

/// Online-first [SrsRepository] backed by Dart Shelf Backend (`/api/v1/srs/*`).
class OnlineSrsRepository implements SrsRepository {
  OnlineSrsRepository({required this.remoteDataSource});

  final SrsRemoteDataSource remoteDataSource;

  @override
  Future<SrsDueResponse> getDueCards({CancelToken? cancelToken}) {
    return remoteDataSource.fetchDueCards(cancelToken: cancelToken);
  }

  @override
  Future<SrsReviewResult> reviewCard({
    required int cardId,
    required SrsRating rating,
    CancelToken? cancelToken,
  }) {
    if (cardId <= 0) {
      throw const AppException(
        'Mã thẻ SRS không hợp lệ.',
        type: AppErrorType.badRequest,
        code: 'INVALID_CARD_ID',
      );
    }
    return remoteDataSource.reviewCard(
      cardId: cardId,
      rating: rating.value,
      cancelToken: cancelToken,
    );
  }
}
