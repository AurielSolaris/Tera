import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../models/partner.dart';
import 'markdown_converter.dart';

/// The neutral character-interchange pack — a `.dexpack` file.
///
/// A `.trbz` is Tera talking to itself: a whole database, restored wholesale.
/// That is the right shape for a backup and the wrong shape for handing a few
/// characters to a different app, which models a character differently and
/// disagrees about which fields exist at all.
///
/// So a pack is a zip of plain JSON rather than a database:
///
/// ```
/// manifest.json     format id, version, timestamp, counts
/// entries.json      the characters, as an array
/// images/…          at most one image per entry
/// ```
///
/// Nothing in the manifest names the app that wrote it. Every app that reads
/// this format has its own name and its own audience, and a manifest that
/// announced its origin would put one app's name on another's screen the
/// first time a file's details were shown to someone.
///
/// **Tera is the additive end of the exchange.** A pack routinely carries
/// fields Tera has no column for — an element type, most obviously. Rather
/// than drop them, they are written into the partner's description as
/// `Element: fire`, so nothing that arrives is ever lost. See
/// [packEntryToPartner]. The reductive end does the opposite and drops what it
/// cannot store, which is why a round trip out and back is not lossless.
abstract final class CharacterPack {
  static const String extension = 'dexpack';
  static const String formatId = 'chardex.pack';
  static const int formatVersion = 1;

  static const String _manifestEntry = 'manifest.json';
  static const String _entriesEntry = 'entries.json';
  static const String imagesPrefix = 'images/';

  static String suggestedFileName() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'characters-${now.year}${two(now.month)}${two(now.day)}'
        '-${two(now.hour)}${two(now.minute)}.$extension';
  }

  /// Zips [entries] and [images] into pack bytes. Pure — no disk, no
  /// database — so the wire format can be tested on its own.
  static Uint8List encode(
    List<PackEntry> entries,
    Map<String, Uint8List> images,
  ) {
    final archive = Archive();
    for (final image in images.entries) {
      archive.addFile(ArchiveFile.bytes(image.key, image.value));
    }
    archive
      ..addFile(
        ArchiveFile.string(
          _manifestEntry,
          const JsonEncoder.withIndent('  ').convert({
            'format': formatId,
            'formatVersion': formatVersion,
            'createdAt': DateTime.now().toUtc().toIso8601String(),
            'entryCount': entries.length,
            'imageCount': images.length,
          }),
        ),
      )
      ..addFile(
        ArchiveFile.string(
          _entriesEntry,
          const JsonEncoder.withIndent('  ').convert([
            for (final entry in entries) entry.toJson(),
          ]),
        ),
      );
    return ZipEncoder().encodeBytes(archive);
  }

  /// Reads pack bytes. Pure; [readAny] handles the database-backed case.
  static PackContents decode(Uint8List bytes) {
    final archive = _open(bytes);
    if (archive.findFile(_entriesEntry) == null) {
      throw const PackException(
        'That archive holds no entries.json — it is not a character pack.',
      );
    }
    return _decodePack(archive);
  }

  /// Reads [bytes] as a pack, or as a dex app's backup archive.
  ///
  /// Accepting both is what makes the exchange work in every direction
  /// without Tera having to know any other app by name: a dex backup is a zip
  /// with a `characters` table inside it, whatever the file happens to be
  /// called, and that is enough to lift the characters out of it.
  static Future<PackContents> readAny(Uint8List bytes) async {
    final archive = _open(bytes);
    if (archive.findFile(_entriesEntry) != null) return _decodePack(archive);
    if (archive.findFile('database.db') != null) {
      return _decodeDexBackup(archive);
    }
    throw const PackException(
      'That archive holds no characters — no entries.json and no database.',
    );
  }

  static Archive _open(Uint8List bytes) {
    try {
      return ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const PackException(
        'That file is not a character pack or a backup archive.',
      );
    }
  }

  static PackContents _decodePack(Archive archive) {
    final manifestFile = archive.findFile(_manifestEntry);
    if (manifestFile != null) {
      final Map<String, dynamic> manifest;
      try {
        manifest =
            jsonDecode(utf8.decode(manifestFile.content))
                as Map<String, dynamic>;
      } catch (_) {
        throw const PackException('The manifest in that pack is corrupt.');
      }
      if (manifest['format'] != formatId) {
        throw const PackException('That file is not a character pack.');
      }
      final version = (manifest['formatVersion'] as num?)?.toInt() ?? 0;
      if (version > formatVersion) {
        throw PackException(
          'That pack is in a newer format (version $version). '
          'Update Tera to read it.',
        );
      }
    }

    final Object? raw;
    try {
      raw = jsonDecode(utf8.decode(archive.findFile(_entriesEntry)!.content));
    } catch (_) {
      throw const PackException('The entry list in that pack is corrupt.');
    }
    if (raw is! List) {
      throw const PackException('The entry list in that pack is not a list.');
    }

    return PackContents(
      entries: [
        for (final item in raw)
          if (item is Map<String, dynamic>) PackEntry.fromJson(item),
      ],
      images: _imagesOf(archive),
    );
  }

  /// Lifts characters out of a dex backup by reading its `characters` table.
  /// The database is opened read-only from a scratch copy and never becomes
  /// Tera's own.
  static Future<PackContents> _decodeDexBackup(Archive archive) async {
    final temp = await getTemporaryDirectory();
    final path =
        '${temp.path}${Platform.pathSeparator}'
        'dex-read-${DateTime.now().millisecondsSinceEpoch}.db';
    final scratch = File(path);
    await scratch.writeAsBytes(archive.findFile('database.db')!.content);

    try {
      final Database source;
      try {
        source = sqlite3.open(path, mode: OpenMode.readOnly);
      } on SqliteException {
        throw const PackException('That backup could not be opened.');
      }
      try {
        final ResultSet rows;
        try {
          rows = source.select('SELECT * FROM characters ORDER BY id');
        } on SqliteException {
          throw const PackException(
            'That backup has no characters table in it.',
          );
        }
        return PackContents(
          entries: [for (final row in rows) _entryFromDexRow(row)],
          images: _imagesOf(archive),
        );
      } finally {
        source.dispose();
      }
    } finally {
      if (scratch.existsSync()) {
        try {
          scratch.deleteSync();
        } on FileSystemException {
          // A leftover scratch file in the cache is harmless.
        }
      }
    }
  }

  static PackEntry _entryFromDexRow(Row row) {
    List<String> tags() {
      final raw = row['tags'];
      if (raw is! String || raw.isEmpty) return const [];
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return [
            for (final tag in decoded)
              if (tag.toString().trim().isNotEmpty) tag.toString().trim(),
          ];
        }
      } on FormatException {
        // Older dex rows stored a comma-separated list.
        return raw
            .split(',')
            .map((tag) => tag.trim())
            .where((tag) => tag.isNotEmpty)
            .toList();
      }
      return const [];
    }

    DateTime? at(String column) {
      final value = row[column];
      return value is int
          ? DateTime.fromMillisecondsSinceEpoch(value)
          : null;
    }

    final image = row['image_path'];
    return PackEntry(
      name: (row['name'] as String?)?.trim() ?? '',
      species: row['species'] as String?,
      age: row['age']?.toString(),
      worldType: row['world_type'] as String?,
      element: row['element_type'] as String?,
      tags: tags(),
      loreMarkdown: row['lore'] as String?,
      image: image is String && image.isNotEmpty
          ? '$imagesPrefix${image.split(RegExp(r'[/\\]')).last}'
          : null,
      createdAt: at('created_at'),
      updatedAt: at('updated_at'),
    );
  }

  static Map<String, Uint8List> _imagesOf(Archive archive) => {
    for (final file in archive.files)
      if (file.isFile && file.name.startsWith(imagesPrefix))
        file.name: file.content,
  };
}

