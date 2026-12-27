import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/core/errors/app_exception.dart';
import 'package:lingotone_mobile/core/network/dio_api_client.dart';
import 'package:lingotone_mobile/core/services/notification_service.dart';
import 'package:lingotone_mobile/core/storage/secure_token_storage.dart';
import 'package:lingotone_mobile/features/auth/data/auth_models.dart';
import 'package:lingotone_mobile/features/auth/presentation/providers/auth_provider.dart';
import 'package:lingotone_mobile/features/srs/data/srs_models.dart';
import 'package:lingotone_mobile/features/srs/data/srs_providers.dart';
import 'package:lingotone_mobile/features/srs/data/srs_remote_data_source.dart';
import 'package:lingotone_mobile/features/srs/data/srs_repository.dart';
import 'package:lingotone_mobile/features/srs/domain/srs_scheduler.dart';

class _InMemoryTokenStorage implements TokenStorage {
  AuthSession? _session;

  @override
  Future<void> clearSession() async => _session = null;

  @override
  Future<String?> readAccessToken() async => _session?.accessToken;

  @override
  Future<String?> readRefreshToken() async => _session?.refreshToken;

  @override
  Future<AuthSession?> readSession() async => _session;

  @override
  Future<void> saveSession(AuthSession session) async => _session = session;
}

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this._onFetch);

  final Future<ResponseBody> Function(RequestOptions options) _onFetch;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _onFetch(options);
}

ResponseBody _jsonResponse(Map<String, dynamic> body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

class _MutableAuthController extends AuthController {
  _MutableAuthController(this._initial);

  final AuthState _initial;

  @override
  AuthState build() => _initial;

  void setAuth(AuthState next) => state = next;

  @override
  Future<void> logout() async {
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

AuthUserModel _user(String id) => AuthUserModel(
  id: id,
  email: '$id@example.test',
  displayName: 'User $id',
  authProvider: 'local',
  xp: 0,
  level: 1,
  streak: 0,
);

class _FakeNotificationAdapter implements LocalNotificationPluginAdapter {
  final List<DateTime> scheduledTimes = [];
  int cancelAllCalls = 0;

  @override
  Future<bool> initialize() async => true;

  @override
  Future<NotificationPermissionStatus> requestPermission() async =>
      NotificationPermissionStatus.granted;

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String channelId,
    required String channelName,
    required String channelDescription,
    String? payload,
  }) async {}

  @override
  Future<void> scheduleAt({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAtUtc,
    required String channelId,
    required String channelName,
    required String channelDescription,
    bool repeatDaily = false,
    String? payload,
  }) async {
    scheduledTimes.add(scheduledAtUtc);
  }

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
  }
}

class _FakeSrsRepository implements SrsRepository {
  int dueCalls = 0;
  int reviewCalls = 0;
  bool failReview = false;
  List<SrsCard> dueCards = [];
  SrsCard? nextCardAfterReview;
  DateTime nextReviewDate = DateTime.utc(2026, 12, 24, 10, 0);

  @override
  Future<SrsDueResponse> getDueCards({CancelToken? cancelToken}) async {
    dueCalls++;
    return SrsDueResponse(totalDue: dueCards.length, cards: dueCards);
  }

  @override
  Future<SrsReviewResult> reviewCard({
    required int cardId,
    required SrsRating rating,
    CancelToken? cancelToken,
  }) async {
    reviewCalls++;
    if (failReview) {
      throw const AppException(
        'Không thể kết nối tới máy chủ.',
        type: AppErrorType.network,
      );
    }
    return SrsReviewResult(
      newLevel: 1,
      nextReviewAt: nextReviewDate,
      xpGained: 5,
      nextCard: nextCardAfterReview,
    );
  }
}

