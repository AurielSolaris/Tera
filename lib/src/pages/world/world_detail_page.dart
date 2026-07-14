import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../lore_providers.dart';
import '../../models/world.dart';
import '../../partner_providers.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/link_sheet.dart';
import '../../widgets/partner_widgets.dart';
import '../../widgets/world_widgets.dart';
import '../../world_providers.dart';
import '../lore/lore_hub_page.dart' show ScopeBadge;

/// World detail — `/world/:id`. The atlas opened to a specific page.
class WorldDetailPage extends ConsumerStatefulWidget {
  const WorldDetailPage({super.key, required this.worldId});

  final int worldId;

  @override
  ConsumerState<WorldDetailPage> createState() => _WorldDetailPageState();
}

class _WorldDetailPageState extends ConsumerState<WorldDetailPage> {
  quill.QuillController? _description;
  quill.QuillController? _notes;
  int? _loadedWorldId;
  bool _notesExpanded = false;

  World? get _world => ref
      .read(worldsProvider)
      .where((world) => world.id == widget.worldId)
      .firstOrNull;

  quill.QuillController? _readOnly(String content) {
    if (content.isEmpty) return null;
    quill.Document document;
    try {
      document = quill.Document.fromJson(jsonDecode(content) as List);
    } catch (_) {
      document = quill.Document()..insert(0, content);
    }
    return quill.QuillController(
      document: document,
      selection: const TextSelection.collapsed(offset: 0),
    )..readOnly = true;
  }

  void _loadContent(World world) {
    if (_loadedWorldId == world.id &&
        _description?.document.toPlainText().trim() ==
            quillPlainText(world.description)) {
      return;
    }
    _description?.dispose();
    _notes?.dispose();
    _description = _readOnly(world.description);
    _notes = _readOnly(world.notes);
    _loadedWorldId = world.id;
  }

  @override
  void dispose() {
    _description?.dispose();
    _notes?.dispose();
    super.dispose();
  }

