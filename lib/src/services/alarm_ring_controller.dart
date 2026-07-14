import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../alarm_providers.dart';
import '../models/partner_alarm.dart';
import '../partner_providers.dart';
import '../providers.dart';
import 'notification_service.dart';

/// One ring being shown to the user right now.
class RingingAlarm {
  const RingingAlarm({
    required this.partnerId,
    required this.message,
    this.alarmId,
    this.logId,
  });

  /// Null for quick messages (spec § VII — no alarm, no log).
  final int? alarmId;
  final int partnerId;
  final String message;

  /// Log row to update on Dismiss / Snooze. Null for quick messages.
  final int? logId;
}

class _PendingSnooze {
  _PendingSnooze(this.ring, this.dueAt);

  final RingingAlarm ring;
  final DateTime dueAt;
}

final alarmRingControllerProvider =
    NotifierProvider<AlarmRingController, RingingAlarm?>(
      AlarmRingController.new,
    );

/// In-app alarm clock for desktop, where system notification scheduling
/// isn't available. While Tera is open, a periodic tick fires any alarm
/// whose scheduled hh:mm passed since the previous tick, logs it, and
/// surfaces it as [state] for the ring overlay. On Android/iOS the
/// NotificationService owns firing (so alarms work with the app closed)
/// and this controller stands down entirely.
class AlarmRingController extends Notifier<RingingAlarm?> {
  Timer? _ticker;
  DateTime _lastTick = DateTime.now();
  final List<RingingAlarm> _queue = [];
  final List<_PendingSnooze> _snoozes = [];

  static const snoozeDuration = Duration(minutes: 10);

  @override
  RingingAlarm? build() {
    _lastTick = DateTime.now();
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 15), (_) => tick());
    ref.onDispose(() => _ticker?.cancel());
    return null;
  }

  /// Visible for tests; called by the periodic timer in the app.
  void tick({DateTime? now}) {
    final at = now ?? DateTime.now();

    // Android/iOS: the system schedules and shows alarms itself — ticking
    // here too would double-ring.
    if (ref.read(notificationServiceProvider).isSupported) {
      _lastTick = at;
      return;
    }

    // No permission, no waking. Advancing _lastTick means alarms that were
    // due while disabled stay silent instead of retro-firing on re-enable.
    if (!(ref.read(profileProvider)?.notificationsEnabled ?? false)) {
      _lastTick = at;
      return;
    }

    final alarms = ref.read(alarmsProvider);

    for (final alarm in alarms.where((a) => a.isEnabled)) {
      if (_dueBetween(alarm, _lastTick, at)) _fire(alarm, at);
    }

    final due = _snoozes.where((s) => !s.dueAt.isAfter(at)).toList();
    for (final snooze in due) {
      _snoozes.remove(snooze);
      _queue.add(snooze.ring);
    }

    _lastTick = at;
    _present();
  }

  /// Whether the alarm's hh:mm fell inside (after, upTo]. Checks both
  /// calendar days the window can span.
  bool _dueBetween(PartnerAlarm alarm, DateTime after, DateTime upTo) {
    for (final day in {_dateOf(after), _dateOf(upTo)}) {
      final candidate = DateTime(
        day.year,
        day.month,
        day.day,
        alarm.hour,
        alarm.minute,
      );
      if (!candidate.isAfter(after) || candidate.isAfter(upTo)) continue;
      if (alarm.isOneTime || alarm.repeatDays[candidate.weekday - 1]) {
        return true;
      }
    }
    return false;
  }

  DateTime _dateOf(DateTime t) => DateTime(t.year, t.month, t.day);

  void _fire(PartnerAlarm alarm, DateTime at) {
    final partner = ref
        .read(partnersProvider)
        .where((p) => p.id == alarm.partnerId)
        .firstOrNull;
    if (partner == null) return;

    final message = selectAlarmMessage(
      alarm,
      partner.name,
      ref.read(alarmLogsProvider),
    );

    final logId = ref.read(alarmLogsProvider.notifier).save(
          AlarmLog()
            ..alarmId = alarm.id
            ..partnerId = partner.id
            ..messageSent = message
            ..firedAt = at,
        );

    // One-time alarms fire once, then disable themselves (spec § Repeat Days).
    if (alarm.isOneTime) {
      alarm.isEnabled = false;
      ref.read(alarmsProvider.notifier).save(alarm);
    }

    _queue.add(
      RingingAlarm(
        alarmId: alarm.id,
        partnerId: partner.id,
        message: message,
        logId: logId,
      ),
    );
  }

  void _present() {
    if (state == null && _queue.isNotEmpty) {
      state = _queue.removeAt(0);
    }
  }

  /// Quick message (spec § VII): rings right now, no log entry. On mobile
  /// this is a real system notification; on desktop, the in-app overlay.
  void sendNow({required int partnerId, required String message}) {
    final service = ref.read(notificationServiceProvider);
    if (service.isSupported) {
      final partner = ref
          .read(partnersProvider)
          .where((p) => p.id == partnerId)
          .firstOrNull;
      if (partner != null) {
        unawaited(service.showNow(partner: partner, message: message));
      }
      return;
    }
    _queue.add(RingingAlarm(partnerId: partnerId, message: message));
    _present();
  }

  void dismiss() {
    final ring = state;
    if (ring == null) return;
    if (ring.logId != null) {
      ref.read(alarmLogsProvider.notifier).markDismissed(ring.logId!);
    }
    state = null;
    _present();
  }

  void snooze() {
    final ring = state;
    if (ring == null) return;
    final until = DateTime.now().add(snoozeDuration);
    if (ring.logId != null) {
      ref.read(alarmLogsProvider.notifier).markSnoozed(ring.logId!, until);
    }
    _snoozes.add(_PendingSnooze(ring, until));
    state = null;
    _present();
  }
}
