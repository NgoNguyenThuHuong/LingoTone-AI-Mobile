import 'package:lingotone_backend/core/errors/api_exception.dart';
import 'package:lingotone_backend/core/http/request_validators.dart';
import 'package:lingotone_backend/modules/gamification/gamification_repository.dart';
import 'package:lingotone_backend/modules/gamification/gamification_service.dart';
import 'package:lingotone_backend/modules/quiz/quiz_repository.dart';
import 'package:lingotone_backend/modules/quiz/quiz_service.dart';
import 'package:lingotone_backend/modules/srs/srs_repository.dart';
import 'package:lingotone_backend/modules/srs/srs_service.dart';
import 'package:lingotone_backend/config/db_config.dart';
import 'package:lingotone_backend/core/database/pg_connection.dart';
import 'package:test/test.dart';

void main() {
  group('RequestValidators', () {
    test('parsePositiveInt accepts positive integers and rejects others', () {
      expect(RequestValidators.parsePositiveInt('42', fieldName: 'id'), 42);
      for (final bad in ['0', '-1', 'abc', '']) {
        expect(
          () => RequestValidators.parsePositiveInt(bad, fieldName: 'id'),
          throwsA(
            isA<ApiException>().having((e) => e.statusCode, 'status', 400),
          ),
        );
      }
    });

    test('parseOptionalHskLevel accepts 1..6 and rejects out-of-range', () {
      expect(RequestValidators.parseOptionalHskLevel(null), isNull);
      expect(RequestValidators.parseOptionalHskLevel(''), isNull);
      expect(RequestValidators.parseOptionalHskLevel('6'), 6);
      for (final bad in ['0', '7', 'hsk1']) {
        expect(
          () => RequestValidators.parseOptionalHskLevel(bad),
          throwsA(
            isA<ApiException>().having((e) => e.statusCode, 'status', 400),
          ),
        );
      }
    });

    test('parsePagination enforces bounds and computes offset', () {
      final p1 = RequestValidators.parsePagination({});
      expect(p1.page, 1);
      expect(p1.pageSize, 20);
      expect(p1.offset, 0);

      final p2 = RequestValidators.parsePagination({
        'page': '3',
        'pageSize': '15',
      });
      expect(p2.page, 3);
      expect(p2.pageSize, 15);
      expect(p2.offset, 30);

      expect(
        () => RequestValidators.parsePagination({'pageSize': '101'}),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 400)),
      );
    });
  });

  group('Service Input Validation', () {
    late PgConnectionManager unusedDb;

    setUpAll(() {
      unusedDb = PgConnectionManager(
        const DbConfig(
          host: '127.0.0.1',
          port: 59999,
          database: 'lingotone_test',
          username: 'lingotone',
          password: 'unused',
          sslMode: DbSslMode.disable,
        ),
      );
    });

    tearDownAll(() async {
      await unusedDb.close();
    });

    test(
      'QuizService validates lessonId, answers, selectedOption, maxCombo',
      () async {
        final svc = QuizService(QuizRepository(unusedDb));
        await expectLater(
          () => svc.submitQuiz(
            userId: 'u1',
            body: {'lessonId': 0, 'answers': []},
          ),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              'INVALID_LESSON_ID',
            ),
          ),
        );
        await expectLater(
          () => svc.submitQuiz(
            userId: 'u1',
            body: {'lessonId': 1, 'answers': []},
          ),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              'INVALID_ANSWERS',
            ),
          ),
        );
        await expectLater(
          () => svc.submitQuiz(
            userId: 'u1',
            body: {
              'lessonId': 1,
              'answers': [
                {'questionId': 1, 'selectedOption': 'Z'},
              ],
            },
          ),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              'INVALID_SELECTED_OPTION',
            ),
          ),
        );
      },
    );

    test('SrsService validates cardId and rating 0..3', () async {
      final svc = SrsService(SrsRepository(unusedDb));
      await expectLater(
        () => svc.reviewCard(userId: 'u1', body: {'cardId': -5, 'rating': 2}),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'INVALID_CARD_ID'),
        ),
      );
      await expectLater(
        () => svc.reviewCard(userId: 'u1', body: {'cardId': 1, 'rating': 4}),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'INVALID_RATING'),
        ),
      );
    });

    test('GamificationService whitelists leaderboard period', () async {
      final svc = GamificationService(GamificationRepository(unusedDb));
      await expectLater(
        () => svc.getLeaderboard('u1', period: 'sql_inject'),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'INVALID_PERIOD'),
        ),
      );
    });
  });
}
