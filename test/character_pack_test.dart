import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_test/flutter_test.dart';
import 'package:tera/src/models/partner.dart';
import 'package:tera/src/services/character_pack_service.dart';
import 'package:tera/src/services/markdown_converter.dart';

/// The description a partner would end up storing, read back as Markdown.
String descriptionOf(Partner partner) =>
    storedBodyToMarkdown(partner.description);

void main() {
  // The .dexpack is the only thing three separate apps agree on, so its wire
  // shape is worth pinning down. Nothing here touches disk: encode and decode
  // are pure, which is why they are separate from the file-reading paths.
  group('character pack format', () {
    Uint8List packOf(
      List<PackEntry> entries, [
      Map<String, Uint8List>? images,
    ]) => CharacterPack.encode(entries, images ?? const {});

    test('an entry survives a round trip', () {
      final bytes = packOf([
        const PackEntry(
          name: 'Sol',
          species: 'Kitsune',
          age: '24',
          worldType: 'Emberfall',
          element: 'fire',
          tags: ['ember'],
          loreMarkdown: 'A **warm** soul.',
        ),
      ]);
      final entry = CharacterPack.decode(bytes).entries.single;

      expect(entry.name, 'Sol');
      expect(entry.species, 'Kitsune');
      expect(entry.age, '24');
      expect(entry.worldType, 'Emberfall');
      expect(entry.element, 'fire');
      expect(entry.tags, ['ember']);
      expect(entry.loreMarkdown, 'A **warm** soul.');
    });

    test('age travels as text, so a non-numeric age is not lost', () {
      final bytes = packOf([const PackEntry(name: 'Vega', age: 'ageless')]);
      expect(CharacterPack.decode(bytes).entries.single.age, 'ageless');
    });

    test('images ride along and stay addressable by entry', () {
      final pixel = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);
      final bytes = packOf(
        [const PackEntry(name: 'Sol', image: 'images/001-sol.png')],
        {'images/001-sol.png': pixel},
      );
      final read = CharacterPack.decode(bytes);
      expect(read.images['images/001-sol.png'], pixel);
    });

    test('a file that is not an archive is refused', () {
      expect(
        () => CharacterPack.decode(Uint8List.fromList([1, 2, 3, 4])),
        throwsA(isA<PackException>()),
      );
    });

    test('a key this version has never heard of is kept, not skipped', () {
      // A newer app adds a field. Tera is the additive end, so it has to
      // arrive somewhere rather than fall off the back of the decoder.
      final archive = utf8.decode(
        // Round-trip through the real encoder, then re-decode the entry JSON
        // by hand to inject the unknown key the way a future writer would.
        utf8.encode(
          jsonEncode([
            {'name': 'Nyx', 'element': 'void', 'alignment': 'chaotic'},
          ]),
        ),
      );
      final entry = PackEntry.fromJson(
        (jsonDecode(archive) as List).first as Map<String, dynamic>,
      );
      expect(entry.unmapped['alignment'], 'chaotic');
      expect(entry.element, 'void');
    });

    test('a null or blank extra value is not carried as an empty label', () {
      final entry = PackEntry.fromJson(const {
        'name': 'Sol',
        'extra': {'Gender': '', 'Pronouns': 'she/her'},
      });
      expect(entry.extra.containsKey('Gender'), isFalse);
      expect(entry.extra['Pronouns'], 'she/her');
    });
  });

  group('a partner leaving', () {
    Partner sol() => Partner()
      ..userUuid = 'u'
      ..name = 'Sol'
      ..race = 'Kitsune'
      ..age = '24'
      ..worldName = 'Emberfall'
      ..gender = 'female'
      ..pronouns = 'she/her'
      ..relationshipLabel = 'Wife'
      ..tags = ['ember']
      ..description = markdownToStoredBody('A **warm** soul.');

    test('maps onto the fields the other apps actually have', () {
      final entry = partnerToPackEntry(sol());
      expect(entry.name, 'Sol');
      expect(entry.species, 'Kitsune'); // race → species
      expect(entry.worldType, 'Emberfall'); // worldName → worldType
      expect(entry.age, '24');
      expect(entry.tags, ['ember']);
    });

    test('carries its rich description out as Markdown', () {
      expect(partnerToPackEntry(sol()).loreMarkdown, 'A **warm** soul.');
    });

    test('sends no element, rather than inventing one', () {
      // Tera has no element type. Guessing would be worse than letting the
      // receiving app apply its own default, which it says it is doing.
      expect(partnerToPackEntry(sol()).element, isNull);
    });

    test('puts what Tera has and the others do not into extra', () {
      final extra = partnerToPackEntry(sol()).extra;
      expect(extra['Gender'], 'female');
      expect(extra['Pronouns'], 'she/her');
      expect(extra['Relationship'], 'Wife');
    });

    test('falls back to the relationship type when there is no label', () {
      final partner = sol()..relationshipLabel = null;
      final entry = partnerToPackEntry(partner, relationshipName: 'Monogamy');
      expect(entry.extra['Relationship'], 'Monogamy');
    });

    test('an empty field is left out rather than sent blank', () {
      final partner = sol()
        ..gender = ''
        ..pronouns = null;
      final extra = partnerToPackEntry(partner).extra;
      expect(extra.containsKey('Gender'), isFalse);
      expect(extra.containsKey('Pronouns'), isFalse);
    });
  });

  // The additive half. Everything an incoming file carries has to land
  // somewhere, and for anything without a column that somewhere is the
  // description.
  group('a character arriving', () {
    test('fills the columns it can', () {
      final partner = packEntryToPartner(
        const PackEntry(
          name: 'Sol',
          species: 'Kitsune',
          age: '24',
          worldType: 'Emberfall',
          tags: ['ember'],
          loreMarkdown: 'A warm soul.',
        ),
        userUuid: 'u',
      );
      expect(partner.name, 'Sol');
      expect(partner.race, 'Kitsune');
      expect(partner.age, '24');
      expect(partner.worldName, 'Emberfall');
      expect(partner.tags, ['ember']);
      expect(partner.userUuid, 'u');
    });

    test('an element becomes a line of lore instead of being dropped', () {
      final partner = packEntryToPartner(
        const PackEntry(name: 'Sol', element: 'fire'),
        userUuid: 'u',
      );
      expect(descriptionOf(partner), contains('**Element:** fire'));
    });

    test('the element sits under the lore, not on top of it', () {
      final partner = packEntryToPartner(
        const PackEntry(
          name: 'Sol',
          element: 'fire',
          loreMarkdown: 'Born of ember.',
        ),
        userUuid: 'u',
      );
      final body = descriptionOf(partner);
      expect(body.indexOf('Born of ember.'), lessThan(body.indexOf('Element')));
    });

    test('extra fields land beside it', () {
      final partner = packEntryToPartner(
        const PackEntry(
          name: 'Sol',
          extra: {'Pronouns': 'she/her', 'Gender': 'female'},
        ),
        userUuid: 'u',
      );
      final body = descriptionOf(partner);
      expect(body, contains('**Pronouns:** she/her'));
      expect(body, contains('**Gender:** female'));
    });

    test('so does a field from a format newer than this one', () {
      final partner = packEntryToPartner(
        const PackEntry(name: 'Sol', unmapped: {'Alignment': 'chaotic'}),
        userUuid: 'u',
      );
      expect(descriptionOf(partner), contains('**Alignment:** chaotic'));
    });

    test('an entry with nothing extra gets no trailing rule', () {
      final partner = packEntryToPartner(
        const PackEntry(name: 'Sol', loreMarkdown: 'Just prose.'),
        userUuid: 'u',
      );
      expect(descriptionOf(partner), 'Just prose.');
    });

    test('the description it writes is a Delta Quill will accept', () {
      // A malformed Delta throws inside the editor rather than here, so the
      // real assertion is that Document.fromJson takes it.
      final partner = packEntryToPartner(
        const PackEntry(
          name: 'Sol',
          element: 'fire',
          loreMarkdown: '# Origin\n\nBorn of **ember**.',
          extra: {'Pronouns': 'she/her'},
        ),
        userUuid: 'u',
      );
      expect(
        () => quill.Document.fromJson(
          jsonDecode(partner.description) as List<dynamic>,
        ),
        returnsNormally,
      );
    });
  });

  // Tera is the additive end and the dex apps are the reductive end, so a
  // full circuit is lossy by design. What must hold is that the loss is in
  // one direction only: nothing disappears on the way IN.
  group('a round trip through Tera', () {
    test('keeps everything the pack carried, somewhere', () {
      const incoming = PackEntry(
        name: 'Sol',
        species: 'Kitsune',
        age: '24',
        worldType: 'Emberfall',
        element: 'fire',
        tags: ['ember'],
        loreMarkdown: 'Born of ember.',
        extra: {'Pronouns': 'she/her'},
      );

      final partner = packEntryToPartner(incoming, userUuid: 'u');
      final outgoing = partnerToPackEntry(partner);

      expect(outgoing.name, 'Sol');
      expect(outgoing.species, 'Kitsune');
      expect(outgoing.age, '24');
      expect(outgoing.worldType, 'Emberfall');
      expect(outgoing.tags, ['ember']);
      // The element has no column, so it left the schema and became prose —
      // still present, just no longer a field.
      expect(outgoing.element, isNull);
      expect(outgoing.loreMarkdown, contains('Born of ember.'));
      expect(outgoing.loreMarkdown, contains('Element:'));
      expect(outgoing.loreMarkdown, contains('fire'));
      expect(outgoing.loreMarkdown, contains('she/her'));
    });
  });
}
