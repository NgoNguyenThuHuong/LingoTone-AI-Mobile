import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingotone_mobile/core/services/notification_service.dart';
import 'package:lingotone_mobile/features/auth/data/auth_models.dart';
import 'package:lingotone_mobile/features/auth/presentation/providers/auth_provider.dart';

class _RecordingNotificationAdapter implements LocalNotificationPluginAdapter {
  NotificationPermissionStatus permissionToReturn =
      NotificationPermissionStatus.granted;
  Object? throwOnInit;
  Object? throwOnSchedule;

  int initCalls = 0;
  int permissionCalls = 0;
  int cancelAllCalls = 0;
  final List<int> cancelledIds = [];
  final List<({int id, DateTime when, bool repeatDaily, String channelId})>
  scheduled = [];
  final List<({int id, String title, String body})> shown = [];

  @override
  Future<bool> initialize() async {
    initCalls++;
    if (throwOnInit != null) throw throwOnInit!;
    return true;
  }

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    permissionCalls++;
    return permissionToReturn;
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String channelId,
    required String channelName,
    required String channelDescription,
    String? payload,
  }) async {
    shown.add((id: id, title: title, body: body));
  }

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
    if (throwOnSchedule != null) throw throwOnSchedule!;
    scheduled.add((
      id: id,
      when: scheduledAtUtc,
      repeatDaily: repeatDaily,
      channelId: channelId,
    ));
  }

  @override
  Future<void> cancel(int id) async => cancelledIds.add(id);

  @override
  Future<void> cancelAll() async => cancelAllCalls++;
}

class _TestAuthController extends AuthController {
  _TestAuthController(this._initial);

  final AuthState _initial;

  @override
  AuthState build() => _initial;

  @override
  Future<void> logout() async {
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

void main() {
  group('NotificationService', () {
    final fixedNow = DateTime.utc(2026, 12, 23, 10, 0, 0);

    test('initializes once, schedules future SRS reminder, and clamps past timestamp', () async {
      final adapter = _RecordingNotificationAdapter();
      final service = NotificationService(
        adapter: adapter,
        nowProvider: () => fixedNow,
      );

      final futureDate = DateTime.utc(2026, 12, 24, 9, 30);
      final res1 = await service.scheduleSrsReviewReminder(
        nextReviewAt: futureDate,
        dueCount: 3,
      );
      expect(res1.scheduled, isTrue);
      expect(res1.scheduledFor, futureDate);
      expect(adapter.initCalls, 1);
      expect(
        adapter.scheduled.first.id,
        NotificationService.srsReviewNotificationId,
      );

      // Past timestamp is safely shifted to now + 1 minute.
      final pastDate = DateTime.utc(2026, 12, 20, 10, 0);
      final res2 = await service.scheduleSrsReviewReminder(
        nextReviewAt: pastDate,
      );
      expect(res2.scheduled, isTrue);
      expect(res2.scheduledFor, fixedNow.add(const Duration(minutes: 1)));
      expect(adapter.initCalls, 1); // idempotent init
    });

    test(
      'schedules daily streak reminder and shows immediate notification',
      () async {
        final adapter = _RecordingNotificationAdapter();
        final service = NotificationService(
          adapter: adapter,
          nowProvider: () => fixedNow,
        );

        final streakRes = await service.scheduleDailyStreakReminder(
          hour: 20,
          minute: 30,
        );
        expect(streakRes.scheduled, isTrue);
        expect(adapter.scheduled.single.repeatDaily, isTrue);
        expect(
          adapter.scheduled.single.id,
          NotificationService.dailyStreakNotificationId,
        );

        final instantRes = await service.showImmediateReminder(
          title: 'Kiểm thử SRS',
          body: 'Thông báo hoạt động tốt trên Emulator.',
        );
        expect(instantRes.scheduled, isTrue);
        expect(adapter.shown.single.title, 'Kiểm thử SRS');
      },
    );

    test('falls back gracefully when permission is denied or plugin is unavailable', () async {
      final deniedAdapter = _RecordingNotificationAdapter()
        ..permissionToReturn = NotificationPermissionStatus.denied;
      final deniedService = NotificationService(adapter: deniedAdapter);

      final rDenied = await deniedService.scheduleSrsReviewReminder(
        nextReviewAt: fixedNow.add(const Duration(hours: 1)),
      );
      expect(rDenied.scheduled, isFalse);
      expect(rDenied.permissionStatus, NotificationPermissionStatus.denied);
      expect(deniedAdapter.scheduled, isEmpty);

      final missingAdapter = _RecordingNotificationAdapter()
        ..throwOnInit = MissingPluginException('No implementation');
      final missingService = NotificationService(adapter: missingAdapter);

      final rMissing = await missingService.scheduleDailyStreakReminder();
      expect(rMissing.scheduled, isFalse);
      expect(
        rMissing.permissionStatus,
        NotificationPermissionStatus.unavailable,
      );
    });

    test('cancels all reminders automatically when user logs out', () async {
      final adapter = _RecordingNotificationAdapter();
      final authCtrl = _TestAuthController(
        const AuthState(
          status: AuthStatus.authenticated,
          user: AuthUserModel(
            id: 'u-notif',
            email: 'u@example.test',
            displayName: 'User',
            authProvider: 'local',
            xp: 0,
            level: 1,
            streak: 0,
          ),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => authCtrl),
          localNotificationAdapterProvider.overrideWithValue(adapter),
        ],
      );
      addTearDown(container.dispose);

      // Keep provider subscribed (mirrors active app) so auth listener stays active.
      final sub = container.listen(notificationServiceProvider, (_, _) {});
      addTearDown(sub.close);

      await container.read(authControllerProvider.notifier).logout();
      expect(adapter.cancelAllCalls, 1);
    });
  });
}
