import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../message_providers.dart';
import '../../models/conversation.dart';
import '../../models/partner.dart';
import '../../partner_providers.dart';
import '../../services/ai_service.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';

/// Active conversation — `/conversation/:id`.
///
/// Manual mode: the user writes both sides (a structured roleplay journal),
/// with saved replies that can fire automatically when a user message
/// matches their trigger. AI mode: the partner answers through the user's
/// own API key.
class ConversationThreadPage extends ConsumerStatefulWidget {
  const ConversationThreadPage({super.key, required this.conversationId});

  final int conversationId;

  @override
  ConsumerState<ConversationThreadPage> createState() =>
      _ConversationThreadPageState();
}

class _ConversationThreadPageState
    extends ConsumerState<ConversationThreadPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  /// Manual mode: which side the next Send speaks for.
  MessageSender _sendAs = MessageSender.user;

  bool _generating = false;
  String? _aiError;
  Timer? _autoReplyTimer;

  Conversation? get _conversation => ref
      .read(conversationsProvider)
      .where((c) => c.id == widget.conversationId)
      .firstOrNull;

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
    // Opening the thread clears its unread count.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _conversation;
      if (c != null) {
        ref.read(conversationsProvider.notifier).markRead(c);
      }
    });
  }

  @override
  void dispose() {
    _autoReplyTimer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Message _append(MessageSender sender, String content, {int? tokens}) {
    final message = Message()
      ..conversationId = widget.conversationId
      ..sender = sender
      ..content = content
      ..aiTokensUsed = tokens;
    ref.read(messagesProvider.notifier).save(message);
    if (sender == MessageSender.partner) {
      final c = _conversation;
      if (c != null) ref.read(conversationsProvider.notifier).markRead(c);
    }
    _scrollToBottom();
    return message;
  }

  // ── Manual mode ──

  void _sendManual() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    final sender = _sendAs;
    _append(sender, text);
    _input.clear();
    if (sender == MessageSender.user) _queueAutoReply(text);
  }

  /// Saved reply auto-trigger: a user message containing a saved trigger
  /// makes the partner answer on their own after a beat.
  void _queueAutoReply(String userMessage) {
    final partner = _partner;
    final conversation = _conversation;
    if (partner == null || conversation == null || conversation.isAiMode) {
      return;
    }
    final replies = ref
        .read(autoRepliesProvider.notifier)
        .forPartner(partner.id);
    final match = matchAutoReply(replies, userMessage);
    if (match == null) return;
    _autoReplyTimer?.cancel();
    _autoReplyTimer = Timer(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      _append(MessageSender.partner, match.reply);
    });
  }

  /// Quick replies: insert a saved reply as the partner by hand — for when
  /// the user tires of typing both sides.
  void _openQuickReplies() {
    final partner = _partner;
    if (partner == null) return;
    final replies = ref
        .read(autoRepliesProvider.notifier)
        .forPartner(partner.id);
    if (replies.isEmpty) {
      showTeraToast(
        context,
        'No saved replies for ${partner.name} yet. Add them in '
        'conversation settings.',
      );
      return;
    }
    final colors = Theme.of(context).extension<TeraColors>()!;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => Container(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
              child: Text(
                'Send as ${partner.name}',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: colors.text,
                ),
              ),
            ),
            for (final reply in replies)
              ListTile(
                title: Text(reply.reply, maxLines: 2),
                subtitle: reply.trigger == null || reply.trigger!.isEmpty
                    ? null
                    : Text(
                        'auto: "${reply.trigger}"',
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textMuted,
                        ),
                      ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _append(MessageSender.partner, reply.reply);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _addSystemMessage() {
    final controller = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('System Message'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          maxLength: maxMessageChars,
          decoration: const InputDecoration(
            helperText: 'Scene break, OOC note, or narration.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              Navigator.of(dialogContext).pop();
              if (text.isNotEmpty) _append(MessageSender.system, text);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    ).then((_) => controller.dispose());
  }

  // ── AI mode ──

  Future<void> _sendAi({bool sendTyped = true}) async {
    final conversation = _conversation;
    final partner = _partner;
    if (conversation == null || partner == null || _generating) return;

    final provider = AiProvider.values
        .where((p) => p.name == conversation.aiProvider)
        .firstOrNull;
    final model = conversation.aiModel;
    if (provider == null || (model == null && provider != AiProvider.llamaCpp)) {
      showTeraToast(
        context,
        'AI mode is not set up yet — open settings to pick a provider.',
      );
      context.push('/conversation/${conversation.id}/settings');
      return;
    }
    final credential = ref.read(aiCredentialsProvider)[provider];
    if (provider.requiresKey &&
        (credential == null || credential.apiKey.isEmpty)) {
      showTeraToast(context, 'The gate is locked. Add your API key first.');
      context.push('/conversation/${conversation.id}/settings');
      return;
    }

    final text = _input.text.trim();
    if (sendTyped && text.isNotEmpty) {
      _append(MessageSender.user, text);
      _input.clear();
    }

    final types = ref.read(relationshipTypesProvider);
    final systemPrompt =
        conversation.systemPrompt ??
        partner.systemPrompt ??
        generateDefaultSystemPrompt(
          partner,
          relationshipName: relationshipTypeOf(types, partner).name,
        );
    final history = messagesFor(
      ref.read(messagesProvider),
      conversation.id,
    );

    setState(() {
      _generating = true;
      _aiError = null;
    });
    try {
      final reply = await ref
          .read(aiServiceProvider)
          .generateReply(
            provider: provider,
            model: model ?? '',
            apiKey: credential?.apiKey ?? '',
            baseUrl: credential?.baseUrl,
            systemPrompt: systemPrompt,
            history: history,
            temperature: conversation.temperature,
            maxTokens: conversation.maxResponseTokens,
          );
      if (!mounted) return;
      _append(MessageSender.partner, reply.content, tokens: reply.tokensUsed);
    } on AiServiceException catch (e) {
      if (!mounted) return;
      // Surface the provider's own error text under the themed line — a 400
      // otherwise hides exactly why (bad model id, unsupported temperature…).
      final detail = e.detail?.trim();
      setState(
        () => _aiError = detail == null || detail.isEmpty
            ? e.message
            : '${e.message}\n$detail',
      );
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  // ── UI ──

  void _showMessageMenu(Message message) {
    HapticFeedback.mediumImpact();
    final colors = Theme.of(context).extension<TeraColors>()!;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => Container(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy_outlined),
              title: const Text('Copy'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                Clipboard.setData(ClipboardData(text: message.content));
                showTeraToast(context, 'Copied.', success: true);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: colors.error),
              title: const Text('Delete message'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                ref.read(messagesProvider.notifier).delete(message.id);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final conversation = ref
        .watch(conversationsProvider)
        .where((c) => c.id == widget.conversationId)
        .firstOrNull;
    final partner = conversation == null
        ? null
        : ref
              .watch(partnersProvider)
              .where((p) => p.id == conversation.partnerId)
              .firstOrNull;

    if (conversation == null || partner == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This conversation is gone.')),
      );
    }

    final messages = messagesFor(
      ref.watch(messagesProvider),
      conversation.id,
    );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              conversation.title.isEmpty
                  ? partner.name
                  : '${partner.name} — ${conversation.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 17),
            ),
            Row(
              children: [
                RelationshipBadge(partner: partner, fontSize: 10),
                const SizedBox(width: 6),
                Text(
                  conversation.isAiMode
                      ? '\u{1F916} AI'
                            '${conversation.aiModel == null ? '' : ' (${conversation.aiModel})'}'
                      : '\u{270D}\u{FE0F} Manual',
                  style: TextStyle(fontSize: 11, color: colors.textMuted),
                ),
              ],
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (value) {
              switch (value) {
                case 'system':
                  _addSystemMessage();
                case 'quick':
                  _openQuickReplies();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'system',
                child: Text('Add System Message'),
              ),
              PopupMenuItem(value: 'quick', child: Text('Saved Replies')),
            ],
          ),
          IconButton(
            tooltip: 'Conversation settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () =>
                context.push('/conversation/${conversation.id}/settings'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: messages.isEmpty
                  ? Center(
                      child: Text(
                        conversation.isAiMode
                            ? 'Say something — ${partner.name} is listening.'
                            : 'Write both sides. This is your journal.',
                        style: TextStyle(
                          fontSize: 14,
                          fontStyle: FontStyle.italic,
                          color: colors.textMuted,
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      itemCount: messages.length,
                      itemBuilder: (context, index) => _MessageBubble(
                        message: messages[index],
                        partner: partner,
                        onLongPress: () => _showMessageMenu(messages[index]),
                      ),
                    ),
            ),
            if (_generating) _TypingIndicator(partner: partner),
            if (_aiError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _aiError!,
                        style: TextStyle(
                          fontSize: 13,
                          color: Color.lerp(colors.error, colors.text, 0.3),
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _sendAi(sendTyped: false),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            _inputArea(conversation, partner, colors),
          ],
        ),
      ),
    );
  }

  Widget _inputArea(
    Conversation conversation,
    Partner partner,
    TeraColors colors,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!conversation.isAiMode)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: SegmentedButton<MessageSender>(
                      segments: [
                        const ButtonSegment(
                          value: MessageSender.user,
                          label: Text('You'),
                        ),
                        ButtonSegment(
                          value: MessageSender.partner,
                          label: Text(
                            partner.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      selected: {_sendAs},
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                      onSelectionChanged: (selection) =>
                          setState(() => _sendAs = selection.first),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Saved replies',
                    icon: Icon(Icons.bolt_outlined, color: colors.textMuted),
                    onPressed: _openQuickReplies,
                  ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              PartnerAvatar(partner: partner, size: 32, radius: 8),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: maxMessageChars,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(
                    hintText: conversation.isAiMode
                        ? 'Type a message\u{2026}'
                        : _sendAs == MessageSender.user
                        ? 'Type as you\u{2026}'
                        : 'Type as ${partner.name}\u{2026}',
                    counterText: '',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'Send',
                icon: const Icon(Icons.arrow_upward),
                style: IconButton.styleFrom(
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.text,
                ),
                onPressed: conversation.isAiMode
                    ? (_generating ? null : () => _sendAi())
                    : _sendManual,
              ),
              if (conversation.isAiMode) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'AI Reply',
                  icon: const Text(
                    '\u{1F3B2}',
                    style: TextStyle(fontSize: 20),
                  ),
                  onPressed: _generating
                      ? null
                      : () => _sendAi(sendTyped: true),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Spec § Message Bubble Specs.
class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.partner,
    required this.onLongPress,
  });

  final Message message;
  final Partner partner;
  final VoidCallback onLongPress;

  String _time(BuildContext context) =>
      TimeOfDay.fromDateTime(message.sentAt).format(context);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final width = MediaQuery.sizeOf(context).width;

    if (message.sender == MessageSender.system) {
      return Center(
        child: GestureDetector(
          onLongPress: onLongPress,
          child: Container(
            constraints: BoxConstraints(maxWidth: width * 0.9),
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colors.background,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              children: [
                Text(
                  message.content,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                    color: colors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _time(context),
                  style: TextStyle(fontSize: 10, color: colors.textMuted),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final isUser = message.sender == MessageSender.user;
    final bubble = GestureDetector(
      onLongPress: onLongPress,
      child: Container(
        constraints: BoxConstraints(maxWidth: width * 0.75),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isUser ? colors.surfaceVariant : colors.primaryContainer,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isUser ? 16 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 16),
          ),
        ),
        child: Column(
          crossAxisAlignment: isUser
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Text(
              message.content,
              style: TextStyle(fontSize: 14.5, height: 1.4, color: colors.text),
            ),
            const SizedBox(height: 4),
            Text(
              '${_time(context)}'
              '${message.aiTokensUsed == null ? '' : ' • ${message.aiTokensUsed} tok'}',
              style: TextStyle(fontSize: 10, color: colors.textMuted),
            ),
          ],
        ),
      ),
    );

    if (isUser) {
      return Align(alignment: Alignment.centerRight, child: bubble);
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6, right: 6),
            child: PartnerAvatar(partner: partner, size: 32, radius: 8),
          ),
          Flexible(child: bubble),
        ],
      ),
    );
  }
}

/// Three pulsing dots in the partner's corner while the AI writes.
class _TypingIndicator extends StatefulWidget {
  const _TypingIndicator({required this.partner});

  final Partner partner;

  @override
  State<_TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<_TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          PartnerAvatar(partner: widget.partner, size: 24, radius: 6),
          const SizedBox(width: 8),
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => Row(
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Opacity(
                      opacity: 0.3 + 0.7 * _pulse(_controller.value, i / 3),
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: colors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 0→1 pulse, phase-shifted per dot.
  double _pulse(double t, double offset) =>
      0.5 + 0.5 * math.sin((t + offset) * 2 * math.pi);
}
