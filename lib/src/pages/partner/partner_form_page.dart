import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/conversation.dart';
import '../../models/partner.dart';
import '../../models/relationship_type.dart';
import '../../partner_providers.dart';
import '../../providers.dart';
import '../../services/partner_image_service.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';

const racePresets = [
  'Human',
  'Angel',
  'Archangel',
  'Demon',
  'Deity',
  'Outer God',
  'Spirit',
  'Fae',
  'Android',
  'Other',
];

const partnerGenderPresets = [
  'Female',
  'Male',
  'Non-binary',
  'Genderfluid',
  'Agender',
  'None',
  'Other',
];

const maxDescriptionWords = 5000;
final _tagPattern = RegExp(r'^[a-zA-Z0-9\-]{1,20}$');

/// Add / edit a partner — `/partner/new`, `/partner/:id/edit`.
class PartnerFormPage extends ConsumerStatefulWidget {
  const PartnerFormPage({super.key, this.partnerId, this.baseId});

  /// Non-null when editing an existing partner.
  final int? partnerId;

  /// Non-null when adding an alt self from a base partner's tree.
  final int? baseId;

  @override
  ConsumerState<PartnerFormPage> createState() => _PartnerFormPageState();
}

class _PartnerFormPageState extends ConsumerState<PartnerFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _scroll = ScrollController();

  late final TextEditingController _name;
  late final TextEditingController _displayName;
  late final TextEditingController _age;
  late final TextEditingController _customRace;
  late final TextEditingController _customGender;
  late final TextEditingController _pronouns;
  late final TextEditingController _variantName;
  late final TextEditingController _worldName;
  late final TextEditingController _sortOrder;
  late final TextEditingController _relationshipLabel;
  late final TextEditingController _systemPrompt;
  final _tagInput = TextEditingController();
  late final quill.QuillController _quill;

  Partner? _editing;
  String? _racePreset;
  String? _genderPreset;
  Uint8List? _avatarBytes;
  String? _avatarFileName;
  bool _processingAvatar = false;
  List<String> _tags = [];
  bool _isAltSelf = false;
  bool _enableAltSelves = false;
  int? _selectedBaseId;
  int _relationshipTypeId = RelationshipType.monogamyId;
  DateTime? _anniversary;

  // Word count lives in its own notifier so typing never rebuilds the whole
  // form (full-page setState per keystroke made the editor glitch).
  final _descriptionWords = ValueNotifier<int>(0);

  bool get _isEdit => widget.partnerId != null;

  /// True when this create was launched from an alt tree's "+ Add Alt".
  bool get _altEntry => widget.baseId != null;

  @override
  void initState() {
    super.initState();
    final partners = ref.read(partnersProvider);
    if (widget.partnerId != null) {
      for (final p in partners) {
        if (p.id == widget.partnerId) _editing = p;
      }
    }
    final e = _editing;

    _name = TextEditingController(text: e?.name ?? '');
    _displayName = TextEditingController(text: e?.displayName ?? '');
    _age = TextEditingController(text: e?.age ?? '');
    _pronouns = TextEditingController(text: e?.pronouns ?? '');
    _variantName = TextEditingController(text: e?.variantName ?? '');
    _worldName = TextEditingController(text: e?.worldName ?? '');
    _relationshipLabel = TextEditingController(
      text: e?.relationshipLabel ?? '',
    );
    _systemPrompt = TextEditingController(text: e?.systemPrompt ?? '');
    _relationshipTypeId =
        e?.relationshipTypeId ?? RelationshipType.monogamyId;
    _anniversary = e?.anniversary;

    _racePreset = _presetFor(e?.race, racePresets);
    _customRace = TextEditingController(
      text: _racePreset == 'Other' ? (e?.race ?? '') : '',
    );
    _genderPreset = _presetFor(e?.gender, partnerGenderPresets);
    _customGender = TextEditingController(
      text: _genderPreset == 'Other' ? (e?.gender ?? '') : '',
    );

    _avatarBytes = e?.avatar;
    _tags = List.of(e?.tags ?? const []);
    _isAltSelf = e?.isAlt ?? _altEntry;
    _enableAltSelves = e?.isBasePartner ?? false;
    _selectedBaseId = e?.basePartnerId != null
        ? int.tryParse(e!.basePartnerId!)
        : widget.baseId;

    final bases = partners.where((p) => p.isBasePartner).toList();
    if (_isAltSelf && _selectedBaseId == null && bases.length == 1) {
      _selectedBaseId = bases.first.id;
    }

    _sortOrder = TextEditingController(
      text: (e?.sortOrder ?? _nextSortOrder(partners)).toString(),
    );

    quill.Document doc;
    try {
      doc = (e == null || e.description.isEmpty)
          ? quill.Document()
          : quill.Document.fromJson(jsonDecode(e.description) as List);
    } catch (_) {
      doc = quill.Document()..insert(0, e?.description ?? '');
    }
    _quill = quill.QuillController(
      document: doc,
      selection: const TextSelection.collapsed(offset: 0),
    );
    _descriptionWords.value = wordCount(doc.toPlainText());
    _quill.addListener(_onQuillChanged);
  }

  String? _presetFor(String? stored, List<String> presets) {
    if (stored == null) return null;
    return presets.contains(stored) ? stored : 'Other';
  }

  int _nextSortOrder(List<Partner> partners) {
    final scope = _isAltSelf
        ? partners.where((p) => p.basePartnerId == _selectedBaseId?.toString())
        : partners.where((p) => !p.isAlt);
    var next = 0;
    for (final p in scope) {
      if (p.sortOrder >= next) next = p.sortOrder + 1;
    }
    return next;
  }

  void _onQuillChanged() {
    _descriptionWords.value = wordCount(_quill.document.toPlainText());
  }

  @override
  void dispose() {
    _quill.removeListener(_onQuillChanged);
    _quill.dispose();
    _descriptionWords.dispose();
    _scroll.dispose();
    for (final c in [
      _name,
      _displayName,
      _age,
      _customRace,
      _customGender,
      _pronouns,
      _variantName,
      _worldName,
      _sortOrder,
      _relationshipLabel,
      _systemPrompt,
      _tagInput,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;
    final ext = file.name.split('.').last.toLowerCase();
    if (!PartnerImageService.allowedExtensions.contains(ext)) {
      showTeraToast(context, 'Only PNG, JPEG, and WebP images are supported.');
      return;
    }
    setState(() => _processingAvatar = true);
    try {
      final processed = await PartnerImageService.process(
        await file.readAsBytes(),
      );
      if (!mounted) return;
      setState(() {
        _avatarBytes = processed;
        _avatarFileName = file.name;
      });
    } on SizeExceededError {
      if (mounted) showTeraToast(context, 'That image is larger than 10 MB.');
    } on InvalidImageError {
      if (mounted) {
        showTeraToast(context, 'That file could not be read as an image.');
      }
    } finally {
      if (mounted) setState(() => _processingAvatar = false);
    }
  }

  void _addTag(String raw) {
    final tag = raw.trim().replaceFirst(RegExp(r'^#'), '');
    if (tag.isEmpty) return;
    if (!_tagPattern.hasMatch(tag)) {
      showTeraToast(
        context,
        'Tags are 1–20 characters: letters, numbers, hyphens.',
      );
      return;
    }
    if (_tags.length >= 20) {
      showTeraToast(context, 'Up to 20 tags per partner.');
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
    if (_descriptionWords.value > maxDescriptionWords) {
      showTeraToast(context, 'Description is over $maxDescriptionWords words.');
      return;
    }
    final profile = ref.read(profileProvider);
    final partners = ref.read(partnersProvider);
    final isAlt = _variantSectionVisible && _isAltSelf;

    if (isAlt && _selectedBaseId == null) {
      showTeraToast(context, 'Select the base partner this alt belongs to.');
      return;
    }

    final plain = _quill.document.toPlainText().trim();
    final partner = (_editing ?? Partner())
      ..userUuid = profile?.uuid ?? ''
      ..name = _name.text.trim()
      ..displayName = _nullable(_displayName.text)
      ..age = _nullable(_age.text)
      ..race = _racePreset == 'Other'
          ? _nullable(_customRace.text)
          : _racePreset
      ..gender = _genderPreset == 'Other'
          ? _nullable(_customGender.text)
          : _genderPreset
      ..pronouns = _nullable(_pronouns.text)
      ..description = plain.isEmpty
          ? ''
          : jsonEncode(_quill.document.toDelta().toJson())
      ..avatar = _avatarBytes
      ..relationshipTypeId = _relationshipTypeId
      ..anniversary = _anniversary
      ..relationshipLabel = _nullable(_relationshipLabel.text)
      ..systemPrompt = _nullable(_systemPrompt.text)
      ..tags = _tags
      ..sortOrder = int.tryParse(_sortOrder.text.trim()) ?? 0;

    if (!_isEdit) {
      if (isAlt) {
        partner
          ..basePartnerId = _selectedBaseId!.toString()
          ..variantName = _nullable(_variantName.text)
          ..worldName = _nullable(_worldName.text);
      } else {
        partner.isBasePartner = _enableAltSelves || partners.isEmpty;
      }
    } else {
      if (partner.isAlt) {
        partner
          ..variantName = _nullable(_variantName.text)
          ..worldName = _nullable(_worldName.text);
      } else {
        partner.isBasePartner = partner.isBasePartner || _enableAltSelves;
      }
    }

    final wasEdit = _isEdit;
    ref.read(partnersProvider.notifier).save(partner);

    final colors = Theme.of(context).extension<TeraColors>()!;
    final messenger = ScaffoldMessenger.of(context);
    context.pop();
    if (!wasEdit) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('${partner.name} added to your world.'),
            duration: const Duration(seconds: 2),
            backgroundColor: colors.success,
          ),
        );
    }
  }

  String? _nullable(String text) {
    final t = text.trim();
    return t.isEmpty ? null : t;
  }

  /// Variant fields make sense when this partner is (or can become) an alt:
  /// entering via "+ Add Alt", or creating while base partners exist.
  bool get _variantSectionVisible {
    if (_isEdit) return _editing!.isAlt;
    return _altEntry ||
        ref.read(partnersProvider).any((p) => p.isBasePartner);
  }

  bool get _enableAltsToggleVisible {
    if (_isEdit) return !_editing!.isAlt && !_editing!.isBasePartner;
    return !_altEntry && !_isAltSelf;
  }

  String get _title {
    if (_isEdit) return _editing!.name;
    return _altEntry ? 'Add Alt Self' : 'Add Partner';
  }

  String get _saveLabel => (_variantSectionVisible && _isAltSelf && !_isEdit)
      ? 'Save Alt Self'
      : 'Save Partner';

  /// Picker offered when the type enables anniversaries by default, when one
  /// is already set, or when editing (any type can have one via Edit).
  bool get _anniversaryVisible {
    if (_isEdit || _anniversary != null) return true;
    final type = ref
        .read(relationshipTypesProvider)
        .where((t) => t.id == _relationshipTypeId)
        .firstOrNull;
    return type?.anniversaryEnabled ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final bases = ref
        .watch(basePartnersProvider)
        .where((p) => p.isBasePartner)
        .toList();
    final suggestions = ref
        .watch(tagSuggestionsProvider)
        .where((t) => !_tags.contains(t))
        .take(8)
        .toList();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.pop(),
        ),
        title: Text(_title),
        actions: [TextButton(onPressed: _save, child: const Text('Save'))],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 20,
                ),
                children: [
                  _AvatarPicker(
                    bytes: _avatarBytes,
                    fileName: _avatarFileName,
                    processing: _processingAvatar,
                    onPick: _pickAvatar,
                    onRemove: () => setState(() {
                      _avatarBytes = null;
                      _avatarFileName = null;
                    }),
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: _name,
                    maxLength: 60,
                    decoration: const InputDecoration(
                      labelText: 'Name *',
                      helperText: 'The name you call them.',
                      counterText: '',
                    ),
                    validator: (v) {
                      final t = (v ?? '').trim();
                      return (t.isEmpty || t.length > 60)
                          ? 'Your partner needs a name.'
                          : null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _displayName,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Display Name',
                      helperText: 'A title, epithet, or full name.',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 24),
                  _SectionLabel('Identity'),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _age,
                    maxLength: 30,
                    decoration: const InputDecoration(
                      labelText: 'Age',
                      helperText: 'Timeless, 26, Unknown…',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _racePreset,
                    decoration: const InputDecoration(labelText: 'Race'),
                    items: [
                      for (final r in racePresets)
                        DropdownMenuItem(value: r, child: Text(r)),
                    ],
                    onChanged: (v) => setState(() => _racePreset = v),
                  ),
                  if (_racePreset == 'Other')
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TextFormField(
                        controller: _customRace,
                        maxLength: 30,
                        decoration: const InputDecoration(
                          labelText: 'Custom',
                          counterText: '',
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _genderPreset,
                    decoration: const InputDecoration(labelText: 'Gender'),
                    items: [
                      for (final g in partnerGenderPresets)
                        DropdownMenuItem(value: g, child: Text(g)),
                    ],
                    onChanged: (v) => setState(() => _genderPreset = v),
                  ),
                  if (_genderPreset == 'Other')
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TextFormField(
                        controller: _customGender,
                        maxLength: 30,
                        decoration: const InputDecoration(
                          labelText: 'Custom',
                          counterText: '',
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _pronouns,
                    maxLength: 30,
                    decoration: const InputDecoration(
                      labelText: 'Pronouns',
                      helperText: 'e.g. she/her, they/them, it/its',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 24),
                  _SectionLabel('Relationship'),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: _relationshipTypeId,
                    decoration: const InputDecoration(
                      labelText: 'Relationship Type',
                      helperText:
                          'The partner owns their type — mix freely across '
                          'your constellation.',
                    ),
                    items: [
                      for (final t in ref.watch(relationshipTypesProvider))
                        DropdownMenuItem(
                          value: t.id,
                          child: Text('${t.icon} ${t.name}'),
                        ),
                      const DropdownMenuItem(
                        value: -1,
                        child: Text('\u{2795} New type\u{2026}'),
                      ),
                    ],
                    onChanged: (v) async {
                      if (v == null) return;
                      if (v == -1) {
                        final created =
                            await showDialog<RelationshipType>(
                              context: context,
                              builder: (_) => const NewRelationshipTypeDialog(),
                            );
                        if (created != null && mounted) {
                          final id = ref
                              .read(relationshipTypesProvider.notifier)
                              .save(created);
                          setState(() => _relationshipTypeId = id);
                        } else {
                          // Re-render so the dropdown snaps back.
                          setState(() {});
                        }
                        return;
                      }
                      setState(() => _relationshipTypeId = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _relationshipLabel,
                    maxLength: 30,
                    decoration: const InputDecoration(
                      labelText: 'Custom Label',
                      helperText:
                          'Shown instead of the type name — e.g. "Wife", '
                          '"Sworn Sister", "Liege".',
                      counterText: '',
                    ),
                  ),
                  if (_anniversaryVisible) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Text('\u{1F382}'),
                            label: Text(
                              _anniversary == null
                                  ? 'Add anniversary'
                                  : formatAnniversary(
                                      _anniversary!,
                                      withYear: true,
                                    ),
                            ),
                            onPressed: () async {
                              final now = DateTime.now();
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _anniversary ?? now,
                                firstDate: DateTime(1900),
                                lastDate: DateTime(now.year + 10),
                              );
                              if (picked != null) {
                                setState(() => _anniversary = picked);
                              }
                            },
                          ),
                        ),
                        if (_anniversary != null)
                          IconButton(
                            tooltip: 'Remove anniversary',
                            icon: const Icon(Icons.close),
                            onPressed: () =>
                                setState(() => _anniversary = null),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 24),
                  _SectionLabel('Description'),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colors.border),
                    ),
                    child: Column(
                      children: [
                        quill.QuillSimpleToolbar(
                          controller: _quill,
                          config: const quill.QuillSimpleToolbarConfig(
                            multiRowsDisplay: false,
                            showBoldButton: true,
                            showItalicButton: true,
                            showUnderLineButton: true,
                            showHeaderStyle: true,
                            showListBullets: true,
                            showListNumbers: true,
                            showLink: true,
                            showClearFormat: true,
                            showFontFamily: false,
                            showFontSize: false,
                            showStrikeThrough: false,
                            showInlineCode: false,
                            showColorButton: false,
                            showBackgroundColorButton: false,
                            showAlignmentButtons: false,
                            showListCheck: false,
                            showCodeBlock: false,
                            showQuote: false,
                            showIndent: false,
                            showUndo: false,
                            showRedo: false,
                            showSearchButton: false,
                            showSubscript: false,
                            showSuperscript: false,
                            showDividers: false,
                          ),
                        ),
                        Divider(height: 1, color: colors.border),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 160),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: quill.QuillEditor.basic(
                              controller: _quill,
                              // Not internally scrollable: the editor grows
                              // with content and the page scrolls, so scroll
                              // gestures aren't trapped inside the box.
                              config: const quill.QuillEditorConfig(
                                placeholder:
                                    'Write who they are to you. Scripture, '
                                    'headcanon, vows, or silence. '
                                    'Up to 5000 words.',
                                expands: false,
                                scrollable: false,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  ValueListenableBuilder<int>(
                    valueListenable: _descriptionWords,
                    builder: (context, words, _) {
                      final overLimit = words > maxDescriptionWords;
                      return Text(
                        '$words / $maxDescriptionWords words',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 12,
                          color: overLimit ? colors.error : colors.textMuted,
                          fontWeight: overLimit
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      );
                    },
                  ),
                  if (_variantSectionVisible) ...[
                    const SizedBox(height: 24),
                    _SectionLabel('Variant'),
                    const SizedBox(height: 12),
                    if (!_isEdit && !_altEntry)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Is this an alt self?',
                          style: TextStyle(color: colors.text),
                        ),
                        value: _isAltSelf,
                        onChanged: (v) => setState(() => _isAltSelf = v),
                      ),
                    if (_isAltSelf) ...[
                      TextFormField(
                        controller: _variantName,
                        maxLength: 40,
                        autofocus: _altEntry,
                        decoration: const InputDecoration(
                          labelText: 'Variant Name',
                          helperText: 'e.g. Canon, Zombie AU, ORV-999',
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _worldName,
                        maxLength: 60,
                        decoration: const InputDecoration(
                          labelText: 'World Name',
                          helperText: 'The world this self belongs to.',
                          counterText: '',
                        ),
                      ),
                      if (!_isEdit) ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<int>(
                          initialValue: _selectedBaseId,
                          decoration: const InputDecoration(
                            labelText: 'Link to Base Partner',
                            helperText:
                                'Select the root partner this alt belongs to.',
                          ),
                          items: [
                            for (final b in bases)
                              DropdownMenuItem(
                                value: b.id,
                                child: Text(b.name),
                              ),
                          ],
                          onChanged: (v) => setState(() => _selectedBaseId = v),
                        ),
                      ],
                    ],
                  ],
                  if (_enableAltsToggleVisible) ...[
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Enable alt selves for this partner?',
                        style: TextStyle(color: colors.text),
                      ),
                      value: _enableAltSelves,
                      onChanged: (v) => setState(() => _enableAltSelves = v),
                    ),
                  ],
                  const SizedBox(height: 24),
                  _SectionLabel('AI Personality'),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _systemPrompt,
                    maxLength: maxSystemPromptChars,
                    maxLines: 6,
                    minLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'System Prompt',
                      helperText:
                          'Used when a conversation runs in BYOK AI mode. '
                          'Leave empty to auto-generate from this profile.',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 24),
                  _SectionLabel('Organization'),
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
                          decoration: const InputDecoration(
                            labelText: 'Tags',
                            helperText: 'Tap to remove. Tap + to add.',
                          ),
                          onSubmitted: _addTag,
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: () => _addTag(_tagInput.text),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                  if (suggestions.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final s in suggestions)
                          ActionChip(
                            label: Text(
                              '#$s',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textMuted,
                              ),
                            ),
                            onPressed: () => _addTag(s),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _sortOrder,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Sort Order',
                      helperText: 'Manual ordering for your layout.',
                    ),
                  ),
                  const SizedBox(height: 32),
                  FilledButton(onPressed: _save, child: Text(_saveLabel)),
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

