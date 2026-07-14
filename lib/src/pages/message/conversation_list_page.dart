import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../message_providers.dart';
import '../../models/conversation.dart';
import '../../models/partner.dart';
import '../../partner_providers.dart';
import '../../providers.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';

/// "2 hours ago", "Yesterday", "12 Mar" — conversation card timestamps.
String formatRelativeTime(DateTime time, DateTime now) {
  final diff = now.difference(time);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inHours < 1) {
    return '${diff.inMinutes} minute${diff.inMinutes == 1 ? '' : 's'} ago';
  }
  if (diff.inHours < 24 && time.day == now.day) {
    return '${diff.inHours} hour${diff.inHours == 1 ? '' : 's'} ago';
  }
  final yesterday = now.subtract(const Duration(days: 1));
  if (time.year == yesterday.year &&
      time.month == yesterday.month &&
      time.day == yesterday.day) {
    return 'Yesterday';
  }
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${time.day} ${months[time.month - 1]}'
      '${time.year == now.year ? '' : ' ${time.year}'}';
}

/// Conversations — the Messages tab (`/dashboard/messages`, all partners,
/// grouped) or one partner's list (`/partner/:id/messages`).
class ConversationListPage extends ConsumerWidget {
  const ConversationListPage({super.key, this.partnerId});

  final int? partnerId;

  void _startConversation(
    BuildContext context,
    WidgetRef ref,
    Partner partner,
  ) {
    final profile = ref.read(profileProvider);
    final conversation = Conversation()
      ..userUuid = profile?.uuid ?? ''
      ..partnerId = partner.id;
    final id = ref.read(conversationsProvider.notifier).save(conversation);
    context.push('/conversation/$id');
  }

  void _pickPartner(BuildContext context, WidgetRef ref) {
    final partners = ref.read(partnersProvider);
    if (partners.isEmpty) {
      showTeraToast(context, 'Add a partner first — they answer the phone.');
      return;
    }
    if (partners.length == 1) {
      _startConversation(context, ref, partners.first);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).extension<TeraColors>()!;
        return Container(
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
                  'Who is this conversation with?',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: colors.text,
                  ),
                ),
              ),
              for (final partner in partners)
                ListTile(
                  leading: PartnerAvatar(partner: partner, size: 40, radius: 10),
                  title: Text(partnerListLabel(partner)),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _startConversation(context, ref, partner);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  void _showContextMenu(
    BuildContext context,
    WidgetRef ref,
    Conversation conversation,
  ) {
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
              leading: Icon(
                conversation.isPinned
                    ? Icons.push_pin
                    : Icons.push_pin_outlined,
              ),
              title: Text(conversation.isPinned ? 'Unpin' : 'Pin'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                ref
                    .read(conversationsProvider.notifier)
                    .togglePinned(conversation);
              },
            ),
            ListTile(
              leading: const Icon(Icons.settings_outlined),
              title: const Text('Settings'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                context.push('/conversation/${conversation.id}/settings');
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: colors.error),
              title: const Text('Delete'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                showDialog<void>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    content: Text(
                      'Delete "${conversation.title.isEmpty ? 'this conversation' : conversation.title}" '
                      'and all of its messages? This cannot be undone.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.of(dialogContext).pop();
                          ref
                              .read(conversationsProvider.notifier)
                              .delete(conversation);
                        },
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final partners = ref.watch(partnersProvider);
    final allConversations = ref.watch(conversationsProvider);
    final messages = ref.watch(messagesProvider);

    final partner = partnerId == null
        ? null
        : partners.where((p) => p.id == partnerId).firstOrNull;
    final conversations = sortedConversations(
      partnerId == null
          ? allConversations
          : allConversations.where((c) => c.partnerId == partnerId).toList(),
    );

    final body = conversations.isEmpty
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('\u{1F4AC}', style: TextStyle(fontSize: 40)),
                const SizedBox(height: 12),
                Text(
                  'No conversations yet. Tap + to start one.',
                  style: TextStyle(fontSize: 14, color: colors.textMuted),
                ),
              ],
            ),
          )
        : ListView.separated(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 96),
            itemCount: conversations.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final conversation = conversations[index];
              final withPartner = partners
                  .where((p) => p.id == conversation.partnerId)
                  .firstOrNull;
              return _ConversationCard(
                conversation: conversation,
                partner: withPartner,
                showPartner: partnerId == null,
                messages: messagesFor(messages, conversation.id),
                onTap: () =>
                    context.push('/conversation/${conversation.id}'),
                onLongPress: () =>
                    _showContextMenu(context, ref, conversation),
              );
            },
          );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (partnerId == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: Text(
              'Messages',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: colors.text,
              ),
            ),
          ),
        Expanded(child: body),
      ],
    );

    // Inside the shell (Messages tab) vs. pushed per-partner page.
    if (partnerId == null) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: content,
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'messages-new-fab',
          onPressed: () => _pickPartner(context, ref),
          backgroundColor: colors.primaryContainer,
          foregroundColor: colors.text,
          icon: const Icon(Icons.add),
          label: const Text('New'),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          partner == null
              ? 'Messages'
              : 'Messages with ${partner.name}',
        ),
      ),
      body: content,
      floatingActionButton: partner == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _startConversation(context, ref, partner),
              backgroundColor: colors.primaryContainer,
              foregroundColor: colors.text,
              icon: const Icon(Icons.add),
              label: const Text('New'),
            ),
    );
  }
}

