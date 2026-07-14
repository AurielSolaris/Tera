import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tera/src/data/gallery_store.dart';
import 'package:tera/src/data/partner_store.dart';
import 'package:tera/src/data/profile_store.dart';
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
  });
}
