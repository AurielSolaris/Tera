import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/gallery_folder.dart';
import '../../models/gallery_image.dart';
import '../../models/partner.dart';
import '../../partner_providers.dart';
import '../../services/partner_image_service.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';

/// What can be done to one picture, from any of the three entry points:
/// right-click, long-press, or the ⋮ in the fullscreen viewer.
enum ImageAction {
  caption(Icons.notes_outlined, 'Caption'),
  tags(Icons.sell_outlined, 'Tags'),
  move(Icons.drive_file_move_outlined, 'Move to folder'),
  delete(Icons.delete_outline, 'Delete');

  const ImageAction(this.icon, this.label);

  final IconData icon;
  final String label;
}

enum FolderAction { open, rename, move, delete }

/// One row of a gallery context menu.
typedef GalleryMenuEntry<T> = ({
  T value,
  IconData icon,
  String label,
  String? subtitle,
  bool isDestructive,
});

/// Shows [entries] the way the platform expects, and returns what was picked.
///
/// A right-click passes the pointer's global [position] and gets a menu
/// anchored to the cursor. Everything else gets a bottom sheet on touch
/// platforms and a popup on desktop, where a sheet sliding up from the bottom
/// of a large window for a right-click would feel wrong.
Future<T?> showGalleryMenu<T>(
  BuildContext context, {
  required List<GalleryMenuEntry<T>> entries,
  Offset? position,
}) {
  final colors = Theme.of(context).extension<TeraColors>()!;
  final platform = Theme.of(context).platform;
  final isDesktop =
      platform == TargetPlatform.windows ||
      platform == TargetPlatform.linux ||
      platform == TargetPlatform.macOS;

  Color? colorFor(GalleryMenuEntry<T> entry) =>
      entry.isDestructive ? colors.error : null;

  if (position != null || isDesktop) {
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    final anchor =
        position ??
        (context.findRenderObject() as RenderBox?)?.localToGlobal(
          Offset.zero,
        ) ??
        Offset.zero;
    final size = overlay?.size ?? MediaQuery.sizeOf(context);
    return showMenu<T>(
      context: context,
      position: RelativeRect.fromLTRB(
        anchor.dx,
        anchor.dy,
        size.width - anchor.dx,
        size.height - anchor.dy,
      ),
      items: [
        for (final entry in entries)
          PopupMenuItem<T>(
            value: entry.value,
            child: Row(
              children: [
                Icon(entry.icon, size: 18, color: colorFor(entry)),
                const SizedBox(width: 12),
                Text(entry.label, style: TextStyle(color: colorFor(entry))),
              ],
            ),
          ),
      ],
    );
  }

  return showModalBottomSheet<T>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in entries)
            ListTile(
              leading: Icon(entry.icon, color: colorFor(entry)),
              title: Text(entry.label),
              subtitle: entry.subtitle == null ? null : Text(entry.subtitle!),
              onTap: () => Navigator.of(sheetContext).pop(entry.value),
            ),
        ],
      ),
    ),
  );
}

/// Per-partner image gallery — `/partner/:id/gallery`.
///
/// Pictures live in a folder tree, carry tags, and can be searched. A gallery
/// from before 0.3.0 opens as a flat root folder with untagged images, which
/// is exactly how it looked then.
///
/// Every action on a picture or folder is reachable three ways: right-click
/// (desktop), long-press (touch), and — for a picture you have opened — the ⋮
/// in the viewer's app bar.
class PartnerGalleryPage extends ConsumerStatefulWidget {
  const PartnerGalleryPage({super.key, required this.partnerId});

  final int partnerId;

  @override
  ConsumerState<PartnerGalleryPage> createState() => _PartnerGalleryPageState();
}

class _PartnerGalleryPageState extends ConsumerState<PartnerGalleryPage> {
  final _search = TextEditingController();

  List<GalleryImage> _images = [];
  List<GalleryFolder> _folders = [];

  /// Folder currently open, or null at the root.
  int? _folderId;
  String _query = '';

  /// Tags the user has ticked. An image must carry all of them.
  Set<String> _activeTags = {};

  bool _importing = false;

  Partner? get _partner {
    for (final p in ref.read(partnersProvider)) {
      if (p.id == widget.partnerId) return p;
    }
    return null;
  }

