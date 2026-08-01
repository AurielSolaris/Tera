import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../lore_providers.dart';
import '../../models/lore.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';
import '../../world_providers.dart';

enum _LoreSort { recent, title, timeline }

enum _LoreFilter { all, baseOnly, variantOnly, allVariants, freestanding }

class LoreHubPage extends ConsumerStatefulWidget {
  const LoreHubPage({super.key});

  @override
  ConsumerState<LoreHubPage> createState() => _LoreHubPageState();
}

class _LoreHubPageState extends ConsumerState<LoreHubPage> {
  final _search = TextEditingController();
  String _query = '';
  _LoreSort _sort = _LoreSort.recent;
  LoreScope? _scope;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Lore> _visibleLores(List<Lore> lores) {
    final filtered = searchLores(
      lores,
      _query,
    ).where((lore) => _scope == null || lore.scope == _scope).toList();
    switch (_sort) {
      case _LoreSort.recent:
        return filtered;
      case _LoreSort.title:
        filtered.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case _LoreSort.timeline:
        filtered.sort((a, b) {
          final aTime = a.chronologicalOrder;
          final bTime = b.chronologicalOrder;
          if (aTime == null && bTime == null) {
            return (a.timelineDate ?? '').compareTo(b.timelineDate ?? '');
          }
          if (aTime == null) return 1;
          if (bTime == null) return -1;
          return aTime.compareTo(bTime);
        });
    }
    return filtered;
  }

  void _showMenu(Lore lore) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit'),
              onTap: () {
                Navigator.pop(sheetContext);
                context.push('/lore/${lore.id}/edit');
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy_outlined),
              title: const Text('Duplicate'),
              onTap: () {
                Navigator.pop(sheetContext);
                ref.read(loresProvider.notifier).duplicate(lore);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('"${lore.title}" duplicated.')),
                );
              },
            ),
            ListTile(
              leading: Icon(
                lore.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
              ),
              title: Text(lore.isPinned ? 'Unpin' : 'Pin'),
              onTap: () {
                Navigator.pop(sheetContext);
                ref.read(loresProvider.notifier).togglePinned(lore);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete'),
              onTap: () {
                Navigator.pop(sheetContext);
                _confirmDelete(lore);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(Lore lore) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text('Delete "${lore.title}"? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              ref.read(loresProvider.notifier).delete(lore);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final lores = _visibleLores(ref.watch(loresProvider));
    final hasFilters = _query.trim().isNotEmpty || _scope != null;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Your Lore',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: colors.text,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Import from a file',
                    icon: const Icon(Icons.file_download_outlined),
                    onPressed: () => context.push('/lore/import'),
                  ),
                  PopupMenuButton<_LoreFilter>(
                    tooltip: 'Filter',
                    onSelected: (filter) => setState(() {
                      _scope = switch (filter) {
                        _LoreFilter.all => null,
                        _LoreFilter.baseOnly => LoreScope.baseOnly,
                        _LoreFilter.variantOnly => LoreScope.variantOnly,
                        _LoreFilter.allVariants => LoreScope.allVariants,
                        _LoreFilter.freestanding => LoreScope.freestanding,
                      };
                    }),
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: _LoreFilter.all,
                        child: Text('All lore'),
                      ),
                      for (final filter in _LoreFilter.values.skip(1))
                        PopupMenuItem(
                          value: filter,
                          child: Text(
                            scopeLabel(switch (filter) {
                              _LoreFilter.all => LoreScope.freestanding,
                              _LoreFilter.baseOnly => LoreScope.baseOnly,
                              _LoreFilter.variantOnly => LoreScope.variantOnly,
                              _LoreFilter.allVariants => LoreScope.allVariants,
                              _LoreFilter.freestanding =>
                                LoreScope.freestanding,
                            }),
                          ),
                        ),
                    ],
                    icon: const Icon(Icons.filter_list),
                  ),
                  PopupMenuButton<_LoreSort>(
                    tooltip: 'Sort',
                    onSelected: (sort) => setState(() => _sort = sort),
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: _LoreSort.recent,
                        child: Text('Recent'),
                      ),
                      PopupMenuItem(
                        value: _LoreSort.title,
                        child: Text('Title'),
                      ),
                      PopupMenuItem(
                        value: _LoreSort.timeline,
                        child: Text('Timeline'),
                      ),
                    ],
                    icon: const Icon(Icons.sort),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: TextField(
                controller: _search,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  labelText: 'Search lore...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: hasFilters
                      ? IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: 'Clear filters',
                          onPressed: () => setState(() {
                            _search.clear();
                            _query = '';
                            _scope = null;
                          }),
                        )
                      : null,
                ),
              ),
            ),
            Expanded(
              child: lores.isEmpty
                  ? _EmptyLoreState(
                      filtered: hasFilters,
                      onAdd: () => context.push('/lore/new'),
                      onImport: () => context.push('/lore/import'),
                      onClear: () => setState(() {
                        _search.clear();
                        _query = '';
                        _scope = null;
                      }),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(24, 4, 24, 96),
                      itemCount: lores.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) => LoreCard(
                        lore: lores[index],
                        onTap: () => context.push('/lore/${lores[index].id}'),
                        onLongPress: () => _showMenu(lores[index]),
                      ),
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/lore/new'),
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.text,
        icon: Icon(Icons.add, color: colors.primary),
        label: const Text('Add Lore'),
      ),
    );
  }
}

