import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../lore_providers.dart';
import '../../models/world.dart';
import '../../partner_providers.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/partner_widgets.dart';
import '../../widgets/world_widgets.dart';
import '../../world_providers.dart';

enum _WorldSort { recent, title, mostPartners, mostLore }

/// World Hub — `/dashboard/worlds`. The atlas.
class WorldHubPage extends ConsumerStatefulWidget {
  const WorldHubPage({super.key});

  @override
  ConsumerState<WorldHubPage> createState() => _WorldHubPageState();
}

class _WorldHubPageState extends ConsumerState<WorldHubPage> {
  final _search = TextEditingController();
  String _query = '';
  _WorldSort _sort = _WorldSort.recent;
  String? _typeFilter;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<World> _visibleWorlds(List<World> worlds) {
    final partners = ref.read(partnersProvider);
    final lores = ref.read(loresProvider);
    final filtered = searchWorlds(worlds, _query)
        .where((world) => _typeFilter == null || world.worldType == _typeFilter)
        .toList();
    switch (_sort) {
      case _WorldSort.recent:
        return filtered; // Provider order: pinned first, then newest.
      case _WorldSort.title:
        filtered.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      case _WorldSort.mostPartners:
        filtered.sort(
          (a, b) => partnersInWorld(
            partners,
            b,
          ).length.compareTo(partnersInWorld(partners, a).length),
        );
      case _WorldSort.mostLore:
        filtered.sort(
          (a, b) => loresInWorld(
            lores,
            b,
          ).length.compareTo(loresInWorld(lores, a).length),
        );
    }
    return filtered;
  }

  void _showMenu(World world) {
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
                context.push('/world/${world.id}/edit');
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy_outlined),
              title: const Text('Duplicate'),
              onTap: () {
                Navigator.pop(sheetContext);
                ref.read(worldsProvider.notifier).duplicate(world);
                showTeraToast(
                  context,
                  '"${world.name}" duplicated.',
                  success: true,
                );
              },
            ),
            ListTile(
              leading: Icon(
                world.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
              ),
              title: Text(world.isPinned ? 'Unpin' : 'Pin'),
              onTap: () {
                Navigator.pop(sheetContext);
                ref.read(worldsProvider.notifier).togglePinned(world);
                showTeraToast(
                  context,
                  world.isPinned
                      ? '"${world.name}" pinned.'
                      : '"${world.name}" unpinned.',
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete'),
              onTap: () {
                Navigator.pop(sheetContext);
                _confirmDelete(world);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(World world) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(
          'Delete "${world.name}"? Partners, entities, and lore '
          'linked to this world will become freestanding.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              ref.read(worldsProvider.notifier).delete(world);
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
    final worlds = _visibleWorlds(ref.watch(worldsProvider));
    final partners = ref.watch(partnersProvider);
    final lores = ref.watch(loresProvider);
    final types = {
      for (final world in ref.watch(worldsProvider))
        if (world.worldType != null) world.worldType!,
    }.toList();
    final hasFilters = _query.trim().isNotEmpty || _typeFilter != null;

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
                      'Your Worlds',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: colors.text,
                      ),
                    ),
                  ),
                  PopupMenuButton<String?>(
                    tooltip: 'Filter',
                    onSelected: (type) => setState(
                      () => _typeFilter = type == 'all' ? null : type,
                    ),
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'all',
                        child: Text('All worlds'),
                      ),
                      for (final type in types)
                        PopupMenuItem(value: type, child: Text(type)),
                    ],
                    icon: const Icon(Icons.filter_list),
                  ),
                  PopupMenuButton<_WorldSort>(
                    tooltip: 'Sort',
                    onSelected: (sort) => setState(() => _sort = sort),
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: _WorldSort.recent,
                        child: Text('Recent'),
                      ),
                      PopupMenuItem(
                        value: _WorldSort.title,
                        child: Text('Title'),
                      ),
                      PopupMenuItem(
                        value: _WorldSort.mostPartners,
                        child: Text('Most partners'),
                      ),
                      PopupMenuItem(
                        value: _WorldSort.mostLore,
                        child: Text('Most lore'),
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
                  labelText: 'Search worlds...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: hasFilters
                      ? IconButton(
                          icon: const Icon(Icons.close),
                          tooltip: 'Clear filters',
                          onPressed: () => setState(() {
                            _search.clear();
                            _query = '';
                            _typeFilter = null;
                          }),
                        )
                      : null,
                ),
              ),
            ),
            Expanded(
              child: worlds.isEmpty
                  ? _EmptyAtlas(
                      filtered: hasFilters,
                      onAdd: () => context.push('/world/new'),
                      onClear: () => setState(() {
                        _search.clear();
                        _query = '';
                        _typeFilter = null;
                      }),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(24, 4, 24, 96),
                      itemCount: worlds.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final world = worlds[index];
                        return WorldCard(
                          world: world,
                          partnerCount: partnersInWorld(partners, world).length,
                          loreCount: loresInWorld(lores, world).length,
                          onTap: () => context.push('/world/${world.id}'),
                          onLongPress: () => _showMenu(world),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/world/new'),
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.text,
        icon: Icon(Icons.add, color: colors.primary),
        label: const Text('Add World'),
      ),
    );
  }
}

class _EmptyAtlas extends StatelessWidget {
  const _EmptyAtlas({
    required this.filtered,
    required this.onAdd,
    required this.onClear,
  });

  final bool filtered;
  final VoidCallback onAdd;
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
              'No worlds match your filters.',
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
    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          radius: 1.1,
          colors: [
            colors.primary.withValues(alpha: 0.03),
            colors.background.withValues(alpha: 0),
          ],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.public_outlined, size: 52, color: colors.primary),
              const SizedBox(height: 16),
              Text(
                'Your atlas is blank.',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: colors.text,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'The worlds are waiting for you to name them.',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.textMuted),
              ),
              const SizedBox(height: 20),
              OutlinedButton(
                onPressed: onAdd,
                child: const Text('+ Add World'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
