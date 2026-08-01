import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/ai_credential_store.dart';
import '../../message_providers.dart';
import '../../models/conversation.dart';
import '../../models/partner.dart';
import '../../partner_providers.dart';
import '../../proxy_providers.dart';
import '../../services/ai_service.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';

/// Conversation settings — `/conversation/:id/settings`.
class ConversationSettingsPage extends ConsumerStatefulWidget {
  const ConversationSettingsPage({super.key, required this.conversationId});

  final int conversationId;

  @override
  ConsumerState<ConversationSettingsPage> createState() =>
      _ConversationSettingsPageState();
}

class _ConversationSettingsPageState
    extends ConsumerState<ConversationSettingsPage> {
  late final TextEditingController _title;
  late final TextEditingController _model;
  late final TextEditingController _apiKey;
  late final TextEditingController _baseUrl;
  late final TextEditingController _customPrompt;
  late final TextEditingController _maxTokens;

  Conversation? _conversation;
  AiProvider _provider = AiProvider.anthropic;
  bool _useCustomPrompt = false;
  bool _testing = false;

  Partner? get _partner {
    final c = _conversation;
    if (c == null) return null;
    return ref
        .read(partnersProvider)
        .where((p) => p.id == c.partnerId)
        .firstOrNull;
  }

  @override
  void initState() {
    super.initState();
    _conversation = ref
        .read(conversationsProvider)
        .where((c) => c.id == widget.conversationId)
        .firstOrNull;
    final c = _conversation;
    _title = TextEditingController(text: c?.title ?? '');
    _model = TextEditingController(text: c?.aiModel ?? '');
    _customPrompt = TextEditingController(text: c?.systemPrompt ?? '');
    _maxTokens = TextEditingController(
      text: (c?.maxResponseTokens ?? 300).toString(),
    );
    _useCustomPrompt = c?.systemPrompt != null;
    _provider =
        AiProvider.values
            .where((p) => p.name == c?.aiProvider)
            .firstOrNull ??
        AiProvider.anthropic;
    final credential = ref.read(aiCredentialsProvider)[_provider];
    _apiKey = TextEditingController(text: credential?.apiKey ?? '');
    _baseUrl = TextEditingController(text: credential?.baseUrl ?? '');
  }

  @override
  void dispose() {
    _title.dispose();
    _model.dispose();
    _apiKey.dispose();
    _baseUrl.dispose();
    _customPrompt.dispose();
    _maxTokens.dispose();
    super.dispose();
  }

  void _saveConversation(void Function(Conversation) mutate) {
    final c = _conversation;
    if (c == null) return;
    mutate(c);
    ref.read(conversationsProvider.notifier).save(c);
    setState(() {});
  }

  void _switchProvider(AiProvider provider) {
    // Persist the typed credential before jumping providers.
    _saveCredential();
    final credential = ref.read(aiCredentialsProvider)[provider];
    setState(() {
      _provider = provider;
      _apiKey.text = credential?.apiKey ?? '';
      _baseUrl.text = credential?.baseUrl ?? '';
      _model.text = '';
    });
    _saveConversation((c) {
      c.aiProvider = provider.name;
      c.aiModel = null;
    });
  }

  void _saveCredential() {
    final key = _apiKey.text.trim();
    final baseUrl = _baseUrl.text.trim();
    // Nothing typed and nothing stored — don't create an empty row. If one
    // already exists, write through so clearing the endpoint sticks.
    final existing = ref.read(aiCredentialsProvider)[_provider];
    if (key.isEmpty && baseUrl.isEmpty && existing == null) return;
    ref
        .read(aiCredentialsProvider.notifier)
        .save(
          AiCredential(
            provider: _provider,
            apiKey: key,
            baseUrl: baseUrl.isEmpty ? null : baseUrl,
          ),
        );
  }

  Future<void> _testConnection() async {
    _saveCredential();
    _saveConversation((c) {
      c.aiProvider = _provider.name;
      c.aiModel = _model.text.trim().isEmpty ? null : _model.text.trim();
    });
    setState(() => _testing = true);
    try {
      final reply = await ref
          .read(aiServiceProvider)
          .testConnection(
            provider: _provider,
            model: _model.text.trim(),
            apiKey: _apiKey.text.trim(),
            baseUrl: _baseUrl.text.trim().isEmpty
                ? null
                : _baseUrl.text.trim(),
          );
      if (!mounted) return;
      showTeraToast(
        context,
        'Connected. "${reply.content}"',
        success: true,
      );
    } on AiServiceException catch (e) {
      if (!mounted) return;
      final detail = e.detail?.trim();
      showTeraToast(
        context,
        detail == null || detail.isEmpty ? e.message : '${e.message} — $detail',
      );
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  void _setMode(bool aiMode) {
    if (aiMode) {
      final key = ref.read(aiCredentialsProvider)[_provider]?.apiKey ?? '';
      if (_provider.requiresKey && key.isEmpty && _apiKey.text.trim().isEmpty) {
        showTeraToast(
          context,
          'AI mode needs a provider and API key below first.',
        );
      }
    }
    _saveConversation((c) {
      c.isAiMode = aiMode;
      if (aiMode) {
        c.aiProvider = _provider.name;
        c.aiModel = _model.text.trim().isEmpty ? null : _model.text.trim();
      }
    });
  }

  void _exportConversation() {
    final c = _conversation;
    final partner = _partner;
    if (c == null || partner == null) return;
    final messages = messagesFor(
      ref.read(messagesProvider),
      c.id,
    );
    final buffer = StringBuffer()
      ..writeln(c.title.isEmpty ? 'Conversation with ${partner.name}' : c.title)
      ..writeln('With ${partner.name} — ${messages.length} messages')
      ..writeln();
    for (final m in messages) {
      final who = switch (m.sender) {
        MessageSender.user => 'You',
        MessageSender.partner => partner.name,
        MessageSender.system => '[System]',
      };
      buffer.writeln('$who: ${m.content}');
    }
    Clipboard.setData(ClipboardData(text: buffer.toString()));
    showTeraToast(context, 'Conversation copied to clipboard.', success: true);
  }

  void _deleteConversation() {
    final c = _conversation;
    if (c == null) return;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: const Text(
          'Delete this conversation and all of its messages? '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              ref.read(conversationsProvider.notifier).delete(c);
              // Pop settings AND the (now dead) thread beneath it.
              context.go('/dashboard/messages');
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _addSavedReply(Partner partner) {
    final trigger = TextEditingController();
    final reply = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Saved Reply for ${partner.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: reply,
              autofocus: true,
              maxLines: 3,
              maxLength: maxMessageChars,
              decoration: const InputDecoration(
                labelText: 'Reply *',
                helperText: 'What they say.',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: trigger,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: 'Trigger',
                helperText:
                    'Optional. Auto-fires when your message contains this '
                    'text. Leave empty for manual-only.',
                counterText: '',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final text = reply.text.trim();
              if (text.isEmpty) return;
              Navigator.of(dialogContext).pop();
              ref
                  .read(autoRepliesProvider.notifier)
                  .save(
                    AutoReply()
                      ..partnerId = partner.id
                      ..trigger = trigger.text.trim().isEmpty
                          ? null
                          : trigger.text.trim()
                      ..reply = text,
                  );
              setState(() {});
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ).then((_) {
      trigger.dispose();
      reply.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final conversation = _conversation;
    final partner = _partner;
    if (conversation == null || partner == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This conversation is gone.')),
      );
    }

    final proxy = ref.watch(proxySettingsProvider);
    final types = ref.watch(relationshipTypesProvider);
    final defaultPrompt =
        partner.systemPrompt ??
        generateDefaultSystemPrompt(
          partner,
          relationshipName: relationshipTypeOf(types, partner).name,
        );
    final savedReplies = ref
        .watch(autoRepliesProvider)
        .where((r) => r.partnerId == partner.id)
        .toList();
    final tokenTotal = messagesFor(
      ref.watch(messagesProvider),
      conversation.id,
    ).fold<int>(0, (sum, m) => sum + (m.aiTokensUsed ?? 0));

    return Scaffold(
      appBar: AppBar(title: const Text('Conversation Settings')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 20,
              ),
              children: [
                TextField(
                  controller: _title,
                  maxLength: 60,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    counterText: '',
                  ),
                  onSubmitted: (v) =>
                      _saveConversation((c) => c.title = v.trim()),
                  onTapOutside: (_) =>
                      _saveConversation((c) => c.title = _title.text.trim()),
                ),
                const SizedBox(height: 20),
                Text(
                  'Mode',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: colors.text,
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: Text('\u{270D}\u{FE0F} Manual'),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text('\u{1F916} AI'),
                    ),
                  ],
                  selected: {conversation.isAiMode},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) =>
                      _setMode(selection.first),
                ),
                const SizedBox(height: 6),
                Text(
                  conversation.isAiMode
                      ? 'Replies come from your own API key. Keys stay in '
                            'Tera\u{2019}s local database on this device — Tera has '
                            'no servers.'
                      : 'You write both sides. A structured roleplay journal.',
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
                if (conversation.isAiMode) ...[
                  const SizedBox(height: 20),
                  Divider(color: colors.border),
                  const SizedBox(height: 12),
                  Text(
                    'AI Settings',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<AiProvider>(
                    initialValue: _provider,
                    decoration: const InputDecoration(labelText: 'Provider'),
                    // AiProvider.values is declared A→Z.
                    items: [
                      for (final p in AiProvider.values)
                        DropdownMenuItem(value: p, child: Text(p.label)),
                    ],
                    onChanged: (p) {
                      if (p != null) _switchProvider(p);
                    },
                  ),
                  if (proxy.isUsable) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(Icons.lan_outlined, size: 14, color: colors.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Requests go through ${proxy.authority}. Change it '
                            'in Settings \u{2192} Network.',
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: _baseUrl,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: _provider.requiresBaseUrl
                          ? 'Server URL'
                          : 'Endpoint (optional)',
                      helperText: _provider.baseUrlHelperText,
                      helperMaxLines: 3,
                    ),
                    onTapOutside: (_) => _saveCredential(),
                    onSubmitted: (_) => _saveCredential(),
                  ),
                  if (_provider.alternateEndpoints.length > 1) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final entry
                            in _provider.alternateEndpoints.entries)
                          ActionChip(
                            label: Text(
                              entry.key,
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textMuted,
                              ),
                            ),
                            onPressed: () {
                              setState(() => _baseUrl.text = entry.value);
                              _saveCredential();
                            },
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: _apiKey,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: _provider.requiresKey
                          ? 'API Key'
                          : 'API Key (optional)',
                      helperText:
                          'Stored only on this device. Sent only to '
                          '${_provider.label}.',
                      suffixIcon: IconButton(
                        tooltip: 'Delete key',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () {
                          ref
                              .read(aiCredentialsProvider.notifier)
                              .delete(_provider);
                          _apiKey.clear();
                          showTeraToast(
                            context,
                            'Key deleted. This conversation behaves as '
                            'Manual until a new key is added.',
                          );
                        },
                      ),
                    ),
                    onTapOutside: (_) => _saveCredential(),
                    onSubmitted: (_) => _saveCredential(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _model,
                    decoration: InputDecoration(
                      labelText: 'Model',
                      helperText: _provider.modelHelperText,
                    ),
                    onTapOutside: (_) => _saveConversation(
                      (c) => c.aiModel = _model.text.trim().isEmpty
                          ? null
                          : _model.text.trim(),
                    ),
                  ),
                  if (_provider.suggestedModels.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final m in _provider.suggestedModels)
                          ActionChip(
                            label: Text(
                              m,
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textMuted,
                              ),
                            ),
                            onPressed: () {
                              _model.text = m;
                              _saveConversation((c) => c.aiModel = m);
                            },
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _testing ? null : _testConnection,
                    icon: _testing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_tethering),
                    label: const Text('Test Connection'),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'System Prompt',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: Text('Partner default'),
                      ),
                      ButtonSegment(value: true, label: Text('Custom')),
                    ],
                    selected: {_useCustomPrompt},
                    showSelectedIcon: false,
                    onSelectionChanged: (selection) {
                      setState(() => _useCustomPrompt = selection.first);
                      _saveConversation(
                        (c) => c.systemPrompt = selection.first
                            ? (_customPrompt.text.trim().isEmpty
                                  ? defaultPrompt
                                  : _customPrompt.text.trim())
                            : null,
                      );
                      if (selection.first && _customPrompt.text.isEmpty) {
                        _customPrompt.text = defaultPrompt;
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  if (_useCustomPrompt)
                    TextField(
                      controller: _customPrompt,
                      maxLines: 8,
                      minLines: 4,
                      maxLength: maxSystemPromptChars,
                      decoration: const InputDecoration(
                        alignLabelWithHint: true,
                        labelText: 'Custom prompt (this conversation only)',
                      ),
                      onTapOutside: (_) => _saveConversation(
                        (c) => c.systemPrompt = _customPrompt.text.trim(),
                      ),
                    )
                  else
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.border),
                      ),
                      child: Text(
                        defaultPrompt,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  Text(
                    'Temperature — '
                    '${conversation.temperature.toStringAsFixed(1)}',
                    style: TextStyle(fontSize: 14, color: colors.text),
                  ),
                  Slider(
                    value: conversation.temperature,
                    min: 0,
                    max: 1,
                    divisions: 10,
                    label: conversation.temperature.toStringAsFixed(1),
                    onChanged: (v) =>
                        _saveConversation((c) => c.temperature = v),
                  ),
                  Text(
                    'Creativity vs consistency.',
                    style: TextStyle(fontSize: 12, color: colors.textMuted),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _maxTokens,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Max Response Length (tokens)',
                    ),
                    onTapOutside: (_) => _saveConversation(
                      (c) => c.maxResponseTokens =
                          int.tryParse(_maxTokens.text) ?? 300,
                    ),
                  ),
                  if (tokenTotal > 0) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Tokens used in this conversation: $tokenTotal',
                      style: TextStyle(fontSize: 12, color: colors.textMuted),
                    ),
                  ],
                ],
                const SizedBox(height: 20),
                Divider(color: colors.border),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Saved Replies — ${partner.name}',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: colors.text,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Add saved reply',
                      icon: const Icon(Icons.add),
                      onPressed: () => _addSavedReply(partner),
                    ),
                  ],
                ),
                Text(
                  'Fire automatically when your message contains the '
                  'trigger, or insert them by hand from the thread.',
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
                const SizedBox(height: 8),
                if (savedReplies.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'None yet.',
                      style: TextStyle(
                        fontSize: 13,
                        fontStyle: FontStyle.italic,
                        color: colors.textMuted,
                      ),
                    ),
                  )
                else
                  for (final reply in savedReplies)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text(reply.reply, maxLines: 2),
                        subtitle: reply.trigger == null
                            ? const Text('Manual only')
                            : Text('Trigger: "${reply.trigger}"'),
                        leading: Switch(
                          value: reply.isEnabled,
                          onChanged: (_) => ref
                              .read(autoRepliesProvider.notifier)
                              .toggleEnabled(reply),
                        ),
                        trailing: IconButton(
                          tooltip: 'Delete',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => ref
                              .read(autoRepliesProvider.notifier)
                              .delete(reply.id),
                        ),
                      ),
                    ),
                const SizedBox(height: 20),
                Divider(color: colors.border),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _exportConversation,
                  icon: const Icon(Icons.copy_all_outlined),
                  label: const Text('Export Conversation'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _deleteConversation,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Color.lerp(colors.error, colors.text, 0.3),
                  ),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete Conversation'),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
