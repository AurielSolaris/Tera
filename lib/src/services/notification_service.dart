import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../alarm_providers.dart';
import '../models/partner.dart';
import '../models/partner_alarm.dart';

const _channelId = 'tera_alarms';
const _channelName = 'Partner Alarms';
const _channelDescription = 'Wake-up messages from your partners';

const dismissActionId = 'dismiss';
const snoozeActionId = 'snooze';

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => NotificationService(),
);

/// System notifications via flutter_local_notifications. Active on
/// Android/iOS; on desktop [isSupported] is false and the in-app
/// AlarmRingController does the ringing instead.
///
/// Because Android delivers scheduled notifications while the app may be
/// dead, the message is chosen at *schedule* time. [syncAlarms] re-rolls and
/// re-registers everything, and is called on app start and whenever alarms,
/// partners, or the permission flag change.
class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> init({
    void Function(NotificationResponse response)? onResponse,
  }) async {
    if (!isSupported || _initialized) return;

    tz_data.initializeTimeZones();
    try {
      tz.setLocalLocation(
        tz.getLocation(await FlutterTimezone.getLocalTimezone()),
      );
    } catch (_) {
      // Unknown zone: scheduling still works, instants stay correct.
    }

    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          // Requested through requestPermission(), not on init.
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: onResponse,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    // Spec § Notification Channel Setup.
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            _channelId,
            _channelName,
            description: _channelDescription,
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
          ),
        );

    _initialized = true;
  }

  /// The notification tap that launched the app from a dead state, if any.
  /// Those taps never reach onDidReceiveNotificationResponse.
  Future<NotificationResponse?> launchResponse() async {
    if (!isSupported || !_initialized) return null;
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp ?? false) {
      return details!.notificationResponse;
    }
    return null;
  }

  /// Shows the system permission dialogs. Returns whether notifications are
  /// allowed. Desktop always returns true — the in-app ring needs no grant.
  Future<bool> requestPermission() async {
    if (!isSupported) return true;

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      // POST_NOTIFICATIONS dialog (Android 13+; auto-granted below).
      final granted = await android.requestNotificationsPermission() ?? false;
      // Exact-alarm access (Android 12+). Best effort: if the user declines,
      // scheduling falls back to inexact (± a few minutes of drift).
      if (!(await android.canScheduleExactNotifications() ?? false)) {
        await android.requestExactAlarmsPermission();
      }
      return granted;
    }

    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      return await ios.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }
    return true;
  }

  /// Cancels everything and re-registers one system notification per enabled
  /// alarm weekday (weekly repeating), or a single shot for one-time alarms.
  Future<void> syncAlarms({
    required List<PartnerAlarm> alarms,
    required List<Partner> partners,
    required List<AlarmLog> logs,
    required bool enabled,
  }) async {
    if (!isSupported || !_initialized) return;
    await _plugin.cancelAll();
    if (!enabled) return;

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final scheduleMode =
        (await android?.canScheduleExactNotifications() ?? false)
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    final now = tz.TZDateTime.now(tz.local);
    for (final alarm in alarms.where((a) => a.isEnabled)) {
      final partner = partners
          .where((p) => p.id == alarm.partnerId)
          .firstOrNull;
      if (partner == null) continue;

      final title = _title(partner);
      final message = selectAlarmMessage(alarm, partner.name, logs);
      final payload = _payload(alarm, partner, title, message);
      final details = _details(partner, message);

      if (alarm.isOneTime) {
        final at = nextOccurrence(alarm, DateTime.now());
        if (at == null) continue;
        await _plugin.zonedSchedule(
          alarm.id * 10,
          title,
          message,
          tz.TZDateTime.from(at, tz.local),
          details,
          androidScheduleMode: scheduleMode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: payload,
        );
        continue;
      }

      for (var day = 0; day < 7; day++) {
        if (!alarm.repeatDays[day]) continue;
        await _plugin.zonedSchedule(
          // Stable id per alarm+weekday so re-syncs replace, not stack.
          alarm.id * 10 + day + 1,
          title,
          message,
          _nextWeekday(now, day + 1, alarm.hour, alarm.minute),
          details,
          androidScheduleMode: scheduleMode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          payload: payload,
        );
      }
    }
  }

  /// Quick message (spec § VII): a system notification, right now.
  Future<void> showNow({
    required Partner partner,
    required String message,
  }) async {
    if (!isSupported || !_initialized) return;
    await _plugin.show(
      // Quick messages get ids far above the alarm range.
      1000000 + (DateTime.now().millisecondsSinceEpoch % 1000000),
      _title(partner),
      message,
      _details(partner, message),
    );
  }

  /// Reschedules a ringing alarm's notification 10 minutes out.
  Future<void> scheduleSnooze({
    required Partner partner,
    required String message,
    required Duration delay,
  }) async {
    if (!isSupported || !_initialized) return;
    await _plugin.zonedSchedule(
      2000000 + partner.id,
      _title(partner),
      message,
      tz.TZDateTime.now(tz.local).add(delay),
      _details(partner, message),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: jsonEncode({
        'partnerId': partner.id,
        'title': _title(partner),
        'message': message,
      }),
    );
  }

  String _title(Partner partner) => partner.variantName != null
      ? '${partner.name} — ${partner.variantName}'
      : partner.name;

  String _payload(
    PartnerAlarm alarm,
    Partner partner,
    String title,
    String message,
  ) => jsonEncode({
    'alarmId': alarm.id,
    'partnerId': partner.id,
    'title': title,
    'message': message,
  });

  NotificationDetails _details(Partner partner, String message) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.max,
        priority: Priority.high,
        category: AndroidNotificationCategory.alarm,
        // Rings over the lockscreen (USE_FULL_SCREEN_INTENT).
        fullScreenIntent: true,
        largeIcon: partner.avatar != null
            ? ByteArrayAndroidBitmap(partner.avatar!)
            : null,
        styleInformation: BigTextStyleInformation(message),
        actions: const [
          AndroidNotificationAction(
            dismissActionId,
            'Dismiss',
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            snoozeActionId,
            'Snooze 10m',
            cancelNotification: true,
          ),
        ],
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        interruptionLevel: InterruptionLevel.timeSensitive,
      ),
    );
  }

  /// Next [weekday] (Mon=1…Sun=7) at hh:mm strictly after [now].
  tz.TZDateTime _nextWeekday(
    tz.TZDateTime now,
    int weekday,
    int hour,
    int minute,
  ) {
    var at = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    while (at.weekday != weekday || !at.isAfter(now)) {
      at = at.add(const Duration(days: 1));
    }
    return at;
  }
}

/// Runs in its own isolate when an action button is tapped while the app is
/// dead. No database access here — snooze just re-schedules the same
/// notification from the payload; the main isolate logs interactions when
/// it's alive.
@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  if (response.actionId != snoozeActionId || response.payload == null) return;
  try {
    final data = jsonDecode(response.payload!) as Map<String, dynamic>;
    tz_data.initializeTimeZones();
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.zonedSchedule(
      2000000 + ((data['partnerId'] as int?) ?? 0),
      data['title'] as String? ?? 'Tera',
      data['message'] as String? ?? '',
      tz.TZDateTime.now(tz.local).add(const Duration(minutes: 10)),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.max,
          priority: Priority.high,
          category: AndroidNotificationCategory.alarm,
          fullScreenIntent: true,
          actions: [
            AndroidNotificationAction(
              dismissActionId,
              'Dismiss',
              cancelNotification: true,
            ),
            AndroidNotificationAction(
              snoozeActionId,
              'Snooze 10m',
              cancelNotification: true,
            ),
          ],
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: response.payload,
    );
  } catch (_) {
    // Best effort — a failed snooze must never crash the background isolate.
  }
}
