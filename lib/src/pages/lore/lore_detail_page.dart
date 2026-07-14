import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../lore_providers.dart';
import '../../models/lore.dart';
import '../../models/partner.dart';
import '../../partner_providers.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';
import '../../world_providers.dart';
import 'lore_hub_page.dart';

class LoreDetailPage extends ConsumerStatefulWidget {
  const LoreDetailPage({super.key, required this.loreId});

  final int loreId;

  @override
  ConsumerState<LoreDetailPage> createState() => _LoreDetailPageState();
}

class _LoreDetailPageState extends ConsumerState<LoreDetailPage> {
  quill.QuillController? _quill;
  int? _loadedLoreId;

  Lore? get _lore => ref
      .read(loresProvider)
      .where((lore) => lore.id == widget.loreId)
      .firstOrNull;

  void _loadContent(Lore lore) {
    if (_loadedLoreId == lore.id) return;
    _quill?.dispose();
    if (lore.content.isEmpty || lore.format == LoreFormat.bulletPoints) {
      // Bullet lores render as a custom list, not through Quill.
      _quill = null;
    } else {
      quill.Document document;
      try {
        document = quill.Document.fromJson(jsonDecode(lore.content) as List);
      } catch (_) {
        document = quill.Document()..insert(0, lore.content);
      }
      _quill = quill.QuillController(
        document: document,
        selection: const TextSelection.collapsed(offset: 0),
      )..readOnly = true;
    }
    _loadedLoreId = lore.id;
  }

  @override
  void dispose() {
    _quill?.dispose();
    super.dispose();
  }

  Partner? _partner(String? id) {
    final parsed = int.tryParse(id ?? '');
    return ref
        .read(partnersProvider)
        .where((partner) => partner.id == parsed)
        .firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final lore = _lore;
    if (lore == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(
            'This lore entry no longer exists.',
            style: TextStyle(color: colors.textMuted),
          ),
        ),
      );
    }
    _loadContent(lore);
    final partner = _partner(lore.partnerId ?? lore.variantPartnerId);
    final related = ref
        .watch(loresProvider)
        .where(
          (other) =>
              other.id != lore.id &&
              ((lore.partnerId != null && other.partnerId == lore.partnerId) ||
                  (lore.variantPartnerId != null &&
                      other.variantPartnerId == lore.variantPartnerId) ||
                  (lore.worldId != null && other.worldId == lore.worldId) ||
                  other.tags.any(lore.tags.contains)),
        )
        .take(6)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lore'),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/lore/${lore.id}/edit'),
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
                Text(
                  lore.title,
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w700,
                    color: colors.text,
                  ),
                ),
                if (lore.subtitle != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    lore.subtitle!,
                    style: TextStyle(fontSize: 15, color: colors.textMuted),
                  ),
                ],
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ScopeBadge(scope: lore.scope),
                        if (lore.timelineDate != null)
                          Chip(label: Text(lore.timelineDate!)),
                        if (lore.worldId != null)
                          Builder(
                            builder: (context) {
                              final worlds = ref.watch(worldsProvider);
                              final label = worldLabelFor(
                                lore.worldId,
                                worlds,
                              )!;
                              final worldId = int.tryParse(lore.worldId!);
                              final exists =
                                  worldId != null &&
                                  worlds.any((w) => w.id == worldId);
                              return exists
                                  ? ActionChip(
                                      label: Text(label),
                                      onPressed: () =>
                                          context.push('/world/$worldId'),
                                    )
                                  : Chip(label: Text(label));
                            },
                          ),
                        if (partner != null)
                          ActionChip(
                            label: Text('About: ${partner.name}'),
                            onPressed: () =>
                                context.push('/partner/${partner.id}'),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                if (lore.format == LoreFormat.bulletPoints &&
                    loreBullets(lore).isNotEmpty)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final bullet in loreBullets(lore))
                        Semantics(
                          label: 'Bullet: $bullet',
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(
                                    left: 24,
                                    top: 8,
                                  ),
                                  child: Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: colors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    bullet,
                                    style: TextStyle(
                                      fontSize: 16,
                                      height: 1.5,
                                      color: colors.text,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  )
                else if (_quill == null)
                  Text(
                    'No content yet.',
                    style: TextStyle(
                      fontStyle: FontStyle.italic,
                      color: colors.textMuted,
                    ),
                  )
                else
                  quill.QuillEditor.basic(
                    controller: _quill!,
                    config: const quill.QuillEditorConfig(
                      showCursor: false,
                      // Rendered inline; the page's ListView does the
                      // scrolling.
                      scrollable: false,
                    ),
                  ),
                if (lore.tags.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tag in lore.tags) TagPill(tag, fontSize: 12),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                Text(
                  'Created: ${_date(lore.createdAt)}',
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
                const SizedBox(height: 4),
                Text(
                  'Last edited: ${_date(lore.updatedAt)}',
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
                if (related.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  Text(
                    'Related Lores',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 110,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: related.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) => SizedBox(
                        width: 160,
                        child: Card(
                          child: InkWell(
                            onTap: () =>
                                context.push('/lore/${related[index].id}'),
                            borderRadius: BorderRadius.circular(16),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                related[index].title,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: colors.text,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _date(DateTime date) => '${date.day}/${date.month}/${date.year}';
}