/// One character as it travels between apps.
///
/// Every field except [name] is optional: the apps that speak this format
/// disagree about which fields are mandatory, and a transfer must not fail
/// over a column the sender never had.
class PackEntry {
  const PackEntry({
    required this.name,
    this.species,
    this.age,
    this.worldType,
    this.element,
    this.tags = const [],
    this.loreMarkdown,
    this.image,
    this.extra = const {},
    this.unmapped = const {},
    this.createdAt,
    this.updatedAt,
  });

  final String name;
  final String? species;

  /// Text, not a number: Tera stores free text like "ageless" and the dex
  /// apps store an integer. Text is the only shape that survives both.
  final String? age;

  final String? worldType;

  /// No Tera column corresponds to this. It arrives as prose instead — see
  /// [packEntryToPartner].
  final String? element;

  final List<String> tags;
  final String? loreMarkdown;

  /// Entry name inside the pack's `images/` directory, or null.
  final String? image;

  /// Fields the sender had that this schema has no column for. Human-readable
  /// labels rather than identifiers, because the additive end writes them
  /// straight into prose.
  final Map<String, String> extra;

  /// Top-level keys this version of the format does not know about.
  ///
  /// A newer app may add fields to an entry. Tera is the additive end, so
  /// they are captured here and land in the description with everything else
  /// rather than being silently discarded on the way past.
  final Map<String, String> unmapped;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  static const _knownKeys = {
    'name',
    'species',
    'age',
    'worldType',
    'element',
    'tags',
    'loreMarkdown',
    'image',
    'extra',
    'createdAt',
    'updatedAt',
  };

  Map<String, Object?> toJson() => {
    'name': name,
    'species': species,
    'age': age,
    'worldType': worldType,
    'element': element,
    'tags': tags,
    'loreMarkdown': loreMarkdown,
    'image': image,
    'extra': extra,
    'createdAt': createdAt?.toUtc().toIso8601String(),
    'updatedAt': updatedAt?.toUtc().toIso8601String(),
  };

