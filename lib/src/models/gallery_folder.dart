/// A folder inside one partner's gallery. Folders nest: [parentId] is null at
/// the root and otherwise points at the folder this one sits in.
class GalleryFolder {
  /// SQLite rowid. 0 means not yet persisted.
  int id = 0;

  /// Owning Partner.id. Rows cascade-delete with the partner.
  late int partnerId;

  /// Enclosing folder, or null when this folder sits at the gallery root.
  int? parentId;

  late String name;

  DateTime createdAt = DateTime.now();
}

/// How deep folders may nest. Deep enough to organise, shallow enough that the
/// breadcrumb still fits on a phone.
const maxGalleryFolderDepth = 5;

/// Longest folder name the form accepts.
const maxGalleryFolderNameLength = 40;

/// Tags allowed on a single image.
const maxGalleryImageTags = 15;

/// The children of [parentId], A→Z. Pass null for the root.
List<GalleryFolder> foldersIn(List<GalleryFolder> folders, int? parentId) {
  final children = folders.where((f) => f.parentId == parentId).toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return children;
}

/// The chain from the root down to [folderId], outermost first. Empty at the
/// root. A folder whose parent has vanished simply starts the chain itself.
List<GalleryFolder> breadcrumbTo(List<GalleryFolder> folders, int? folderId) {
  final trail = <GalleryFolder>[];
  var current = folderId;
  // Bounded by the folder count so a cycle in hand-edited data can't hang us.
  for (var guard = 0; guard <= folders.length && current != null; guard++) {
    final folder = folders.where((f) => f.id == current).firstOrNull;
    if (folder == null) break;
    trail.insert(0, folder);
    current = folder.parentId;
  }
  return trail;
}

/// How deeply [folderId] is nested — 0 at the root, 1 for a top-level folder.
int folderDepth(List<GalleryFolder> folders, int? folderId) =>
    breadcrumbTo(folders, folderId).length;

/// [folderId] plus every folder beneath it, used to gather the images of a
/// whole branch. Pass null to get every folder id in the gallery.
Set<int> folderSubtree(List<GalleryFolder> folders, int? folderId) {
  final ids = <int>{?folderId};
  var frontier = <int?>[folderId];
  while (frontier.isNotEmpty) {
    final next = <int?>[];
    for (final parent in frontier) {
      for (final child in folders.where((f) => f.parentId == parent)) {
        if (ids.add(child.id)) {
          next.add(child.id);
        }
      }
    }
    frontier = next;
  }
  return ids;
}

/// True when [candidateParentId] sits inside [folderId] — the move that would
/// detach a branch from the tree, so the UI refuses it.
bool isDescendantOf(
  List<GalleryFolder> folders,
  int? candidateParentId,
  int folderId,
) {
  if (candidateParentId == null) return false;
  if (candidateParentId == folderId) return true;
  return breadcrumbTo(
    folders,
    candidateParentId,
  ).any((folder) => folder.id == folderId);
}
