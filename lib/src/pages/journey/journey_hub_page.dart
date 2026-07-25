import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/journey.dart';
import '../../models/partner.dart';
import '../../partner_providers.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';

/// Journey Hub — `/journey`. Every partner's time-together at a glance, sorted
/// by longest together first. Partners without an anniversary are gathered at
/// the bottom with a gentle nudge to set one.
class JourneyHubPage extends ConsumerWidget {
  const JourneyHubPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final partners = ref.watch(partnersProvider);
    final now = DateTime.now();

    final tracked =
        partners.where((p) => p.anniversary != null).toList()
          ..sort(
            (a, b) => a.anniversary!.compareTo(b.anniversary!),
          );
    final untracked = partners.where((p) => p.anniversary == null).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Journey')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: partners.isEmpty
                ? _EmptyJourney(colors: colors)
                : ListView(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 96),
                    children: [
                      if (tracked.isEmpty)
                        _NudgeCard(colors: colors)
                      else
                        for (final partner in tracked)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _JourneyCard(partner: partner, now: now),
                          ),
                      if (untracked.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          'No anniversary yet',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final partner in untracked)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _UntrackedTile(partner: partner),
                          ),
                      ],
                    ],
                  ).animate().fadeIn(duration: 350.ms, curve: Curves.easeOut),
          ),
        ),
      ),
    );
  }
}

class _JourneyCard extends StatelessWidget {
  const _JourneyCard({required this.partner, required this.now});

  final Partner partner;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final anniversary = partner.anniversary!;
    final days = daysTogether(anniversary, now)!;
    final periods = earnedPeriodCount(anniversary, now);
    final months = clearedMonthCount(anniversary, now);
    final next = nextPeriodBadge(anniversary, now);

    return Semantics(
      button: true,
      label:
          '${partner.name}. $days days together. '
          '$periods of ${periodBadges.length} milestones, '
          '$months of 12 months cleared. Double-tap to open journey.',
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.border),
        ),
        child: InkWell(
          onTap: () => context.push('/partner/${partner.id}/journey'),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                PartnerAvatar(partner: partner, size: 56, radius: 14),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        partner.variantName != null
                            ? '${partner.name} (${partner.variantName})'
                            : partner.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: colors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      RichText(
                        text: TextSpan(
                          style: TextStyle(fontSize: 20, color: colors.text),
                          children: [
                            TextSpan(
                              text: '$days',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            TextSpan(
                              text: days == 1 ? ' day' : ' days',
                              style: TextStyle(
                                fontSize: 13,
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        next == null
                            ? '\u{1F3C6} All milestones earned'
                            : '${next.emoji} Next: ${next.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: colors.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _CountPill(
                      icon: Icons.emoji_events_outlined,
                      value: '$periods/${periodBadges.length}',
                    ),
                    const SizedBox(height: 6),
                    _CountPill(
                      icon: Icons.calendar_month_outlined,
                      value: '$months/12',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({required this.icon, required this.value});

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: colors.text),
          const SizedBox(width: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colors.text,
            ),
          ),
        ],
      ),
    );
  }
}

class _UntrackedTile extends StatelessWidget {
  const _UntrackedTile({required this.partner});

  final Partner partner;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Material(
      color: colors.surface.withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.border),
      ),
      child: InkWell(
        onTap: () => context.push('/partner/${partner.id}/journey'),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              PartnerAvatar(partner: partner, size: 36, radius: 10),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  partner.variantName != null
                      ? '${partner.name} (${partner.variantName})'
                      : partner.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: colors.text),
                ),
              ),
              Text(
                'Set anniversary',
                style: TextStyle(fontSize: 12, color: colors.textMuted),
              ),
              Icon(Icons.chevron_right, size: 18, color: colors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _NudgeCard extends StatelessWidget {
  const _NudgeCard({required this.colors});

  final TeraColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          const Text('\u{1F5D3}\u{FE0F}', style: TextStyle(fontSize: 32)),
          const SizedBox(height: 12),
          Text(
            'No journeys yet.',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: colors.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Give a partner an anniversary to start counting your days '
            'together and collecting badges.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: colors.text),
          ),
        ],
      ),
    );
  }
}

class _EmptyJourney extends StatelessWidget {
  const _EmptyJourney({required this.colors});

  final TeraColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          radius: 1.1,
          colors: [
            colors.primary.withValues(alpha: 0.03),
            colors.background.withValues(alpha: 0),
          ],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.timeline_outlined, size: 52, color: colors.primary),
              const SizedBox(height: 16),
              Text(
                'No journeys yet.',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: colors.text,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Add a partner and set an anniversary to begin counting your '
                'days together.',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.textMuted),
              ),
              const SizedBox(height: 20),
              OutlinedButton(
                onPressed: () => context.push('/partner/new'),
                child: const Text('+ Add Partner'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
