import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/journey.dart';
import '../../models/partner.dart';
import '../../partner_providers.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';

/// A single partner's time-together journey — `/partner/:id/journey`.
/// The days counter plus the period and calendar-month badge collections.
class PartnerJourneyPage extends ConsumerWidget {
  const PartnerJourneyPage({super.key, required this.partnerId});

  final int partnerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final partner = ref
        .watch(partnersProvider)
        .where((p) => p.id == partnerId)
        .firstOrNull;

    if (partner == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(
            'This partner no longer exists.',
            style: TextStyle(color: colors.textMuted),
          ),
        ),
      );
    }

    final title = partner.variantName != null
        ? '${partner.name} (${partner.variantName})'
        : partner.name;

    return Scaffold(
      appBar: AppBar(title: Text('$title — Journey')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: partner.anniversary == null
                ? _NoAnniversary(partner: partner)
                : _JourneyBody(partner: partner)
                      .animate()
                      .fadeIn(duration: 350.ms, curve: Curves.easeOut),
          ),
        ),
      ),
    );
  }
}

/// Shown when the partner has no anniversary yet — the whole feature hinges on
/// one, so we point the user straight at the edit form.
class _NoAnniversary extends StatelessWidget {
  const _NoAnniversary({required this.partner});

  final Partner partner;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.event_outlined, size: 52, color: colors.primary),
            const SizedBox(height: 16),
            Text(
              'No anniversary set.',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: colors.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Set the day your story with ${partner.name} began to start '
              'counting days and earning badges.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textMuted),
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: () => context.push('/partner/${partner.id}/edit'),
              child: const Text('Set Anniversary'),
            ),
          ],
        ),
      ),
    );
  }
}

class _JourneyBody extends StatelessWidget {
  const _JourneyBody({required this.partner});

  final Partner partner;

  @override
  Widget build(BuildContext context) {
    final anniversary = partner.anniversary!;
    final now = DateTime.now();
    final days = daysTogether(anniversary, now)!;
    final months = clearedMonthCount(anniversary, now);
    final periods = earnedPeriodCount(anniversary, now);

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 96),
      children: [
        _CounterCard(partner: partner, days: days),
        const SizedBox(height: 16),
        _NextMilestoneCard(anniversary: anniversary, now: now),
        const SizedBox(height: 28),
        _JourneySectionTitle(
          'Months Cleared · ${now.year}',
          trailing: '$months / 12',
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.82,
          children: [
            for (final badge in monthBadges)
              _MonthBadgeTile(
                badge: badge,
                cleared: badge.clearedBy(anniversary, now),
              ),
          ],
        ),
        const SizedBox(height: 28),
        _JourneySectionTitle(
          'Milestones',
          trailing: '$periods / ${periodBadges.length}',
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final badge in periodBadges)
              _PeriodBadgeChip(
                badge: badge,
                anniversary: anniversary,
                now: now,
              ),
          ],
        ),
      ],
    );
  }
}

class _CounterCard extends StatelessWidget {
  const _CounterCard({required this.partner, required this.days});

  final Partner partner;
  final int days;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Semantics(
      label:
          '$days days with ${partner.name}. Together since '
          '${formatAnniversary(partner.anniversary!, withYear: true)}.',
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.primary, width: 2),
          boxShadow: [
            BoxShadow(
              color: colors.shadow,
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            PartnerAvatar(partner: partner, size: 88, radius: 20),
            const SizedBox(height: 14),
            Text(
              '$days',
              style: TextStyle(
                fontSize: 52,
                fontWeight: FontWeight.w800,
                height: 1,
                color: colors.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              days == 1 ? 'day with ${partner.name}' : 'days with '
                  '${partner.name}',
              style: TextStyle(fontSize: 15, color: colors.text),
            ),
            const SizedBox(height: 8),
            Text(
              'Together since '
              '${formatAnniversary(partner.anniversary!, withYear: true)}',
              style: TextStyle(fontSize: 13, color: colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _NextMilestoneCard extends StatelessWidget {
  const _NextMilestoneCard({required this.anniversary, required this.now});

  final DateTime anniversary;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final next = nextPeriodBadge(anniversary, now);

    if (next == null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.secondaryContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            const Text('\u{1F3C6}', style: TextStyle(fontSize: 22)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Every milestone earned. Ten years and still counting.',
                style: TextStyle(fontSize: 14, color: colors.text),
              ),
            ),
          ],
        ),
      );
    }

    final target = next.dateFor(anniversary);
    final remaining = target.difference(dateOnly(now)).inDays;
    final total = target.difference(dateOnly(anniversary)).inDays;
    final progress = total <= 0 ? 1.0 : (total - remaining) / total;

    return Semantics(
      label:
          'Next milestone: ${next.label} in $remaining '
          'day${remaining == 1 ? '' : 's'}.',
      container: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(next.emoji, style: const TextStyle(fontSize: 20)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Next: ${next.label}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                ),
                Text(
                  '$remaining day${remaining == 1 ? '' : 's'} to go',
                  style: TextStyle(fontSize: 13, color: colors.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: colors.surfaceVariant,
                valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JourneySectionTitle extends StatelessWidget {
  const _JourneySectionTitle(this.title, {this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Semantics(
      header: true,
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
                color: colors.textMuted,
              ),
            ),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: colors.textMuted,
              ),
            ),
        ],
      ),
    );
  }
}

class _PeriodBadgeChip extends StatelessWidget {
  const _PeriodBadgeChip({
    required this.badge,
    required this.anniversary,
    required this.now,
  });

  final PeriodBadge badge;
  final DateTime anniversary;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final earned = badge.earnedBy(anniversary, now);
    final tint = earned ? colors.primary : colors.textMuted;
    final remaining = badge.dateFor(anniversary).difference(dateOnly(now)).inDays;

    return Semantics(
      label: earned
          ? '${badge.label} badge earned.'
          : '${badge.label} badge locked. $remaining days remaining.',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: earned
              ? Color.lerp(tint, colors.surface, 0.75)
              : colors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: earned ? tint : colors.border,
            width: earned ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(
              opacity: earned ? 1 : 0.35,
              child: Text(badge.emoji, style: const TextStyle(fontSize: 24)),
            ),
            const SizedBox(height: 4),
            Text(
              badge.label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: earned ? colors.text : colors.textMuted,
              ),
            ),
            const SizedBox(height: 2),
            if (earned)
              Icon(Icons.check_circle, size: 14, color: tint)
            else
              Text(
                '$remaining d',
                style: TextStyle(fontSize: 10, color: colors.textMuted),
              ),
          ],
        ),
      ),
    );
  }
}

class _MonthBadgeTile extends StatelessWidget {
  const _MonthBadgeTile({required this.badge, required this.cleared});

  final MonthBadge badge;
  final bool cleared;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final tint = colors.secondary;

    return Semantics(
      label: cleared
          ? '${badge.name} cleared.'
          : '${badge.name} not cleared yet.',
      child: Container(
        decoration: BoxDecoration(
          color: cleared
              ? Color.lerp(tint, colors.surface, 0.7)
              : colors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: cleared ? tint : colors.border,
            width: cleared ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Opacity(
              opacity: cleared ? 1 : 0.3,
              child: Text(badge.emoji, style: const TextStyle(fontSize: 20)),
            ),
            const SizedBox(height: 4),
            Text(
              badge.short,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: cleared ? colors.text : colors.textMuted,
              ),
            ),
            if (cleared)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(Icons.check, size: 12, color: tint),
              ),
          ],
        ),
      ),
    );
  }
}