  /// Searching or filtering looks through the whole gallery, not just the
  /// folder you happen to be standing in — otherwise a tag you know exists
  /// would come back empty.
  bool get _isSearching => _query.trim().isNotEmpty || _activeTags.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() {
    final images = ref.read(galleryStoreProvider).forPartner(widget.partnerId);
    final folders = ref
        .read(galleryFolderStoreProvider)
        .forPartner(widget.partnerId);
    setState(() {
      _images = images;
      _folders = folders;
      // The open folder may have just been deleted.
      if (_folderId != null && !folders.any((f) => f.id == _folderId)) {
        _folderId = null;
      }
      // Drop filters for tags nobody uses any more.
      final live = images.expand((image) => image.tags).toSet();
      _activeTags = _activeTags.intersection(live);
    });
  }

  /// Images shown right now: the open folder's contents, or the whole gallery
  /// when a search or tag filter is on.
  List<GalleryImage> get _visibleImages {
    var images = _images;
    if (!_isSearching) {
      images = images
          .where((image) => _resolvedFolder(image) == _folderId)
          .toList();
    } else {
      images = searchGalleryImages(images, _query);
      if (_activeTags.isNotEmpty) {
        images = images
            .where((image) => _activeTags.every(image.tags.contains))
            .toList();
      }
    }
    return images;
  }

  /// An image whose folder has been deleted out from under it shows at the
  /// root rather than disappearing.
  int? _resolvedFolder(GalleryImage image) {
    final id = image.folderId;
    if (id == null) return null;
    return _folders.any((f) => f.id == id) ? id : null;
  }

  List<GalleryFolder> get _visibleFolders =>
      _isSearching ? const [] : foldersIn(_folders, _folderId);

  /// How many pictures sit in a folder, counting its subfolders.
  int _countIn(GalleryFolder folder) {
    final subtree = folderSubtree(_folders, folder.id);
    return _images
        .where((image) => subtree.contains(_resolvedFolder(image)))
        .length;
  }

  // ── Images ──

  Future<void> _addImages() async {
    final files = await ImagePicker().pickMultiImage();
    if (files.isEmpty || !mounted) return;
    setState(() => _importing = true);
    // Land new pictures in the folder the user is looking at.
    final destination = _isSearching ? null : _folderId;
    var added = 0;
    var rejected = 0;
    final store = ref.read(galleryStoreProvider);
    for (final file in files) {
      final ext = file.name.split('.').last.toLowerCase();
      if (!PartnerImageService.allowedExtensions.contains(ext)) {
        rejected++;
        continue;
      }
      try {
        final bytes = await PartnerImageService.processGallery(
          await file.readAsBytes(),
        );
        store.save(
          GalleryImage()
            ..partnerId = widget.partnerId
            ..folderId = destination
            ..bytes = bytes,
        );
        added++;
      } on SizeExceededError {
        rejected++;
      } on InvalidImageError {
        rejected++;
      }
    }
    if (!mounted) return;
    setState(() => _importing = false);
    _reload();
    final note = rejected > 0 ? ' ($rejected skipped)' : '';
    showTeraToast(
      context,
      added == 1 ? '1 image added.$note' : '$added images added.$note',
      success: added > 0,
    );
  }

  /// Returns true once the image is actually gone, so the fullscreen viewer
  /// knows to drop it.
  Future<bool> _confirmDeleteImage(GalleryImage image) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: const Text('Delete this image? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return false;
    ref.read(galleryStoreProvider).delete(image.id);
    _reload();
    showTeraToast(context, 'Image removed.', success: true);
    return true;
  }

