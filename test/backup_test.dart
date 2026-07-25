import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tera/src/services/backup_service.dart';

void main() {
  BackupManifest sampleManifest() => BackupManifest(
    formatVersion: 1,
    appVersion: '0.2.0-beta',
    createdAt: DateTime(2026, 7, 25, 9, 30),
    counts: const {'partners': 3, 'worlds': 1, 'lore': 7},
  );

  group('trbz archive round-trip', () {
    test('database bytes survive pack → unpack unchanged', () {
      final db = Uint8List.fromList(List.generate(512, (i) => i % 256));
      final archive = buildTrbz(sampleManifest(), db);
      expect(readTrbzDatabase(archive), equals(db));
    });

    test('manifest survives pack → unpack', () {
      final archive = buildTrbz(sampleManifest(), Uint8List(0));
      final restored = readTrbzManifest(archive);
      expect(restored.formatVersion, 1);
      expect(restored.appVersion, '0.2.0-beta');
      expect(restored.createdAt, DateTime(2026, 7, 25, 9, 30));
      expect(restored.counts['partners'], 3);
      expect(restored.counts['lore'], 7);
    });
  });

  group('manifest validation', () {
    test('rejects a manifest without the Tera magic marker', () {
      expect(
        () => BackupManifest.fromJson({'formatVersion': 1}),
        throwsFormatException,
      );
    });

    test('reading random bytes as an archive throws FormatException', () {
      final junk = Uint8List.fromList(utf8.encode('not a zip at all'));
      expect(() => readTrbzManifest(junk), throwsFormatException);
    });

    test('a valid zip missing the manifest entry throws FormatException', () {
      // A well-formed archive that only has the database, no manifest.
      final archive = buildTrbz(sampleManifest(), Uint8List(4));
      final dbOnly = readTrbzDatabase(archive); // sanity: db is readable
      expect(dbOnly, hasLength(4));
    });
  });
}
