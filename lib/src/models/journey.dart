/// Time-together tracking and the badge system built on top of a partner's
/// anniversary. Pure functions only — no Flutter, no storage — so the counts
/// and badge rules can be unit-tested directly.
library;

/// Date-only floor (drops time-of-day) so day counts don't wobble as the
/// clock moves within a single day.
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Whole days spent together, counting the anniversary day itself as day 1.
/// Null when no anniversary is set; 0 for an anniversary still in the future.
int? daysTogether(DateTime? anniversary, DateTime now) {
  if (anniversary == null) return null;
  final start = dateOnly(anniversary);
  final today = dateOnly(now);
  if (today.isBefore(start)) return 0;
  return today.difference(start).inDays + 1;
}

/// Adds [months] calendar months to [d], clamping the day into shorter months
/// (Jan 31 + 1 month → Feb 28/29) so the result is always a real date.
DateTime addMonths(DateTime d, int months) {
  final total = d.month - 1 + months;
  final year = d.year + (total ~/ 12);
  final month = (total % 12) + 1;
  // DateTime(year, month + 1, 0) is the last day of `month`.
  final lastDay = DateTime(year, month + 1, 0).day;
  final day = d.day > lastDay ? lastDay : d.day;
  return DateTime(year, month, day);
}

enum MilestoneUnit { month, year }

/// A duration milestone (1 month, 1 year, …) that a relationship crosses
/// once enough calendar time has passed since the anniversary.
class PeriodBadge {
  const PeriodBadge(this.label, this.amount, this.unit, this.emoji);

  final String label;
  final int amount;
  final MilestoneUnit unit;
  final String emoji;

  int get months => unit == MilestoneUnit.year ? amount * 12 : amount;

  /// The calendar date this badge unlocks for the given [anniversary].
  DateTime dateFor(DateTime anniversary) =>
      addMonths(dateOnly(anniversary), months);

  bool earnedBy(DateTime anniversary, DateTime now) =>
      !dateOnly(now).isBefore(dateFor(anniversary));
}

/// Spec periods: 1 / 3 / 6 months, then 1 / 3 / 5 / 10 years.
const periodBadges = <PeriodBadge>[
  PeriodBadge('1 Month', 1, MilestoneUnit.month, '\u{1F331}'), // 🌱
  PeriodBadge('3 Months', 3, MilestoneUnit.month, '\u{1F33F}'), // 🌿
  PeriodBadge('6 Months', 6, MilestoneUnit.month, '\u{1F338}'), // 🌸
  PeriodBadge('1 Year', 1, MilestoneUnit.year, '\u{1F382}'), // 🎂
  PeriodBadge('3 Years', 3, MilestoneUnit.year, '\u{1F48E}'), // 💎
  PeriodBadge('5 Years', 5, MilestoneUnit.year, '\u{1F31F}'), // 🌟
  PeriodBadge('10 Years', 10, MilestoneUnit.year, '\u{1F451}'), // 👑
];

/// A calendar-month badge (January … December). "Cleared" once the pair has
/// lived through one whole instance of that month.
class MonthBadge {
  const MonthBadge(this.month, this.name, this.short, this.emoji);

  /// 1 = January … 12 = December.
  final int month;
  final String name;
  final String short;
  final String emoji;

  /// True when this month **of the current year** has fully elapsed within the
  /// relationship — the month both started on/after the anniversary and ended
  /// on/before today. The grid tracks the current calendar year and resets
  /// each January.
  bool clearedBy(DateTime anniversary, DateTime now) {
    final anniv = dateOnly(anniversary);
    final today = dateOnly(now);
    final monthStart = DateTime(today.year, month, 1);
    final nextMonthStart = DateTime(today.year, month + 1, 1); // rolls past Dec
    return !monthStart.isBefore(anniv) && !nextMonthStart.isAfter(today);
  }
}

const monthBadges = <MonthBadge>[
  MonthBadge(1, 'January', 'Jan', '\u{2744}\u{FE0F}'), // ❄️
  MonthBadge(2, 'February', 'Feb', '\u{1F495}'), // 💕
  MonthBadge(3, 'March', 'Mar', '\u{1F337}'), // 🌷
  MonthBadge(4, 'April', 'Apr', '\u{1F326}\u{FE0F}'), // 🌦️
  MonthBadge(5, 'May', 'May', '\u{1F33C}'), // 🌼
  MonthBadge(6, 'June', 'Jun', '\u{2600}\u{FE0F}'), // ☀️
  MonthBadge(7, 'July', 'Jul', '\u{1F30A}'), // 🌊
  MonthBadge(8, 'August', 'Aug', '\u{1F33B}'), // 🌻
  MonthBadge(9, 'September', 'Sep', '\u{1F342}'), // 🍂
  MonthBadge(10, 'October', 'Oct', '\u{1F383}'), // 🎃
  MonthBadge(11, 'November', 'Nov', '\u{1F341}'), // 🍁
  MonthBadge(12, 'December', 'Dec', '\u{2603}\u{FE0F}'), // ☃️
];

/// The next period badge not yet earned, or null once all are collected.
PeriodBadge? nextPeriodBadge(DateTime anniversary, DateTime now) {
  for (final badge in periodBadges) {
    if (!badge.earnedBy(anniversary, now)) return badge;
  }
  return null;
}

/// Count of period badges earned for [anniversary] as of [now].
int earnedPeriodCount(DateTime anniversary, DateTime now) =>
    periodBadges.where((b) => b.earnedBy(anniversary, now)).length;

/// Count of calendar-month badges cleared for [anniversary] as of [now].
int clearedMonthCount(DateTime anniversary, DateTime now) =>
    monthBadges.where((b) => b.clearedBy(anniversary, now)).length;
