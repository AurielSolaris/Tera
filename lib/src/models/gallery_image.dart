import 'dart:typed_data';

class GalleryImage {
  /// SQLite rowid. 0 means not yet persisted.
  int id = 0;

  /// Owning Partner.id. Rows cascade-delete with the partner.
  late int partnerId;

  /// Processed image bytes (max 1600px long side).
  late Uint8List bytes;

  String? caption;

  /// Free-form labels, lowercase. Every image saved before 0.3.0 reads back
  /// with an empty list.
  List<String> tags = [];

  /// Enclosing GalleryFolder.id, or null at the gallery root. Not a foreign
  /// key: an id whose folder has been deleted reads as the root rather than
  /// taking the picture down with it.
  int? folderId;

  DateTime createdAt = DateTime.now();
}

/// Search across captions and tags. Every whitespace-separated term must
/// match somewhere, so terms narrow rather than widen — the same rule the
/// lore hub search uses. A leading `#` matches tags only.
List<GalleryImage> searchGalleryImages(
  List<GalleryImage> images,
  String query,
) {
  final terms = query
      .trim()
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((term) => term.isNotEmpty)
      .toList();
  if (terms.isEmpty) return images;
  return images.where((image) {
    final caption = (image.caption ?? '').toLowerCase();
    final tags = image.tags.map((tag) => tag.toLowerCase()).toList();
    return terms.every((term) {
      if (term.startsWith('#') && term.length > 1) {
        final wanted = term.substring(1);
        return tags.any((tag) => tag.contains(wanted));
      }
      return caption.contains(term) || tags.any((tag) => tag.contains(term));
    });
  }).toList();
}

/// Every tag in use, most-used first then A→Z — the filter chip row.
List<String> galleryTagIndex(List<GalleryImage> images) {
  final counts = <String, int>{};
  for (final image in images) {
    for (final tag in image.tags) {
      counts[tag] = (counts[tag] ?? 0) + 1;
    }
  }
  final tags = counts.keys.toList()
    ..sort((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);
      return byCount != 0 ? byCount : a.compareTo(b);
    });
  return tags;
}

/// Normalises a typed tag: trimmed, lowercase, no leading `#`. Returns null
/// when nothing usable is left.
String? normalizeGalleryTag(String raw) {
  final tag = raw.trim().replaceFirst(RegExp(r'^#+'), '').trim().toLowerCase();
  if (tag.isEmpty || tag.length > 24) return null;
  return tag;
}