void main() {
  group('SrsScheduler (SM-2/Level Intervals matching Backend)', () {
    final now = DateTime.utc(2026, 12, 23, 8, 0, 0);

    test('computes exact Backend intervals for ratings 0..3 across levels', () {
      // Level 0
      final again = SrsScheduler.computeNextSchedule(
        currentLevel: 0,
        rating: SrsRating.again,
        now: now,
      );
      expect(again.newLevel, 0);
      expect(again.interval, const Duration(minutes: 10));
      expect(again.formattedIntervalVi, '10 phút');

      final hard0 = SrsScheduler.computeNextSchedule(
        currentLevel: 0,
        rating: SrsRating.hard,
        now: now,
      );
      expect(hard0.newLevel, 1);
      expect(hard0.interval, const Duration(days: 1));
      expect(hard0.formattedIntervalVi, '1 ngày');

      final good0 = SrsScheduler.computeNextSchedule(
        currentLevel: 0,
        rating: SrsRating.good,
        now: now,
      );
      expect(good0.newLevel, 1);
      expect(good0.interval, const Duration(days: 3));
      expect(good0.formattedIntervalVi, '3 ngày');

      final easy0 = SrsScheduler.computeNextSchedule(
        currentLevel: 0,
        rating: SrsRating.easy,
        now: now,
      );
      expect(easy0.newLevel, 2);
      expect(easy0.interval, const Duration(days: 7));
      expect(easy0.formattedIntervalVi, '7 ngày');

      // Level 2 progression
      final hard2 = SrsScheduler.computeNextSchedule(
        currentLevel: 2,
        rating: SrsRating.hard,
        now: now,
      );
      expect(hard2.newLevel, 2);
      expect(hard2.interval, const Duration(days: 1));

      final good2 = SrsScheduler.computeNextSchedule(
        currentLevel: 2,
        rating: SrsRating.good,
        now: now,
      );
      expect(good2.newLevel, 3);
      expect(good2.interval, const Duration(days: 9));

      final easy2 = SrsScheduler.computeNextSchedule(
        currentLevel: 2,
        rating: SrsRating.easy,
        now: now,
      );
      expect(easy2.newLevel, 4);
      expect(easy2.interval, const Duration(days: 21));
      expect(easy2.nextReviewAt, now.add(const Duration(days: 21)));
    });

    test('previewAllRatings returns all 4 Vietnamese labels and intervals', () {
      final previews = SrsScheduler.previewAllRatings(
        currentLevel: 1,
        now: now,
      );
      expect(previews.keys, containsAll(SrsRating.values));
      expect(SrsRating.again.labelVi, 'Quên');
      expect(SrsRating.hard.labelVi, 'Khó');
      expect(SrsRating.good.labelVi, 'Nhớ');
      expect(SrsRating.easy.labelVi, 'Dễ');
      expect(previews[SrsRating.good]!.interval, const Duration(days: 6));
      expect(previews[SrsRating.easy]!.interval, const Duration(days: 14));
    });
  });

  group('OnlineSrsRepository (DioApiClient)', () {
    test('fetches due cards and submits review cleanly', () async {
      final storage = _InMemoryTokenStorage();
      await storage.saveSession(
        AuthSession(
          accessToken: 'jwt-srs',
          refreshToken: 'ref-srs',
          expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 15)),
          userId: 'u1',
          email: 'u1@example.test',
        ),
      );

      final adapter = _MockAdapter((options) async {
        if (options.path == '/api/v1/srs/due') {
          return _jsonResponse({
            'success': true,
            'message': 'OK',
            'isFallback': false,
            'data': {
              'totalDue': 1,
              'cards': [
                {
                  'id': 101,
                  'word': '你好',
                  'pinyin': 'nǐ hǎo',
                  'meaning': 'xin chào',
                  'srsLevel': 1,
                  'nextReviewAt': '2026-12-23T08:00:00.000Z',
                },
              ],
            },
          });
        }
        if (options.path == '/api/v1/srs/review') {
          final body = options.data as Map<String, dynamic>;
          expect(body['cardId'], 101);
          expect(body['rating'], 2);
          return _jsonResponse({
            'success': true,
            'message': 'OK',
            'isFallback': false,
            'data': {
              'newLevel': 2,
              'nextReviewAt': '2026-12-29T08:00:00.000Z',
              'xpGained': 5,
              'nextCard': null,
            },
          });
        }
        return _jsonResponse({
          'success': false,
          'message': 'Not found',
        }, statusCode: 404);
      });

      final client = DioApiClient(
        tokenStorage: storage,
        baseUrl: 'http://10.0.2.2:8080',
        environment: 'dev',
        httpClientAdapter: adapter,
      );
      final repo = OnlineSrsRepository(
        remoteDataSource: SrsRemoteDataSource(apiClient: client),
      );

      final due = await repo.getDueCards();
      expect(due.totalDue, 1);
      expect(due.cards.first.word, '你好');

      final reviewed = await repo.reviewCard(
        cardId: 101,
        rating: SrsRating.good,
      );
      expect(reviewed.newLevel, 2);
      expect(reviewed.xpGained, 5);
      expect(reviewed.nextCard, isNull);

      expect(
        () => repo.reviewCard(cardId: 0, rating: SrsRating.good),
        throwsA(
          isA<AppException>().having((e) => e.code, 'code', 'INVALID_CARD_ID'),
        ),
      );
    });
  });

  group('SrsReviewSessionNotifier & Auth Isolation', () {
    test('advances queue, schedules notification on 2xx, and preserves card on network failure', () async {
      final card1 = SrsCard(
        id: 1,
        word: '学习',
        pinyin: 'xuéxí',
        meaning: 'học tập',
        srsLevel: 0,
        nextReviewAt: DateTime.utc(2026, 12, 23, 8, 0),
      );
      final card2 = SrsCard(
        id: 2,
        word: '谢谢',
        pinyin: 'xièxie',
        meaning: 'cảm ơn',
        srsLevel: 1,
        nextReviewAt: DateTime.utc(2026, 12, 23, 8, 5),
      );

      final expectedNextReview = DateTime.now().toUtc().add(
        const Duration(days: 2),
      );
      final fakeRepo = _FakeSrsRepository()
        ..dueCards = [card1, card2]
        ..nextCardAfterReview = card2
        ..nextReviewDate = expectedNextReview
        ..failReview = true;
      final fakeNotif = _FakeNotificationAdapter();
      final authCtrl = _MutableAuthController(
        AuthState(status: AuthStatus.authenticated, user: _user('user-a')),
      );

      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => authCtrl),
          srsRepositoryProvider.overrideWithValue(fakeRepo),
          localNotificationAdapterProvider.overrideWithValue(fakeNotif),
        ],
      );
      addTearDown(container.dispose);

      final sub = container.listen(srsReviewSessionProvider, (_, _) {});
      addTearDown(sub.close);

      final initial = await container.read(srsReviewSessionProvider.future);
      expect(initial.currentCard?.id, 1);
      expect(initial.isAllDone, isFalse);

      // Network failure MUST NOT advance card or schedule notification.
      await expectLater(
        () => container
            .read(srsReviewSessionProvider.notifier)
            .reviewCurrentCard(SrsRating.good),
        throwsA(isA<AppException>()),
      );
      final afterError = container.read(srsReviewSessionProvider).requireValue;
      expect(afterError.currentCard?.id, 1);
      expect(afterError.reviewedCount, 0);
      expect(fakeNotif.scheduledTimes, isEmpty);

      // Successful review advances to card2 and schedules notification for nextReviewDate.
      fakeRepo.failReview = false;
      final res = await container
          .read(srsReviewSessionProvider.notifier)
          .reviewCurrentCard(SrsRating.good);
      expect(res.xpGained, 5);
      final afterOk = container.read(srsReviewSessionProvider).requireValue;
      expect(afterOk.currentCard?.id, 2);
      expect(afterOk.reviewedCount, 1);
      expect(afterOk.totalXpGained, 5);
      expect(fakeNotif.scheduledTimes, [expectedNextReview]);

      // Logging out resets SRS session and cancels reminders.
      fakeRepo.dueCards = [];
      await authCtrl.logout();
      final afterLogout = await container.read(srsReviewSessionProvider.future);
      expect(afterLogout.isAllDone, isTrue);
      expect(fakeNotif.cancelAllCalls, greaterThanOrEqualTo(1));
    });
  });
}
