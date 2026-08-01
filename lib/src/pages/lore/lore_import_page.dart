import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../lore_providers.dart';
import '../../models/lore.dart';
import '../../models/partner.dart';
import '../../partner_providers.dart';
import '../../providers.dart';
import '../../services/lore_import_service.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';
import '../../world_providers.dart';

/// Import lore from a file or pasted Markdown — `/lore/import`.
///
/// Whatever comes in is converted to the same Quill Delta the rich-text
/// editor writes, so imported entries render as real headings, lists, and
/// emphasis and can be edited afterwards like anything else.
class LoreImportPage extends ConsumerStatefulWidget {
  const LoreImportPage({super.key});

  @override
  ConsumerState<LoreImportPage> createState() => _LoreImportPageState();
}

class _LoreImportPageState extends ConsumerState<LoreImportPage> {
  final _paste = TextEditingController();
  final _tagInput = TextEditingController();

  ParsedLoreSource? _source;
  LoreSplitMode _mode = LoreSplitMode.single;
  List<LoreDraft> _drafts = [];

  int? _attributionId;
  String? _worldRef;
  List<String> _tags = [];
  bool _pinned = false;

  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _paste.dispose();
    _tagInput.dispose();
    super.dispose();
  }

  void _adopt(ParsedLoreSource source) {
    // A world named in front matter only counts if it matches one that
    // exists; Tera never invents records the user didn't make.
    final worlds = ref.read(worldsProvider);
    final named = source.world?.trim().toLowerCase();
    final matched = named == null || named.isEmpty
        ? null
        : worlds
              .where((world) => world.name.toLowerCase() == named)
              .firstOrNull;

    setState(() {
      _source = source;
      _error = null;
      _mode = source.availableModes.first;
      _tags = List.of(source.tags);
      _worldRef = matched?.id.toString();
      _drafts = source.drafts(_mode);
    });
  }

  Future<void> _pickFile() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picked = await FilePicker.platform.pickFiles(
        dialogTitle: 'Choose a document',
        type: FileType.custom,
        allowedExtensions: loreImportExtensions,
        withData: true,
      );
      if (picked == null) return; // cancelled
      final file = picked.files.single;
      final bytes =
          file.bytes ??
          (file.path != null ? await File(file.path!).readAsBytes() : null);
      if (bytes == null) {
        setState(() => _error = 'That file could not be read.');
        return;
      }
      _adopt(parseLoreSource(file.name, bytes));
    } on LoreImportException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = 'That file could not be read — $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _usePasted() {
    final text = _paste.text;
    if (text.trim().isEmpty) {
      setState(() => _error = 'Paste some text first.');
      return;
    }
    try {
      _adopt(
        parseLoreSource('Pasted Markdown.md', utf8.encode(text)),
      );
    } on LoreImportException catch (e) {
      setState(() => _error = e.message);
    }
  }

  void _changeMode(LoreSplitMode mode) {
    final source = _source;
    if (source == null) return;
    setState(() {
      _mode = mode;
      _drafts = source.drafts(mode);
    });
  }

  void _addTag(String raw) {
    final tag = raw.trim().replaceFirst(RegExp(r'^#+'), '');
    if (tag.isEmpty) return;
    if (_tags.length >= 20) {
      showTeraToast(context, 'Up to 20 tags per lore entry.');
      return;
    }
    setState(() {
      if (!_tags.contains(tag)) _tags = [..._tags, tag];
      _tagInput.clear();
    });
  }

  Future<void> _renameDraft(int index) async {
    final controller = TextEditingController(text: _drafts[index].title);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Entry title'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 120,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true && mounted) {
      final title = controller.text.trim();
      if (title.isNotEmpty) setState(() => _drafts[index].title = title);
    }
    controller.dispose();
  }

  void _import() {
    final source = _source;
    if (source == null || _drafts.isEmpty) return;

    final partner = _attributionId;
    final scope = partner == null ? LoreScope.freestanding : LoreScope.baseOnly;
    final uuid = ref.read(profileProvider)?.uuid ?? '';
    final notifier = ref.read(loresProvider.notifier);

    for (final draft in _drafts) {
      notifier.save(
        Lore()
          ..userUuid = uuid
          ..title = draft.title
          ..subtitle = draft.subtitle
          ..content = draft.content
          ..format = LoreFormat.paragraph
          ..scope = scope
          ..partnerId = partner?.toString()
          ..variantPartnerId = null
          ..entityId = null
          ..worldId = _worldRef
          ..timelineDate = source.timeline
          ..tags = [..._tags, ...draft.tags.where((t) => !_tags.contains(t))]
          ..isPinned = _pinned
          ..sourceFile = source.fileName,
      );
    }

    final count = _drafts.length;
    context.pop();
    showTeraToast(
      context,
      count == 1
          ? '1 lore entry imported.'
          : '$count lore entries imported.',
      success: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final source = _source;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Import Lore'),
        actions: [
          if (source != null)
            TextButton(onPressed: _import, child: const Text('Import')),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colors.error.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _error!,
                      style: TextStyle(fontSize: 13, color: colors.text),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (source == null)
                  _SourcePicker(
                    busy: _busy,
                    paste: _paste,
                    onPickFile: _pickFile,
                    onUsePasted: _usePasted,
                  )
                else ...[
                  _SourceSummary(
                    source: source,
                    entryCount: _drafts.length,
                    onChange: () => setState(() {
                      _source = null;
                      _drafts = [];
                      _error = null;
                    }),
                  ),
                  const SizedBox(height: 20),
                  if (source.availableModes.length > 1) ...[
                    _Section('Split'),
                    const SizedBox(height: 10),
                    SegmentedButton<LoreSplitMode>(
                      segments: [
                        for (final mode in source.availableModes)
                          ButtonSegment(value: mode, label: Text(mode.label)),
                      ],
                      selected: {_mode},
                      showSelectedIcon: false,
                      onSelectionChanged: (selection) =>
                          _changeMode(selection.first),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _mode.description,
                      style: TextStyle(fontSize: 12, color: colors.textMuted),
                    ),
                    const SizedBox(height: 20),
                  ],
                  _Section(
                    _drafts.length == 1
                        ? 'One entry'
                        : '${_drafts.length} entries',
                  ),
                  const SizedBox(height: 10),
                  for (final (index, draft) in _drafts.indexed)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text(
                          draft.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: colors.text,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text(
                              '${draft.wordCount} words',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textMuted,
                              ),
                            ),
                            if (draft.preview.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                draft.preview,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.textMuted,
                                ),
                              ),
                            ],
                          ],
                        ),
                        trailing: IconButton(
                          tooltip: 'Rename',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _renameDraft(index),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  _Section('Attribution'),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int?>(
                    initialValue: _attributionId,
                    decoration: const InputDecoration(
                      labelText: 'Who is this lore about?',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('No one / Freestanding'),
                      ),
                      for (final partner in _basePartners)
                        DropdownMenuItem(
                          value: partner.id,
                          child: Text('Partner: ${partner.name}'),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _attributionId = value),
                  ),
                  const SizedBox(height: 12),
                  Builder(
                    builder: (context) {
                      final worlds = ref.watch(worldsProvider);
                      return DropdownButtonFormField<String?>(
                        initialValue: _worldRef,
                        decoration: const InputDecoration(
                          labelText: 'Belongs to a world?',
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text('Freestanding'),
                          ),
                          for (final world in worlds)
                            DropdownMenuItem(
                              value: world.id.toString(),
                              child: Text(world.name),
                            ),
                        ],
                        onChanged: (value) =>
                            setState(() => _worldRef = value),
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                  _Section('Organization'),
                  const SizedBox(height: 12),
                  Text(
                    'Applied to every entry from this import.',
                    style: TextStyle(fontSize: 12, color: colors.textMuted),
                  ),
                  const SizedBox(height: 8),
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
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _tagInput,
                          onSubmitted: _addTag,
                          decoration: const InputDecoration(labelText: 'Tags'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: () => _addTag(_tagInput.text),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _pinned,
                    onChanged: (value) =>
                        setState(() => _pinned = value ?? false),
                    title: const Text('Pin these to the top'),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _import,
                    child: Text(
                      _drafts.length == 1
                          ? 'Import 1 Entry'
                          : 'Import ${_drafts.length} Entries',
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Partner> get _basePartners =>
      ref.read(partnersProvider).where((partner) => !partner.isAlt).toList();
}

class _SourcePicker extends StatelessWidget {
  const _SourcePicker({
    required this.busy,
    required this.paste,
    required this.onPickFile,
    required this.onUsePasted,
  });

  final bool busy;
  final TextEditingController paste;
  final VoidCallback onPickFile;
  final VoidCallback onUsePasted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(Icons.description_outlined, size: 48, color: colors.primary),
        const SizedBox(height: 16),
        Text(
          'Bring in what you already wrote.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: colors.text,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Markdown, plain text, or a PDF. Headings, lists, and emphasis are '
          'kept — the entry stays editable afterwards.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: colors.textMuted),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: busy ? null : onPickFile,
          icon: busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.folder_open_outlined),
          label: const Text('Choose a File'),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(child: Divider(color: colors.border)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'or paste',
                style: TextStyle(fontSize: 12, color: colors.textMuted),
              ),
            ),
            Expanded(child: Divider(color: colors.border)),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: paste,
          maxLines: 10,
          minLines: 5,
          decoration: const InputDecoration(
            alignLabelWithHint: true,
            labelText: 'Markdown',
            helperText: 'Headings, lists, bold, links — all rendered.',
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onUsePasted,
          icon: const Icon(Icons.notes_outlined),
          label: const Text('Use This Text'),
        ),
        const SizedBox(height: 20),
        Text(
          'A PDF made of scans holds pictures of words, not words. There is '
          'nothing in one for Tera to read.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: colors.textMuted),
        ),
      ],
    );
  }
}

class _SourceSummary extends StatelessWidget {
  const _SourceSummary({
    required this.source,
    required this.entryCount,
    required this.onChange,
  });

  final ParsedLoreSource source;
  final int entryCount;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              source.kind == LoreSourceKind.pdf
                  ? Icons.picture_as_pdf_outlined
                  : Icons.article_outlined,
              color: colors.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    source.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      source.kind.label,
                      '${source.wordCount} words',
                      if (source.pages.isNotEmpty)
                        '${source.pages.length} '
                            '${source.pages.length == 1 ? 'page' : 'pages'}',
                    ].join(' · '),
                    style: TextStyle(fontSize: 12, color: colors.textMuted),
                  ),
                ],
              ),
            ),
            TextButton(onPressed: onChange, child: const Text('Change')),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Row(
      children: [
        Expanded(child: Divider(color: colors.border)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              letterSpacing: 1.1,
              color: colors.textMuted,
            ),
          ),
        ),
        Expanded(child: Divider(color: colors.border)),
      ],
    );
  }
}
