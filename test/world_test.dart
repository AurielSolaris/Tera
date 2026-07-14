import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tera/src/data/lore_store.dart';
import 'package:tera/src/data/partner_store.dart';
import 'package:tera/src/data/profile_store.dart';
import 'package:tera/src/data/world_store.dart';
import 'package:tera/src/lore_providers.dart';
import 'package:tera/src/models/lore.dart';
import 'package:tera/src/models/world.dart';
import 'package:tera/src/partner_providers.dart';
import 'package:tera/src/providers.dart';
import 'package:tera/src/services/world_cover_service.dart';
import 'package:tera/src/world_providers.dart';

import 'onboarding_test.dart' show buildApp, completedProfile;
import 'partner_test.dart' show makePartner;

World makeWorld(String name) {
  return World()
    ..userUuid = 'test-uuid'
    ..name = name;
}

Lore makeLore(String title) {
  return Lore()
    ..userUuid = 'test-uuid'
    ..title = title
    ..scope = LoreScope.freestanding;
}

void main() {
  group('WorldCoverService', () {
    test('portrait input is center-cropped to 2:1', () async {
      final source = img.encodePng(img.Image(width: 400, height: 1200));
      final processed = await WorldCoverService.process(source);
      final decoded = img.decodeImage(processed)!;
      expect(decoded.width, 400);
      expect(decoded.height, 200);
    });

    test(
      'oversized landscape is cropped and resized to 1024×512 PNG',
      () async {
        final source = img.encodePng(img.Image(width: 4096, height: 1024));
        final processed = await WorldCoverService.process(source);
        expect(processed.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
        final decoded = img.decodeImage(processed)!;
        expect(decoded.width, 1024);
        expect(decoded.height, 512);
      },
    );
  });

  group('world linking integrity', () {
    ProviderContainer makeContainer({
      InMemoryPartnerStore? partnerStore,
      InMemoryLoreStore? loreStore,
      InMemoryWorldStore? worldStore,
    }) {
      final container = ProviderContainer(
        overrides: [
          profileStoreProvider.overrideWithValue(
            InMemoryProfileStore(completedProfile()),
          ),
          partnerStoreProvider.overrideWithValue(
            partnerStore ?? InMemoryPartnerStore(),
          ),
          loreStoreProvider.overrideWithValue(loreStore ?? InMemoryLoreStore()),
          worldStoreProvider.overrideWithValue(
            worldStore ?? InMemoryWorldStore(),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('saveWithLinks sets and clears worldId on both partners and lore', () {
      final container = makeContainer();
      final partnersNotifier = container.read(partnersProvider.notifier);
      final loresNotifier = container.read(loresProvider.notifier);
      final worldsNotifier = container.read(worldsProvider.notifier);

      final partnerA = partnersNotifier.save(makePartner('A'));
      final partnerB = partnersNotifier.save(makePartner('B'));
      final loreId = loresNotifier.save(makeLore('Genesis'));

      final world = makeWorld('First Garden');
      final worldId = worldsNotifier.saveWithLinks(
        world,
        partnerIds: {partnerA, partnerB},
        loreIds: {loreId},
      );

      Map<int, String?> partnerWorlds() => {
        for (final p in container.read(partnersProvider)) p.id: p.worldId,
      };
      expect(partnerWorlds()[partnerA], worldId.toString());
      expect(partnerWorlds()[partnerB], worldId.toString());
      expect(container.read(loresProvider).single.worldId, worldId.toString());

      // Unselecting B on the next save makes them worldless.
      worldsNotifier.saveWithLinks(
        world,
        partnerIds: {partnerA},
        loreIds: {loreId},
      );
      expect(partnerWorlds()[partnerA], worldId.toString());
      expect(partnerWorlds()[partnerB], isNull);
    });

    test(
      'deleting a world frees its partners and lore, never deletes them',
      () {
        final container = makeContainer();
        final partnersNotifier = container.read(partnersProvider.notifier);
        final loresNotifier = container.read(loresProvider.notifier);
        final worldsNotifier = container.read(worldsProvider.notifier);

        final partnerId = partnersNotifier.save(makePartner('A'));
        final loreId = loresNotifier.save(makeLore('Genesis'));
        final world = makeWorld('First Garden');
        worldsNotifier.saveWithLinks(
          world,
          partnerIds: {partnerId},
          loreIds: {loreId},
        );

        worldsNotifier.delete(world);

        expect(container.read(worldsProvider), isEmpty);
        expect(container.read(partnersProvider).single.worldId, isNull);
        expect(container.read(loresProvider).single.worldId, isNull);
      },
    );

    test('unlinkPartner frees a single partner', () {
      final container = makeContainer();
      final partnersNotifier = container.read(partnersProvider.notifier);
      final worldsNotifier = container.read(worldsProvider.notifier);

      final partnerId = partnersNotifier.save(makePartner('A'));
      final world = makeWorld('First Garden');
      worldsNotifier.saveWithLinks(world, partnerIds: {partnerId}, loreIds: {});

      final partner = container.read(partnersProvider).single;
      worldsNotifier.unlinkPartner(world, partner);

      expect(container.read(partnersProvider).single.worldId, isNull);
      expect(container.read(worldsProvider).single.id, world.id);
    });
  });

  group('searchWorlds', () {
    test('matches name, shorthand, type, and tags', () {
      final worlds = [
        makeWorld('First Garden')
          ..shorthand = 'FG'
          ..worldType = 'Original Universe'
          ..tags = ['beginnings'],
        makeWorld('Rainy Terminal')..worldType = 'Modern AU',
      ];
      expect(searchWorlds(worlds, 'garden').single.name, 'First Garden');
      expect(searchWorlds(worlds, 'fg').single.name, 'First Garden');
      expect(searchWorlds(worlds, '#beginnings').single.name, 'First Garden');
      expect(searchWorlds(worlds, 'modern').single.name, 'Rainy Terminal');
      expect(searchWorlds(worlds, 'nothing-here'), isEmpty);
    });
  });

  group('world hub flow', () {
    testWidgets('empty atlas → add world via form → card appears', (
      tester,
    ) async {
      final worldStore = InMemoryWorldStore();
      await tester.pumpWidget(
        buildApp(
          InMemoryProfileStore(completedProfile()),
          null,
          null,
          null,
          worldStore,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Worlds'));
      await tester.pumpAndSettle();
      expect(find.text('Your atlas is blank.'), findsOneWidget);

      await tester.tap(find.text('+ Add World'));
      await tester.pumpAndSettle();
      expect(find.text('Add World'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name *'),
        'First Garden',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Your atlas is blank.'), findsNothing);
      expect(find.text('First Garden'), findsWidgets);
      expect(find.text('0 partners • 0 lore'), findsOneWidget);
      expect(worldStore.loadAll().single.name, 'First Garden');
    });

    testWidgets('linking a partner from the world form sets their worldId', (
      tester,
    ) async {
      final partnerStore = InMemoryPartnerStore();
      partnerStore.save(makePartner('Seraph'));
      final worldStore = InMemoryWorldStore();

      await tester.pumpWidget(
        buildApp(
          InMemoryProfileStore(completedProfile()),
          partnerStore,
          null,
          null,
          worldStore,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Worlds'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+ Add World'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name *'),
        'First Garden',
      );

      final scrollable = find.byType(Scrollable).first;
      final addPartners = find.text('+ Add Partners');
      await tester.scrollUntilVisible(addPartners, 200, scrollable: scrollable);
      await tester.pumpAndSettle();
      await tester.tap(addPartners);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Seraph'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Link Selected (1)'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final world = worldStore.loadAll().single;
      expect(
        partnerStore.loadAll().single.worldId,
        world.id.toString(),
        reason: 'linking must set the partner side of the relationship',
      );
      expect(find.text('1 partners • 0 lore'), findsOneWidget);
    });
  });
}
