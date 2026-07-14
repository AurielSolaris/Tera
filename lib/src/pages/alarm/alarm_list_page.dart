import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../alarm_providers.dart';
import '../../models/partner.dart';
import '../../models/partner_alarm.dart';
import '../../partner_providers.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/alarm_widgets.dart';

/// Alarm list for one partner — `/partner/:id/alarms`.
class AlarmListPage extends ConsumerWidget {
  const AlarmListPage({super.key, required this.partnerId});

  final int partnerId;

  void _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    PartnerAlarm alarm,
    String partnerName,
  ) {
    final label = alarm.label ?? formatAlarmTime(context, alarm.hour, alarm.minute);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text('Delete the $label alarm for $partnerName?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              ref.read(alarmsProvider.notifier).delete(alarm);
              Navigator.of(dialogContext).pop();
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final partner = ref
        .watch(partnersProvider)
        .where((p) => p.id == partnerId)
        .firstOrNull;
    if (partner == null) {
      return const Scaffold(body: Center(child: Text('Partner not found.')));
    }

    final alarms = alarmsForPartner(ref.watch(alarmsProvider), partnerId);
    final slotsLeft = maxAlarmsPerPartner - alarms.length;

    return Scaffold(
      appBar: AppBar(
        title: Text('Alarms for ${partnerDisplayLabel(partner)}'),
        actions: [
          TextButton(
            onPressed: slotsLeft > 0
                ? () => context.push('/partner/$partnerId/alarm/new')
                : null,
            child: const Text('+ Add'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: alarms.isEmpty
              ? _EmptyAlarms(partner: partner, partnerId: partnerId)
              : ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text(
                      '${alarms.length} of $maxAlarmsPerPartner set',
                      style: TextStyle(fontSize: 13, color: colors.textMuted),
                    ),
                    const SizedBox(height: 12),
                    for (final alarm in alarms) ...[
                      _AlarmCard(
                        alarm: alarm,
                        onEdit: () => context.push(
                          '/partner/$partnerId/alarm/${alarm.id}/edit',
                        ),
                        onDelete: () =>
                            _confirmDelete(context, ref, alarm, partner.name),
                        onToggle: () => ref
                            .read(alarmsProvider.notifier)
                            .toggleEnabled(alarm),
                      ),
                      const SizedBox(height: 12),
                    ],
                    _AddAlarmSlot(
                      slotsLeft: slotsLeft,
                      partnerName: partner.name,
                      onTap: slotsLeft > 0
                          ? () =>
                                context.push('/partner/$partnerId/alarm/new')
                          : null,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _AlarmCard extends StatelessWidget {
  const _AlarmCard({
    required this.alarm,
    required this.onEdit,
    required this.onDelete,
    required this.onToggle,
  });

  final PartnerAlarm alarm;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final preview = alarm.messages.isEmpty
        ? defaultAlarmMessage('…')
        : alarm.messages.first;

    return Opacity(
      opacity: alarm.isEnabled ? 1.0 : 0.5,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    formatAlarmTime(context, alarm.hour, alarm.minute),
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        RepeatDots(repeatDays: alarm.repeatDays),
                        if (alarm.label != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            alarm.label!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Semantics(
                    label:
                        'Alarm ${alarm.isEnabled ? 'on' : 'off'}. '
                        'Double-tap to turn ${alarm.isEnabled ? 'off' : 'on'}.',
                    child: Switch(
                      value: alarm.isEnabled,
                      onChanged: (_) => onToggle(),
                    ),
                  ),
                ],
              ),
              Text(
                '"$preview"',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontStyle: FontStyle.italic,
                  color: colors.textMuted,
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: onEdit, child: const Text('Edit')),
                  TextButton(onPressed: onDelete, child: const Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddAlarmSlot extends StatelessWidget {
  const _AddAlarmSlot({
    required this.slotsLeft,
    required this.partnerName,
    this.onTap,
  });

  final int slotsLeft;
  final String partnerName;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final enabled = onTap != null;
    return Tooltip(
      message: enabled
          ? ''
          : '$partnerName already has $maxAlarmsPerPartner alarms. '
                'Edit or delete one to add another.',
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.border.withValues(alpha: 0.8)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Icon(
                  Icons.add,
                  color: colors.textMuted.withValues(alpha: enabled ? 1 : 0.5),
                ),
                const SizedBox(height: 4),
                Text(
                  enabled
                      ? 'Add Alarm ($slotsLeft slot'
                            '${slotsLeft == 1 ? '' : 's'} remaining)'
                      : '$partnerName already has $maxAlarmsPerPartner alarms.',
                  style: TextStyle(fontSize: 13, color: colors.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyAlarms extends StatelessWidget {
  const _EmptyAlarms({required this.partner, required this.partnerId});

  final Partner partner;
  final int partnerId;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('⏰', style: TextStyle(fontSize: 44)),
            const SizedBox(height: 16),
            Text(
              'No alarms set yet.',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: colors.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Set up to $maxAlarmsPerPartner alarms and ${partner.name} '
              'will wake you with a message.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: colors.textMuted),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () =>
                  context.push('/partner/$partnerId/alarm/new'),
              child: const Text('+ Add First Alarm'),
            ),
          ],
        ),
      ),
    );
  }
}