  Future<void> _editCaption(GalleryImage image) async {
    final controller = TextEditingController(text: image.caption ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Caption'),
        content: TextField(
          controller: controller,
          maxLength: 120,
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true && mounted) {
      final text = controller.text.trim();
      image.caption = text.isEmpty ? null : text;
      ref.read(galleryStoreProvider).save(image);
      _reload();
    }
    controller.dispose();
  }

  Future<void> _editTags(GalleryImage image) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) =>
          _TagEditorDialog(image: image, suggestions: galleryTagIndex(_images)),
    );
    if (saved == true && mounted) {
      ref.read(galleryStoreProvider).save(image);
      _reload();
    }
  }

  Future<void> _moveImage(GalleryImage image) async {
    final destination = await _pickFolder(
      title: 'Move image to',
      currentId: _resolvedFolder(image),
    );
    if (destination == null || !mounted) return;
    image.folderId = destination.id;
    ref.read(galleryStoreProvider).save(image);
    _reload();
    showTeraToast(
      context,
      destination.id == null
          ? 'Moved to the gallery root.'
          : 'Moved to "${destination.name}".',
      success: true,
    );
  }

  /// Runs one image action. Returns true when the image no longer exists.
  Future<bool> _runImageAction(GalleryImage image, ImageAction action) async {
    switch (action) {
      case ImageAction.caption:
        await _editCaption(image);
      case ImageAction.tags:
        await _editTags(image);
      case ImageAction.move:
        await _moveImage(image);
      case ImageAction.delete:
        return _confirmDeleteImage(image);
    }
    return false;
  }

  /// Opens the image menu. [position] is the pointer's global position on a
  /// right-click, which anchors the menu to the cursor the way a desktop
  /// context menu should.
  Future<void> _showImageMenu(GalleryImage image, {Offset? position}) async {
    final action = await showGalleryMenu<ImageAction>(
      context,
      position: position,
      entries: [
        for (final action in ImageAction.values)
          (
            value: action,
            icon: action.icon,
            label: action.label,
            subtitle: action == ImageAction.tags && image.tags.isNotEmpty
                ? image.tags.map((t) => '#$t').join('  ')
                : null,
            isDestructive: action == ImageAction.delete,
          ),
      ],
    );
    if (action != null && mounted) await _runImageAction(image, action);
  }

  // ── Folders ──

  Future<void> _createFolder() async {
    if (folderDepth(_folders, _folderId) >= maxGalleryFolderDepth) {
      showTeraToast(context, 'Folders nest up to $maxGalleryFolderDepth deep.');
      return;
    }
    final name = await _askFolderName();
    if (name == null || !mounted) return;
    ref
        .read(galleryFolderStoreProvider)
        .save(
          GalleryFolder()
            ..partnerId = widget.partnerId
            ..parentId = _folderId
            ..name = name,
        );
    _reload();
    showTeraToast(context, 'Folder "$name" created.', success: true);
  }

  Future<void> _renameFolder(GalleryFolder folder) async {
    final name = await _askFolderName(initial: folder.name);
    if (name == null || !mounted) return;
    folder.name = name;
    ref.read(galleryFolderStoreProvider).save(folder);
    _reload();
  }

  Future<String?> _askFolderName({String? initial}) async {
    final controller = TextEditingController(text: initial ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(initial == null ? 'New folder' : 'Rename folder'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: maxGalleryFolderNameLength,
          decoration: const InputDecoration(labelText: 'Name'),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: Text(initial == null ? 'Create' : 'Rename'),
          ),
        ],
      ),
    );
    controller.dispose();
    return (name == null || name.isEmpty) ? null : name;
  }

  Future<void> _moveFolder(GalleryFolder folder) async {
    final destination = await _pickFolder(
      title: 'Move folder into',
      currentId: folder.parentId,
      excluding: folder,
    );
    if (destination == null || !mounted) return;
    folder.parentId = destination.id;
    ref.read(galleryFolderStoreProvider).save(folder);
    _reload();
    showTeraToast(context, 'Folder moved.', success: true);
  }

  /// Deleting a folder never deletes pictures — everything inside moves up to
  /// where the folder used to be.
  void _confirmDeleteFolder(GalleryFolder folder) {
    final count = _countIn(folder);
    final parent = folder.parentId;
    final parentName = parent == null
        ? 'the gallery root'
        : '"${_folders.where((f) => f.id == parent).firstOrNull?.name ?? 'the parent folder'}"';
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(
          count == 0
              ? 'Delete the empty folder "${folder.name}"?'
              : 'Delete "${folder.name}"? Its $count '
                    '${count == 1 ? 'picture' : 'pictures'} and any '
                    'subfolders move to $parentName — nothing is lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              final folderStore = ref.read(galleryFolderStoreProvider);
              ref.read(galleryStoreProvider).moveAll(folder.id, parent);
              folderStore.reparentChildren(folder.id, parent);
              folderStore.delete(folder.id);
              _reload();
              showTeraToast(context, 'Folder deleted.', success: true);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _showFolderMenu(GalleryFolder folder, {Offset? position}) async {
    final action = await showGalleryMenu<FolderAction>(
      context,
      position: position,
      entries: [
        (
          value: FolderAction.open,
          icon: Icons.folder_open_outlined,
          label: 'Open',
          subtitle: null,
          isDestructive: false,
        ),
        (
          value: FolderAction.rename,
          icon: Icons.drive_file_rename_outline,
          label: 'Rename',
          subtitle: null,
          isDestructive: false,
        ),
        (
          value: FolderAction.move,
          icon: Icons.drive_file_move_outlined,
          label: 'Move',
          subtitle: null,
          isDestructive: false,
        ),
        (
          value: FolderAction.delete,
          icon: Icons.delete_outline,
          label: 'Delete',
          subtitle: 'Contents move up, nothing is deleted.',
          isDestructive: true,
        ),
      ],
    );
    if (action == null || !mounted) return;
    switch (action) {
      case FolderAction.open:
        setState(() => _folderId = folder.id);
      case FolderAction.rename:
        await _renameFolder(folder);
      case FolderAction.move:
        await _moveFolder(folder);
      case FolderAction.delete:
        _confirmDeleteFolder(folder);
    }
  }

  /// Folder chooser. Returns a `(id, name)` record — null id means the root —
  /// or null when the user backs out. [excluding] and its descendants are
  /// left out, since a folder cannot be moved inside itself.
  Future<({int? id, String name})?> _pickFolder({
    required String title,
    required int? currentId,
    GalleryFolder? excluding,
  }) {
    final candidates = _folders.where((folder) {
      if (excluding == null) return true;
      return folder.id != excluding.id &&
          !isDescendantOf(_folders, folder.id, excluding.id);
    }).toList();

    return showDialog<({int? id, String name})>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(title),
        children: [
          SimpleDialogOption(
            onPressed: currentId == null
                ? null
                : () => Navigator.of(
                    dialogContext,
                  ).pop((id: null, name: 'Gallery')),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: currentId != null,
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Gallery root'),
            ),
          ),
          for (final folder in candidates)
            SimpleDialogOption(
              onPressed: folder.id == currentId
                  ? null
                  : () => Navigator.of(
                      dialogContext,
                    ).pop((id: folder.id, name: folder.name)),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                enabled: folder.id != currentId,
                leading: const Icon(Icons.folder_outlined),
                title: Text(_folderPath(folder)),
              ),
            ),
        ],
      ),
    );
  }

  String _folderPath(GalleryFolder folder) =>
      breadcrumbTo(_folders, folder.id).map((f) => f.name).join(' / ');

  // ── View ──

  void _openViewer(List<GalleryImage> images, int startIndex) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => _GalleryViewer(
          images: images,
          startIndex: startIndex,
          onAction: _runImageAction,
        ),
      ),
    );
  }

  void _clearFilters() {
    setState(() {
      _search.clear();
      _query = '';
      _activeTags = {};
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final partner = _partner;
    final images = _visibleImages;
    final folders = _visibleFolders;
    final trail = breadcrumbTo(_folders, _folderId);
    final allTags = galleryTagIndex(_images);
    final isEmptyGallery = _images.isEmpty && _folders.isEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(partner == null ? 'Gallery' : '${partner.name} — Gallery'),
        actions: [
          if (!isEmptyGallery)
            IconButton(
              tooltip: 'New folder',
              icon: const Icon(Icons.create_new_folder_outlined),
              onPressed: _createFolder,
            ),
        ],
      ),
      body: SafeArea(
        child: isEmptyGallery
            ? _EmptyGallery(importing: _importing, onAdd: _addImages)
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: TextField(
                      controller: _search,
                      onChanged: (value) => setState(() => _query = value),
                      decoration: InputDecoration(
                        labelText: 'Search captions and #tags...',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _isSearching
                            ? IconButton(
                                tooltip: 'Clear',
                                icon: const Icon(Icons.close),
                                onPressed: _clearFilters,
                              )
                            : null,
                      ),
                    ),
                  ),
                  if (allTags.isNotEmpty)
                    SizedBox(
                      height: 48,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        itemCount: allTags.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 6),
                        itemBuilder: (context, index) {
                          final tag = allTags[index];
                          final selected = _activeTags.contains(tag);
                          return FilterChip(
                            label: Text('#$tag'),
                            selected: selected,
                            onSelected: (on) => setState(() {
                              _activeTags = {..._activeTags};
                              if (on) {
                                _activeTags.add(tag);
                              } else {
                                _activeTags.remove(tag);
                              }
                            }),
                          );
                        },
                      ),
                    ),
                  if (!_isSearching && trail.isNotEmpty)
                    _Breadcrumb(
                      trail: trail,
                      onOpen: (id) => setState(() => _folderId = id),
                    ),
                  if (_isSearching)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          images.isEmpty
                              ? 'Nothing matches.'
                              : '${images.length} '
                                    '${images.length == 1 ? 'match' : 'matches'} '
                                    'across every folder.',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.textMuted,
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: folders.isEmpty && images.isEmpty
                        ? _EmptyFolder(
                            searching: _isSearching,
                            onClear: _clearFilters,
                            onAdd: _importing ? null : _addImages,
                          )
                        : GridView(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 180,
                                  mainAxisSpacing: 8,
                                  crossAxisSpacing: 8,
                                ),
                            children: [
                              for (final folder in folders)
                                _FolderTile(
                                  key: ValueKey('folder-${folder.id}'),
                                  folder: folder,
                                  count: _countIn(folder),
                                  onTap: () =>
                                      setState(() => _folderId = folder.id),
                                  onMenu: (at) =>
                                      _showFolderMenu(folder, position: at),
                                ),
                              for (final (index, image) in images.indexed)
                                _ImageTile(
                                  key: ValueKey('image-${image.id}'),
                                  image: image,
                                  position: index + 1,
                                  onTap: () => _openViewer(images, index),
                                  onMenu: (at) =>
                                      _showImageMenu(image, position: at),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
      ),
      floatingActionButton: isEmptyGallery
          ? null
          : FloatingActionButton.extended(
              onPressed: _importing ? null : _addImages,
              backgroundColor: colors.primaryContainer,
              foregroundColor: colors.text,
              icon: _importing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      Icons.add_photo_alternate_outlined,
                      color: colors.primary,
                    ),
              label: const Text('Add Images'),
            ),
    );
  }
}