/// Creates a custom relationship type: name, icon, color, description.
/// Custom types get default behavior (no anniversary prompt, no stats).
class NewRelationshipTypeDialog extends StatefulWidget {
  const NewRelationshipTypeDialog({super.key});

  @override
  State<NewRelationshipTypeDialog> createState() =>
      _NewRelationshipTypeDialogState();
}

class _NewRelationshipTypeDialogState extends State<NewRelationshipTypeDialog> {
  final _name = TextEditingController();
  final _icon = TextEditingController();
  final _description = TextEditingController();
  String _colorKey = 'textMuted';
  bool _anniversaryEnabled = false;

  @override
  void dispose() {
    _name.dispose();
    _icon.dispose();
    _description.dispose();
    super.dispose();
  }

  void _create() {
    final name = _name.text.trim();
    if (name.isEmpty || name.length > 30) return;
    final icon = _icon.text.trim();
    Navigator.of(context).pop(
      RelationshipType()
        ..name = name
        ..icon = icon.isEmpty ? '\u{2728}' : icon
        ..colorKey = _colorKey
        ..description = _description.text.trim()
        ..anniversaryEnabled = _anniversaryEnabled,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return AlertDialog(
      title: const Text('New Relationship Type'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              maxLength: 30,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Name *',
                counterText: '',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _icon,
              maxLength: 4,
              decoration: const InputDecoration(
                labelText: 'Icon',
                helperText: 'An emoji for the badge.',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Color',
              style: TextStyle(fontSize: 13, color: colors.textMuted),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final key in relationshipColorKeys)
                  Semantics(
                    button: true,
                    selected: _colorKey == key,
                    label: 'Color $key',
                    child: GestureDetector(
                      onTap: () => setState(() => _colorKey = key),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: resolveRelationshipColor(colors, key),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _colorKey == key
                                ? colors.text
                                : colors.border,
                            width: _colorKey == key ? 2 : 1,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _description,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Description',
                counterText: '',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Offer anniversary by default',
                style: TextStyle(fontSize: 14, color: colors.text),
              ),
              value: _anniversaryEnabled,
              onChanged: (v) => setState(() => _anniversaryEnabled = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _name.text.trim().isEmpty ? null : _create,
          child: const Text('Create'),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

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
              fontSize: 13,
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

class _AvatarPicker extends StatelessWidget {
  const _AvatarPicker({
    required this.bytes,
    required this.fileName,
    required this.processing,
    required this.onPick,
    required this.onRemove,
  });

  final Uint8List? bytes;
  final String? fileName;
  final bool processing;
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
            height: 180,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.border),
            ),
            child: Center(
              child: processing
                  ? const CircularProgressIndicator()
                  : bytes == null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '+ Add Photo',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: colors.text,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '512×512 recommended\nPNG, JPEG, WebP',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        bytes!,
                        width: 148,
                        height: 148,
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