  void _viewCover(World world) {
    if (world.coverImage == null) return;
    final colors = Theme.of(context).extension<TeraColors>()!;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => Scaffold(
          backgroundColor: colors.text,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            foregroundColor: colors.background,
          ),
          body: InteractiveViewer(
            maxScale: 6,
            child: Center(
              child: Image.memory(world.coverImage!, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _linkPartners(World world) async {
    final partners = ref.read(partnersProvider);
    final current = {for (final p in partnersInWorld(partners, world)) p.id};
    final selected = await showLinkSheet(
      context: context,
      title: 'Link Partners',
      searchHint: 'Search partners...',
      initiallySelected: current,
      items: [
        for (final partner in partners)
          LinkSheetItem(
            id: partner.id,
            title: partner.variantName != null
                ? '${partner.name} (${partner.variantName})'
                : partner.name,
            subtitle: partner.isAlt ? 'Alt Self' : 'Base Partner',
            leading: PartnerAvatar(partner: partner, size: 40, radius: 8),
          ),
      ],
    );
    if (selected != null) {
      ref
          .read(worldsProvider.notifier)
          .saveWithLinks(
            world,
            partnerIds: selected,
            loreIds: {
              for (final l in loresInWorld(ref.read(loresProvider), world))
                l.id,
            },
          );
      setState(() {});
    }
  }

  Future<void> _linkLore(World world) async {
    final lores = ref.read(loresProvider);
    final current = {for (final l in loresInWorld(lores, world)) l.id};
    final selected = await showLinkSheet(
      context: context,
      title: 'Link Lore',
      searchHint: 'Search lore...',
      initiallySelected: current,
      items: [
        for (final lore in lores)
          LinkSheetItem(
            id: lore.id,
            title: lore.title,
            subtitle: lorePlainText(lore).split('\n').firstOrNull,
          ),
      ],
    );
    if (selected != null) {
      ref
          .read(worldsProvider.notifier)
          .saveWithLinks(
            world,
            partnerIds: {
              for (final p in partnersInWorld(
                ref.read(partnersProvider),
                world,
              ))
                p.id,
            },
            loreIds: selected,
          );
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final world = _world;
    if (world == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(
            'This world no longer exists.',
            style: TextStyle(color: colors.textMuted),
          ),
        ),
      );
    }
    _loadContent(world);
    ref.watch(worldsProvider);
    final partners = partnersInWorld(ref.watch(partnersProvider), world);
    final lores = loresInWorld(ref.watch(loresProvider), world);
    final notesWords = wordCount(quillPlainText(world.notes));

    return Scaffold(
      appBar: AppBar(
        title: Text(world.name),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/world/${world.id}/edit'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                GestureDetector(
                  onTap: () => _viewCover(world),
                  child: WorldCover(world: world, radius: 16),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (world.isPinned) ...[
                      Icon(Icons.push_pin, size: 19, color: colors.primary),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        world.name,
                        style: TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w700,
                          color: colors.text,
                        ),
                      ),
                    ),
                    if (world.shorthand != null)
                      Text(
                        world.shorthand!,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                          color: colors.textMuted,
                        ),
                      ),
                  ],
                ),
                if (world.subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    world.subtitle!,
                    style: TextStyle(fontSize: 15, color: colors.textMuted),
                  ),
                ],
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (world.worldType != null)
                          WorldBadge(world.worldType!, color: colors.primary),
                        if (world.creator != null)
                          WorldBadge(world.creator!, color: colors.secondary),
                        if (world.age != null)
                          WorldBadge('Age: ${world.age}', color: colors.accent),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                if (_description == null)
                  Text(
                    'No description yet.',
                    style: TextStyle(
                      fontStyle: FontStyle.italic,
                      color: colors.textMuted,
                    ),
                  )
                else
                  quill.QuillEditor.basic(
                    controller: _description!,
                    config: const quill.QuillEditorConfig(
                      showCursor: false,
                      scrollable: false,
                    ),
                  ),
                if (_notes != null) ...[
                  const SizedBox(height: 20),
                  Container(
                    decoration: BoxDecoration(
                      color: colors.surfaceVariant.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border(
                        left: BorderSide(
                          color: colors.textMuted.withValues(alpha: 0.3),
                          width: 3,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          button: true,
                          label:
                              'Notes, $notesWords words, '
                              '${_notesExpanded ? 'expanded' : 'collapsed'}. '
                              'Double-tap to '
                              '${_notesExpanded ? 'collapse' : 'expand'}.',
                          child: InkWell(
                            onTap: () => setState(
                              () => _notesExpanded = !_notesExpanded,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _notesExpanded
                                          ? 'Notes'
                                          : 'Notes — $notesWords words',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: colors.textMuted,
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    _notesExpanded
                                        ? Icons.expand_less
                                        : Icons.expand_more,
                                    color: colors.textMuted,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (_notesExpanded)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                            child: quill.QuillEditor.basic(
                              controller: _notes!,
                              config: const quill.QuillEditorConfig(
                                showCursor: false,
                                scrollable: false,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                _LinkedHeader(
                  title: 'Linked Partners',
                  showSeeAll: partners.length > 3,
                  onSeeAll: () => context.push('/world/${world.id}/partners'),
                ),
                const SizedBox(height: 10),
                if (partners.isEmpty)
                  _EmptyLink(
                    message: 'No partners inhabit this world yet.',
                    buttonLabel: '+ Link Partners',
                    onPressed: () => _linkPartners(world),
                  )
                else
                  SizedBox(
                    height: 168,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: partners.length.clamp(0, 3),
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) => SizedBox(
                        width: 130,
                        child: PartnerMiniCard(
                          partner: partners[index],
                          onTap: () =>
                              context.push('/partner/${partners[index].id}'),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                _LinkedHeader(
                  title: 'Linked Lore',
                  showSeeAll: lores.length > 3,
                  onSeeAll: () => context.push('/world/${world.id}/lore'),
                ),
                const SizedBox(height: 10),
                if (lores.isEmpty)
                  _EmptyLink(
                    message: 'No lore is set in this world yet.',
                    buttonLabel: '+ Link Lore',
                    onPressed: () => _linkLore(world),
                  )
                else
                  SizedBox(
                    height: 120,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: lores.length.clamp(0, 3),
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final lore = lores[index];
                        return SizedBox(
                          width: 180,
                          child: Card(
                            child: InkWell(
                              onTap: () => context.push('/lore/${lore.id}'),
                              borderRadius: BorderRadius.circular(16),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      lore.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: colors.text,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    ScopeBadge(scope: lore.scope),
                                    const SizedBox(height: 6),
                                    Text(
                                      lorePlainText(
                                            lore,
                                          ).split('\n').firstOrNull ??
                                          '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: colors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                if (world.tags.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tag in world.tags) TagPill(tag, fontSize: 12),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                Text(
                  'Created: ${_date(world.createdAt)}',
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
                const SizedBox(height: 4),
                Text(
                  'Last edited: ${_date(world.updatedAt)}',
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => context.push('/world/${world.id}/edit'),
                  child: const Text('Edit World'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _date(DateTime date) => '${date.day}/${date.month}/${date.year}';
}

class _LinkedHeader extends StatelessWidget {
  const _LinkedHeader({
    required this.title,
    required this.showSeeAll,
    required this.onSeeAll,
  });

  final String title;
  final bool showSeeAll;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(fontWeight: FontWeight.w600, color: colors.text),
          ),
        ),
        if (showSeeAll)
          TextButton(onPressed: onSeeAll, child: const Text('See All →')),
      ],
    );
  }
}

class _EmptyLink extends StatelessWidget {
  const _EmptyLink({
    required this.message,
    required this.buttonLabel,
    required this.onPressed,
  });

  final String message;
  final String buttonLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message, style: TextStyle(fontSize: 13, color: colors.textMuted)),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: onPressed, child: Text(buttonLabel)),
      ],
    );
  }
}
