import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/gallery_image.dart';
import '../../models/partner.dart';
import '../../partner_providers.dart';
import '../../services/partner_image_service.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';

/// Per-partner image gallery — `/partner/:id/gallery`.
class PartnerGalleryPage extends ConsumerStatefulWidget {
  const PartnerGalleryPage({super.key, required this.partnerId});

  final int partnerId;

  @override
  ConsumerState<PartnerGalleryPage> createState() => _PartnerGalleryPageState();
}

class _PartnerGalleryPageState extends ConsumerState<PartnerGalleryPage> {
  List<GalleryImage> _images = [];
  bool _importing = false;

  Partner? get _partner {
    for (final p in ref.read(partnersProvider)) {
      if (p.id == widget.partnerId) return p;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _images = ref.read(galleryStoreProvider).forPartner(widget.partnerId);
  }

  void _reload() {
    setState(() {
      _images = ref.read(galleryStoreProvider).forPartner(widget.partnerId);
    });
  }

  Future<void> _addImages() async {
    final files = await ImagePicker().pickMultiImage();
    if (files.isEmpty || !mounted) return;
    setState(() => _importing = true);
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

  void _confirmDelete(GalleryImage image) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: const Text('Delete this image? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              ref.read(galleryStoreProvider).delete(image.id);
              _reload();
              showTeraToast(context, 'Image removed.', success: true);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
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

  void _showImageMenu(GalleryImage image) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.notes_outlined),
            title: const Text('Caption'),
            onTap: () {
              Navigator.of(sheetContext).pop();
              _editCaption(image);
            },
          ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: colors.error),
            title: const Text('Delete'),
            onTap: () {
              Navigator.of(sheetContext).pop();
              _confirmDelete(image);
            },
          ),
        ],
      ),
    );
  }

  void _openViewer(int startIndex) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) =>
            _GalleryViewer(images: _images, startIndex: startIndex),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final partner = _partner;

    return Scaffold(
      appBar: AppBar(
        title: Text(partner == null ? 'Gallery' : '${partner.name} — Gallery'),
      ),
      body: SafeArea(
        child: _images.isEmpty
            ? Center(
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
                      onPressed: _importing ? null : _addImages,
                      child: _importing
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('+ Add Images'),
                    ),
                  ],
                ),
              )
            : GridView.builder(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 180,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemCount: _images.length,
                itemBuilder: (context, index) {
                  final image = _images[index];
                  return Semantics(
                    image: true,
                    label: image.caption ?? 'Gallery image ${index + 1}',
                    child: InkWell(
                      onTap: () => _openViewer(index),
                      onLongPress: () => _showImageMenu(image),
                      borderRadius: BorderRadius.circular(12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(
                          image.bytes,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
      floatingActionButton: _images.isEmpty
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

/// Fullscreen swipeable viewer with pinch-to-zoom.
class _GalleryViewer extends StatefulWidget {
  const _GalleryViewer({required this.images, required this.startIndex});

  final List<GalleryImage> images;
  final int startIndex;

  @override
  State<_GalleryViewer> createState() => _GalleryViewerState();
}

class _GalleryViewerState extends State<_GalleryViewer> {
  late final PageController _controller = PageController(
    initialPage: widget.startIndex,
  );
  late int _index = widget.startIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final caption = widget.images[_index].caption;
    return Scaffold(
      backgroundColor: colors.text, // near-black charcoal backdrop
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: colors.background,
        title: Text('${_index + 1} / ${widget.images.length}'),
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _controller,
              onPageChanged: (i) => setState(() => _index = i),
              itemCount: widget.images.length,
              itemBuilder: (context, index) => InteractiveViewer(
                maxScale: 6,
                child: Center(
                  child: Image.memory(
                    widget.images[index].bytes,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                  ),
                ),
              ),
            ),
          ),
          if (caption != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Text(
                caption,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: colors.background),
              ),
            ),
        ],
      ),
    );
  }
}
