import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tera/src/data/message_store.dart';
import 'package:tera/src/data/partner_store.dart';
import 'package:tera/src/data/profile_store.dart';
import 'package:tera/src/message_providers.dart';
import 'package:tera/src/models/conversation.dart';
import 'package:tera/src/models/partner.dart';
import 'package:tera/src/partner_providers.dart';
import 'package:tera/src/providers.dart';
import 'package:tera/src/services/ai_service.dart';

import 'onboarding_test.dart' show completedProfile;
import 'partner_test.dart' show makePartner;

AutoReply reply(int partnerId, String? trigger, String text) => AutoReply()
  ..partnerId = partnerId
  ..trigger = trigger
  ..reply = text;

void main() {
  group('matchAutoReply', () {
    final replies = [
      reply(1, 'good morning', 'Rise, beloved.'),
      reply(1, 'morning', 'Mm. Five more minutes.'),
      reply(1, null, 'A manual-only quick reply.'),
      reply(1, 'tired', 'Then rest. I will keep watch.')..isEnabled = false,
    ];

    test('case-insensitive substring match', () {
      expect(
        matchAutoReply(replies, 'GOOD MORNING, love')?.reply,
        'Rise, beloved.',
      );
    });

    test('longest (most specific) trigger wins', () {
      // Both "morning" and "good morning" match; the longer one is chosen.
      expect(
        matchAutoReply(replies, 'good morning')?.reply,
        'Rise, beloved.',
      );
      expect(
        matchAutoReply(replies, 'morning!')?.reply,
        'Mm. Five more minutes.',
      );
    });

    test('disabled and trigger-less replies never auto-fire', () {
      expect(matchAutoReply(replies, 'so tired today'), isNull);
      expect(matchAutoReply(replies, 'quick'), isNull);
    });

    test('no match returns null', () {
      expect(matchAutoReply(replies, 'the demons are gone'), isNull);
    });
  });

  group('titleFromFirstMessage', () {
    test('takes the first line, capped at 40 chars', () {
      expect(titleFromFirstMessage('Did you sleep well?\nSecond line'),
          'Did you sleep well?');
      final long = 'A' * 60;
      expect(titleFromFirstMessage(long).length, 41); // 40 + ellipsis
      expect(titleFromFirstMessage('   '), 'New conversation');
    });
  });

  group('generateDefaultSystemPrompt', () {
    test('includes identity, relationship, and label', () {
      final partner = makePartner('Uriel')
        ..race = 'Archangel'
        ..pronouns = 'she/her'
        ..relationshipLabel = 'Wife';
      final prompt = generateDefaultSystemPrompt(
        partner,
        relationshipName: 'Monogamy',
      );
      expect(prompt, contains('You are Uriel, a Archangel.'));
      expect(prompt, contains('Your pronouns are she/her.'));
      expect(prompt, contains('monogamy relationship'));
      expect(prompt, contains('They call you Wife.'));
      expect(prompt, contains('Respond as Uriel would.'));
    });
  });

  group('daysUntilAnniversary', () {
    test('wraps Dec → Jan and treats today as 0', () {
      final now = DateTime(2026, 7, 14);
      expect(daysUntilAnniversary(DateTime(2020, 7, 14), now), 0);
      expect(daysUntilAnniversary(DateTime(2020, 7, 15), now), 1);
      // Already passed this year → next year.
      expect(
        daysUntilAnniversary(DateTime(2020, 7, 13), now),
        DateTime(2027, 7, 13).difference(now).inDays,
      );
      expect(daysUntilAnniversary(null, now), isNull);
    });
  });

  group('conversations + messages providers', () {
    ProviderContainer makeContainer() {
      final container = ProviderContainer(
        overrides: [
          profileStoreProvider.overrideWithValue(
            InMemoryProfileStore(completedProfile()),
          ),
          partnerStoreProvider.overrideWithValue(InMemoryPartnerStore()),
          conversationStoreProvider.overrideWithValue(
            InMemoryConversationStore(),
          ),
          messageStoreProvider.overrideWithValue(InMemoryMessageStore()),
          autoReplyStoreProvider.overrideWithValue(InMemoryAutoReplyStore()),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('first message titles the conversation and bumps recency', () {
      final container = makeContainer();
      final partnerId = container
          .read(partnersProvider.notifier)
          .save(makePartner('Uriel'));
      final conversations = container.read(conversationsProvider.notifier);
      final id = conversations.save(
        Conversation()
          ..userUuid = 'test-uuid'
          ..partnerId = partnerId,
      );

      container.read(messagesProvider.notifier).save(
            Message()
              ..conversationId = id
              ..sender = MessageSender.user
              ..content = 'Did you sleep well?',
          );

      final saved = container
          .read(conversationsProvider)
          .firstWhere((c) => c.id == id);
      expect(saved.title, 'Did you sleep well?');
    });

    test('deleting a conversation removes its messages', () {
      final container = makeContainer();
      final partnerId = container
          .read(partnersProvider.notifier)
          .save(makePartner('Uriel'));
      final conversations = container.read(conversationsProvider.notifier);
      final id = conversations.save(
        Conversation()
          ..userUuid = 'test-uuid'
          ..partnerId = partnerId,
      );
      container.read(messagesProvider.notifier).save(
            Message()
              ..conversationId = id
              ..sender = MessageSender.user
              ..content = 'Hello',
          );

      conversations.delete(
        container.read(conversationsProvider).firstWhere((c) => c.id == id),
      );

      expect(container.read(conversationsProvider), isEmpty);
      expect(container.read(messagesProvider), isEmpty);
    });

    test('unread counts partner messages after lastReadAt', () {
      final conversation = Conversation()
        ..id = 1
        ..userUuid = 'u'
        ..partnerId = 1
        ..lastReadAt = DateTime(2026, 1, 1);
      final messages = [
        Message()
          ..id = 1
          ..conversationId = 1
          ..sender = MessageSender.partner
          ..content = 'old'
          ..sentAt = DateTime(2025, 12, 31),
        Message()
          ..id = 2
          ..conversationId = 1
          ..sender = MessageSender.partner
          ..content = 'new'
          ..sentAt = DateTime(2026, 1, 2),
        Message()
          ..id = 3
          ..conversationId = 1
          ..sender = MessageSender.user
          ..content = 'mine'
          ..sentAt = DateTime(2026, 1, 3),
      ];
      expect(unreadCount(conversation, messages), 1);
    });
  });

  group('AiProvider registry', () {
    test('providers are ordered A→Z', () {
      final labels = [for (final p in AiProvider.values) p.label];
      final sorted = [...labels]
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      expect(labels, sorted);
    });

    test('llama.cpp needs a URL but not a key', () {
      expect(AiProvider.llamaCpp.requiresKey, isFalse);
      expect(AiProvider.llamaCpp.requiresBaseUrl, isTrue);
      for (final p in AiProvider.values.where(
        (p) => p != AiProvider.llamaCpp,
      )) {
        expect(p.requiresKey, isTrue, reason: '${p.label} should need a key');
        expect(p.requiresBaseUrl, isFalse);
      }
    });
  });

  group('partner relationship fields', () {
    test('round-trip through the in-memory store', () {
      final store = InMemoryPartnerStore();
      final partner = makePartner('Uriel')
        ..relationshipTypeId = 6
        ..anniversary = DateTime(2024, 3, 15)
        ..relationshipLabel = 'My Star'
        ..systemPrompt = 'You are Uriel.';
      final id = store.save(partner);
      final loaded = store.loadAll().firstWhere((p) => p.id == id);
      expect(loaded.relationshipTypeId, 6);
      expect(loaded.anniversary, DateTime(2024, 3, 15));
      expect(loaded.relationshipLabel, 'My Star');
      expect(loaded.systemPrompt, 'You are Uriel.');
    });
  });
}
