import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../features/auth/presentation/providers/auth_provider.dart';

/// Permission status for local notifications (especially Android 13+ runtime permission).
enum NotificationPermissionStatus { unknown, granted, denied, unavailable }

/// Structured outcome of a [NotificationService] schedule/show operation.
class NotificationActionResult {
  const NotificationActionResult({
    required this.scheduled,
    required this.permissionStatus,
    this.scheduledFor,
    this.message,
  });

  final bool scheduled;
  final NotificationPermissionStatus permissionStatus;
  final DateTime? scheduledFor;
  final String? message;
}

/// Platform-agnostic adapter around [FlutterLocalNotificationsPlugin] for deterministic unit tests.
abstract interface class LocalNotificationPluginAdapter {
  Future<bool> initialize();

  Future<NotificationPermissionStatus> requestPermission();

  Future<void> show({
    required int id,
    required String title,
    required String body,
    required String channelId,
    required String channelName,
    required String channelDescription,
    String? payload,
  });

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
  });

  Future<void> cancel(int id);

  Future<void> cancelAll();
}

/// Production [LocalNotificationPluginAdapter] backed by `flutter_local_notifications` v23+.
class FlutterLocalNotificationPluginAdapter
    implements LocalNotificationPluginAdapter {
  FlutterLocalNotificationPluginAdapter({
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  static bool _timeZonesInitialized = false;

  void _ensureTimeZones() {
    if (!_timeZonesInitialized) {
      tz_data.initializeTimeZones();
      _timeZonesInitialized = true;
    }
  }

  @override
  Future<bool> initialize() async {
    _ensureTimeZones();
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const settings = InitializationSettings(android: androidSettings);
    final result = await _plugin.initialize(settings: settings);
    return result ?? true;
  }

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    final androidImpl = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidImpl == null) {
      return NotificationPermissionStatus.granted;
    }
    final granted = await androidImpl.requestNotificationsPermission();
    if (granted == null) {
      return NotificationPermissionStatus.granted;
    }
    return granted
        ? NotificationPermissionStatus.granted
        : NotificationPermissionStatus.denied;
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
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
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
    _ensureTimeZones();
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    final tzDate = tz.TZDateTime.from(scheduledAtUtc.toUtc(), tz.UTC);
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: tzDate,
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: repeatDaily ? DateTimeComponents.time : null,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<void> cancelAll() => _plugin.cancelAll();
}

/// Manages SRS review reminders and daily streak notifications with graceful fallback.
class NotificationService {
  NotificationService({
    LocalNotificationPluginAdapter? adapter,
    DateTime Function()? nowProvider,
  }) : _adapter = adapter ?? FlutterLocalNotificationPluginAdapter(),
       _now = nowProvider ?? (() => DateTime.now().toUtc());

  static const int srsReviewNotificationId = 1001;
  static const int dailyStreakNotificationId = 1002;
  static const int instantReminderNotificationId = 1003;

  static const String srsChannelId = 'lingotone_srs_review';
  static const String srsChannelName = 'Ôn tập SRS LingoTone';
  static const String srsChannelDescription =
      'Nhắc lịch ôn tập thẻ từ vựng HSK đến hạn theo thuật toán SRS.';

  static const String streakChannelId = 'lingotone_daily_streak';
  static const String streakChannelName = 'Duy trì Streak hằng ngày';
  static const String streakChannelDescription =
      'Nhắc nhở học tiếng Trung mỗi ngày để không bị mất chuỗi Streak.';

  final LocalNotificationPluginAdapter _adapter;
  final DateTime Function() _now;

  bool _initialized = false;
  NotificationPermissionStatus _permissionStatus =
      NotificationPermissionStatus.unknown;

  bool get isInitialized => _initialized;

  NotificationPermissionStatus get permissionStatus => _permissionStatus;

  Future<bool> initialize() async {
    if (_initialized) return true;
    try {
      _initialized = await _adapter.initialize();
      return _initialized;
    } on MissingPluginException {
      _permissionStatus = NotificationPermissionStatus.unavailable;
      return false;
    } on PlatformException {
      _permissionStatus = NotificationPermissionStatus.unavailable;
      return false;
    } catch (_) {
      _permissionStatus = NotificationPermissionStatus.unavailable;
      return false;
    }
  }

  Future<NotificationPermissionStatus> requestPermission() async {
    final ready = await initialize();
    if (!ready) {
      return NotificationPermissionStatus.unavailable;
    }
    try {
      _permissionStatus = await _adapter.requestPermission();
      return _permissionStatus;
    } on MissingPluginException {
      _permissionStatus = NotificationPermissionStatus.unavailable;
      return _permissionStatus;
    } on PlatformException {
      _permissionStatus = NotificationPermissionStatus.unavailable;
      return _permissionStatus;
    } catch (_) {
      _permissionStatus = NotificationPermissionStatus.unavailable;
      return _permissionStatus;
    }
  }

  /// Schedules the next SRS review reminder for [nextReviewAt].
  ///
  /// If [nextReviewAt] is already in the past, schedules safely 1 minute ahead.
  Future<NotificationActionResult> scheduleSrsReviewReminder({
    required DateTime nextReviewAt,
    int dueCount = 1,
  }) async {
    final permission = await _ensureReadyAndPermitted();
    if (permission != NotificationPermissionStatus.granted) {
      return NotificationActionResult(
        scheduled: false,
        permissionStatus: permission,
        message: permission == NotificationPermissionStatus.denied
            ? 'Bạn chưa cấp quyền thông báo cho LingoTone AI.'
            : 'Dịch vụ thông báo cục bộ hiện không khả dụng.',
      );
    }

    final now = _now().toUtc();
    final targetUtc = nextReviewAt.toUtc();
    final effectiveUtc = targetUtc.isAfter(now)
        ? targetUtc
        : now.add(const Duration(minutes: 1));
    final count = dueCount < 1 ? 1 : dueCount;

    try {
      await _adapter.scheduleAt(
        id: srsReviewNotificationId,
        title: 'Đến giờ ôn tập thẻ SRS!',
        body: count == 1
            ? 'Bạn có 1 thẻ từ vựng HSK đến hạn ôn tập để nhớ lâu hơn.'
            : 'Bạn có $count thẻ từ vựng HSK đến hạn ôn tập ngay bây giờ.',
        scheduledAtUtc: effectiveUtc,
        channelId: srsChannelId,
        channelName: srsChannelName,
        channelDescription: srsChannelDescription,
        payload: '/srs',
      );
      return NotificationActionResult(
        scheduled: true,
        permissionStatus: NotificationPermissionStatus.granted,
        scheduledFor: effectiveUtc,
      );
    } catch (_) {
      return const NotificationActionResult(
        scheduled: false,
        permissionStatus: NotificationPermissionStatus.unavailable,
        message: 'Không thể lên lịch thông báo ôn tập SRS.',
      );
    }
  }

  /// Schedules a daily reminder to preserve the learner's study streak.
  Future<NotificationActionResult> scheduleDailyStreakReminder({
    int hour = 20,
    int minute = 0,
  }) async {
    final permission = await _ensureReadyAndPermitted();
    if (permission != NotificationPermissionStatus.granted) {
      return NotificationActionResult(
        scheduled: false,
        permissionStatus: permission,
        message: permission == NotificationPermissionStatus.denied
            ? 'Bạn chưa cấp quyền thông báo để bật nhắc giữ Streak.'
            : 'Dịch vụ thông báo cục bộ hiện không khả dụng.',
      );
    }

    final clampedHour = hour.clamp(0, 23);
    final clampedMinute = minute.clamp(0, 59);
    final nowLocal = _now().toLocal();
    var scheduledLocal = DateTime(
      nowLocal.year,
      nowLocal.month,
      nowLocal.day,
      clampedHour,
      clampedMinute,
    );
    if (!scheduledLocal.isAfter(nowLocal)) {
      scheduledLocal = scheduledLocal.add(const Duration(days: 1));
    }
    final scheduledUtc = scheduledLocal.toUtc();

    try {
      await _adapter.scheduleAt(
        id: dailyStreakNotificationId,
        title: 'Đừng quên giữ chuỗi Streak hôm nay!',
        body:
            'Dành 5 phút ôn từ vựng hoặc làm 1 bài Quiz trên LingoTone AI nhé.',
        scheduledAtUtc: scheduledUtc,
        channelId: streakChannelId,
        channelName: streakChannelName,
        channelDescription: streakChannelDescription,
        repeatDaily: true,
        payload: '/dashboard',
      );
      return NotificationActionResult(
        scheduled: true,
        permissionStatus: NotificationPermissionStatus.granted,
        scheduledFor: scheduledUtc,
      );
    } catch (_) {
      return const NotificationActionResult(
        scheduled: false,
        permissionStatus: NotificationPermissionStatus.unavailable,
        message: 'Không thể lên lịch thông báo giữ Streak.',
      );
    }
  }

  /// Displays an immediate notification (useful for alerts and Emulator QA).
  Future<NotificationActionResult> showImmediateReminder({
    required String title,
    required String body,
    String? payload,
  }) async {
    final permission = await _ensureReadyAndPermitted();
    if (permission != NotificationPermissionStatus.granted) {
      return NotificationActionResult(
        scheduled: false,
        permissionStatus: permission,
        message: 'Không thể hiển thị thông báo vì chưa được cấp quyền.',
      );
    }

    try {
      await _adapter.show(
        id: instantReminderNotificationId,
        title: title,
        body: body,
        channelId: srsChannelId,
        channelName: srsChannelName,
        channelDescription: srsChannelDescription,
        payload: payload,
      );
      return const NotificationActionResult(
        scheduled: true,
        permissionStatus: NotificationPermissionStatus.granted,
      );
    } catch (_) {
      return const NotificationActionResult(
        scheduled: false,
        permissionStatus: NotificationPermissionStatus.unavailable,
        message: 'Không thể hiển thị thông báo cục bộ.',
      );
    }
  }

  Future<void> cancelSrsReminder() async {
    try {
      await _adapter.cancel(srsReviewNotificationId);
    } catch (_) {}
  }

  Future<void> cancelStreakReminder() async {
    try {
      await _adapter.cancel(dailyStreakNotificationId);
    } catch (_) {}
  }

  Future<void> cancelAllReminders() async {
    try {
      await _adapter.cancelAll();
    } catch (_) {}
  }

  Future<NotificationPermissionStatus> _ensureReadyAndPermitted() async {
    if (_permissionStatus == NotificationPermissionStatus.granted &&
        _initialized) {
      return _permissionStatus;
    }
    return requestPermission();
  }
}

/// Overridable adapter provider for unit & widget tests.
final localNotificationAdapterProvider =
    Provider<LocalNotificationPluginAdapter>(
      (ref) => FlutterLocalNotificationPluginAdapter(),
    );

/// Shared [NotificationService] provider that cancels reminders on logout/session expiry.
final notificationServiceProvider = Provider<NotificationService>((ref) {
  final service = NotificationService(
    adapter: ref.watch(localNotificationAdapterProvider),
  );
  ref.listen<AuthState>(authControllerProvider, (previous, next) {
    final wasAuthenticated = previous?.isAuthenticated ?? false;
    if (wasAuthenticated && !next.isAuthenticated) {
      unawaited(service.cancelAllReminders());
    }
  });
  return service;
});