class _EmptyLoreState extends StatelessWidget {
  const _EmptyLoreState({
    required this.filtered,
    required this.onAdd,
    required this.onImport,
    required this.onClear,
  });

  final bool filtered;
  final VoidCallback onAdd;
  final VoidCallback onImport;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    if (filtered) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'No lore matches your filters.',
              style: TextStyle(color: colors.textMuted),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onClear,
              child: const Text('Clear Filters'),
            ),
          ],
        ),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_stories_outlined, size: 52, color: colors.primary),
            const SizedBox(height: 16),
            Text(
              'Your library is silent.',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: colors.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'The stories are waiting for you to write them.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.textMuted),
            ),
            const SizedBox(height: 20),
            OutlinedButton(onPressed: onAdd, child: const Text('+ Add Lore')),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: onImport,
              icon: const Icon(Icons.file_download_outlined, size: 18),
              label: const Text('Import from a file'),
            ),
          ],
        ),
      ),
    );
  }
}

class LoreCard extends ConsumerWidget {
  const LoreCard({
    super.key,
    required this.lore,
    required this.onTap,
    this.onLongPress,
  });

  final Lore lore;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final worldLabel = worldLabelFor(lore.worldId, ref.watch(worldsProvider));
    final preview = lore.format == LoreFormat.bulletPoints
        ? loreBullets(lore).take(2).map((bullet) => '• $bullet').join('\n')
        : lorePlainText(lore);
    return Semantics(
      button: true,
      label: '${lore.title}. ${scopeLabel(lore.scope)}. Double-tap to read.',
      child: Card(
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (lore.isPinned) ...[
                      Icon(Icons.push_pin, size: 17, color: colors.primary),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        lore.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: colors.text,
                        ),
                      ),
                    ),
                  ],
                ),
                if (lore.subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    lore.subtitle!,
                    style: TextStyle(fontSize: 13, color: colors.textMuted),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ScopeBadge(scope: lore.scope),
                    if (lore.timelineDate != null)
                      Chip(
                        label: Text(lore.timelineDate!),
                        backgroundColor: colors.primaryContainer,
                      ),
                    if (worldLabel != null)
                      Chip(
                        label: Text(worldLabel),
                        backgroundColor: colors.secondaryContainer,
                      ),
                  ],
                ),
                if (preview.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    preview,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: colors.text),
                  ),
                ],
                if (lore.tags.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [for (final tag in lore.tags) TagPill(tag)],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String scopeLabel(LoreScope scope) => switch (scope) {
  LoreScope.baseOnly => 'Base Only',
  LoreScope.variantOnly => 'Variant Only',
  LoreScope.allVariants => 'All Variants',
  LoreScope.freestanding => 'Freestanding',
};

class ScopeBadge extends StatelessWidget {
  const ScopeBadge({super.key, required this.scope});

  final LoreScope scope;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final (color, icon) = switch (scope) {
      LoreScope.baseOnly => (colors.primary, null),
      LoreScope.variantOnly => (colors.secondary, Icons.account_tree),
      LoreScope.allVariants => (colors.accent, Icons.auto_awesome),
      LoreScope.freestanding => (colors.textMuted, Icons.cloud_outlined),
    };
    return Chip(
      avatar: icon == null ? null : Icon(icon, size: 15, color: colors.text),
      label: Text(
        scopeLabel(scope),
        style: TextStyle(fontSize: 12, color: colors.text),
      ),
      backgroundColor: color,
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
    );
  }
}