class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb({required this.trail, required this.onOpen});

  final List<GalleryFolder> trail;
  final void Function(int? folderId) onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        children: [
          _Crumb(label: 'Gallery', onTap: () => onOpen(null)),
          for (final folder in trail) ...[
            Icon(Icons.chevron_right, size: 16, color: colors.textMuted),
            _Crumb(
              label: folder.name,
              isLast: folder.id == trail.last.id,
              onTap: () => onOpen(folder.id),
            ),
          ],
        ],
      ),
    );
  }
}

class _Crumb extends StatelessWidget {
  const _Crumb({required this.label, required this.onTap, this.isLast = false});

  final String label;
  final VoidCallback onTap;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return InkWell(
      onTap: isLast ? null : onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isLast ? FontWeight.w700 : FontWeight.w500,
            color: isLast ? colors.text : colors.primary,
          ),
        ),
      ),
    );
  }
}

/// Adds right-click to a tile. Long-press stays on the tile's own [InkWell],
/// which keeps its ripple and avoids two recognisers firing on one press.
///
/// This is registered on every platform rather than behind a check: a mouse
/// attached to an Android tablet, or a Chromebook, gets the same right-click
/// as Windows does, and a touchscreen laptop keeps long-press. Only how the
/// menu is *drawn* varies — see [showGalleryMenu].
class _ContextMenuRegion extends StatelessWidget {
  const _ContextMenuRegion({required this.onMenu, required this.child});

