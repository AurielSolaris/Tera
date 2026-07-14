import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../alarm_providers.dart';
import '../models/partner.dart';
import '../models/partner_alarm.dart';
import '../partner_providers.dart';
import '../providers.dart';
import '../services/alarm_ring_controller.dart';
import '../services/notification_service.dart';
import '../theme/tera_theme.dart';
import 'partner_widgets.dart';

/// Locale-aware "07:00" / "7:00 AM".
String formatAlarmTime(BuildContext context, int hour, int minute) =>
    TimeOfDay(hour: hour, minute: minute).format(context);

/// "Today", "Yesterday", or "12 Jul".
String formatWakeDate(DateTime firedAt, DateTime now) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final day = DateTime(firedAt.year, firedAt.month, firedAt.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return '${firedAt.day} ${months[firedAt.month - 1]}';
}

/// Display name with variant: "Uriel (Supernatural AU)".
String partnerDisplayLabel(Partner partner) =>
    partner.variantName != null
        ? '${partner.name} (${partner.variantName})'
        : partner.name;

/// Spec § Next alarm indicator: pulsing primary dot, soft loop.
/// Decorative only — pair it with a text label for screen readers.
class PulsingDot extends StatelessWidget {
  const PulsingDot({super.key, this.size = 8});

  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return ExcludeSemantics(
      child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: colors.primary,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: colors.primary.withValues(alpha: 0.5),
                  blurRadius: 6,
                ),
              ],
            ),
          )
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .scale(
            begin: const Offset(1, 1),
            end: const Offset(1.3, 1.3),
            duration: 1.seconds,
            curve: Curves.easeInOut,
          )
          .fade(begin: 1.0, end: 0.5),
    );
  }
}

/// Spec § Alarm time badge: accent pill, dark text, small clock icon.
class AlarmTimeBadge extends StatelessWidget {
  const AlarmTimeBadge({super.key, required this.hour, required this.minute});

  final int hour;
  final int minute;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colors.accent,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.access_time, size: 14, color: colors.text),
          const SizedBox(width: 4),
          Text(
            formatAlarmTime(context, hour, minute),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colors.text,
            ),
          ),
        ],
      ),
    );
  }
}

const _dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const _dayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// Announced list: "Repeats Monday, Tuesday." / "One-time alarm."
String repeatDaysLabel(List<bool> repeatDays) {
  final days = [
    for (var i = 0; i < 7; i++)
      if (repeatDays[i]) _dayNames[i],
  ];
  if (days.isEmpty) return 'One-time alarm.';
  if (days.length == 7) return 'Repeats every day.';
  return 'Repeats ${days.join(', ')}.';
}

/// Spec § Alarm Card: 7 dots Mon–Sun, filled = primary, empty = border.
class RepeatDots extends StatelessWidget {
  const RepeatDots({super.key, required this.repeatDays});

  final List<bool> repeatDays;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Semantics(
      label: repeatDaysLabel(repeatDays),
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 7; i++)
              Padding(
                padding: const EdgeInsets.only(right: 3),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: repeatDays[i] ? colors.primary : null,
                    border: repeatDays[i]
                        ? null
                        : Border.all(color: colors.border),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Weekday initial letters, for toggle rows.
String dayLetter(int index) => _dayLetters[index];

String dayName(int index) => _dayNames[index];

/// Status pill for a wake log entry: Dismissed / Snoozed 10m / Missed.
class WakeStatusPill extends StatelessWidget {
  const WakeStatusPill({super.key, required this.log});

  final AlarmLog log;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final (label, background) = log.snoozed
        ? ('Snoozed 10m', colors.accent)
        : log.dismissed
        ? ('Dismissed', colors.surfaceVariant)
        : ('Missed', colors.error.withValues(alpha: 0.2));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, color: colors.text),
      ),
    );
  }
}

/// Mounted in the MaterialApp builder. On desktop it keeps the in-app alarm
/// clock alive and draws the ring overlay when an alarm fires. On Android/iOS
/// it owns the system notification lifecycle instead: initializes the plugin,
/// re-registers every scheduled notification whenever alarms, partners, wake
/// logs, or the permission flag change, and logs Dismiss/Snooze taps.
class AlarmRingHost extends ConsumerStatefulWidget {
  const AlarmRingHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AlarmRingHost> createState() => _AlarmRingHostState();
}

class _AlarmRingHostState extends ConsumerState<AlarmRingHost> {
  @override
  void initState() {
    super.initState();
    final service = ref.read(notificationServiceProvider);
    if (service.isSupported) {
      unawaited(
        service.init(onResponse: _onNotificationResponse).then((_) async {
          // A tap on a notification may be what launched us — log it before
          // the first sync so the message re-roll sees it.
          final launch = await service.launchResponse();
          if (launch != null && mounted) _onNotificationResponse(launch);
          if (mounted) _sync();
        }),
      );
    }
  }

