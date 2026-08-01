import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tera/main.dart';
import 'package:tera/src/alarm_providers.dart';
import 'package:tera/src/data/alarm_store.dart';
import 'package:tera/src/data/gallery_store.dart';
import 'package:tera/src/data/lore_store.dart';
import 'package:tera/src/data/message_store.dart';
import 'package:tera/src/data/partner_store.dart';
import 'package:tera/src/data/profile_store.dart';
import 'package:tera/src/data/proxy_store.dart';
import 'package:tera/src/data/relationship_type_store.dart';
import 'package:tera/src/data/world_store.dart';
import 'package:tera/src/data/ai_credential_store.dart';
import 'package:tera/src/lore_providers.dart';
import 'package:tera/src/message_providers.dart';
import 'package:tera/src/app_info.dart';
import 'package:tera/src/models/user_profile.dart';
import 'package:tera/src/pages/onboarding/you_page.dart';
import 'package:tera/src/partner_providers.dart';
import 'package:tera/src/providers.dart';
import 'package:tera/src/proxy_providers.dart';
import 'package:tera/src/world_providers.dart';

Widget buildApp(
  ProfileStore store, [
  PartnerStore? partnerStore,
  GalleryStore? galleryStore,
  LoreStore? loreStore,
  WorldStore? worldStore,
  GalleryFolderStore? galleryFolderStore,
  ProxyStore? proxyStore,
]) {
  return ProviderScope(
    overrides: [
      profileStoreProvider.overrideWithValue(store),
      partnerStoreProvider.overrideWithValue(
        partnerStore ?? InMemoryPartnerStore(),
      ),
      galleryStoreProvider.overrideWithValue(
        galleryStore ?? InMemoryGalleryStore(),
      ),
      loreStoreProvider.overrideWithValue(loreStore ?? InMemoryLoreStore()),
      worldStoreProvider.overrideWithValue(worldStore ?? InMemoryWorldStore()),
      alarmStoreProvider.overrideWithValue(InMemoryAlarmStore()),
      alarmLogStoreProvider.overrideWithValue(InMemoryAlarmLogStore()),
      relationshipTypeStoreProvider.overrideWithValue(
        InMemoryRelationshipTypeStore(),
      ),
      conversationStoreProvider.overrideWithValue(InMemoryConversationStore()),
      messageStoreProvider.overrideWithValue(InMemoryMessageStore()),
      autoReplyStoreProvider.overrideWithValue(InMemoryAutoReplyStore()),
      aiCredentialStoreProvider.overrideWithValue(InMemoryAiCredentialStore()),
      galleryFolderStoreProvider.overrideWithValue(
        galleryFolderStore ?? InMemoryGalleryFolderStore(),
      ),
      proxyStoreProvider.overrideWithValue(
        proxyStore ?? InMemoryProxyStore(),
      ),
    ],
    child: const TeraApp(),
  );
}

UserProfile completedProfile() {
  return UserProfile()
    ..uuid = 'test-uuid'
    ..username = 'test_user'
    ..appTheme = AppTheme.roseQuartz
    ..sharingMode = SharingMode.partial
    ..onboardingComplete = true
    // A returning user who has already dismissed this version's what's-new
    // popup — keeps it from covering the dashboard during widget tests.
    ..seenReleaseNotes = kReleaseNotesVersion;
}

void main() {
  group('username validation', () {
    test('accepts letters, numbers, spaces, hyphens, underscores', () {
      expect(isValidUsername('test_user'), isTrue);
      expect(isValidUsername('a b-c_13'), isTrue);
      expect(isValidUsername('ab'), isTrue);
    });

    test('rejects too short, too long, and invalid characters', () {
      expect(isValidUsername('a'), isFalse);
      expect(isValidUsername('a' * 31), isFalse);
      expect(isValidUsername('name!'), isFalse);
      expect(isValidUsername(''), isFalse);
    });
  });

  group('onboarding flow (single page)', () {
    testWidgets('new user is routed to You and Finish is gated', (
      tester,
    ) async {
      await tester.pumpWidget(buildApp(InMemoryProfileStore()));
      await tester.pumpAndSettle();

      expect(find.text('Tell us about you'), findsOneWidget);

      // The single onboarding page is taller now — bring Finish into view.
      final finishButton = find.widgetWithText(FilledButton, 'Finish');
      await tester.scrollUntilVisible(
        finishButton,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.widget<FilledButton>(finishButton).onPressed, isNull);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Username *'),
        'test_user',
      );
      await tester.pump();
      expect(tester.widget<FilledButton>(finishButton).onPressed, isNotNull);
    });

    testWidgets('Finish writes the profile and lands on the dashboard', (
      tester,
    ) async {
      final store = InMemoryProfileStore();
      await tester.pumpWidget(buildApp(store));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Username *'),
        'test_user',
      );
      await tester.pump();

      final finishButton = find.widgetWithText(FilledButton, 'Finish');
      await tester.scrollUntilVisible(
        finishButton,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(finishButton);
      await tester.pumpAndSettle();

      expect(find.text('Your constellation is empty.'), findsOneWidget);

      final saved = store.load();
      expect(saved, isNotNull);
      expect(saved!.username, 'test_user');
      expect(saved.onboardingComplete, isTrue);
      expect(saved.appTheme, AppTheme.sapphireMist);
      expect(saved.sharingMode, SharingMode.partial);
      expect(saved.uuid, isNotEmpty);
    });
  });

  group('router guard', () {
    testWidgets('returning user with a complete profile lands on dashboard', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildApp(InMemoryProfileStore(completedProfile())),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your constellation is empty.'), findsOneWidget);
      expect(find.text('Tell us about you'), findsNothing);
    });
  });

  group('release notes popup', () {
    testWidgets('shows once for an upgrading user, then persists as seen', (
      tester,
    ) async {
      // An existing user from before this version — seenReleaseNotes defaults
      // to '' (as the additive migration leaves it).
      final store = InMemoryProfileStore(completedProfile()..seenReleaseNotes = '');
      await tester.pumpWidget(buildApp(store));
      await tester.pumpAndSettle();

      expect(find.text(kReleaseNotesTitle), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Got it'));
      await tester.pumpAndSettle();

      expect(find.text(kReleaseNotesTitle), findsNothing);
      expect(store.load()!.seenReleaseNotes, kReleaseNotesVersion);
    });

    testWidgets('does not show for a user who already saw it', (tester) async {
      await tester.pumpWidget(
        buildApp(InMemoryProfileStore(completedProfile())),
      );
      await tester.pumpAndSettle();

      expect(find.text(kReleaseNotesTitle), findsNothing);
    });
  });

  group('settings', () {
    testWidgets('notifications can be toggled on and off and persist', (
      tester,
    ) async {
      final store = InMemoryProfileStore(completedProfile());
      await tester.pumpWidget(buildApp(store));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();

      final toggle = find.widgetWithText(SwitchListTile, 'Wake-up messages');
      await tester.scrollUntilVisible(
        toggle,
        100,
        scrollable: find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(store.load()!.notificationsEnabled, isFalse);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(store.load()!.notificationsEnabled, isTrue);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(store.load()!.notificationsEnabled, isFalse);
    });
  });
}