  final void Function(Offset? position) onMenu;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.deferToChild,
      onSecondaryTapDown: (details) => onMenu(details.globalPosition),
      child: child,
    );
  }
}

class _FolderTile extends StatelessWidget {
  const _FolderTile({
    super.key,
    required this.folder,
    required this.count,
    required this.onTap,
    required this.onMenu,
  });

  final GalleryFolder folder;
  final int count;
  final VoidCallback onTap;
  final void Function(Offset? position) onMenu;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Semantics(
      button: true,
      label:
          'Folder ${folder.name}, $count '
          '${count == 1 ? 'picture' : 'pictures'}. Double-tap to open, '
          'long-press for options.',
      child: _ContextMenuRegion(
        onMenu: onMenu,
        child: Material(
          color: colors.surfaceVariant,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onTap,
            onLongPress: () => onMenu(null),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.folder_rounded, size: 44, color: colors.primary),
                  const SizedBox(height: 8),
                  Text(
                    folder.name,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    count == 1 ? '1 picture' : '$count pictures',
                    style: TextStyle(fontSize: 11, color: colors.textMuted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ImageTile extends StatelessWidget {
  const _ImageTile({
    super.key,
    required this.image,
    required this.position,
    required this.onTap,
    required this.onMenu,
  });

  final GalleryImage image;
  final int position;
  final VoidCallback onTap;
  final void Function(Offset? position) onMenu;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Semantics(
      image: true,
      label: [
        image.caption ?? 'Gallery image $position',
        if (image.tags.isNotEmpty) 'Tagged ${image.tags.join(', ')}',
        'Long-press for options',
      ].join('. '),
      child: _ContextMenuRegion(
        onMenu: onMenu,
        child: InkWell(
          onTap: onTap,
          onLongPress: () => onMenu(null),
          borderRadius: BorderRadius.circular(12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.memory(
                  image.bytes,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                ),
                if (image.tags.isNotEmpty)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            colors.text.withValues(alpha: 0),
                            colors.text.withValues(alpha: 0.65),
                          ],
                        ),
                      ),
                      child: Text(
                        image.tags.map((tag) => '#$tag').join(' '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colors.background,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyGallery extends StatelessWidget {
  const _EmptyGallery({required this.importing, required this.onAdd});

  final bool importing;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('\u{1F30C}', style: TextStyle(fontSize: 40)),
          const SizedBox(height: 16),
          Text(
            'No images yet.',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: colors.text,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Add them when you are ready.',
            style: TextStyle(fontSize: 14, color: colors.textMuted),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: importing ? null : onAdd,
            child: importing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('+ Add Images'),
          ),
        ],
      ),
    );
  }
}

class _EmptyFolder extends StatelessWidget {
  const _EmptyFolder({
    required this.searching,
    required this.onClear,
    required this.onAdd,
  });

  final bool searching;
  final VoidCallback onClear;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              searching
                  ? 'No pictures match your search.'
                  : 'This folder is empty.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textMuted),
            ),
            const SizedBox(height: 12),
            if (searching)
              OutlinedButton(
                onPressed: onClear,
                child: const Text('Clear Search'),
              )
            else
              OutlinedButton(
                onPressed: onAdd,
                child: const Text('+ Add Images'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Tag editor for one image. Edits [image] in place; the caller persists it
/// when this pops true.
class _TagEditorDialog extends StatefulWidget {
  const _TagEditorDialog({required this.image, required this.suggestions});

  final GalleryImage image;
  final List<String> suggestions;

  @override
  State<_TagEditorDialog> createState() => _TagEditorDialogState();
}

class _TagEditorDialogState extends State<_TagEditorDialog> {
  final _input = TextEditingController();
  late List<String> _tags = List.of(widget.image.tags);
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _add(String raw) {
    final tag = normalizeGalleryTag(raw);
    if (tag == null) {
      setState(() => _error = 'Tags are 1–24 characters.');
      return;
    }
    if (_tags.length >= maxGalleryImageTags) {
      setState(() => _error = 'Up to $maxGalleryImageTags tags per image.');
      return;
    }
    setState(() {
      _error = null;
      if (!_tags.contains(tag)) _tags = [..._tags, tag];
      _input.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final unused = widget.suggestions
        .where((tag) => !_tags.contains(tag))
        .take(12)
        .toList();

    return AlertDialog(
      title: const Text('Tags'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_tags.isEmpty)
              Text(
                'No tags yet.',
                style: TextStyle(fontSize: 13, color: colors.textMuted),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final tag in _tags)
                    InputChip(
                      label: Text('#$tag'),
                      onDeleted: () =>
                          setState(() => _tags = [..._tags]..remove(tag)),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    autofocus: true,
                    onSubmitted: _add,
                    decoration: InputDecoration(
                      labelText: 'Add a tag',
                      errorText: _error,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: () => _add(_input.text),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (unused.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Already used',
                style: TextStyle(fontSize: 12, color: colors.textMuted),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final tag in unused)
                    ActionChip(
                      label: Text('#$tag'),
                      onPressed: () => _add(tag),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            widget.image.tags = _tags;
            Navigator.of(context).pop(true);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// Fullscreen swipeable viewer with pinch-to-zoom.
///
/// Carries the same actions as the grid, reachable from the ⋮ in the app bar
/// or by right-clicking the picture — so you never have to back out to
/// caption, tag, move, or delete what you are looking at.
class _GalleryViewer extends StatefulWidget {
  const _GalleryViewer({
    required this.images,
    required this.startIndex,
    required this.onAction,
  });

  final List<GalleryImage> images;
  final int startIndex;

  /// Runs the action and resolves true when the image was deleted.
  final Future<bool> Function(GalleryImage image, ImageAction action) onAction;

  @override
  State<_GalleryViewer> createState() => _GalleryViewerState();
}

class _GalleryViewerState extends State<_GalleryViewer> {
  late final PageController _controller = PageController(
    initialPage: widget.startIndex,
  );

  /// A local copy so a deletion can leave the viewer without disturbing the
  /// grid's list underneath.
  late final List<GalleryImage> _images = List.of(widget.images);
  late int _index = widget.startIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run(ImageAction action) async {
    final image = _images[_index];
    final deleted = await widget.onAction(image, action);
    if (!mounted) return;
    if (!deleted) {
      setState(() {}); // a new caption or tag to show
      return;
    }
    if (_images.length == 1) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _images.removeAt(_index);
      if (_index >= _images.length) _index = _images.length - 1;
    });
    // jumpToPage keeps the controller in step with the shortened list.
    _controller.jumpToPage(_index);
  }

  Future<void> _openMenu([Offset? position]) async {
    final image = _images[_index];
    final action = await showGalleryMenu<ImageAction>(
      context,
      position: position,
      entries: [
        for (final action in ImageAction.values)
          (
            value: action,
            icon: action.icon,
            label: action.label,
            subtitle: action == ImageAction.tags && image.tags.isNotEmpty
                ? image.tags.map((t) => '#$t').join('  ')
                : null,
            isDestructive: action == ImageAction.delete,
          ),
      ],
    );
    if (action != null && mounted) await _run(action);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final current = _images[_index];
    final caption = current.caption;
    return Scaffold(
      backgroundColor: colors.text, // near-black charcoal backdrop
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: colors.background,
        title: Text('${_index + 1} / ${_images.length}'),
        actions: [
          PopupMenuButton<ImageAction>(
            tooltip: 'Options',
            icon: const Icon(Icons.more_vert),
            onSelected: _run,
            itemBuilder: (context) => [
              for (final action in ImageAction.values)
                PopupMenuItem<ImageAction>(
                  value: action,
                  child: Row(
                    children: [
                      Icon(
                        action.icon,
                        size: 18,
                        color: action == ImageAction.delete
                            ? colors.error
                            : null,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        action.label,
                        style: TextStyle(
                          color: action == ImageAction.delete
                              ? colors.error
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _ContextMenuRegion(
              onMenu: _openMenu,
              child: PageView.builder(
                controller: _controller,
                onPageChanged: (i) => setState(() => _index = i),
                itemCount: _images.length,
                itemBuilder: (context, index) => InteractiveViewer(
                  maxScale: 6,
                  child: Center(
                    child: Image.memory(
                      _images[index].bytes,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (caption != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
              child: Text(
                caption,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: colors.background),
              ),
            ),
          if (current.tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 6, 24, 4),
              child: Text(
                current.tags.map((tag) => '#$tag').join('  '),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: colors.background.withValues(alpha: 0.75),
                ),
              ),
            ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
