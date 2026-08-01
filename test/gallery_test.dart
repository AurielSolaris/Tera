import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tera/src/data/gallery_store.dart';
import 'package:tera/src/data/partner_store.dart';
import 'package:tera/src/data/profile_store.dart';
import 'package:tera/src/data/tera_database.dart';
import 'package:tera/src/models/gallery_folder.dart';
import 'package:tera/src/models/gallery_image.dart';
import 'package:tera/src/services/partner_image_service.dart';

import 'onboarding_test.dart' show buildApp, completedProfile;
import 'partner_test.dart' show makePartner;

Uint8List pngBytes({int width = 4, int height = 4}) {
  return img.encodePng(img.Image(width: width, height: height));
}

void main() {
  group('PartnerImageService.processGallery', () {
    test('caps the long side at 1600 and keeps aspect ratio', () async {
      final source = img.encodePng(img.Image(width: 3200, height: 1600));
      final processed = await PartnerImageService.processGallery(source);
      final decoded = img.decodeImage(processed)!;
      expect(decoded.width, 1600);
      expect(decoded.height, 800);
    });

    test('always encodes PNG, even from JPEG input', () async {
      final source = img.encodeJpg(img.Image(width: 32, height: 32));
      final processed = await PartnerImageService.processGallery(source);
      // PNG magic bytes.
      expect(processed.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    });

    test('small images are not upscaled', () async {
      final processed = await PartnerImageService.processGallery(pngBytes());
      final decoded = img.decodeImage(processed)!;
      expect(decoded.width, 4);
      expect(decoded.height, 4);
    });

    test('rejects oversized input', () {
      expect(
        () => PartnerImageService.processGallery(
          Uint8List(PartnerImageService.maxBytes + 1),
        ),
        throwsA(isA<SizeExceededError>()),
      );
    });
  });

  group('folder tree helpers', () {
    /// root
    ///   ├── Portraits
    ///   │     └── Winter
    ///   └── Scenes
    late List<GalleryFolder> folders;
    late GalleryFolder portraits;
    late GalleryFolder winter;
    late GalleryFolder scenes;

    setUp(() {
      portraits = GalleryFolder()
        ..id = 1
        ..partnerId = 1
        ..name = 'Portraits';
      winter = GalleryFolder()
        ..id = 2
        ..partnerId = 1
        ..parentId = 1
        ..name = 'Winter';
      scenes = GalleryFolder()
        ..id = 3
        ..partnerId = 1
        ..name = 'Scenes';
      folders = [portraits, winter, scenes];
    });

    test('foldersIn lists the children of one level, A→Z', () {
      expect(foldersIn(folders, null).map((f) => f.name), [
        'Portraits',
        'Scenes',
      ]);
      expect(foldersIn(folders, 1).map((f) => f.name), ['Winter']);
      expect(foldersIn(folders, 3), isEmpty);
    });

    test('breadcrumbTo walks outermost-first', () {
      expect(breadcrumbTo(folders, null), isEmpty);
      expect(breadcrumbTo(folders, 2).map((f) => f.name), [
        'Portraits',
        'Winter',
      ]);
    });

    test('breadcrumbTo survives a folder whose parent is gone', () {
      final orphan = GalleryFolder()
        ..id = 9
        ..partnerId = 1
        ..parentId = 404
        ..name = 'Orphan';
      expect(breadcrumbTo([orphan], 9).map((f) => f.name), ['Orphan']);
    });

    test('breadcrumbTo terminates on a cycle in hand-edited data', () {
      final a = GalleryFolder()
        ..id = 1
        ..partnerId = 1
        ..parentId = 2
        ..name = 'A';
      final b = GalleryFolder()
        ..id = 2
        ..partnerId = 1
        ..parentId = 1
        ..name = 'B';
      expect(breadcrumbTo([a, b], 1).length, lessThanOrEqualTo(3));
    });

    test('folderDepth counts nesting from the root', () {
      expect(folderDepth(folders, null), 0);
      expect(folderDepth(folders, 1), 1);
      expect(folderDepth(folders, 2), 2);
    });

    test('folderSubtree gathers a branch, and everything from the root', () {
      expect(folderSubtree(folders, 1), {1, 2});
      expect(folderSubtree(folders, 2), {2});
      expect(folderSubtree(folders, null), {1, 2, 3});
    });

    test('isDescendantOf blocks moving a folder inside itself', () {
      expect(isDescendantOf(folders, 2, portraits.id), isTrue);
      expect(isDescendantOf(folders, 1, portraits.id), isTrue);
      expect(isDescendantOf(folders, 3, portraits.id), isFalse);
      expect(isDescendantOf(folders, null, portraits.id), isFalse);
      expect(isDescendantOf(folders, 1, scenes.id), isFalse);
      expect(isDescendantOf(folders, 2, winter.id), isTrue);
    });
  });

  group('image search and tags', () {
    GalleryImage image(String? caption, List<String> tags) => GalleryImage()
      ..partnerId = 1
      ..bytes = pngBytes()
      ..caption = caption
      ..tags = tags;

    late List<GalleryImage> images;

    setUp(() {
      images = [
        image('Winter morning', ['snow', 'portrait']),
        image('Summer field', ['portrait']),
        image(null, ['snow', 'sketch']),
        image('Untagged memory', []),
      ];
    });

    test('an empty query returns everything', () {
      expect(searchGalleryImages(images, ''), hasLength(4));
      expect(searchGalleryImages(images, '   '), hasLength(4));
    });

    test('matches captions and tags, case-insensitively', () {
      expect(searchGalleryImages(images, 'winter'), hasLength(1));
      expect(searchGalleryImages(images, 'SNOW'), hasLength(2));
      expect(searchGalleryImages(images, 'portrait'), hasLength(2));
    });

    test('a hash prefix restricts the term to tags', () {
      // "Untagged memory" has the word but no such tag.
      expect(searchGalleryImages(images, 'untagged'), hasLength(1));
      expect(searchGalleryImages(images, '#untagged'), isEmpty);
      expect(searchGalleryImages(images, '#snow'), hasLength(2));
    });

    test('multiple terms narrow rather than widen', () {
      expect(searchGalleryImages(images, 'snow portrait'), hasLength(1));
      expect(searchGalleryImages(images, 'snow summer'), isEmpty);
    });

    test('galleryTagIndex ranks by use, then alphabetically', () {
      expect(galleryTagIndex(images), ['portrait', 'snow', 'sketch']);
      expect(galleryTagIndex(const []), isEmpty);
    });

    test('normalizeGalleryTag trims, lowercases, and drops hashes', () {
      expect(normalizeGalleryTag('  #Winter '), 'winter');
      expect(normalizeGalleryTag('##double'), 'double');
      expect(normalizeGalleryTag(''), isNull);
      expect(normalizeGalleryTag('#'), isNull);
      expect(normalizeGalleryTag('x' * 25), isNull);
      expect(normalizeGalleryTag('x' * 24), 'x' * 24);
    });
  });

  group('gallery stores', () {
    test('images round-trip their tags and folder through SQLite', () {
      final db = TeraDatabase.inMemory();
      addTearDown(db.close);
      db.db.execute(
        "INSERT INTO partners (user_uuid, name, created_at, updated_at) "
        "VALUES ('u','Seraph',0,0)",
      );
      final partnerId = db.db.lastInsertRowId;

      final folderStore = SqliteGalleryFolderStore(db);
      final folderId = folderStore.save(
        GalleryFolder()
          ..partnerId = partnerId
          ..name = 'Portraits',
      );

      final store = SqliteGalleryStore(db);
      store.save(
        GalleryImage()
          ..partnerId = partnerId
          ..bytes = pngBytes()
          ..caption = 'Her, in winter'
          ..tags = ['snow', 'portrait']
          ..folderId = folderId,
      );

      final loaded = store.forPartner(partnerId).single;
      expect(loaded.caption, 'Her, in winter');
      expect(loaded.tags, ['snow', 'portrait']);
      expect(loaded.folderId, folderId);
    });

    test('an image saved with no tags reads back with an empty list', () {
      final db = TeraDatabase.inMemory();
      addTearDown(db.close);
      db.db.execute(
        "INSERT INTO partners (user_uuid, name, created_at, updated_at) "
        "VALUES ('u','Seraph',0,0)",
      );
      final partnerId = db.db.lastInsertRowId;
      SqliteGalleryStore(db).save(
        GalleryImage()
          ..partnerId = partnerId
          ..bytes = pngBytes(),
      );
      final loaded = SqliteGalleryStore(db).forPartner(partnerId).single;
      expect(loaded.tags, isEmpty);
      expect(loaded.folderId, isNull);
    });

    test('deleting a folder keeps its pictures — they move up', () {
      final db = TeraDatabase.inMemory();
      addTearDown(db.close);
      db.db.execute(
        "INSERT INTO partners (user_uuid, name, created_at, updated_at) "
        "VALUES ('u','Seraph',0,0)",
      );
      final partnerId = db.db.lastInsertRowId;

      final folderStore = SqliteGalleryFolderStore(db);
      final parent = folderStore.save(
        GalleryFolder()
          ..partnerId = partnerId
          ..name = 'Portraits',
      );
      final child = folderStore.save(
        GalleryFolder()
          ..partnerId = partnerId
          ..parentId = parent
          ..name = 'Winter',
      );

      final store = SqliteGalleryStore(db);
      store.save(
        GalleryImage()
          ..partnerId = partnerId
          ..bytes = pngBytes()
          ..folderId = child,
      );

      // Delete "Winter" the way the page does: contents up, then the row.
      store.moveAll(child, parent);
      folderStore.reparentChildren(child, parent);
      folderStore.delete(child);

      final images = store.forPartner(partnerId);
      expect(images, hasLength(1), reason: 'the picture survived');
      expect(images.single.folderId, parent);
      expect(folderStore.forPartner(partnerId).map((f) => f.name), [
        'Portraits',
      ]);
    });

    test('deleting a partner takes their folders with them', () {
      final db = TeraDatabase.inMemory();
      addTearDown(db.close);
      db.db.execute(
        "INSERT INTO partners (user_uuid, name, created_at, updated_at) "
        "VALUES ('u','Seraph',0,0)",
      );
      final partnerId = db.db.lastInsertRowId;
      SqliteGalleryFolderStore(db).save(
        GalleryFolder()
          ..partnerId = partnerId
          ..name = 'Portraits',
      );

      db.db.execute('DELETE FROM partners WHERE id = ?', [partnerId]);
      expect(SqliteGalleryFolderStore(db).forPartner(partnerId), isEmpty);
    });

    test('the in-memory store behaves like the SQLite one', () {
      final store = InMemoryGalleryStore();
      final folders = InMemoryGalleryFolderStore();
      final parent = folders.save(
        GalleryFolder()
          ..partnerId = 1
          ..name = 'Portraits',
      );
      final child = folders.save(
        GalleryFolder()
          ..partnerId = 1
          ..parentId = parent
          ..name = 'Winter',
      );
      store.save(
        GalleryImage()
          ..partnerId = 1
          ..bytes = pngBytes()
          ..folderId = child,
      );

      store.moveAll(child, parent);
      folders.reparentChildren(child, parent);
      folders.delete(child);

      expect(store.forPartner(1).single.folderId, parent);
      expect(folders.forPartner(1), hasLength(1));
    });
  });

  group('gallery page', () {
    testWidgets('empty state, then seeded images render in the grid', (
      tester,
    ) async {
      final partnerStore = InMemoryPartnerStore();
      final partnerId = partnerStore.save(makePartner('Seraph'));
      final galleryStore = InMemoryGalleryStore();

      await tester.pumpWidget(
        buildApp(
          InMemoryProfileStore(completedProfile()),
          partnerStore,
          galleryStore,
        ),
      );
      await tester.pumpAndSettle();

      // Hub → detail sheet → Gallery (scroll the sheet to reach the button).
      await tester.tap(find.text('Partners'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Seraph'));
      await tester.pumpAndSettle();
      final sheetScrollable = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      );
      final galleryButton = find.text('Gallery');
      await tester.scrollUntilVisible(
        galleryButton,
        100,
        scrollable: sheetScrollable.first,
      );
      await tester.pumpAndSettle();
      await tester.tap(galleryButton);
      await tester.pumpAndSettle();

      expect(find.text('No images yet.'), findsOneWidget);

      // Seed an image and revisit.
      galleryStore.save(
        GalleryImage()
          ..partnerId = partnerId
          ..bytes = pngBytes(),
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(galleryButton, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.text('No images yet.'), findsNothing);
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Add Images'), findsOneWidget);
    });

    testWidgets('folders, tags and search render and filter', (tester) async {
      final partnerStore = InMemoryPartnerStore();
      final partnerId = partnerStore.save(makePartner('Seraph'));
      final galleryStore = InMemoryGalleryStore();
      final folderStore = InMemoryGalleryFolderStore();

      final folderId = folderStore.save(
        GalleryFolder()
          ..partnerId = partnerId
          ..name = 'Portraits',
      );
      // One at the root, one tucked inside the folder.
      galleryStore
        ..save(
          GalleryImage()
            ..partnerId = partnerId
            ..bytes = pngBytes()
            ..caption = 'Winter morning'
            ..tags = ['snow'],
        )
        ..save(
          GalleryImage()
            ..partnerId = partnerId
            ..bytes = pngBytes()
            ..caption = 'Summer field'
            ..folderId = folderId,
        );

      await tester.pumpWidget(
        buildApp(
          InMemoryProfileStore(completedProfile()),
          partnerStore,
          galleryStore,
          null,
          null,
          folderStore,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Partners'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Seraph'));
      await tester.pumpAndSettle();
      final sheetScrollable = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      );
      final galleryButton = find.text('Gallery');
      await tester.scrollUntilVisible(
        galleryButton,
        100,
        scrollable: sheetScrollable.first,
      );
      await tester.pumpAndSettle();
      await tester.tap(galleryButton);
      await tester.pumpAndSettle();

      // The root shows the folder tile and only the root's own picture.
      expect(find.text('Portraits'), findsOneWidget);
      expect(find.text('1 picture'), findsOneWidget);
      expect(find.text('#snow'), findsWidgets, reason: 'tag chip and overlay');

      // Opening the folder swaps in its contents and a breadcrumb.
      await tester.tap(find.text('Portraits'));
      await tester.pumpAndSettle();
      expect(find.text('Gallery'), findsWidgets, reason: 'breadcrumb root');

      // Search reaches across every folder, not just the open one.
      await tester.enterText(
        find.byType(TextField).first,
        'summer',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('across every folder'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'nothing-matches');
      await tester.pumpAndSettle();
      expect(find.text('No pictures match your search.'), findsOneWidget);
    });
  });

  group('acting on an existing image', () {
    /// Boots straight into a gallery holding one folder and one root image.
    Future<
      ({InMemoryGalleryStore images, InMemoryGalleryFolderStore folders})
    >
    openGallery(WidgetTester tester) async {
      final partnerStore = InMemoryPartnerStore();
      final partnerId = partnerStore.save(makePartner('Seraph'));
      final galleryStore = InMemoryGalleryStore();
      final folderStore = InMemoryGalleryFolderStore();

      folderStore.save(
        GalleryFolder()
          ..partnerId = partnerId
          ..name = 'Portraits',
      );
      galleryStore.save(
        GalleryImage()
          ..partnerId = partnerId
          ..bytes = pngBytes()
          ..caption = 'Winter morning',
      );

      await tester.pumpWidget(
        buildApp(
          InMemoryProfileStore(completedProfile()),
          partnerStore,
          galleryStore,
          null,
          null,
          folderStore,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Partners'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Seraph'));
      await tester.pumpAndSettle();
      final galleryButton = find.text('Gallery');
      await tester.scrollUntilVisible(
        galleryButton,
        100,
        scrollable: find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(galleryButton);
      await tester.pumpAndSettle();

      return (images: galleryStore, folders: folderStore);
    }

    /// The tile showing the picture, as opposed to the folder tile.
    Finder imageTile() => find.ancestor(
      of: find.byType(Image),
      matching: find.byType(InkWell),
    );

    testWidgets('long-press opens the menu with move and tag', (tester) async {
      await openGallery(tester);
      await tester.longPress(imageTile().first);
      await tester.pumpAndSettle();

      for (final label in ['Caption', 'Tags', 'Move to folder', 'Delete']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });

    testWidgets('right-click opens the same menu', (tester) async {
      await openGallery(tester);

      // A secondary-button press, the way a mouse delivers one.
      final gesture = await tester.startGesture(
        tester.getCenter(imageTile().first),
        buttons: kSecondaryButton,
      );
      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.text('Move to folder'), findsOneWidget);
      expect(find.text('Tags'), findsOneWidget);
    });

    testWidgets('an existing image can be moved into a subfolder', (
      tester,
    ) async {
      final stores = await openGallery(tester);
      expect(stores.images.forPartner(1).single.folderId, isNull);

      await tester.longPress(imageTile().first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to folder'));
      await tester.pumpAndSettle();

      // The chooser lists the root plus every folder.
      expect(find.text('Gallery root'), findsOneWidget);
      await tester.tap(find.text('Portraits').last);
      await tester.pumpAndSettle();

      final folderId = stores.folders.forPartner(1).single.id;
      expect(stores.images.forPartner(1).single.folderId, folderId);
    });

    testWidgets('an existing image can be tagged', (tester) async {
      final stores = await openGallery(tester);
      expect(stores.images.forPartner(1).single.tags, isEmpty);

      await tester.longPress(imageTile().first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tags'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).last, '#Snow');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      // Normalised on the way in.
      expect(stores.images.forPartner(1).single.tags, ['snow']);
    });

    testWidgets('the viewer carries a ⋮ with the same actions', (tester) async {
      await openGallery(tester);
      await tester.tap(imageTile().first);
      await tester.pumpAndSettle();

      // In the fullscreen viewer now.
      expect(find.text('1 / 1'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      for (final label in ['Caption', 'Tags', 'Move to folder', 'Delete']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });

    testWidgets('deleting the last image closes the viewer', (tester) async {
      final stores = await openGallery(tester);
      await tester.tap(imageTile().first);
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(stores.images.forPartner(1), isEmpty);
      expect(find.text('1 / 1'), findsNothing, reason: 'viewer popped');
    });
  });
}
