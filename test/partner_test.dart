import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tera/src/data/partner_store.dart';
import 'package:tera/src/data/profile_store.dart';
import 'package:tera/src/models/partner.dart';
import 'package:tera/src/partner_providers.dart';
import 'package:tera/src/providers.dart';

import 'onboarding_test.dart' show buildApp, completedProfile;

Partner makePartner(
  String name, {
  bool isBase = false,
  int? baseId,
  String? variant,
  List<String> tags = const [],
}) {
  return Partner()
    ..userUuid = 'test-uuid'
    ..name = name
    ..isBasePartner = isBase
    ..basePartnerId = baseId?.toString()
    ..variantName = variant
    ..tags = tags;
}

void main() {
  group('searchPartners', () {
    final partners = [
      makePartner('Amaryllis', tags: ['judgment', 'sapphire']),
      makePartner('Briar', variant: 'Zombie AU', baseId: 1),
      makePartner('Caspian', tags: ['healer']),
    ];

    test('empty query returns everything', () {
      expect(searchPartners(partners, ''), hasLength(3));
    });

    test('fuzzy: substring and subsequence both match', () {
      expect(searchPartners(partners, 'amary').single.name, 'Amaryllis');
      // Subsequence with gaps: "zbau" → "Zombie AU".
      expect(searchPartners(partners, 'zbau').single.name, 'Briar');
    });

    test('fuzzy: searches tags and variant names', () {
      expect(searchPartners(partners, '#judgment').single.name, 'Amaryllis');
      expect(searchPartners(partners, 'zombie').single.name, 'Briar');
    });

    test('regex: /pattern/ syntax, case-insensitive', () {
      expect(
        searchPartners(partners, r'/^(ama|cas)/').map((p) => p.name),
        unorderedEquals(['Amaryllis', 'Caspian']),
      );
      expect(searchPartners(partners, '/[invalid/'), isEmpty);
    });

    test('no match returns empty', () {
      expect(searchPartners(partners, 'xyzzy-nothing'), isEmpty);
    });
  });

  group('PartnersNotifier', () {
    ProviderContainer makeContainer() {
      final container = ProviderContainer(
        overrides: [
          profileStoreProvider.overrideWithValue(
            InMemoryProfileStore(completedProfile()),
          ),
          partnerStoreProvider.overrideWithValue(InMemoryPartnerStore()),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('deleting a base partner cascades to its alts', () {
      final container = makeContainer();
      final notifier = container.read(partnersProvider.notifier);

      final baseId = notifier.save(makePartner('Root', isBase: true));
      notifier.save(makePartner('Root', baseId: baseId, variant: 'Canon'));
      notifier.save(makePartner('Root', baseId: baseId, variant: 'Zombie AU'));
      final standaloneId = notifier.save(makePartner('Bystander'));

      expect(container.read(partnersProvider), hasLength(4));

      final base = container
          .read(partnersProvider)
          .firstWhere((p) => p.id == baseId);
      final removed = notifier.delete(base);

      expect(removed, 3);
      final remaining = container.read(partnersProvider);
      expect(remaining.single.id, standaloneId);
    });

    test('deleting an alt leaves the base and siblings alone', () {
      final container = makeContainer();
      final notifier = container.read(partnersProvider.notifier);

      final baseId = notifier.save(makePartner('Root', isBase: true));
      final altId = notifier.save(
        makePartner('Root', baseId: baseId, variant: 'Canon'),
      );
      notifier.save(makePartner('Root', baseId: baseId, variant: 'Idol AU'));

      final alt = container
          .read(partnersProvider)
          .firstWhere((p) => p.id == altId);
      final removed = notifier.delete(alt);

      expect(removed, 1);
      expect(container.read(partnersProvider), hasLength(2));
    });
  });

  group('partner hub flow', () {
    testWidgets('empty hub → add partner via form → card appears', (
      tester,
    ) async {
      final partnerStore = InMemoryPartnerStore();
      await tester.pumpWidget(
        buildApp(InMemoryProfileStore(completedProfile()), partnerStore),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Partners'));
      await tester.pumpAndSettle();
      expect(find.text('Your constellation is empty.'), findsOneWidget);

      await tester.tap(find.text('+ Add Partner'));
      await tester.pumpAndSettle();
      expect(find.text('Add Partner'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name *'),
        'Seraph',
      );
      // The app-bar Save avoids scrolling to the bottom button.
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Your constellation is empty.'), findsNothing);
      expect(find.text('Seraph'), findsWidgets);
      expect(partnerStore.loadAll().single.name, 'Seraph');
      expect(
        partnerStore.loadAll().single.isBasePartner,
        isTrue,
        reason: 'the first partner becomes a base so alts can link later',
      );
    });

    testWidgets('adding an alt self records variant and world name', (
      tester,
    ) async {
      final partnerStore = InMemoryPartnerStore();
      final baseId = partnerStore.save(makePartner('Root', isBase: true));

      await tester.pumpWidget(
        buildApp(InMemoryProfileStore(completedProfile()), partnerStore),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Partners'));
      await tester.pumpAndSettle();

      // Card → detail sheet → "+ Add Alt" opens the alt form pre-linked.
      await tester.tap(find.text('Root'));
      await tester.pumpAndSettle();
      final sheetScrollable = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      );
      final addAltChip = find.widgetWithText(ActionChip, '+ Add Alt');
      await tester.scrollUntilVisible(
        addAltChip,
        150,
        scrollable: sheetScrollable.first,
      );
      await tester.pumpAndSettle();
      await tester.tap(addAltChip);
      await tester.pumpAndSettle();
      expect(find.text('Add Alt Self'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name *'),
        'Root',
      );
      final scrollable = find.byType(Scrollable).first;
      final variantField = find.widgetWithText(TextFormField, 'Variant Name');
      await tester.scrollUntilVisible(
        variantField,
        100,
        scrollable: scrollable,
      );
      await tester.enterText(variantField, 'Canon');
      final worldField = find.widgetWithText(TextFormField, 'World Name');
      await tester.scrollUntilVisible(worldField, 100, scrollable: scrollable);
      await tester.enterText(worldField, 'First Garden');

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final alt = partnerStore.loadAll().firstWhere(
        (p) => p.basePartnerId != null,
      );
      expect(alt.basePartnerId, baseId.toString());
      expect(alt.variantName, 'Canon');
      expect(alt.worldName, 'First Garden');

      // Alt shows as its own first-class card in the grid: "Root (Canon)".
      expect(find.textContaining('Canon'), findsWidgets);
    });

    testWidgets('hub search filters cards and can be cleared', (tester) async {
      final partnerStore = InMemoryPartnerStore()
        ..save(makePartner('Amaryllis'))
        ..save(makePartner('Caspian'));

      await tester.pumpWidget(
        buildApp(InMemoryProfileStore(completedProfile()), partnerStore),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Partners'));
      await tester.pumpAndSettle();
      expect(find.text('Amaryllis'), findsOneWidget);
      expect(find.text('Caspian'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Search'), 'amary');
      await tester.pumpAndSettle();
      expect(find.text('Amaryllis'), findsOneWidget);
      expect(find.text('Caspian'), findsNothing);

      await tester.enterText(find.widgetWithText(TextField, 'Search'), 'xyzzy');
      await tester.pumpAndSettle();
      expect(find.textContaining('No partners match'), findsOneWidget);

      await tester.tap(find.text('Clear Filters'));
      await tester.pumpAndSettle();
      expect(find.text('Caspian'), findsOneWidget);
    });
  });
}
