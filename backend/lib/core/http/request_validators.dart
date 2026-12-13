import '../errors/api_exception.dart';

/// Shared query/path validation helpers for Core REST APIs.
class RequestValidators {
  const RequestValidators._();

  static int parsePositiveInt(String raw, {required String fieldName}) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed <= 0) {
      throw ApiException.badRequest(
        '$fieldName must be a positive integer.',
        code: 'INVALID_${fieldName.toUpperCase()}',
      );
    }
    return parsed;
  }

  static int? parseOptionalPositiveInt(
    String? raw, {
    required String fieldName,
  }) {
    if (raw == null || raw.trim().isEmpty) return null;
    return parsePositiveInt(raw, fieldName: fieldName);
  }

  static int? parseOptionalHskLevel(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed < 1 || parsed > 6) {
      throw ApiException.badRequest(
        'hskLevel must be between 1 and 6.',
        code: 'INVALID_HSK_LEVEL',
      );
    }
    return parsed;
  }

  static ({int page, int pageSize, int offset}) parsePagination(
    Map<String, String> queryParams, {
    int defaultPageSize = 20,
    int maxPageSize = 100,
  }) {
    final pageRaw = queryParams['page'];
    final sizeRaw = queryParams['pageSize'];

    final page = pageRaw == null || pageRaw.trim().isEmpty
        ? 1
        : parsePositiveInt(pageRaw, fieldName: 'page');
    final pageSize = sizeRaw == null || sizeRaw.trim().isEmpty
        ? defaultPageSize
        : parsePositiveInt(sizeRaw, fieldName: 'pageSize');

    if (pageSize > maxPageSize) {
      throw ApiException.badRequest(
        'pageSize must not exceed $maxPageSize.',
        code: 'INVALID_PAGE_SIZE',
      );
    }

    return (page: page, pageSize: pageSize, offset: (page - 1) * pageSize);
  }
}
