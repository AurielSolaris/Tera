import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/partner.dart';
import '../../partner_providers.dart';
import '../../providers.dart';
import '../../services/character_pack_service.dart';
import '../../services/partner_image_service.dart';
import '../../theme/tera_theme.dart';

/// Character transfer — `/settings/transfer`.
///
/// Moves partners in and out as `.dexpack` files, the neutral format other
/// character apps read and write. This is not backup: a `.trbz` is the whole
/// of Tera and restoring one replaces everything, whereas a pack carries
/// characters and importing one only ever adds to what is already here.
///
/// Only the avatar travels with a partner. A gallery is a body of work in its
/// own right and belongs here; the apps on the other end of this exchange
/// hold one picture per character and have nowhere to put the rest.
class CharacterTransferPage extends ConsumerStatefulWidget {
  const CharacterTransferPage({super.key, this.initialFilePath});

  /// A file handed in from outside — tapped in a file manager rather than
  /// chosen here. It is read and reviewed as soon as the page opens, so the
  /// tap lands on the same confirmation screen the picker leads to.
  final String? initialFilePath;

  @override
  ConsumerState<CharacterTransferPage> createState() =>
      _CharacterTransferPageState();
}

class _CharacterTransferPageState
    extends ConsumerState<CharacterTransferPage> {
  bool _busy = false;

  /// Set once a file has been read and matched against the current roster.
  _ImportReview? _review;

  bool get _isMobile => Platform.isAndroid || Platform.isIOS;

  @override
  void initState() {
    super.initState();
    final path = widget.initialFilePath;
    if (path != null && path.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reviewFile(path));
    }
  }

  void _toast(String message, {bool success = false}) {
    if (!mounted) return;
    final colors = Theme.of(context).extension<TeraColors>()!;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: success ? colors.success : colors.error,
      ),
    );
  }

  // ── Export ──

  Future<void> _export() async {
    final partners = ref.read(partnersProvider);
    if (partners.isEmpty) {
      _toast('There are no partners to export yet.');
      return;
    }

    setState(() => _busy = true);
    try {
      final types = {
        for (final type in ref.read(relationshipTypesProvider))
          type.id: type.name,
      };

      final entries = <PackEntry>[];
      final images = <String, Uint8List>{};
      var index = 0;
      for (final partner in partners) {
        index++;
        String? imageEntry;
        final avatar = partner.avatar;
        if (avatar != null && avatar.isNotEmpty) {
          imageEntry =
              '${CharacterPack.imagesPrefix}'
              '${index.toString().padLeft(3, '0')}'
              '-${packSlug(partner.name)}.png';
          images[imageEntry] = avatar;
        }
        entries.add(
          partnerToPackEntry(
            partner,
            imageEntry: imageEntry,
            relationshipName: types[partner.relationshipTypeId],
          ),
        );
      }

      final bytes = CharacterPack.encode(entries, images);
      final outPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Save character pack',
        fileName: CharacterPack.suggestedFileName(),
        type: FileType.custom,
        allowedExtensions: const [CharacterPack.extension],
        // On mobile FilePicker writes the bytes itself; on desktop it hands
        // back a path for us to write to.
        bytes: _isMobile ? bytes : null,
      );
      if (outPath == null) return; // cancelled
      if (!_isMobile) await File(outPath).writeAsBytes(bytes, flush: true);

      _toast(
        'Packed ${entries.length} '
        '${entries.length == 1 ? 'partner' : 'partners'}.',
        success: true,
      );
    } catch (e) {
      _toast('Export failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Import ──

  Future<void> _pickAndReview() async {
    final picked = await FilePicker.platform.pickFiles(
      dialogTitle: 'Choose a character pack',
      withData: true,
    );
    if (picked == null) return; // cancelled

    final file = picked.files.single;
    final bytes =
        file.bytes ??
        (file.path != null ? await File(file.path!).readAsBytes() : null);
    if (bytes == null) {
      _toast('Could not read that file.');
      return;
    }
    await _reviewBytes(file.name, bytes);
  }

  /// Reads a file from disk and reviews it. The path arrives from a file
  /// manager, where there is no picker result to carry the bytes.
  Future<void> _reviewFile(String path) async {
    final file = File(path);
    if (!file.existsSync()) {
      _toast('That file is no longer there.');
      return;
    }
    await _reviewBytes(
      path.split(RegExp(r'[/\\]')).last,
      await file.readAsBytes(),
    );
  }

  Future<void> _reviewBytes(String fileName, Uint8List bytes) async {
    setState(() => _busy = true);
    try {
      final contents = await CharacterPack.readAny(bytes);
      if (contents.isEmpty) {
        _toast('There are no characters in that file.');
        return;
      }

      final existing = ref.read(partnersProvider);
      final byName = <String, Partner>{};
      for (final partner in existing) {
        byName.putIfAbsent(partner.name.trim().toLowerCase(), () => partner);
      }

      final fresh = <PackEntry>[];
      final conflicts = <_Conflict>[];
      for (final entry in contents.entries) {
        if (entry.name.trim().isEmpty) continue;
        final match = byName[entry.name.trim().toLowerCase()];
        if (match == null) {
          fresh.add(entry);
        } else {
          conflicts.add(_Conflict(entry, match));
        }
      }

      setState(() {
        _review = _ImportReview(
          fileName: fileName,
          contents: contents,
          fresh: fresh,
          conflicts: conflicts,
        );
      });
    } on PackException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast('Could not read that file: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _applyReview() async {
    final review = _review;
    final uuid = ref.read(profileProvider)?.uuid;
    if (review == null || uuid == null) return;

    setState(() => _busy = true);
    final notifier = ref.read(partnersProvider.notifier);
    var added = 0;
    var replaced = 0;
    var skipped = 0;

    try {
      Future<Partner> build(PackEntry entry) async {
        return packEntryToPartner(
          entry,
          userUuid: uuid,
          avatar: await _avatarFor(entry, review.contents),
        );
      }

      for (final entry in review.fresh) {
        notifier.save(await build(entry));
        added++;
      }

      for (final conflict in review.conflicts) {
        switch (conflict.choice) {
          case _Choice.skip:
            skipped++;
          case _Choice.addNew:
            notifier.save(await build(conflict.incoming));
            added++;
          case _Choice.replace:
            final incoming = await build(conflict.incoming);
            final target = conflict.existing;
            // Everything the pack describes is overwritten; everything it
            // knows nothing about — the relationship, alarms, conversations,
            // the gallery — is left exactly where it was. A pack has no
            // opinion about those, so it does not get to clear them.
            target
              ..name = incoming.name
              ..race = incoming.race
              ..age = incoming.age
              ..worldName = incoming.worldName
              ..tags = incoming.tags
              ..description = incoming.description;
            if (incoming.avatar != null) target.avatar = incoming.avatar;
            notifier.save(target);
            replaced++;
        }
      }

      final parts = [
        if (added > 0) 'added $added',
        if (replaced > 0) 'updated $replaced',
        if (skipped > 0) 'skipped $skipped',
      ];
      final summary = parts.isEmpty
          ? 'Nothing was imported.'
          : '${parts.join(', ')}.';
      _toast(
        '${summary[0].toUpperCase()}${summary.substring(1)}',
        success: parts.isNotEmpty,
      );
      setState(() => _review = null);
    } catch (e) {
      _toast('Import failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Runs an incoming picture through the same pipeline a hand-picked avatar
  /// takes, so imported partners are stored exactly like every other one.
  Future<Uint8List?> _avatarFor(PackEntry entry, PackContents contents) async {
    final raw = entry.image == null ? null : contents.images[entry.image];
    if (raw == null || raw.isEmpty) return null;
    try {
      return await PartnerImageService.process(raw);
    } on InvalidImageError {
      return null; // Unreadable art is not a reason to lose the partner.
    } on SizeExceededError {
      return null;
    }
  }

  // ── Build ──

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final review = _review;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(review == null ? 'Characters' : 'Import characters'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (review != null) {
              setState(() => _review = null);
            } else {
              Navigator.of(context).pop();
            }
          },
        ),
      ),
      body: SafeArea(
        child: review == null
            ? _transferBody(colors)
            : _reviewBody(colors, review),
      ),
    );
  }

  Widget _transferBody(TeraColors colors) {
    final partners = ref.watch(partnersProvider);
    final withArt = partners.where((p) => p.avatar != null).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        Text(
          'Move partners between character apps',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: colors.text,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'A .dexpack holds characters rather than a database, so importing '
          'one adds to your roster instead of replacing it. Only a partner\'s '
          'avatar travels — galleries, conversations, and alarms stay here.',
          style: TextStyle(fontSize: 13, color: colors.textMuted),
        ),
        const SizedBox(height: 20),

        _TransferTile(
          colors: colors,
          icon: Icons.swap_horiz_outlined,
          title: 'Export to WaifuDex',
          subtitle:
              '${partners.length} '
              '${partners.length == 1 ? 'partner' : 'partners'}'
              '${withArt == 0 ? '' : ', $withArt with an avatar'}.',
          enabled: !_busy && partners.isNotEmpty,
          onTap: _export,
        ),
        const SizedBox(height: 10),
        _TransferTile(
          colors: colors,
          icon: Icons.person_add_alt_outlined,
          title: 'Import characters',
          subtitle:
              'Read a .dexpack, or another character app\'s backup archive.',
          enabled: !_busy,
          onTap: _pickAndReview,
        ),

        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Nothing is thrown away on the way in',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colors.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Other apps track things Tera has no field for — an element '
                'type, most often. Rather than drop them, they are written '
                'into the partner\'s description as a short labelled list, '
                'where you can read and edit them like anything else you '
                'wrote.',
                style: TextStyle(fontSize: 13, color: colors.textMuted),
              ),
            ],
          ),
        ),

        if (_busy) ...[
          const SizedBox(height: 24),
          const Center(child: CircularProgressIndicator()),
        ],
      ],
    );
  }

  Widget _reviewBody(TeraColors colors, _ImportReview review) {
    final incoming =
        review.fresh.length +
        review.conflicts.where((c) => c.choice != _Choice.skip).length;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            children: [
              Text(
                review.fileName,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: colors.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                review.conflicts.isEmpty
                    ? '${review.fresh.length} new '
                          '${review.fresh.length == 1 ? 'partner' : 'partners'}'
                          ', none of them already on your roster.'
                    : '${review.total} in the file · '
                          '${review.fresh.length} new · '
                          '${review.conflicts.length} already here',
                style: TextStyle(fontSize: 13, color: colors.textMuted),
              ),

              if (review.conflicts.isNotEmpty) ...[
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'ALREADY ON YOUR ROSTER',
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 1.1,
                          fontWeight: FontWeight.w600,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        for (final c in review.conflicts) {
                          c.choice = _Choice.skip;
                        }
                      }),
                      child: const Text('Skip all'),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        for (final c in review.conflicts) {
                          c.choice = _Choice.replace;
                        }
                      }),
                      child: const Text('Update all'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                for (final conflict in review.conflicts) ...[
                  _ConflictCard(
                    colors: colors,
                    conflict: conflict,
                    onChanged: (choice) =>
                        setState(() => conflict.choice = choice),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 8),
                Text(
                  'Update overwrites the name, race, age, world, tags, '
                  'description, and avatar from the file. The relationship, '
                  'gallery, alarms, and conversations you already have are '
                  'left alone — a pack says nothing about those.',
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _busy || incoming == 0 ? null : _applyReview,
              child: Text(
                incoming == 0
                    ? 'Nothing selected'
                    : 'Import $incoming '
                          '${incoming == 1 ? 'partner' : 'partners'}',
              ),
            ),
          ),
        ),
      ],
    );
  }
}

