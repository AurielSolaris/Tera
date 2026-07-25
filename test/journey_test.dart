import 'package:flutter_test/flutter_test.dart';
import 'package:tera/src/models/journey.dart';

void main() {
  group('daysTogether', () {
    test('null anniversary returns null', () {
      expect(daysTogether(null, DateTime(2026, 7, 25)), isNull);
    });

    test('anniversary day itself counts as day 1', () {
      final d = DateTime(2026, 7, 25);
      expect(daysTogether(d, d), 1);
    });

    test('counts whole elapsed days inclusively', () {
      expect(
        daysTogether(DateTime(2026, 1, 1), DateTime(2026, 1, 11)),
        11,
      );
    });

    test('ignores time-of-day so counts are stable within a day', () {
      final anniv = DateTime(2026, 1, 1, 23, 59);
      expect(daysTogether(anniv, DateTime(2026, 1, 2, 0, 1)), 2);
    });

    test('a future anniversary is zero, never negative', () {
      expect(
        daysTogether(DateTime(2026, 12, 25), DateTime(2026, 7, 25)),
        0,
      );
    });
  });

  group('addMonths', () {
    test('rolls the year over past December', () {
      expect(addMonths(DateTime(2026, 11, 10), 3), DateTime(2027, 2, 10));
    });

    test('clamps the day into shorter months', () {
      // Jan 31 + 1 month has no Feb 31 → Feb 28 in a non-leap year.
      expect(addMonths(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
      // Leap year keeps Feb 29.
      expect(addMonths(DateTime(2024, 1, 31), 1), DateTime(2024, 2, 29));
    });
  });

  group('period badges', () {
    test('1 Month unlocks on the calendar month mark, not day 30', () {
      final anniv = DateTime(2026, 1, 15);
      final oneMonth = periodBadges.first;
      expect(oneMonth.label, '1 Month');
      expect(oneMonth.earnedBy(anniv, DateTime(2026, 2, 14)), isFalse);
      expect(oneMonth.earnedBy(anniv, DateTime(2026, 2, 15)), isTrue);
    });

    test('year badges use calendar years', () {
      final anniv = DateTime(2020, 6, 1);
      final oneYear = periodBadges.firstWhere((b) => b.label == '1 Year');
      expect(oneYear.earnedBy(anniv, DateTime(2021, 5, 31)), isFalse);
      expect(oneYear.earnedBy(anniv, DateTime(2021, 6, 1)), isTrue);
    });

    test('earnedPeriodCount grows monotonically with elapsed time', () {
      final anniv = DateTime(2020, 1, 1);
      expect(earnedPeriodCount(anniv, DateTime(2020, 1, 1)), 0);
      // 6 months in: 1 + 3 + 6 month badges.
      expect(earnedPeriodCount(anniv, DateTime(2020, 7, 1)), 3);
      // 10 years in: all seven.
      expect(
        earnedPeriodCount(anniv, DateTime(2030, 1, 1)),
        periodBadges.length,
      );
    });

    test('nextPeriodBadge points at the first unearned badge, then null', () {
      final anniv = DateTime(2020, 1, 1);
      expect(nextPeriodBadge(anniv, DateTime(2020, 1, 1))!.label, '1 Month');
      expect(nextPeriodBadge(anniv, DateTime(2020, 7, 1))!.label, '1 Year');
      expect(nextPeriodBadge(anniv, DateTime(2035, 1, 1)), isNull);
    });
  });

  group('month badges (current year)', () {
    MonthBadge badgeFor(int month) =>
        monthBadges.firstWhere((b) => b.month == month);

    test('a month clears once it fully elapses in the current year', () {
      final anniv = DateTime(2024, 1, 1);
      final march = badgeFor(3);
      expect(march.clearedBy(anniv, DateTime(2026, 3, 20)), isFalse);
      expect(march.clearedBy(anniv, DateTime(2026, 4, 1)), isTrue);
    });

    test('only the current year counts, not past years', () {
      final anniv = DateTime(2020, 1, 1);
      // Mid-February 2026: July cleared in many past years, but not yet this
      // year, so a current-year tracker leaves it locked.
      expect(badgeFor(7).clearedBy(anniv, DateTime(2026, 2, 15)), isFalse);
      // January 2026 has fully elapsed this year → cleared.
      expect(badgeFor(1).clearedBy(anniv, DateTime(2026, 2, 15)), isTrue);
    });

    test('months before the anniversary in its first year do not clear', () {
      final anniv = DateTime(2026, 3, 10);
      expect(badgeFor(1).clearedBy(anniv, DateTime(2026, 12, 31)), isFalse);
      expect(badgeFor(2).clearedBy(anniv, DateTime(2026, 12, 31)), isFalse);
      // April 2026 is a full month together → cleared.
      expect(badgeFor(4).clearedBy(anniv, DateTime(2026, 12, 31)), isTrue);
    });

    test('clearedMonthCount tallies the current year only', () {
      final anniv = DateTime(2020, 1, 1);
      // Through end of June 2026 → Jan–Jun of this year = 6.
      expect(clearedMonthCount(anniv, DateTime(2026, 7, 1)), 6);
      // Early January 2026 → no month of this year has finished = 0.
      expect(clearedMonthCount(anniv, DateTime(2026, 1, 5)), 0);
    });
  });
}
