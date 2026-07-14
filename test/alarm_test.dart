import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tera/src/alarm_providers.dart';
import 'package:tera/src/data/alarm_store.dart';
import 'package:tera/src/data/partner_store.dart';
import 'package:tera/src/data/profile_store.dart';
import 'package:tera/src/models/partner_alarm.dart';
import 'package:tera/src/partner_providers.dart';
import 'package:tera/src/providers.dart';
import 'package:tera/src/services/alarm_ring_controller.dart';

import 'onboarding_test.dart' show completedProfile;
import 'partner_test.dart' show makePartner;

PartnerAlarm makeAlarm({
  int partnerId = 1,
  int hour = 7,
  int minute = 0,
  List<bool>? repeatDays,
  List<String> messages = const [],
  bool isEnabled = true,
}) {
  return PartnerAlarm()
    ..userUuid = 'test-uuid'
    ..partnerId = partnerId
    ..hour = hour
    ..minute = minute
    ..repeatDays = repeatDays ?? List.filled(7, true)
    ..messages = [...messages]
    ..isEnabled = isEnabled;
}

// 2030-01-07 is a Monday.
final monday = DateTime(2030, 1, 7);

void main() {
  group('nextOccurrence', () {
    test('daily alarm rolls to tomorrow once today has passed', () {
      final alarm = makeAlarm(hour: 7);
      expect(
        nextOccurrence(alarm, monday.add(const Duration(hours: 6))),
        DateTime(2030, 1, 7, 7),
      );
      expect(
        nextOccurrence(alarm, monday.add(const Duration(hours: 8))),
        DateTime(2030, 1, 8, 7),
      );
    });

    test('respects repeat days', () {
      // Monday only.
      final alarm = makeAlarm(
        repeatDays: [true, false, false, false, false, false, false],
      );
      // From Monday 08:00 → next Monday 07:00.
      expect(
        nextOccurrence(alarm, monday.add(const Duration(hours: 8))),
        DateTime(2030, 1, 14, 7),
      );
    });

    test('one-time alarm (all days off) fires at next hh:mm', () {
      final alarm = makeAlarm(repeatDays: List.filled(7, false));
      expect(alarm.isOneTime, isTrue);
      expect(
        nextOccurrence(alarm, monday.add(const Duration(hours: 6))),
        DateTime(2030, 1, 7, 7),
      );
    });

    test('disabled alarm has no occurrence', () {
      expect(nextOccurrence(makeAlarm(isEnabled: false), monday), isNull);
    });
  });

  group('selectAlarmMessage', () {
    AlarmLog log(int alarmId, String message, DateTime at) => AlarmLog()
      ..alarmId = alarmId
      ..partnerId = 1
      ..messageSent = message
      ..firedAt = at;

    test('empty messages fall back to the default', () {
      expect(
        selectAlarmMessage(makeAlarm(), 'Uriel', const []),
        'Good morning, beloved. — Uriel',
      );
    });

    test('single message is always used', () {
      final alarm = makeAlarm(messages: ['Rise.']);
      expect(selectAlarmMessage(alarm, 'Uriel', const []), 'Rise.');
    });

    test('avoids recently sent messages when possible', () {
      final alarm = makeAlarm(messages: ['A', 'B', 'C'])..id = 9;
      final logs = [
        log(9, 'A', monday),
        log(9, 'B', monday.add(const Duration(days: 1))),
        // Different alarm's log must not count.
        log(8, 'C', monday.add(const Duration(days: 2))),
      ];
      for (var i = 0; i < 20; i++) {
        expect(
          selectAlarmMessage(alarm, 'Uriel', logs, random: Random(i)),
          'C',
        );
      }
    });

    test('all messages recently used → still returns one of them', () {
      final alarm = makeAlarm(messages: ['A', 'B'])..id = 9;
      final logs = [
        log(9, 'A', monday),
        log(9, 'B', monday.add(const Duration(days: 1))),
        log(9, 'A', monday.add(const Duration(days: 2))),
      ];
      expect(
        selectAlarmMessage(alarm, 'Uriel', logs, random: Random(1)),
        anyOf('A', 'B'),
      );
    });
  });

  group('greetingFor', () {
    String at(int hour) =>
        greetingFor(DateTime(2030, 1, 7, hour), 'test_user');

    test('changes by time of day', () {
      expect(at(5), 'Good morning, test_user.');
      expect(at(11), 'Good morning, test_user.');
      expect(at(12), 'Good afternoon, test_user.');
      expect(at(16), 'Good afternoon, test_user.');
      expect(at(17), 'Good evening, test_user.');
      expect(at(20), 'Good evening, test_user.');
      expect(at(21), 'Good night, test_user.');
      expect(at(2), 'Good night, test_user.');
    });
  });

  group('active partner selection', () {
    test('partner with the soonest alarm within 24h wins', () {
      final a = makePartner('A')..id = 1;
      final b = makePartner('B')..id = 2;
      final alarms = [
        makeAlarm(partnerId: 1, hour: 9),
        makeAlarm(partnerId: 2, hour: 8),
      ];
      final now = monday.add(const Duration(hours: 6));
      expect(partnerWithNextAlarm([a, b], alarms, now)?.id, 2);
    });

    test('disabled alarms do not count', () {
      final a = makePartner('A')..id = 1;
      expect(
        partnerWithNextAlarm(
          [a],
          [makeAlarm(partnerId: 1, isEnabled: false)],
          monday,
        ),
        isNull,
      );
    });

    test('nextAlarmForPartner picks the soonest of its alarms', () {
      final alarms = [
        makeAlarm(partnerId: 1, hour: 22)..id = 1,
        makeAlarm(partnerId: 1, hour: 7)..id = 2,
        makeAlarm(partnerId: 2, hour: 6)..id = 3,
      ];
      final next = nextAlarmForPartner(
        alarms,
        1,
        monday.add(const Duration(hours: 5)),
      );
      expect(next?.$1.id, 2);
      expect(next?.$2, DateTime(2030, 1, 7, 7));
    });
  });

  group('AlarmsNotifier', () {
    ProviderContainer makeContainer() {
      final container = ProviderContainer(
        overrides: [
          partnerStoreProvider.overrideWithValue(InMemoryPartnerStore()),
          alarmStoreProvider.overrideWithValue(InMemoryAlarmStore()),
          alarmLogStoreProvider.overrideWithValue(InMemoryAlarmLogStore()),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('save, toggle, and delete round-trip', () {
      final container = makeContainer();
      final notifier = container.read(alarmsProvider.notifier);

      final id = notifier.save(makeAlarm(hour: 7, messages: ['Rise.']));
      expect(container.read(alarmsProvider), hasLength(1));

      final alarm = container.read(alarmsProvider).single;
      expect(alarm.id, id);

      notifier.toggleEnabled(alarm);
      expect(container.read(alarmsProvider).single.isEnabled, isFalse);

      notifier.delete(alarm);
      expect(container.read(alarmsProvider), isEmpty);
    });

    test('alarmsForPartner filters and sorts by time of day', () {
      final container = makeContainer();
      final notifier = container.read(alarmsProvider.notifier);
      notifier.save(makeAlarm(partnerId: 1, hour: 22, minute: 30));
      notifier.save(makeAlarm(partnerId: 1, hour: 7));
      notifier.save(makeAlarm(partnerId: 2, hour: 6));

      final own = alarmsForPartner(container.read(alarmsProvider), 1);
      expect(own, hasLength(2));
      expect(own.first.hour, 7);
      expect(own.last.hour, 22);
    });
  });

  group('AlarmRingController', () {
    ProviderContainer makeContainer({bool notificationsEnabled = true}) {
      final container = ProviderContainer(
        overrides: [
          profileStoreProvider.overrideWithValue(
            InMemoryProfileStore(
              completedProfile()..notificationsEnabled = notificationsEnabled,
            ),
          ),
          partnerStoreProvider.overrideWithValue(InMemoryPartnerStore()),
          alarmStoreProvider.overrideWithValue(InMemoryAlarmStore()),
          alarmLogStoreProvider.overrideWithValue(InMemoryAlarmLogStore()),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('fires a due alarm, logs it, and dismiss marks the log', () {
      final container = makeContainer();
      final partnerId = container
          .read(partnersProvider.notifier)
          .save(makePartner('Uriel'));
      final controller = container.read(alarmRingControllerProvider.notifier);
      // First tick anchors the window; second sweeps across 07:00. The
      // alarm is saved between them: the anchor window starts at the real
      // wall clock, so an alarm that already exists would retro-fire
      // whenever the suite runs before its hh:mm.
      controller.tick(now: monday.add(const Duration(hours: 6, minutes: 59)));
      container
          .read(alarmsProvider.notifier)
          .save(makeAlarm(partnerId: partnerId, hour: 7, messages: ['Rise.']));
      controller.tick(now: monday.add(const Duration(hours: 7, minutes: 1)));

      final ring = container.read(alarmRingControllerProvider);
      expect(ring, isNotNull);
      expect(ring!.message, 'Rise.');
      expect(ring.partnerId, partnerId);

      final log = container.read(alarmLogsProvider).single;
      expect(log.messageSent, 'Rise.');
      expect(log.dismissed, isFalse);

      controller.dismiss();
      expect(container.read(alarmRingControllerProvider), isNull);
      expect(container.read(alarmLogsProvider).single.dismissed, isTrue);
    });

    test('does not fire outside the window or on off days', () {
      final container = makeContainer();
      final partnerId = container
          .read(partnersProvider.notifier)
          .save(makePartner('Uriel'));
      final controller = container.read(alarmRingControllerProvider.notifier);
      controller.tick(now: monday.add(const Duration(hours: 6, minutes: 59)));
      container.read(alarmsProvider.notifier).save(
            // Tuesday-only alarm; the window sweeps a Monday.
            makeAlarm(
              partnerId: partnerId,
              hour: 7,
              repeatDays: [false, true, false, false, false, false, false],
            ),
          );
      controller.tick(now: monday.add(const Duration(hours: 7, minutes: 1)));

      expect(container.read(alarmRingControllerProvider), isNull);
      expect(container.read(alarmLogsProvider), isEmpty);
    });

    test('one-time alarm disables itself after firing', () {
      final container = makeContainer();
      final partnerId = container
          .read(partnersProvider.notifier)
          .save(makePartner('Uriel'));
      final controller = container.read(alarmRingControllerProvider.notifier);
      controller.tick(now: monday.add(const Duration(hours: 6, minutes: 59)));
      container.read(alarmsProvider.notifier).save(
            makeAlarm(
              partnerId: partnerId,
              hour: 7,
              repeatDays: List.filled(7, false),
            ),
          );
      controller.tick(now: monday.add(const Duration(hours: 7, minutes: 1)));

      expect(container.read(alarmRingControllerProvider), isNotNull);
      expect(container.read(alarmsProvider).single.isEnabled, isFalse);
    });

    test('does not fire while notifications are disabled', () {
      final container = makeContainer(notificationsEnabled: false);
      final partnerId = container
          .read(partnersProvider.notifier)
          .save(makePartner('Uriel'));
      container
          .read(alarmsProvider.notifier)
          .save(makeAlarm(partnerId: partnerId, hour: 7));

      final controller = container.read(alarmRingControllerProvider.notifier);
      controller.tick(now: monday.add(const Duration(hours: 6, minutes: 59)));
      controller.tick(now: monday.add(const Duration(hours: 7, minutes: 1)));

      expect(container.read(alarmRingControllerProvider), isNull);
      expect(container.read(alarmLogsProvider), isEmpty);

      // Enabling later must not retro-fire the missed alarm.
      container.read(profileProvider.notifier).setNotificationsEnabled(true);
      controller.tick(now: monday.add(const Duration(hours: 7, minutes: 2)));
      expect(container.read(alarmRingControllerProvider), isNull);

      // But the next scheduled occurrence fires normally.
      controller.tick(now: monday.add(const Duration(days: 1, hours: 7)));
      expect(container.read(alarmRingControllerProvider), isNotNull);
    });

    test('quick message rings without a log entry', () {
      final container = makeContainer();
      final partnerId = container
          .read(partnersProvider.notifier)
          .save(makePartner('Uriel'));

      final controller = container.read(alarmRingControllerProvider.notifier);
      controller.sendNow(partnerId: partnerId, message: 'Hello, beloved.');

      final ring = container.read(alarmRingControllerProvider);
      expect(ring!.message, 'Hello, beloved.');
      expect(ring.logId, isNull);
      expect(container.read(alarmLogsProvider), isEmpty);

      controller.dismiss();
      expect(container.read(alarmRingControllerProvider), isNull);
    });
  });
}
