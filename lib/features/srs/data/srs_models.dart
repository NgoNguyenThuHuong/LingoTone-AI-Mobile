/// Rating options matching Backend `/api/v1/srs/review` (`rating` 0..3).
enum SrsReviewRating {
  again(0, 'Quên'),
  hard(1, 'Khó'),
  good(2, 'Nhớ'),
  easy(3, 'Dễ');

  const SrsReviewRating(this.value, this.label);
  final int value;
  final String label;
}

/// Flashcard data model for SRS UI (`ISS-23`), ready to bind to `SrsProvider` (`ISS-09`).
class SrsCardModel {
  const SrsCardModel({
    required this.cardId,
    required this.hanzi,
    required this.pinyin,
    required this.meaningVi,
    this.exampleSentence,
  });

  final int cardId;
  final String hanzi;
  final String pinyin;
  final String meaningVi;
  final String? exampleSentence;

  factory SrsCardModel.fromJson(Map<String, dynamic> json) {
    return SrsCardModel(
      cardId: (json['cardId'] as num?)?.toInt() ?? 0,
      hanzi: json['hanzi']?.toString() ?? '',
      pinyin: json['pinyin']?.toString() ?? '',
      meaningVi: json['meaningVi']?.toString() ?? '',
      exampleSentence: json['exampleSentence']?.toString(),
    );
  }
}
