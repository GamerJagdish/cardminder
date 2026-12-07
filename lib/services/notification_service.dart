import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:github_release_apk_updater/github_release_apk_updater.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/app_settings.dart';
import '../models/credit_card.dart';
import 'settings_storage.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static const int _debugImmediateId = 99999;
  static const int _debugScheduledId = 99998;

  static final StreamController<String> _cardClickController =
      StreamController<String>.broadcast();

  /// Stream emitting card IDs when a user taps a card push notification.
  static Stream<String> get onCardClick => _cardClickController.stream;

  static String? _initialCardLaunchId;

  /// Returns card ID if the app was launched by tapping a card notification from a terminated state.
  static String? get initialCardLaunchId => _initialCardLaunchId;

  /// Clears initial card launch ID after it has been consumed.
  static void clearInitialCardLaunchId() => _initialCardLaunchId = null;

  static const String _reminderChannelId = 'cardminder_channel';

  static const NotificationDetails _notificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      _reminderChannelId,
      'Card Expiry Reminders',
      channelDescription:
          'Notifications for upcoming card transaction deadlines',
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_notification',
    ),
    iOS: DarwinNotificationDetails(),
  );

  static Future<void>? _initFuture;
  static bool _isInitialized = false;

  /// Idempotent, thread-safe initialization of timezone database and local notifications.
  static Future<void> init() async {
    if (_isInitialized) return;
    if (_initFuture != null) return _initFuture!;
    _initFuture = _doInit();
    await _initFuture;
    _isInitialized = true;
  }

  static Future<void> _doInit() async {
    tz.initializeTimeZones();
    if (kDebugMode && Platform.environment.containsKey('FLUTTER_TEST')) {
      tz.setLocalLocation(tz.getLocation('UTC'));
    } else {
      try {
        final timeZoneInfo = await FlutterTimezone.getLocalTimezone()
            .timeout(const Duration(seconds: 2));
        final timeZoneName = timeZoneInfo.identifier;
        tz.setLocalLocation(tz.getLocation(timeZoneName));
      } catch (_) {
        try {
          final dynamic timeZoneInfo = await FlutterTimezone.getLocalTimezone()
              .timeout(const Duration(seconds: 2));
          final String timeZoneName = timeZoneInfo.toString();
          tz.setLocalLocation(tz.getLocation(timeZoneName));
        } catch (_) {}
      }
    }

    void onNotificationResponse(NotificationResponse response) {
      final payload = response.payload;
      if (payload != null) {
        if (payload.startsWith(_installApkPrefix)) {
          _installDownloadedApk(payload);
        } else if (payload.startsWith('card:')) {
          final cardId = payload.substring('card:'.length);
          if (cardId.isNotEmpty) {
            _initialCardLaunchId = cardId;
            _cardClickController.add(cardId);
          }
        }
      }
    }

    try {
      const androidSettings = AndroidInitializationSettings('ic_notification');
      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _notificationsPlugin.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: onNotificationResponse,
      );
    } catch (e) {
      debugPrint('Notification init with ic_notification failed: $e. Falling back to @mipmap/ic_launcher');
      try {
        const androidFallback =
            AndroidInitializationSettings('@mipmap/ic_launcher');
        const iosSettings = DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        );
        const fallbackSettings = InitializationSettings(
          android: androidFallback,
          iOS: iosSettings,
        );
        await _notificationsPlugin.initialize(
          settings: fallbackSettings,
          onDidReceiveNotificationResponse: onNotificationResponse,
        );
      } catch (_) {}
    }

    try {
      final launchDetails =
          await _notificationsPlugin.getNotificationAppLaunchDetails();
      if (launchDetails != null && launchDetails.didNotificationLaunchApp) {
        final payload = launchDetails.notificationResponse?.payload;
        if (payload != null && payload.startsWith('card:')) {
          final cardId = payload.substring('card:'.length);
          if (cardId.isNotEmpty) {
            _initialCardLaunchId = cardId;
          }
        } else if (payload != null && payload.startsWith(_installApkPrefix)) {
          // Wait for the first frame so the installer opens over the app.
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _installDownloadedApk(payload),
          );
        }
      }
    } catch (_) {}

    // Downloads run inside the app process, so a progress notification that
    // is still showing at startup was left behind by a killed process.
    try {
      await _notificationsPlugin.cancel(id: downloadProgressNotificationId);
    } catch (_) {}
  }

  static const String _installApkPrefix = 'install_apk:';

  /// Opens the system installer for the APK named in an update notification
  /// payload, if the file is still there.
  static Future<void> _installDownloadedApk(String payload) async {
    final filePath = payload.substring(_installApkPrefix.length);
    try {
      if (filePath.isEmpty || !await File(filePath).exists()) return;
      await GithubReleaseApkUpdater().installApk(filePath);
    } catch (e) {
      debugPrint('Could not open the update installer: $e');
    }
  }

  /// "Update ready to install" notification.
  static const int updateNotificationId = 77777;

  /// Ongoing "Downloading" progress notification.
  static const int downloadProgressNotificationId = 77778;

  static Future<void> showDownloadProgressNotification({
    required String versionName,
    required int progressPercent,
    required String progressText,
  }) async {
    await init();
    final androidDetails = AndroidNotificationDetails(
      'cardminder_updates',
      'App Updates',
      channelDescription: 'Notifications for app updates and downloads',
      importance: Importance.low,
      priority: Priority.low,
      showProgress: true,
      maxProgress: 100,
      progress: progressPercent,
      ongoing: true,
      onlyAlertOnce: true,
      icon: 'ic_notification',
    );

    await _notificationsPlugin.show(
      id: downloadProgressNotificationId,
      title: 'Downloading CardMinder v$versionName',
      body: progressText,
      notificationDetails: NotificationDetails(android: androidDetails),
    );
  }

  static Future<void> showDownloadCompleteNotification({
    required String versionName,
    required String filePath,
  }) async {
    await init();
    await cancelDownloadProgressNotification();
    // Own channel: Android fixes a channel's importance when it is created,
    // and the progress channel is low importance, which made this one silent.
    const androidDetails = AndroidNotificationDetails(
      'cardminder_update_ready',
      'Update Ready',
      channelDescription: 'Notifies you when a downloaded update can be installed',
      importance: Importance.high,
      priority: Priority.high,
      showProgress: false,
      ongoing: false,
      autoCancel: true,
      icon: 'ic_notification',
    );

    await _notificationsPlugin.show(
      id: updateNotificationId,
      title: 'Update Ready to Install',
      body: 'CardMinder v$versionName is downloaded. Tap to install.',
      notificationDetails: const NotificationDetails(android: androidDetails),
      payload: '$_installApkPrefix$filePath',
    );
  }

  static Future<void> cancelDownloadProgressNotification() async {
    if (!_isInitialized) return;
    try {
      await _notificationsPlugin.cancel(id: downloadProgressNotificationId);
    } catch (_) {}
  }

  static Future<void> requestPermissions() async {
    await init();
    try {
      final androidImplementation =
          _notificationsPlugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidImplementation != null) {
        await androidImplementation.requestNotificationsPermission();
      }
    } catch (_) {}
  }

  static Future<void> _lastSync = Future.value();

  /// Reschedules all card reminders. Calls run one at a time, in call order,
  /// so the most recent call always decides what ends up scheduled.
  static Future<void> syncCardNotifications(
    List<CreditCard> cards, {
    AppSettings? settings,
  }) {
    final sync = _lastSync.then((_) => _syncNow(cards, settings));
    _lastSync = sync.catchError((_) {});
    return sync;
  }

  static Future<void> _syncNow(
    List<CreditCard> cards,
    AppSettings? settings,
  ) async {
    await init();
    await _cancelCardReminders();
    await _dismissOutdatedReminders(cards);

    final config = settings ?? SettingsStorage.load();
    if (!config.notificationsEnabled) return;

    for (final card in cards) {
      await _scheduleCardReminders(card, config);
    }
  }

  /// Cancels every scheduled reminder, including ones scheduled by older
  /// app versions with other ids. Update notifications are shown, never
  /// scheduled, so they aren't affected.
  static Future<void> _cancelCardReminders() async {
    final pending = await _notificationsPlugin.pendingNotificationRequests();
    for (final request in pending) {
      if (request.id == _debugScheduledId) continue;
      await _notificationsPlugin.cancel(id: request.id);
    }
  }

  /// Removes reminders already shown in the tray for cards that were deleted
  /// or no longer need one (for example a card that was just marked as used).
  static Future<void> _dismissOutdatedReminders(List<CreditCard> cards) async {
    final cardByReminderId = {
      for (final card in cards)
        for (var i = 0; i < _reminderDays.length; i++)
          reminderId(card.id, i): card,
    };

    final active = await _notificationsPlugin.getActiveNotifications();
    for (final notification in active) {
      final id = notification.id;
      if (id == null || notification.channelId != _reminderChannelId) continue;
      if (id == _debugImmediateId || id == _debugScheduledId) continue;

      final card = cardByReminderId[id];
      final stillRelevant =
          card != null && card.daysRemaining <= _reminderDays.first;
      if (!stillRelevant) {
        await _notificationsPlugin.cancel(id: id);
      }
    }
  }

  /// How many days before the deadline each reminder fires.
  static const List<int> _reminderDays = [30, 14, 7, 1];

  /// Card reminder ids start above the fixed update and debug ids.
  static const int _firstReminderId = 100000;

  /// Id for reminder [reminderIndex] of the card with [cardId]. It depends
  /// only on the card id, so it stays the same when cards are reordered.
  @visibleForTesting
  static int reminderId(String cardId, int reminderIndex) {
    var hash = 0;
    for (final unit in cardId.codeUnits) {
      hash = (hash * 31 + unit) % 100000000;
    }
    return _firstReminderId + hash * _reminderDays.length + reminderIndex;
  }

  static bool _isReminderEnabled(AppSettings settings, int daysBefore) =>
      switch (daysBefore) {
        30 => settings.notify30Days,
        14 => settings.notify14Days,
        7 => settings.notify7Days,
        1 => settings.notify1Day,
        _ => false,
      };

  static Future<void> _scheduleCardReminders(
      CreditCard card, AppSettings settings) async {
    final deactivationDate = card.deactivationDate;
    final now = DateTime.now();

    for (var i = 0; i < _reminderDays.length; i++) {
      final daysBefore = _reminderDays[i];
      if (!_isReminderEnabled(settings, daysBefore)) continue;
      final notificationId = reminderId(card.id, i);

      // Fire at 9:00 AM local time on the reminder day; skip passed ones.
      final reminderDate = DateTime(
        deactivationDate.year,
        deactivationDate.month,
        deactivationDate.day - daysBefore,
        9,
      );

      if (reminderDate.isAfter(now)) {
        final scheduledTZDate = tz.TZDateTime.from(reminderDate, tz.local);
        final notificationBody =
            '$daysBefore day${daysBefore == 1 ? '' : 's'} left until deactivation';

        try {
          await _notificationsPlugin.zonedSchedule(
            id: notificationId,
            title: card.cardName,
            body: notificationBody,
            payload: 'card:${card.id}',
            scheduledDate: scheduledTZDate,
            notificationDetails: _notificationDetails,
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          );
        } catch (_) {
          await _notificationsPlugin.zonedSchedule(
            id: notificationId,
            title: card.cardName,
            body: notificationBody,
            payload: 'card:${card.id}',
            scheduledDate: scheduledTZDate,
            notificationDetails: _notificationDetails,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          );
        }
      }
    }
  }

  /// Debug-only: fire a notification immediately to verify permissions/channel.
  static Future<void> showTestNotification() async {
    assert(kDebugMode);
    await init();
    await _notificationsPlugin.show(
      id: _debugImmediateId,
      title: '💳 CardMinder Test',
      body: 'If you see this, notifications are working.',
      notificationDetails: _notificationDetails,
    );
  }

  /// Debug-only: schedule a notification ~1 minute from now.
  static Future<DateTime> scheduleTestNotificationInOneMinute() async {
    assert(kDebugMode);
    await init();
    final scheduledDate =
        tz.TZDateTime.now(tz.local).add(const Duration(minutes: 1));
    try {
      await _notificationsPlugin.zonedSchedule(
        id: _debugScheduledId,
        title: '💳 CardMinder Scheduled Test',
        body: 'This test notification was scheduled 1 minute ago.',
        scheduledDate: scheduledDate,
        notificationDetails: _notificationDetails,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    } catch (_) {
      await _notificationsPlugin.zonedSchedule(
        id: _debugScheduledId,
        title: '💳 CardMinder Scheduled Test',
        body: 'This test notification was scheduled 1 minute ago.',
        scheduledDate: scheduledDate,
        notificationDetails: _notificationDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
    return DateTime.now().add(const Duration(minutes: 1));
  }

  /// Debug-only: list notifications the OS has queued.
  static Future<List<PendingNotificationRequest>> getPendingNotifications() async {
    assert(kDebugMode);
    await init();
    return _notificationsPlugin.pendingNotificationRequests();
  }
}