/// "Name (Variant)" for pickers.
String partnerListLabel(Partner partner) => partner.variantName != null
    ? '${partner.name} (${partner.variantName})'
    : partner.name;

class _ConversationCard extends StatelessWidget {
  const _ConversationCard({
    required this.conversation,
    required this.partner,
    required this.showPartner,
    required this.messages,
    required this.onTap,
    required this.onLongPress,
  });

  final Conversation conversation;
  final Partner? partner;
  final bool showPartner;
  final List<Message> messages;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final lastTwo = messages.length <= 2
        ? messages
        : messages.sublist(messages.length - 2);
    final unread = conversation.lastReadAt == null
        ? messages
              .where((m) => m.sender == MessageSender.partner)
              .length
        : messages
              .where(
                (m) =>
                    m.sender == MessageSender.partner &&
                    m.sentAt.isAfter(conversation.lastReadAt!),
              )
              .length;

    String senderPrefix(Message m) => switch (m.sender) {
      MessageSender.user => 'You: ',
      MessageSender.partner => '${partner?.name ?? 'Them'}: ',
      MessageSender.system => '\u{2014} ',
    };

    return Card(
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (conversation.isPinned) ...[
                    Icon(Icons.push_pin, size: 14, color: colors.accent),
                    const SizedBox(width: 4),
                  ],
                  Expanded(
                    child: Text(
                      conversation.title.isEmpty
                          ? 'New conversation'
                          : conversation.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: colors.text,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      conversation.isAiMode
                          ? '\u{1F916} AI'
                                '${conversation.aiModel == null ? '' : ' (${conversation.aiModel})'}'
                          : '\u{270D}\u{FE0F} Manual',
                      style: TextStyle(fontSize: 11, color: colors.text),
                    ),
                  ),
                  if (unread > 0) ...[
                    const SizedBox(width: 6),
                    Badge(label: Text('$unread')),
                  ],
                ],
              ),
              if (showPartner && partner != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      PartnerAvatar(partner: partner!, size: 18, radius: 5),
                      const SizedBox(width: 6),
                      Text(
                        partnerListLabel(partner!),
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              if (lastTwo.isNotEmpty) ...[
                const SizedBox(height: 8),
                for (final m in lastTwo)
                  Text(
                    '${senderPrefix(m)}"${m.content}"',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: colors.textMuted),
                  ),
              ],
              const SizedBox(height: 8),
              Text(
                '${formatRelativeTime(conversation.updatedAt, DateTime.now())}'
                ' • ${messages.length} '
                'message${messages.length == 1 ? '' : 's'}',
                style: TextStyle(fontSize: 12, color: colors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
