import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/alarm_store.dart';
import 'models/partner.dart';
import 'models/partner_alarm.dart';
import 'partner_providers.dart';

/// Spec: max 5 alarms per partner (UI enforces).
const maxAlarmsPerPartner = 5;

/// Spec: max 50 messages per alarm, 500 chars each.
const maxMessagesPerAlarm = 50;
const maxMessageLength = 500;

/// Overridden in `main()` with a SQLite-backed store (in-memory in tests).
final alarmStoreProvider = Provider<AlarmStore>(
  (ref) => throw UnimplementedError('alarmStoreProvider must be overridden'),
);

/// Overridden in `main()` with a SQLite-backed store (in-memory in tests).
final alarmLogStoreProvider = Provider<AlarmLogStore>(
  (ref) =>
      throw UnimplementedError('alarmLogStoreProvider must be overridden'),
);

final alarmsProvider = NotifierProvider<AlarmsNotifier, List<PartnerAlarm>>(
  AlarmsNotifier.new,
);

class AlarmsNotifier extends Notifier<List<PartnerAlarm>> {
  @override
  List<PartnerAlarm> build() => ref.read(alarmStoreProvider).loadAll();

  // Alarm objects are mutated in place; identity checks would swallow updates.
  @override
  bool updateShouldNotify(
    List<PartnerAlarm> previous,
    List<PartnerAlarm> next,
  ) => true;

  void _reload() => state = ref.read(alarmStoreProvider).loadAll();

  int save(PartnerAlarm alarm) {
    alarm.updatedAt = DateTime.now();
    final id = ref.read(alarmStoreProvider).save(alarm);
    _reload();
    return id;
  }

  void toggleEnabled(PartnerAlarm alarm) {
    alarm.isEnabled = !alarm.isEnabled;
    save(alarm);
  }

  void delete(PartnerAlarm alarm) {
    ref.read(alarmStoreProvider).delete(alarm.id);
    _reload();
  }

  List<PartnerAlarm> forPartner(int partnerId) =>
      state.where((a) => a.partnerId == partnerId).toList();
}

/// Alarms for one partner, sorted by time of day.
List<PartnerAlarm> alarmsForPartner(List<PartnerAlarm> alarms, int partnerId) {
  final own = alarms.where((a) => a.partnerId == partnerId).toList()
    ..sort((a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));
  return own;
}

final alarmLogsProvider = NotifierProvider<AlarmLogsNotifier, List<AlarmLog>>(
  AlarmLogsNotifier.new,
);

class AlarmLogsNotifier extends Notifier<List<AlarmLog>> {
  @override
  List<AlarmLog> build() => ref.read(alarmLogStoreProvider).loadAll();

  @override
  bool updateShouldNotify(List<AlarmLog> previous, List<AlarmLog> next) =>
      true;

  void _reload() => state = ref.read(alarmLogStoreProvider).loadAll();

  int save(AlarmLog log) {
    final id = ref.read(alarmLogStoreProvider).save(log);
    _reload();
    return id;
  }

  void markDismissed(int logId) {
    final log = state.where((l) => l.id == logId).firstOrNull;
    if (log == null) return;
    log.dismissed = true;
    save(log);
  }

  void markSnoozed(int logId, DateTime until) {
    final log = state.where((l) => l.id == logId).firstOrNull;
    if (log == null) return;
    log
      ..snoozed = true
      ..snoozedUntil = until;
    save(log);
  }

  void delete(int logId) {
    ref.read(alarmLogStoreProvider).delete(logId);
    _reload();
  }
}

/// The last 10 firings across all partners, newest first (Recent Wakes).
final recentWakesProvider = Provider<List<AlarmLog>>((ref) {
  final logs = [...ref.watch(alarmLogsProvider)]
    ..sort((a, b) => b.firedAt.compareTo(a.firedAt));
  return logs.take(10).toList();
});

// ─────────────────────────────────────────────────────────────────────────
// Pure scheduling / selection logic (spec § Random Selection Logic et al.)
// ─────────────────────────────────────────────────────────────────────────

/// Spec default fallback when the messages array is empty.
String defaultAlarmMessage(String partnerName) =>
    'Good morning, beloved. — $partnerName';

/// Picks the message an alarm says when it fires. Random with no repeat
/// among the most recent firings when possible.
String selectAlarmMessage(
  PartnerAlarm alarm,
  String partnerName,
  List<AlarmLog> allLogs, {
  Random? random,
}) {
  if (alarm.messages.isEmpty) return defaultAlarmMessage(partnerName);
  if (alarm.messages.length == 1) return alarm.messages.first;

  final rng = random ?? Random();
  final recentLogs =
      allLogs.where((l) => l.alarmId == alarm.id).toList()
        ..sort((a, b) => b.firedAt.compareTo(a.firedAt));
  final recentMessages = recentLogs
      .take(alarm.messages.length - 1)
      .map((l) => l.messageSent)
      .toSet();
  final available = alarm.messages
      .where((m) => !recentMessages.contains(m))
      .toList();

  if (available.isNotEmpty) {
    return available[rng.nextInt(available.length)];
  }
  // All messages recently used — pick truly random.
  return alarm.messages[rng.nextInt(alarm.messages.length)];
}