  /// Re-rolls messages and re-registers every system notification. Also
  /// retires enabled one-time alarms whose moment passed while the app was
  /// closed — the system already fired them; they must not fire again.
  void _sync() {
    final service = ref.read(notificationServiceProvider);
    if (!service.isSupported) return;

    final now = DateTime.now();
    for (final alarm in ref
        .read(alarmsProvider)
        .where((a) => a.isEnabled && a.isOneTime)) {
      final firedAt = nextOccurrence(alarm, alarm.updatedAt);
      if (firedAt != null && firedAt.isBefore(now)) {
        alarm.isEnabled = false;
        ref.read(alarmsProvider.notifier).save(alarm);
      }
    }

    unawaited(
      service.syncAlarms(
        alarms: ref.read(alarmsProvider),
        partners: ref.read(partnersProvider),
        logs: ref.read(alarmLogsProvider),
        enabled: ref.read(profileProvider)?.notificationsEnabled ?? false,
      ),
    );
  }

  /// A notification was tapped (body, Dismiss, or Snooze) while the app was
  /// alive enough to reach the main isolate. Quick messages carry no payload
  /// and fall straight through.
  void _onNotificationResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    final Map<String, dynamic> data;
    try {
      data = jsonDecode(payload) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final alarmId = data['alarmId'] as int?;
    final partnerId = data['partnerId'] as int?;
    final message = data['message'] as String? ?? '';
    if (partnerId == null) return;

    if (response.actionId == snoozeActionId) {
      if (alarmId != null) {
        ref.read(alarmLogsProvider.notifier).save(
              AlarmLog()
                ..alarmId = alarmId
                ..partnerId = partnerId
                ..messageSent = message
                ..firedAt = DateTime.now()
                ..snoozed = true
                ..snoozedUntil =
                    DateTime.now().add(AlarmRingController.snoozeDuration),
            );
      }
      final partner = ref
          .read(partnersProvider)
          .where((p) => p.id == partnerId)
          .firstOrNull;
      if (partner != null) {
        unawaited(
          ref.read(notificationServiceProvider).scheduleSnooze(
                partner: partner,
                message: message,
                delay: AlarmRingController.snoozeDuration,
              ),
        );
      }
      return;
    }

    // Dismiss action, or a plain tap that opened the app.
    if (alarmId != null) {
      ref.read(alarmLogsProvider.notifier).save(
            AlarmLog()
              ..alarmId = alarmId
              ..partnerId = partnerId
              ..messageSent = message
              ..firedAt = DateTime.now()
              ..dismissed = true,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Any change that affects what should ring — alarms edited, partner
    // renamed, a message sent (re-roll to avoid repeats), permission toggled —
    // rebuilds the whole schedule. No-op on desktop.
    ref.listen(alarmsProvider, (_, _) => _sync());
    ref.listen(partnersProvider, (_, _) => _sync());
    ref.listen(alarmLogsProvider, (_, _) => _sync());
    ref.listen(profileProvider, (_, _) => _sync());

    final ring = ref.watch(alarmRingControllerProvider);
    return Stack(
      children: [
        widget.child,
        if (ring != null) _RingOverlay(ring: ring),
      ],
    );
  }
}

class _RingOverlay extends ConsumerWidget {
  const _RingOverlay({required this.ring});

  final RingingAlarm ring;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final controller = ref.read(alarmRingControllerProvider.notifier);
    final partner = ref
        .watch(partnersProvider)
        .where((p) => p.id == ring.partnerId)
        .firstOrNull;

    return Positioned.fill(
      child: Material(
        color: colors.text.withValues(alpha: 0.35),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: colors.primary, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: colors.shadow,
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (partner != null) ...[
                    PartnerAvatar(partner: partner, size: 96, radius: 20),
                    const SizedBox(height: 12),
                    Text(
                      partnerDisplayLabel(partner),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: colors.text,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    '"${ring.message}"',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontStyle: FontStyle.italic,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: controller.dismiss,
                          child: const Text('Dismiss'),
                        ),
                      ),
                      // Quick messages (no log) can't be snoozed.
                      if (ring.logId != null) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: controller.snooze,
                            child: const Text('Snooze 10m'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ).animate().fadeIn(duration: 250.ms).scale(
                  begin: const Offset(0.95, 0.95),
                  end: const Offset(1, 1),
                  duration: 250.ms,
                  curve: Curves.easeOut,
                ),
          ),
        ),
      ),
    );
  }
}
