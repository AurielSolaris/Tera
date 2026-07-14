import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../alarm_providers.dart';
import '../../partner_providers.dart';
import '../../providers.dart';
import '../../services/alarm_ring_controller.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/alarm_widgets.dart';
import '../../widgets/partner_widgets.dart';

/// Quick message (no alarm) — `/partner/:id/message`.
/// "I want to hear from them *now*, not at 7 AM."
class QuickMessagePage extends ConsumerStatefulWidget {
  const QuickMessagePage({super.key, required this.partnerId});

  final int partnerId;

  @override
  ConsumerState<QuickMessagePage> createState() => _QuickMessagePageState();
}

class _QuickMessagePageState extends ConsumerState<QuickMessagePage> {
  final _controller = TextEditingController();
  final _random = Random();
  String? _suggestion;

  /// All messages from this partner's alarms combined (spec § VII).
  List<String> get _pool {
    final alarms = alarmsForPartner(
      ref.read(alarmsProvider),
      widget.partnerId,
    );
    return [for (final a in alarms) ...a.messages];
  }

  @override
  void initState() {
    super.initState();
    _pickRandom();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _pickRandom() {
    final pool = _pool;
    setState(() {
      _suggestion = pool.isEmpty ? null : pool[_random.nextInt(pool.length)];
    });
  }

  void _editSuggestion() {
    if (_suggestion == null) return;
    _controller.text = _suggestion!;
    setState(() {});
  }

  void _send(String partnerName) {
    if (!(ref.read(profileProvider)?.notificationsEnabled ?? false)) {
      showTeraToast(
        context,
        'Notifications are disabled. Turn them on in Settings first.',
      );
      return;
    }
    final typed = _controller.text.trim();
    final message = typed.isNotEmpty
        ? typed
        : (_suggestion ?? defaultAlarmMessage(partnerName));
    ref
        .read(alarmRingControllerProvider.notifier)
        .sendNow(partnerId: widget.partnerId, message: message);
    Navigator.of(context).pop();
  }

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
        title: Text('Send a message from ${partnerDisplayLabel(partner)}'),
        actions: [
          TextButton(
            onPressed: () => _send(partner.name),
            child: const Text('Send'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _suggestion != null
                            ? '"$_suggestion"'
                            : '"${defaultAlarmMessage(partner.name)}"',
                        style: TextStyle(
                          fontSize: 15,
                          fontStyle: FontStyle.italic,
                          color: colors.text,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          OutlinedButton(
                            onPressed: _pool.isEmpty ? null : _pickRandom,
                            child: const Text('\u{1F3B2} Pick Random'),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed:
                                _suggestion == null ? null : _editSuggestion,
                            child: const Text('\u{270E} Edit'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Or write a new message:',
                style: TextStyle(fontSize: 14, color: colors.text),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _controller,
                maxLength: maxMessageLength,
                maxLines: 4,
                minLines: 2,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => _send(partner.name),
                child: const Text('Send Now'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
