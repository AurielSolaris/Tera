import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../data/tera_database.dart';

/// Written into every archive so an import can confirm the file really is a
/// Tera backup before it touches any live data.
const _archiveMagic = 'tera-backup';
const _archiveFormatVersion = 1;
const _dbEntryName = 'tera.db';
const _manifestEntryName = 'manifest.json';

/// The extension of a Tera backup archive: a plain zip, fancy name.
const trbzExtension = 'trbz';

/// Human-facing summary of a `.trbz`, shown before an import so the user knows
/// what they are about to overwrite.
class BackupManifest {
  const BackupManifest({
    required this.formatVersion,
    required this.appVersion,
    required this.createdAt,
    required this.counts,
  });

  final int formatVersion;
  final String appVersion;
  final DateTime createdAt;

  /// Table label → row count (partners, worlds, lore, …).
  final Map<String, int> counts;

  Map<String, dynamic> toJson() => {
    'magic': _archiveMagic,
    'formatVersion': formatVersion,
    'appVersion': appVersion,
    'createdAt': createdAt.toIso8601String(),
    'counts': counts,
  };

  factory BackupManifest.fromJson(Map<String, dynamic> json) {
    if (json['magic'] != _archiveMagic) {
      throw const FormatException('Not a Tera backup archive.');
    }
    return BackupManifest(
      formatVersion: (json['formatVersion'] as num?)?.toInt() ?? 0,
      appVersion: json['appVersion'] as String? ?? 'unknown',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      counts: {
        for (final e in (json['counts'] as Map? ?? const {}).entries)
          e.key as String: (e.value as num).toInt(),
      },
    );
  }
}

/// Packs [manifest] + [dbBytes] into a `.trbz` (zip) payload. Pure — no I/O —
/// so the archive format can be unit-tested directly.
Uint8List buildTrbz(BackupManifest manifest, Uint8List dbBytes) {
  final archive = Archive()
    ..addFile(
      ArchiveFile.string(
        _manifestEntryName,
        const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
      ),
    )
    ..addFile(ArchiveFile.bytes(_dbEntryName, dbBytes));
  return ZipEncoder().encodeBytes(archive);
}

/// Reads the manifest from a `.trbz` payload. Throws [FormatException] when the
/// bytes are not a valid Tera backup.
BackupManifest readTrbzManifest(Uint8List archiveBytes) {
  final entry = _decode(archiveBytes).findFile(_manifestEntryName);
  if (entry == null) {
    throw const FormatException('Archive has no manifest.');
  }
  return BackupManifest.fromJson(
    jsonDecode(utf8.decode(entry.content)) as Map<String, dynamic>,
  );
}

/// Extracts the embedded database bytes from a `.trbz` payload.
Uint8List readTrbzDatabase(Uint8List archiveBytes) {
  final entry = _decode(archiveBytes).findFile(_dbEntryName);
  if (entry == null) {
    throw const FormatException('Archive has no database.');
  }
  return entry.content;
}

Archive _decode(Uint8List bytes) {
  try {
    return ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const FormatException('File is not a valid .trbz archive.');
  }
}

/// Orchestrates backup export/import against the live [TeraDatabase].
class BackupService {
  BackupService(this._db, {this.appVersion = 'unknown'});

  final TeraDatabase _db;
  final String appVersion;

  /// Label shown in the manifest → table it counts.
  static const _countableTables = <String, String>{
    'partners': 'partners',
    'worlds': 'worlds',
    'lore': 'lores',
    'alarms': 'partner_alarms',
    'conversations': 'conversations',
    'messages': 'messages',
    'gallery images': 'gallery_images',
  };

  Map<String, int> _liveCounts() {
    final counts = <String, int>{};
    for (final entry in _countableTables.entries) {
      final rows = _db.db.select('SELECT COUNT(*) AS n FROM ${entry.value}');
      counts[entry.key] = rows.first['n'] as int;
    }
    return counts;
  }

  /// Builds a `.trbz` archive of the current database, in memory.
  Future<Uint8List> exportArchive() async {
    final tempDir = await getTemporaryDirectory();
    final snapshotPath =
        '${tempDir.path}${Platform.pathSeparator}'
        'tera-export-${DateTime.now().millisecondsSinceEpoch}.db';
    _db.exportSnapshot(snapshotPath);
    final snapshot = File(snapshotPath);
    try {
      final manifest = BackupManifest(
        formatVersion: _archiveFormatVersion,
        appVersion: appVersion,
        createdAt: DateTime.now(),
        counts: _liveCounts(),
      );
      return buildTrbz(manifest, await snapshot.readAsBytes());
    } finally {
      if (snapshot.existsSync()) snapshot.deleteSync();
    }
  }

  /// Reads (without applying) the manifest of an archive, for confirmation.
  BackupManifest inspect(Uint8List archiveBytes) =>
      readTrbzManifest(archiveBytes);

  /// Replaces all live data with the archive's database. Validates the file is
  /// a real, openable Tera backup before swapping anything in. Callers must
  /// reload every provider afterward.
  Future<void> importArchive(Uint8List archiveBytes) async {
    readTrbzManifest(archiveBytes); // throws if this isn't a Tera backup
    final dbBytes = readTrbzDatabase(archiveBytes);

    final tempDir = await getTemporaryDirectory();
    final incomingPath =
        '${tempDir.path}${Platform.pathSeparator}'
        'tera-import-${DateTime.now().millisecondsSinceEpoch}.db';
    final incoming = File(incomingPath);
    await incoming.writeAsBytes(dbBytes, flush: true);
    try {
      _validateDatabaseFile(incomingPath);
      _db.importReplace(incomingPath);
    } finally {
      if (incoming.existsSync()) incoming.deleteSync();
    }
  }

  /// Opens the candidate read-only to confirm it's a sound SQLite database
  /// with Tera's shape before we overwrite anything.
  void _validateDatabaseFile(String candidatePath) {
    final probe = sqlite3.open(candidatePath, mode: OpenMode.readOnly);
    try {
      final integrity = probe.select('PRAGMA integrity_check');
      final ok =
          integrity.isNotEmpty &&
          (integrity.first.values.first as String).toLowerCase() == 'ok';
      if (!ok) throw const FormatException('Backup database is corrupt.');
      // user_profiles is the app's anchor table; its absence means this isn't
      // a Tera database even if it is valid SQLite.
      probe.select('SELECT 1 FROM user_profiles LIMIT 1');
    } on SqliteException {
      throw const FormatException('This is not a Tera database.');
    } finally {
      probe.dispose();
    }
  }
}
