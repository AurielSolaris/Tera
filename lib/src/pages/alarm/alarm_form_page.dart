import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../alarm_providers.dart';
import '../../models/partner_alarm.dart';
import '../../partner_providers.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/alarm_widgets.dart';
import '../../widgets/partner_widgets.dart';

/// Add / edit an alarm — `/partner/:id/alarm/new` and
/// `/partner/:id/alarm/:alarmId/edit`.
class AlarmFormPage extends ConsumerStatefulWidget {
  const AlarmFormPage({super.key, required this.partnerId, this.alarmId});

  final int partnerId;
  final int? alarmId;

  @override
  ConsumerState<AlarmFormPage> createState() => _AlarmFormPageState();
}

class _AlarmFormPageState extends ConsumerState<AlarmFormPage> {
  TimeOfDay _time = const TimeOfDay(hour: 8, minute: 0);
  late List<bool> _repeatDays = List.filled(7, true);
  final _labelController = TextEditingController();
  final List<TextEditingController> _messageControllers = [];
  bool _useFallback = true;
  PartnerAlarm? _existing;

  @override
  void initState() {
    super.initState();
    if (widget.alarmId != null) {
      _existing = ref
          .read(alarmsProvider)
          .where((a) => a.id == widget.alarmId)
          .firstOrNull;
    }
    final alarm = _existing;
    if (alarm != null) {
      _time = TimeOfDay(hour: alarm.hour, minute: alarm.minute);
      _repeatDays = [...alarm.repeatDays];
      _labelController.text = alarm.label ?? '';
      _useFallback = alarm.useDefaultFallback;
      for (final message in alarm.messages) {
        _messageControllers.add(TextEditingController(text: message));
      }
    }
  }

  @override
  void dispose() {
    _labelController.dispose();
    for (final controller in _messageControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  void _addMessage() {
    if (_messageControllers.length >= maxMessagesPerAlarm) return;
    setState(() => _messageControllers.add(TextEditingController()));
  }

  void _removeMessage(int index) {
    final isLast = _messageControllers.length == 1;
    if (isLast && !_useFallback) {
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          content: const Text(
            'This is the last message and the default fallback is off. '
            'Delete it anyway? The alarm will use the default message.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                setState(() => _messageControllers.removeAt(index).dispose());
              },
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      return;
    }
    setState(() => _messageControllers.removeAt(index).dispose());
  }

  void _save() {
    final label = _labelController.text.trim();
    if (label.length > 30) {
      showTeraToast(context, 'Labels can be at most 30 characters.');
      return;
    }
    final messages = [
      for (final controller in _messageControllers)
        if (controller.text.trim().isNotEmpty) controller.text.trim(),
    ];

    final alarm =
        _existing ??
        (PartnerAlarm()
          ..userUuid = _ownerUuid()
          ..partnerId = widget.partnerId);
    alarm
      ..hour = _time.hour
      ..minute = _time.minute
      ..repeatDays = [..._repeatDays]
      ..messages = messages
      ..useDefaultFallback = _useFallback
      ..label = label.isEmpty ? null : label;

    ref.read(alarmsProvider.notifier).save(alarm);
    showTeraToast(context, 'Alarm saved.', success: true);
    Navigator.of(context).pop();
  }

  String _ownerUuid() =>
      ref
          .read(partnersProvider)
          .where((p) => p.id == widget.partnerId)
          .firstOrNull
          ?.userUuid ??
      '';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final partner = ref
        .watch(partnersProvider)
        .where((p) => p.id == widget.partnerId)
        .firstOrNull;
    if (partner == null) {
      return const Scaffold(body: Center(child: Text('Partner not found.')));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Set Alarm for ${partnerDisplayLabel(partner)}'),
        actions: [TextButton(onPressed: _save, child: const Text('Save'))],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              // ── Time ──
              Card(
                child: InkWell(
                  onTap: _pickTime,
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Semantics(
                      button: true,
                      label:
                          'Time: ${_time.format(context)}. '
                          'Double-tap to change.',
                      child: ExcludeSemantics(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              _time.format(context),
                              style: TextStyle(
                                fontSize: 40,
                                fontWeight: FontWeight.w700,
                                color: colors.text,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Icon(Icons.edit_outlined,
                                size: 20, color: colors.textMuted),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // ── Repeat ──
              Text(
                'Repeat',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: colors.text,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < 7; i++)
                    _DayToggle(
                      letter: dayLetter(i),
                      name: dayName(i),
                      selected: _repeatDays[i],
                      onTap: () =>
                          setState(() => _repeatDays[i] = !_repeatDays[i]),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _repeatDays.every((d) => !d)
                    ? 'No days selected — fires once, then turns itself off.'
                    : repeatDaysLabel(_repeatDays),
                style: TextStyle(fontSize: 12, color: colors.textMuted),
              ),
              const SizedBox(height: 24),

              // ── Label ──
              TextFormField(
                controller: _labelController,
                maxLength: 30,
                decoration: const InputDecoration(
                  labelText: 'Label (optional)',
                  helperText: 'Morning, Nap, Bedtime, Prayer…',
                ),
              ),
              const SizedBox(height: 24),

              // ── Messages ──
              Text(
                'Messages',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: colors.text,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'When this alarm fires, ${partner.name} will say:',
                style: TextStyle(fontSize: 13, color: colors.textMuted),
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < _messageControllers.length; i++) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Semantics(
                        label:
                            'Message ${i + 1} of '
                            '${_messageControllers.length}.',
                        child: TextFormField(
                          controller: _messageControllers[i],
                          maxLength: maxMessageLength,
                          maxLines: null,
                          decoration: InputDecoration(hintText: 'Message ${i + 1}'),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete message',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _removeMessage(i),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              Tooltip(
                message: _messageControllers.length >= maxMessagesPerAlarm
                    ? 'Max $maxMessagesPerAlarm messages per alarm.'
                    : '',
                child: OutlinedButton(
                  onPressed: _messageControllers.length < maxMessagesPerAlarm
                      ? _addMessage
                      : null,
                  child: const Text('+ Add Message'),
                ),
              ),
              const SizedBox(height: 16),

              // ── Default fallback ──
              CheckboxListTile(
                value: _useFallback,
                onChanged: (v) => setState(() => _useFallback = v ?? true),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  'Use default message if empty',
                  style: TextStyle(fontSize: 14, color: colors.text),
                ),
                subtitle: Text(
                  '"${defaultAlarmMessage(partner.name)}"',
                  style: TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: colors.textMuted,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _save, child: const Text('Save Alarm')),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayToggle extends StatelessWidget {
  const _DayToggle({
    required this.letter,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final String letter;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Semantics(
      button: true,
      selected: selected,
      label: '$name, ${selected ? 'selected' : 'not selected'}.',
      child: Material(
        color: selected ? colors.primaryContainer : colors.surface,
        shape: CircleBorder(
          side: BorderSide(
            color: selected ? colors.primary : colors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 40,
            height: 40,
            child: Center(
              child: Text(
                letter,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  color: colors.text,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