/// Next moment this alarm fires strictly after [from], or null when disabled.
/// One-time alarms (all repeat days off) fire at the next hh:mm occurrence.
DateTime? nextOccurrence(PartnerAlarm alarm, DateTime from) {
  if (!alarm.isEnabled) return null;
  for (var i = 0; i < 8; i++) {
    final day = DateTime(from.year, from.month, from.day + i);
    final candidate = DateTime(
      day.year,
      day.month,
      day.day,
      alarm.hour,
      alarm.minute,
    );
    if (!candidate.isAfter(from)) continue;
    // DateTime.weekday: Monday = 1 … Sunday = 7 → repeatDays index 0–6.
    if (alarm.isOneTime || alarm.repeatDays[candidate.weekday - 1]) {
      return candidate;
    }
  }
  return null;
}

/// Spec § Time-of-Day Greeting.
String greetingFor(DateTime now, String username) {
  final hour = now.hour;
  final base = switch (hour) {
    >= 5 && < 12 => 'Good morning',
    >= 12 && < 17 => 'Good afternoon',
    >= 17 && < 21 => 'Good evening',
    _ => 'Good night',
  };
  return '$base, $username.';
}

// ─────────────────────────────────────────────────────────────────────────
// Active partner selection
// ─────────────────────────────────────────────────────────────────────────

/// Manual pick from the constellation row (session-only).
final activePartnerOverrideProvider =
    NotifierProvider<ActivePartnerOverrideNotifier, int?>(
      ActivePartnerOverrideNotifier.new,
    );

class ActivePartnerOverrideNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void select(int partnerId) => state = partnerId;
}

/// The partner "in focus" on the dashboard. Priority (spec § Selection
/// Behavior): manual tap → next alarm within 24h → favorite → most recently
/// interacted-with → first by sort order.
final activePartnerProvider = Provider<Partner?>((ref) {
  final partners = ref.watch(partnersProvider);
  if (partners.isEmpty) return null;

  final override = ref.watch(activePartnerOverrideProvider);
  if (override != null) {
    final picked = partners.where((p) => p.id == override).firstOrNull;
    if (picked != null) return picked;
  }

  final alarms = ref.watch(alarmsProvider);
  final withNextAlarm = partnerWithNextAlarm(
    partners,
    alarms,
    DateTime.now(),
  );
  if (withNextAlarm != null) return withNextAlarm;

  final favorite = partners.where((p) => p.isFavorite).firstOrNull;
  if (favorite != null) return favorite;

  return partners.reduce(
    (a, b) => a.updatedAt.isAfter(b.updatedAt) ? a : b,
  );
});

/// Partner owning the soonest enabled alarm within 24 hours of [now].
Partner? partnerWithNextAlarm(
  List<Partner> partners,
  List<PartnerAlarm> alarms,
  DateTime now,
) {
  final horizon = now.add(const Duration(hours: 24));
  Partner? best;
  DateTime? bestAt;
  for (final alarm in alarms) {
    final at = nextOccurrence(alarm, now);
    if (at == null || at.isAfter(horizon)) continue;
    if (bestAt != null && !at.isBefore(bestAt)) continue;
    final partner = partners
        .where((p) => p.id == alarm.partnerId)
        .firstOrNull;
    if (partner == null) continue;
    best = partner;
    bestAt = at;
  }
  return best;
}

/// (alarm, fire time) of the soonest enabled alarm for [partnerId], or null.
(PartnerAlarm, DateTime)? nextAlarmForPartner(
  List<PartnerAlarm> alarms,
  int partnerId,
  DateTime now,
) {
  PartnerAlarm? best;
  DateTime? bestAt;
  for (final alarm in alarms.where((a) => a.partnerId == partnerId)) {
    final at = nextOccurrence(alarm, now);
    if (at == null) continue;
    if (bestAt == null || at.isBefore(bestAt)) {
      best = alarm;
      bestAt = at;
    }
  }
  return best == null ? null : (best, bestAt!);
}

/// True when the partner has at least one enabled alarm (constellation dot).
bool partnerHasActiveAlarm(List<PartnerAlarm> alarms, int partnerId) =>
    alarms.any((a) => a.partnerId == partnerId && a.isEnabled);
