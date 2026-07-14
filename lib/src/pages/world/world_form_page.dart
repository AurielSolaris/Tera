import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../lore_providers.dart';
import '../../models/world.dart';
import '../../partner_providers.dart';
import '../../providers.dart';
import '../../services/partner_image_service.dart';
import '../../services/world_cover_service.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/link_sheet.dart';
import '../../widgets/partner_widgets.dart';
import '../../world_providers.dart';

const worldTypePresets = [
  'Original Universe',
  'Canon AU',
  'Coffee Shop AU',
  'Modern AU',
  'Fantasy AU',
  'Sci-Fi AU',
  'Crossover',
  'Historical AU',
  'Horror AU',
  'Post-Apocalyptic',
  'Other',
];

const creatorPresets = [
  'You',
  'Original Author',
  'Chuck Shirley',
  'God',
  'The Fandom',
  'Collaborative',
  'Unknown',
  'Other',
];

const maxWorldDescriptionWords = 1000;
const maxWorldNotesWords = 5000;
final _shorthandPattern = RegExp(r'^[a-zA-Z0-9]{1,10}$');
final _worldTagPattern = RegExp(r'^[a-zA-Z0-9\-]{1,20}$');

/// Add / edit a world — `/world/new`, `/world/:id/edit`.
class WorldFormPage extends ConsumerStatefulWidget {
  const WorldFormPage({super.key, this.worldId});

  final int? worldId;

  @override
  ConsumerState<WorldFormPage> createState() => _WorldFormPageState();
}