enum _Choice { skip, replace, addNew }

class _Conflict {
  _Conflict(this.incoming, this.existing);

  final PackEntry incoming;
  final Partner existing;

  /// Defaults to the choice that cannot lose anything already here.
  _Choice choice = _Choice.skip;
}

class _ImportReview {
  const _ImportReview({
    required this.fileName,
    required this.contents,
    required this.fresh,
    required this.conflicts,
  });

  final String fileName;
  final PackContents contents;
  final List<PackEntry> fresh;
  final List<_Conflict> conflicts;

  int get total => fresh.length + conflicts.length;
}

class _TransferTile extends StatelessWidget {
  const _TransferTile({
    required this.colors,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onTap,
  });

  final TeraColors colors;
  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? onTap : null,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              children: [
                Icon(icon, color: colors.primary),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: colors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: colors.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ConflictCard extends StatelessWidget {
  const _ConflictCard({
    required this.colors,
    required this.conflict,
    required this.onChanged,
  });

  final TeraColors colors;
  final _Conflict conflict;
  final ValueChanged<_Choice> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            conflict.existing.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colors.text,
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<_Choice>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12)),
            ),
            segments: const [
              ButtonSegment(value: _Choice.skip, label: Text('Skip')),
              ButtonSegment(value: _Choice.replace, label: Text('Update')),
              ButtonSegment(value: _Choice.addNew, label: Text('Add new')),
            ],
            selected: {conflict.choice},
            onSelectionChanged: (selection) => onChanged(selection.first),
          ),
        ],
      ),
    );
  }
}
