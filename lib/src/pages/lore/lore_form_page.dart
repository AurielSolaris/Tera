import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../lore_providers.dart';
import '../../models/lore.dart';
import '../../models/partner.dart';
import '../../partner_providers.dart';
import '../../providers.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';
import '../../world_providers.dart';

const _maxLoreWords = 10000;
final _loreTagPattern = RegExp(r'^[a-zA-Z0-9\-]{1,20}$');

class LoreFormPage extends ConsumerStatefulWidget {
  const LoreFormPage({super.key, this.loreId, this.partnerId});

  final int? loreId;
  final int? partnerId;

  @override
  ConsumerState<LoreFormPage> createState() => _LoreFormPageState();
}

class _LoreFormPageState extends ConsumerState<LoreFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final _tagInput = TextEditingController();
  final _bulletInput = TextEditingController();
  late final TextEditingController _title;
  late final TextEditingController _subtitle;
  late final TextEditingController _timeline;
  late final TextEditingController _order;
  late final quill.QuillController _quill;

  Lore? _editing;
  int? _attributionId;
  int? _variantId;
  LoreScope _scope = LoreScope.freestanding;
  LoreFormat _format = LoreFormat.paragraph;
  List<String> _tags = [];
  bool _pinned = false;

  /// World reference: a World.id as string, a legacy free-text name, or
  /// null for Freestanding.
  String? _worldRef;

  // Word count lives in its own notifier so typing never rebuilds the whole
  // form (full-page setState per keystroke made the editor glitch).
  final _paragraphWords = ValueNotifier<int>(0);

  /// Bullet texts in the succession the user added them.
  List<String> _bullets = [];

  /// Index of the bullet loaded into the input for editing, or null.
  int? _editingBulletIndex;

  bool get _isEditing => _editing != null;

  @override
  void initState() {
    super.initState();
    final lores = ref.read(loresProvider);
    _editing = widget.loreId == null
        ? null
        : lores.where((lore) => lore.id == widget.loreId).firstOrNull;
    final lore = _editing;
    _title = TextEditingController(text: lore?.title ?? '');
    _subtitle = TextEditingController(text: lore?.subtitle ?? '');
    _worldRef = lore?.worldId;
    _timeline = TextEditingController(text: lore?.timelineDate ?? '');
    _order = TextEditingController(
      text: lore?.chronologicalOrder?.millisecondsSinceEpoch.toString() ?? '',
    );
    _scope = lore?.scope ?? LoreScope.freestanding;
    _format = lore?.format ?? LoreFormat.paragraph;
    _tags = List.of(lore?.tags ?? const []);
    _pinned = lore?.isPinned ?? false;
    _attributionId = int.tryParse(lore?.partnerId ?? '') ?? widget.partnerId;
    _variantId = int.tryParse(lore?.variantPartnerId ?? '');
    if (_variantId != null) _attributionId = _baseForVariant(_variantId!);
    final contextualPartner = _partner(widget.partnerId);
    if (lore == null && contextualPartner?.isAlt == true) {
      _attributionId = int.tryParse(contextualPartner!.basePartnerId!);
      _variantId = contextualPartner.id;
      _scope = LoreScope.variantOnly;
    }

    quill.Document document;
    if (lore != null && lore.format == LoreFormat.bulletPoints) {
      // Bullet lores never touch the rich-text editor.
      _bullets = List.of(loreBullets(lore));
      document = quill.Document();
    } else {
      try {
        document = lore?.content.isNotEmpty == true
            ? quill.Document.fromJson(jsonDecode(lore!.content) as List)
            : quill.Document();
      } catch (_) {
        document = quill.Document()..insert(0, lore?.content ?? '');
      }
    }
    _quill = quill.QuillController(
      document: document,
      selection: const TextSelection.collapsed(offset: 0),
    );
    _paragraphWords.value = wordCount(document.toPlainText());
    _quill.addListener(_onContentChanged);
  }

  /// Total words across the whole lore, bullets counted individually.
  int get _totalWords => _format == LoreFormat.bulletPoints
      ? _bullets.fold(0, (sum, bullet) => sum + wordCount(bullet))
      : _paragraphWords.value;

  /// Spec: switching format converts content instead of destroying it.
  void _changeFormat(LoreFormat next) {
    if (next == _format) return;
    setState(() {
      if (next == LoreFormat.bulletPoints) {
        // Each paragraph break becomes a bullet.
        final paragraphs = _quill.document
            .toPlainText()
            .split('\n')
            .map((line) => line.trim())
            .where((line) => line.isNotEmpty)
            .toList();
        if (paragraphs.isNotEmpty) {
          _bullets = [..._bullets, ...paragraphs];
          _quill.document = quill.Document();
        }
      } else {
        // Each bullet becomes a paragraph separated by a blank line.
        if (_bullets.isNotEmpty) {
          _quill.document = quill.Document()..insert(0, _bullets.join('\n\n'));
          _bullets = [];
        }
        _editingBulletIndex = null;
        _bulletInput.clear();
      }
      _format = next;
      _paragraphWords.value = wordCount(_quill.document.toPlainText());
    });
  }

  /// Adds the input as the next bullet in succession (or updates the one
  /// being edited). Returns false if the text breaks the 100-word limit.
  bool _commitBullet() {
    final text = _bulletInput.text.trim();
    if (text.isEmpty) return true;
    if (wordCount(text) > maxBulletWords) {
      showTeraToast(context, 'A bullet holds up to $maxBulletWords words.');
      return false;
    }
    setState(() {
      if (_editingBulletIndex != null) {
        _bullets[_editingBulletIndex!] = text;
        _editingBulletIndex = null;
      } else {
        _bullets = [..._bullets, text];
      }
      _bulletInput.clear();
    });
    return true;
  }

  void _editBullet(int index) {
    setState(() {
      _editingBulletIndex = index;
      _bulletInput.text = _bullets[index];
    });
  }

  void _removeBullet(int index) {
    setState(() {
      _bullets = [..._bullets]..removeAt(index);
      if (_editingBulletIndex == index) {
        _editingBulletIndex = null;
        _bulletInput.clear();
      } else if (_editingBulletIndex != null && _editingBulletIndex! > index) {
        _editingBulletIndex = _editingBulletIndex! - 1;
      }
    });
  }

  void _reorderBullets(int oldIndex, int newIndex) {
    setState(() {
      final bullets = [..._bullets];
      final moved = bullets.removeAt(oldIndex);
      bullets.insert(newIndex, moved);
      _bullets = bullets;
      _editingBulletIndex = null;
      _bulletInput.clear();
    });
  }

  int? _baseForVariant(int variantId) {
    final variant = ref
        .read(partnersProvider)
        .where((partner) => partner.id == variantId)
        .firstOrNull;
    return variant == null ? null : int.tryParse(variant.basePartnerId ?? '');
  }

  void _onContentChanged() {
    _paragraphWords.value = wordCount(_quill.document.toPlainText());
  }

  @override
  void dispose() {
    _quill
      ..removeListener(_onContentChanged)
      ..dispose();
    _paragraphWords.dispose();
    _scroll.dispose();
    for (final controller in [
      _title,
      _subtitle,
      _timeline,
      _order,
      _tagInput,
      _bulletInput,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Partner? _partner(int? id) {
    if (id == null) return null;
    return ref
        .read(partnersProvider)
        .where((partner) => partner.id == id)
        .firstOrNull;
  }

  List<Partner> get _basePartners =>
      ref.read(partnersProvider).where((partner) => !partner.isAlt).toList();

  List<Partner> get _variants => ref
      .read(partnersProvider)
      .where((partner) => partner.basePartnerId == _attributionId?.toString())
      .toList();

  void _changeAttribution(int? id) {
    setState(() {
      _attributionId = id;
      _variantId = null;
      _scope = id == null ? LoreScope.freestanding : LoreScope.baseOnly;
    });
  }

  void _addTag(String raw) {
    final tag = raw.trim().replaceFirst(RegExp(r'^#'), '');
    if (tag.isEmpty) return;
    if (!_loreTagPattern.hasMatch(tag)) {
      showTeraToast(
        context,
        'Tags are 1–20 characters: letters, numbers, hyphens.',
      );
      return;
    }
    if (_tags.length >= 20) {
      showTeraToast(context, 'Up to 20 tags per lore entry.');
      return;
    }
    if (!_tags.contains(tag)) setState(() => _tags = [..._tags, tag]);
    _tagInput.clear();
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
      return;
    }
    if (_scope == LoreScope.variantOnly && _variantId == null) {
      showTeraToast(context, 'Select a variant.');
      return;
    }
    // Don't lose a bullet the user typed but never tapped Add for.
    if (_format == LoreFormat.bulletPoints && !_commitBullet()) return;

    final base = _partner(_attributionId);
    final selectedVariant = _partner(_variantId);
    final scope = _attributionId == null ? LoreScope.freestanding : _scope;
    final lore = _editing ?? Lore();
    lore
      ..userUuid = ref.read(profileProvider)?.uuid ?? ''
      ..title = _title.text.trim()
      ..subtitle = _nullable(_subtitle.text)
      ..content = _format == LoreFormat.bulletPoints
          ? (_bullets.isEmpty ? '' : encodeBullets(_bullets))
          : _quill.document.toPlainText().trim().isEmpty
          ? ''
          : jsonEncode(_quill.document.toDelta().toJson())
      ..format = _format
      ..scope = scope
      ..partnerId =
          scope == LoreScope.baseOnly || scope == LoreScope.allVariants
          ? base?.id.toString()
          : null
      ..variantPartnerId = scope == LoreScope.variantOnly
          ? selectedVariant?.id.toString()
          : null
      ..entityId = null
      ..worldId = _worldRef
      ..timelineDate = _nullable(_timeline.text)
      ..chronologicalOrder = _order.text.trim().isEmpty
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              int.tryParse(_order.text.trim()) ?? 0,
            )
      ..tags = _tags
      ..isPinned = _pinned;

    ref.read(loresProvider.notifier).save(lore);
    final messenger = ScaffoldMessenger.of(context);
    final totalWords = _totalWords;
    context.pop();
    messenger.showSnackBar(SnackBar(content: Text('"${lore.title}" saved.')));
    if (totalWords > _maxLoreWords) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'This lore is $totalWords words. Longer lores may load slowly.',
          ),
        ),
      );
    }
  }

  String? _nullable(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final hasPartner = _attributionId != null;
    final showVariants = hasPartner && _scope == LoreScope.variantOnly;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Lore' : 'Add Lore'),
        actions: [TextButton(onPressed: _save, child: const Text('Save'))],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Form(
              key: _formKey,
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.all(24),
                children: [
                  TextFormField(
                    controller: _title,
                    maxLength: 120,
                    decoration: const InputDecoration(
                      labelText: 'Title *',
                      helperText: 'The name of this story.',
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Every story needs a name.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _subtitle,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'Subtitle',
                      helperText: 'A line of context.',
                    ),
                  ),
                  const SizedBox(height: 24),
                  _FormSection('Format'),
                  const SizedBox(height: 10),
                  SegmentedButton<LoreFormat>(
                    segments: const [
                      ButtonSegment(
                        value: LoreFormat.paragraph,
                        label: Text('Paragraph'),
                      ),
                      ButtonSegment(
                        value: LoreFormat.bulletPoints,
                        label: Text('Bullet Points'),
                      ),
                    ],
                    selected: {_format},
                    showSelectedIcon: false,
                    onSelectionChanged: (selection) =>
                        _changeFormat(selection.first),
                  ),
                  const SizedBox(height: 24),
                  _FormSection('Content'),
                  const SizedBox(height: 10),
                  if (_format == LoreFormat.paragraph) ...[
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.surfaceVariant,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: quill.QuillSimpleToolbar(
                        controller: _quill,
                        config: const quill.QuillSimpleToolbarConfig(
                          showFontFamily: false,
                          showFontSize: false,
                          showColorButton: false,
                          showBackgroundColorButton: false,
                          showAlignmentButtons: false,
                          showCodeBlock: false,
                          showUndo: true,
                          showRedo: true,
                        ),
                      ),
                    ),
                    Container(
                      constraints: const BoxConstraints(minHeight: 220),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(12),
                        ),
                        border: Border.all(color: colors.border),
                      ),
                      child: quill.QuillEditor.basic(
                        controller: _quill,
                        // Not internally scrollable: the editor grows with
                        // content and the page scrolls, so scroll gestures
                        // aren't trapped inside the box.
                        config: const quill.QuillEditorConfig(
                          // flutter_quill rejects newlines in placeholders
                          // (control-character FormatException), so this is a
                          // single line.
                          placeholder:
                              'Write what happened. Or list the truths. '
                              'Up to 10,000 words.',
                          expands: false,
                          scrollable: false,
                        ),
                      ),
                    ),
                  ] else ...[
                    // One text of lore at a time, stored in succession.
                    if (_bullets.isNotEmpty)
                      Container(
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: colors.border),
                        ),
                        child: ReorderableListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          buildDefaultDragHandles: false,
                          itemCount: _bullets.length,
                          onReorderItem: _reorderBullets,
                          itemBuilder: (context, index) => _BulletRow(
                            key: ValueKey('bullet-$index-${_bullets[index]}'),
                            index: index,
                            text: _bullets[index],
                            isEditing: _editingBulletIndex == index,
                            onEdit: () => _editBullet(index),
                            onDelete: () => _removeBullet(index),
                          ),
                        ),
                      ),
                    if (_bullets.isNotEmpty) const SizedBox(height: 10),
                    TextField(
                      controller: _bulletInput,
                      maxLines: 3,
                      minLines: 2,
                      decoration: InputDecoration(
                        labelText: _editingBulletIndex == null
                            ? 'Bullet ${_bullets.length + 1}'
                            : 'Editing bullet ${_editingBulletIndex! + 1}',
                        helperText:
                            'One truth at a time — up to $maxBulletWords words each.',
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _bulletInput,
                        builder: (context, value, _) {
                          final words = wordCount(value.text);
                          return Text(
                            '$words / $maxBulletWords words',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 12,
                              color: words > maxBulletWords
                                  ? colors.error
                                  : colors.textMuted,
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _commitBullet,
                            icon: const Icon(Icons.add, size: 18),
                            label: Text(
                              _editingBulletIndex == null
                                  ? 'Add Bullet'
                                  : 'Update Bullet',
                            ),
                          ),
                        ),
                        if (_editingBulletIndex != null) ...[
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: () => setState(() {
                              _editingBulletIndex = null;
                              _bulletInput.clear();
                            }),
                            child: const Text('Cancel'),
                          ),
                        ],
                      ],
                    ),
                  ],
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: ValueListenableBuilder<int>(
                      valueListenable: _paragraphWords,
                      builder: (context, _, _) => Text(
                        '$_totalWords / 10,000 words',
                        style: TextStyle(
                          color: _totalWords > _maxLoreWords
                              ? colors.error
                              : colors.textMuted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  _FormSection('Attribution'),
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
                    onChanged: _changeAttribution,
                  ),
                  if (hasPartner) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Scope',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: colors.text,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<LoreScope>(
                      segments: const [
                        ButtonSegment(
                          value: LoreScope.baseOnly,
                          label: Text('Base Only'),
                        ),
                        ButtonSegment(
                          value: LoreScope.variantOnly,
                          label: Text('Variant Only'),
                        ),
                        ButtonSegment(
                          value: LoreScope.allVariants,
                          label: Text('All Variants'),
                        ),
                      ],
                      selected: {_scope},
                      showSelectedIcon: false,
                      onSelectionChanged: (selection) =>
                          setState(() => _scope = selection.first),
                    ),
                  ],
                  if (showVariants) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      key: ValueKey(_attributionId),
                      initialValue: _variantId,
                      decoration: const InputDecoration(labelText: 'Variant'),
                      items: [
                        for (final variant in _variants)
                          DropdownMenuItem(
                            value: variant.id,
                            child: Text(variant.variantName ?? variant.name),
                          ),
                      ],
                      onChanged: (value) => setState(() => _variantId = value),
                    ),
                  ],
                  const SizedBox(height: 24),
                  _FormSection('World & Timeline'),
                  const SizedBox(height: 12),
                  Builder(
                    builder: (context) {
                      final worlds = ref.watch(worldsProvider);
                      // Legacy lores hold free-text world names; keep those
                      // selectable until the user re-picks.
                      final isLegacy =
                          _worldRef != null &&
                          !worlds.any((w) => w.id.toString() == _worldRef);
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
                          if (isLegacy)
                            DropdownMenuItem(
                              value: _worldRef,
                              child: Text(_worldRef!),
                            ),
                        ],
                        onChanged: (value) => setState(() => _worldRef = value),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _timeline,
                    maxLength: 50,
                    decoration: const InputDecoration(
                      labelText: 'When does this take place?',
                      helperText: '745 AD, Day 1, Before Creation, Year 1863…',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _order,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Sort Order (optional)',
                      helperText: 'For chronological sorting.',
                    ),
                  ),
                  const SizedBox(height: 24),
                  _FormSection('Organization'),
                  const SizedBox(height: 12),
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
                    title: const Text('Pin this lore to top'),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _save,
                    child: const Text('Save Lore'),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BulletRow extends StatelessWidget {
  const _BulletRow({
    super.key,
    required this.index,
    required this.text,
    required this.isEditing,
    required this.onEdit,
    required this.onDelete,
  });

  final int index;
  final String text;
  final bool isEditing;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Semantics(
      label: 'Bullet: $text',
      child: Container(
        color: isEditing ? colors.surfaceVariant : null,
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 7, right: 12),
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    color: colors.text,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Edit bullet',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.edit_outlined,
                size: 18,
                color: colors.textMuted,
              ),
              onPressed: onEdit,
            ),
            IconButton(
              tooltip: 'Delete bullet',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.close, size: 18, color: colors.textMuted),
              onPressed: onDelete,
            ),
            ReorderableDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: Icon(
                  Icons.drag_handle,
                  size: 18,
                  color: colors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FormSection extends StatelessWidget {
  const _FormSection(this.label);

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
