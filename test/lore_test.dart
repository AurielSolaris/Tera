import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tera/src/data/lore_store.dart';
import 'package:tera/src/data/profile_store.dart';
import 'package:tera/src/lore_providers.dart';
import 'package:tera/src/models/lore.dart';
import 'package:tera/src/models/partner.dart';

import 'onboarding_test.dart' show buildApp, completedProfile;

Lore _lore(
  String title,
  LoreScope scope, {
  String? partnerId,
  String? variantId,
}) {
  return Lore()
    ..userUuid = 'test-user'
    ..title = title
    ..scope = scope
    ..partnerId = partnerId
    ..variantPartnerId = variantId;
}

void main() {
  test('lore store saves and reloads full lore metadata', () {
    final store = InMemoryLoreStore();
    final lore = _lore('The First Dawn', LoreScope.allVariants, partnerId: '1')
      ..subtitle = 'A beginning'
      ..tags = ['creation']
      ..isPinned = true;

    store.save(lore);
    final saved = store.loadAll().single;

    expect(saved.id, 1);
    expect(saved.title, 'The First Dawn');
    expect(saved.scope, LoreScope.allVariants);
    expect(saved.tags, ['creation']);
    expect(saved.isPinned, isTrue);
  });

  test(
    'all-variants lore propagates while base and variant lore stay scoped',
    () {
      final base = Partner()
        ..id = 1
        ..userUuid = 'test-user'
        ..name = 'Root'
        ..isBasePartner = true;
      final variant = Partner()
        ..id = 2
        ..userUuid = 'test-user'
        ..name = 'Root'
        ..basePartnerId = '1'
        ..variantName = 'Canon';
      final lores = [
        _lore('Base story', LoreScope.baseOnly, partnerId: '1'),
        _lore('Shared story', LoreScope.allVariants, partnerId: '1'),
        _lore('Variant story', LoreScope.variantOnly, variantId: '2'),
      ];

      expect(
        loresForPartner(lores, base).map((lore) => lore.title),
        unorderedEquals(['Base story', 'Shared story']),
      );
      expect(
        loresForPartner(lores, variant).map((lore) => lore.title),
        unorderedEquals(['Shared story', 'Variant story']),
      );
    },
  );

  group('bullet content', () {
    test('encode/decode round-trips bullets in succession', () {
      final lore = _lore('Truths', LoreScope.freestanding)
        ..format = LoreFormat.bulletPoints
        ..content = encodeBullets(['First truth.', 'Second truth.']);

      expect(loreBullets(lore), ['First truth.', 'Second truth.']);
      expect(lorePlainText(lore), 'First truth.\nSecond truth.');
      expect(loreWordCount(lore), 4);
    });

    test('empty content yields no bullets', () {
      final lore = _lore('Empty', LoreScope.freestanding)
        ..format = LoreFormat.bulletPoints;
      expect(loreBullets(lore), isEmpty);
    });

    test('search matches bullet text', () {
      final lores = [
        _lore('Truths', LoreScope.freestanding)
          ..format = LoreFormat.bulletPoints
          ..content = encodeBullets(['The ark held the measure.']),
      ];
      expect(searchLores(lores, 'measure').single.title, 'Truths');
      expect(searchLores(lores, 'nothing-here'), isEmpty);
    });
  });

  group('bullet composer flow', () {
    testWidgets('bullets are added one after another and stored in order', (
      tester,
    ) async {
      final loreStore = InMemoryLoreStore();
      await tester.pumpWidget(
        buildApp(
          InMemoryProfileStore(completedProfile()),
          null,
          null,
          loreStore,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Lore'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Lore'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Title *'),
        'Truths',
      );
      await tester.tap(find.text('Bullet Points'));
      await tester.pumpAndSettle();

      final scrollable = find.byType(Scrollable).first;
      Future<void> tapAddBullet() async {
        final button = find.text('Add Bullet');
        await tester.scrollUntilVisible(button, 100, scrollable: scrollable);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      // First text of lore…
      await tester.enterText(
        find.widgetWithText(TextField, 'Bullet 1'),
        'She taught the builder the measure.',
      );
      await tapAddBullet();
      expect(find.text('She taught the builder the measure.'), findsOneWidget);

      // …then another, stored in succession.
      await tester.enterText(
        find.widgetWithText(TextField, 'Bullet 2'),
        'She did not smile.',
      );
      await tapAddBullet();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final saved = loreStore.loadAll().single;
      expect(saved.format, LoreFormat.bulletPoints);
      expect(loreBullets(saved), [
        'She taught the builder the measure.',
        'She did not smile.',
      ]);
    });

    testWidgets('a bullet over 100 words is rejected', (tester) async {
      final loreStore = InMemoryLoreStore();
      await tester.pumpWidget(
        buildApp(
          InMemoryProfileStore(completedProfile()),
          null,
          null,
          loreStore,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Lore'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Lore'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Title *'),
        'Too long',
      );
      await tester.tap(find.text('Bullet Points'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Bullet 1'),
        List.filled(101, 'word').join(' '),
      );
      await tester.tap(find.text('Add Bullet'));
      await tester.pumpAndSettle();

      expect(find.text('A bullet holds up to 100 words.'), findsOneWidget);

      // Saving is also blocked while the oversized text sits in the input.
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(loreStore.loadAll(), isEmpty);
    });

    testWidgets('switching formats converts content instead of losing it', (
      tester,
    ) async {
      final loreStore = InMemoryLoreStore()
        ..save(
          _lore('Truths', LoreScope.freestanding)
            ..format = LoreFormat.bulletPoints
            ..content = encodeBullets(['First truth.', 'Second truth.']),
        );
      await tester.pumpWidget(
        buildApp(
          InMemoryProfileStore(completedProfile()),
          null,
          null,
          loreStore,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Lore'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('First truth.'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();

      // Bullets are listed in the composer; switch to Paragraph.
      expect(find.text('First truth.'), findsOneWidget);
      await tester.tap(find.text('Paragraph'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final saved = loreStore.loadAll().single;
      expect(saved.format, LoreFormat.paragraph);
      expect(lorePlainText(saved), contains('First truth.'));
      expect(lorePlainText(saved), contains('Second truth.'));
    });
  });

  test('notifier duplicates lore with a new id and copy title', () {
    final store = InMemoryLoreStore();
    final container = ProviderContainer(
      overrides: [loreStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    final notifier = container.read(loresProvider.notifier);
    final source = _lore('The Archive', LoreScope.freestanding);
    notifier.save(source);

    final copy = notifier.duplicate(source);

    expect(copy.id, isNot(source.id));
    expect(copy.title, 'The Archive (Copy)');
    expect(store.loadAll(), hasLength(2));
  });
}