class _WorldFormPageState extends ConsumerState<WorldFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final _tagInput = TextEditingController();

  late final TextEditingController _name;
  late final TextEditingController _subtitle;
  late final TextEditingController _shorthand;
  late final TextEditingController _customType;
  late final TextEditingController _customCreator;
  late final TextEditingController _age;
  late final quill.QuillController _description;
  late final quill.QuillController _notes;

  World? _editing;
  String? _typePreset;
  String? _creatorPreset;
  Uint8List? _coverBytes;
  String? _coverFileName;
  bool _processingCover = false;
  List<String> _tags = [];
  bool _pinned = false;
  Set<int> _linkedPartnerIds = {};
  Set<int> _linkedLoreIds = {};

  final _descriptionWords = ValueNotifier<int>(0);
  final _notesWords = ValueNotifier<int>(0);

  bool get _isEditing => _editing != null;

  @override
  void initState() {
    super.initState();
    _editing = widget.worldId == null
        ? null
        : ref
              .read(worldsProvider)
              .where((world) => world.id == widget.worldId)
              .firstOrNull;
    final world = _editing;

    _name = TextEditingController(text: world?.name ?? '');
    _subtitle = TextEditingController(text: world?.subtitle ?? '');
    _shorthand = TextEditingController(text: world?.shorthand ?? '');
    _age = TextEditingController(text: world?.age ?? '');

    _typePreset = _presetFor(world?.worldType, worldTypePresets);
    _customType = TextEditingController(
      text: _typePreset == 'Other' ? (world?.worldType ?? '') : '',
    );
    _creatorPreset = world == null
        ? 'You'
        : _presetFor(world.creator, creatorPresets);
    _customCreator = TextEditingController(
      text: _creatorPreset == 'Other' ? (world?.creator ?? '') : '',
    );

    _coverBytes = world?.coverImage;
    _tags = List.of(world?.tags ?? const []);
    _pinned = world?.isPinned ?? false;

    if (world != null) {
      _linkedPartnerIds = {
        for (final p in partnersInWorld(ref.read(partnersProvider), world))
          p.id,
      };
      _linkedLoreIds = {
        for (final l in loresInWorld(ref.read(loresProvider), world)) l.id,
      };
    }

    _description = _controllerFor(world?.description ?? '');
    _notes = _controllerFor(world?.notes ?? '');
    _descriptionWords.value = wordCount(_description.document.toPlainText());
    _notesWords.value = wordCount(_notes.document.toPlainText());
    _description.addListener(
      () => _descriptionWords.value = wordCount(
        _description.document.toPlainText(),
      ),
    );
    _notes.addListener(
      () => _notesWords.value = wordCount(_notes.document.toPlainText()),
    );
  }

  quill.QuillController _controllerFor(String content) {
    quill.Document document;
    try {
      document = content.isEmpty
          ? quill.Document()
          : quill.Document.fromJson(jsonDecode(content) as List);
    } catch (_) {
      document = quill.Document()..insert(0, content);
    }
    return quill.QuillController(
      document: document,
      selection: const TextSelection.collapsed(offset: 0),
    );
  }

  String? _presetFor(String? stored, List<String> presets) {
    if (stored == null) return null;
    return presets.contains(stored) ? stored : 'Other';
  }

  @override
  void dispose() {
    _description.dispose();
    _notes.dispose();
    _descriptionWords.dispose();
    _notesWords.dispose();
    _scroll.dispose();
    for (final c in [
      _name,
      _subtitle,
      _shorthand,
      _customType,
      _customCreator,
      _age,
      _tagInput,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickCover() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;
    final ext = file.name.split('.').last.toLowerCase();
    if (!WorldCoverService.allowedExtensions.contains(ext)) {
      showTeraToast(context, 'Only PNG, JPEG, and WebP images are supported.');
      return;
    }
    setState(() => _processingCover = true);
    try {
      final processed = await WorldCoverService.process(
        await file.readAsBytes(),
      );
      if (!mounted) return;
      setState(() {
        _coverBytes = processed;
        _coverFileName = file.name;
      });
    } on SizeExceededError {
      if (mounted) showTeraToast(context, 'That image is larger than 10 MB.');
    } on InvalidImageError {
      if (mounted) {
        showTeraToast(context, 'That file could not be read as an image.');
      }
    } finally {
      if (mounted) setState(() => _processingCover = false);
    }
  }

  Future<void> _linkPartners() async {
    final partners = ref.read(partnersProvider);
    final selected = await showLinkSheet(
      context: context,
      title: 'Link Partners',
      searchHint: 'Search partners...',
      initiallySelected: _linkedPartnerIds,
      items: [
        for (final partner in partners)
          LinkSheetItem(
            id: partner.id,
            title: partner.variantName != null
                ? '${partner.name} (${partner.variantName})'
                : partner.name,
            subtitle: partner.isAlt
                ? 'Alt Self${partner.variantName != null ? ' — ${partner.variantName}' : ''}'
                : 'Base Partner',
            leading: PartnerAvatar(partner: partner, size: 40, radius: 8),
            searchText: [partner.displayName, ...partner.tags].join(' '),
          ),
      ],
    );
    if (selected != null) setState(() => _linkedPartnerIds = selected);
  }

  Future<void> _linkLore() async {
    final lores = ref.read(loresProvider);
    final selected = await showLinkSheet(
      context: context,
      title: 'Link Lore',
      searchHint: 'Search lore...',
      initiallySelected: _linkedLoreIds,
      items: [
        for (final lore in lores)
          LinkSheetItem(
            id: lore.id,
            title: lore.title,
            subtitle: lorePlainText(lore).split('\n').firstOrNull,
            searchText: lore.tags.join(' '),
          ),
      ],
    );
    if (selected != null) setState(() => _linkedLoreIds = selected);
  }

  void _addTag(String raw) {
    final tag = raw.trim().replaceFirst(RegExp(r'^#'), '');
    if (tag.isEmpty) return;
    if (!_worldTagPattern.hasMatch(tag)) {
      showTeraToast(
        context,
        'Tags are 1–20 characters: letters, numbers, hyphens.',
      );
      return;
    }
    if (_tags.length >= 20) {
      showTeraToast(context, 'Up to 20 tags per world.');
      return;
    }
    if (!_tags.contains(tag)) setState(() => _tags = [..._tags, tag]);
    _tagInput.clear();
  }

  String _quillJson(quill.QuillController controller) =>
      controller.document.toPlainText().trim().isEmpty
      ? ''
      : jsonEncode(controller.document.toDelta().toJson());

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
      return;
    }

    final world = _editing ?? World();
    world
      ..userUuid = ref.read(profileProvider)?.uuid ?? ''
      ..name = _name.text.trim()
      ..subtitle = _nullable(_subtitle.text)
      ..shorthand = _nullable(_shorthand.text)
      ..worldType = _typePreset == 'Other'
          ? _nullable(_customType.text)
          : _typePreset
      ..creator = _creatorPreset == 'Other'
          ? _nullable(_customCreator.text)
          : _creatorPreset
      ..age = _nullable(_age.text)
      ..description = _quillJson(_description)
      ..coverImage = _coverBytes
      ..notes = _quillJson(_notes)
      ..tags = _tags
      ..isPinned = _pinned;

    ref
        .read(worldsProvider.notifier)
        .saveWithLinks(
          world,
          partnerIds: _linkedPartnerIds,
          loreIds: _linkedLoreIds,
        );

    final colors = Theme.of(context).extension<TeraColors>()!;
    final messenger = ScaffoldMessenger.of(context);
    final descriptionWords = _descriptionWords.value;
    final notesWords = _notesWords.value;
    context.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${world.name} saved.'),
          duration: const Duration(seconds: 2),
          backgroundColor: colors.success,
        ),
      );
    if (descriptionWords > maxWorldDescriptionWords) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'This description is $descriptionWords words. '
            'Consider trimming for readability.',
          ),
        ),
      );
    }
    if (notesWords > maxWorldNotesWords) {
      messenger.showSnackBar(
        SnackBar(content: Text('This notes section is $notesWords words.')),
      );
    }
  }

  String? _nullable(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Widget _editor({
    required quill.QuillController controller,
    required String placeholder,
    required ValueNotifier<int> words,
    required int maxWords,
    required bool showHeadings,
  }) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceVariant,
            borderRadius: BorderRadius.circular(12),
          ),
          child: quill.QuillSimpleToolbar(
            controller: controller,
            config: quill.QuillSimpleToolbarConfig(
              showFontFamily: false,
              showFontSize: false,
              showColorButton: false,
              showBackgroundColorButton: false,
              showAlignmentButtons: false,
              showCodeBlock: false,
              showStrikeThrough: false,
              showInlineCode: false,
              showListCheck: false,
              showQuote: false,
              showIndent: false,
              showSearchButton: false,
              showSubscript: false,
              showSuperscript: false,
              showUndo: false,
              showRedo: false,
              showHeaderStyle: showHeadings,
              showUnderLineButton: showHeadings,
              showDividers: false,
            ),
          ),
        ),
        Container(
          constraints: const BoxConstraints(minHeight: 160),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(12),
            ),
            border: Border.all(color: colors.border),
          ),
          child: quill.QuillEditor.basic(
            controller: controller,
            config: quill.QuillEditorConfig(
              placeholder: placeholder,
              expands: false,
              scrollable: false,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: ValueListenableBuilder<int>(
            valueListenable: words,
            builder: (context, count, _) => Text(
              '$count / $maxWords words',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                color: count > maxWords ? colors.error : colors.textMuted,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final partners = ref.watch(partnersProvider);
    final lores = ref.watch(loresProvider);
    final linkedPartners = partners
        .where((p) => _linkedPartnerIds.contains(p.id))
        .toList();
    final linkedLores = lores
        .where((l) => _linkedLoreIds.contains(l.id))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit World' : 'Add World'),
        actions: [TextButton(onPressed: _save, child: const Text('Save'))],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.all(24),
                children: [
                  _CoverPicker(
                    bytes: _coverBytes,
                    fileName: _coverFileName,
                    processing: _processingCover,
                    name: _name.text,
                    onPick: _pickCover,
                    onRemove: () => setState(() {
                      _coverBytes = null;
                      _coverFileName = null;
                    }),
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _name,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Name *',
                      helperText: 'The name of your universe.',
                      counterText: '',
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Your world needs a name.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _subtitle,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'Subtitle',
                      helperText: 'A one-line description.',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _shorthand,
                    maxLength: 10,
                    decoration: const InputDecoration(
                      labelText: 'Shorthand',
                      helperText: 'For quick tags and chips. e.g. APC',
                      counterText: '',
                    ),
                    validator: (value) {
                      final text = (value ?? '').trim();
                      if (text.isEmpty) return null;
                      return _shorthandPattern.hasMatch(text)
                          ? null
                          : 'Shorthand must be 1–10 letters or numbers, '
                                'no spaces.';
                    },
                  ),
                  const SizedBox(height: 24),
                  const _FormSection('Classification'),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _typePreset,
                    decoration: const InputDecoration(labelText: 'World Type'),
                    items: [
                      for (final type in worldTypePresets)
                        DropdownMenuItem(value: type, child: Text(type)),
                    ],
                    onChanged: (value) => setState(() => _typePreset = value),
                  ),
                  if (_typePreset == 'Other')
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TextFormField(
                        controller: _customType,
                        maxLength: 40,
                        decoration: const InputDecoration(
                          labelText: 'Custom',
                          counterText: '',
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _creatorPreset,
                    decoration: const InputDecoration(labelText: 'Creator'),
                    items: [
                      for (final creator in creatorPresets)
                        DropdownMenuItem(value: creator, child: Text(creator)),
                    ],
                    onChanged: (value) =>
                        setState(() => _creatorPreset = value),
                  ),
                  if (_creatorPreset == 'Other')
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TextFormField(
                        controller: _customCreator,
                        maxLength: 60,
                        decoration: const InputDecoration(
                          labelText: 'Custom',
                          counterText: '',
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _age,
                    maxLength: 50,
                    decoration: const InputDecoration(
                      labelText: 'Age',
                      helperText:
                          'Timeless, 13.8 billion years, 3 days since '
                          'the coffee shop opened…',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 24),
                  const _FormSection('Description'),
                  const SizedBox(height: 10),
                  _editor(
                    controller: _description,
                    placeholder:
                        'What is this world? What are its rules? '
                        'What makes it breathe? Up to 1000 words.',
                    words: _descriptionWords,
                    maxWords: maxWorldDescriptionWords,
                    showHeadings: true,
                  ),
                  const SizedBox(height: 24),
                  const _FormSection('Notes'),
                  const SizedBox(height: 10),
                  _editor(
                    controller: _notes,
                    placeholder:
                        'Raw ideas, rules, mechanics, messy '
                        "headcanons, things you haven't polished into lore "
                        'yet. Up to 5000 words.',
                    words: _notesWords,
                    maxWords: maxWorldNotesWords,
                    showHeadings: false,
                  ),
                  const SizedBox(height: 24),
                  const _FormSection('Links'),
                  const SizedBox(height: 12),
                  Text(
                    'Linked Partners',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tap to link existing partners to this world. They will '
                    "appear in this world's roster.",
                    style: TextStyle(fontSize: 12, color: colors.textMuted),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final partner in linkedPartners)
                        InputChip(
                          avatar: PartnerAvatar(
                            partner: partner,
                            size: 24,
                            radius: 6,
                          ),
                          label: Text(
                            partner.variantName != null
                                ? '${partner.name} (${partner.variantName})'
                                : partner.name,
                          ),
                          onDeleted: () => setState(
                            () =>
                                _linkedPartnerIds = {..._linkedPartnerIds}
                                  ..remove(partner.id),
                          ),
                        ),
                      ActionChip(
                        label: const Text('+ Add Partners'),
                        onPressed: _linkPartners,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Linked Lore',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tap to link existing lore to this world.',
                    style: TextStyle(fontSize: 12, color: colors.textMuted),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final lore in linkedLores)
                        InputChip(
                          label: Text(
                            lore.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onDeleted: () => setState(
                            () =>
                                _linkedLoreIds = {..._linkedLoreIds}
                                  ..remove(lore.id),
                          ),
                        ),
                      ActionChip(
                        label: const Text('+ Add Lore'),
                        onPressed: _linkLore,
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const _FormSection('Organization'),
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
                    title: const Text('Pin this world to top'),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _save,
                    child: const Text('Save World'),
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

class _CoverPicker extends StatelessWidget {
  const _CoverPicker({
    required this.bytes,
    required this.fileName,
    required this.processing,
    required this.name,
    required this.onPick,
    required this.onRemove,
  });

  final Uint8List? bytes;
  final String? fileName;
  final bool processing;
  final String name;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Column(
      children: [
        InkWell(
          onTap: processing ? null : onPick,
          onLongPress: bytes == null ? null : onRemove,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.border),
            ),
            child: AspectRatio(
              aspectRatio: 2,
              child: processing
                  ? const Center(child: CircularProgressIndicator())
                  : bytes == null
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '+ Add Cover',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: colors.text,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '1024×512 recommended\nLandscape, PNG/JPEG/WebP',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: Image.memory(
                        bytes!,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      ),
                    ),
            ),
          ),
        ),
        if (fileName != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              fileName!,
              style: TextStyle(fontSize: 12, color: colors.textMuted),
            ),
          ),
      ],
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