  factory PackEntry.fromJson(Map<String, dynamic> json) => PackEntry(
    name: (json['name'] as String?)?.trim() ?? '',
    species: json['species'] as String?,
    age: json['age']?.toString(),
    worldType: json['worldType'] as String?,
    element: json['element'] as String?,
    tags: [
      for (final tag in (json['tags'] as List?) ?? const [])
        if (tag.toString().trim().isNotEmpty) tag.toString().trim(),
    ],
    loreMarkdown: json['loreMarkdown'] as String?,
    image: json['image'] as String?,
    extra: {
      for (final e in ((json['extra'] as Map?) ?? const {}).entries)
        if (e.value != null && e.value.toString().trim().isNotEmpty)
          e.key.toString(): e.value.toString(),
    },
    unmapped: {
      for (final e in json.entries)
        if (!_knownKeys.contains(e.key) &&
            e.value != null &&
            e.value.toString().trim().isNotEmpty)
          e.key: e.value.toString(),
    },
    createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
    updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
  );
}

/// A decoded pack: the entries and the image bytes they point at.
class PackContents {
  const PackContents({required this.entries, required this.images});

  final List<PackEntry> entries;

  /// Archive entry name → bytes.
  final Map<String, Uint8List> images;

  bool get isEmpty => entries.isEmpty;
}

// ── Mapping ───────────────────────────────────────────────────────────────

/// Turns a [Partner] into a pack entry.
///
/// Tera's own extras — pronouns, gender, the relationship — have no column on
/// the receiving side. They travel in [PackEntry.extra] so that an app which
/// can hold them does, and one which cannot drops them cleanly instead of
/// failing on a field it does not recognise.
///
/// [imageEntry] is the name the avatar was filed under, or null. Only the
/// avatar travels: a partner's gallery is a body of work in its own right and
/// belongs to Tera, not to a single dex entry that has room for one picture.
PackEntry partnerToPackEntry(
  Partner partner, {
  String? imageEntry,
  String? relationshipName,
}) {
  final extra = <String, String>{};
  void add(String label, String? value) {
    final trimmed = value?.trim();
    if (trimmed != null && trimmed.isNotEmpty) extra[label] = trimmed;
  }

  add('Display name', partner.displayName);
  add('Gender', partner.gender);
  add('Pronouns', partner.pronouns);
  add('Relationship', partner.relationshipLabel ?? relationshipName);
  add('Variant', partner.variantName);
  if (partner.anniversary != null) {
    final date = partner.anniversary!;
    add(
      'Anniversary',
      '${date.year}-${date.month.toString().padLeft(2, '0')}'
          '-${date.day.toString().padLeft(2, '0')}',
    );
  }

  return PackEntry(
    name: partner.name,
    species: partner.race,
    age: partner.age,
    worldType: partner.worldName,
    // Deliberately absent: Tera has no element type. The receiving app fills
    // in its own default rather than being handed a guess.
    element: null,
    tags: partner.tags,
    loreMarkdown: storedBodyToMarkdown(partner.description),
    image: imageEntry,
    extra: extra,
    createdAt: partner.createdAt,
    updatedAt: partner.updatedAt,
  );
}

/// Turns a pack entry into a [Partner], folding everything Tera cannot store
/// in a column into the description.
///
/// This is the additive half of the exchange. An element type, a set of
/// pronouns, a field invented by a future version of the format — none of them
/// have anywhere to live in `partners`, and all of them are things somebody
/// wrote down on purpose. They are appended to the description as a short
/// labelled list under a rule, where they stay readable, searchable, and
/// editable instead of being thrown away at the door.
Partner packEntryToPartner(
  PackEntry entry, {
  required String userUuid,
  Uint8List? avatar,
}) {
  final details = <String, String>{
    if ((entry.element ?? '').trim().isNotEmpty) 'Element': entry.element!.trim(),
    ...entry.extra,
    ...entry.unmapped,
  };

  final body = StringBuffer(entry.loreMarkdown?.trim() ?? '');
  if (details.isNotEmpty) {
    if (body.isNotEmpty) body.write('\n\n---\n\n');
    for (final detail in details.entries) {
      body.writeln('- **${detail.key}:** ${detail.value}');
    }
  }

  final now = DateTime.now();
  return Partner()
    ..userUuid = userUuid
    ..name = entry.name.trim()
    ..race = _blankToNull(entry.species)
    ..age = _blankToNull(entry.age)
    ..worldName = _blankToNull(entry.worldType)
    ..tags = List<String>.from(entry.tags)
    ..description = markdownToStoredBody(body.toString().trim())
    ..avatar = avatar
    ..createdAt = entry.createdAt ?? now
    ..updatedAt = now;
}

String? _blankToNull(String? value) {
  final trimmed = value?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}

/// Filename-safe form of a partner name, for the pack's `images/` entries.
String packSlug(String name) {
  final slug = name
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.isEmpty ? 'partner' : slug;
}

class PackException implements Exception {
  const PackException(this.message);

  final String message;

  @override
  String toString() => message;
}
