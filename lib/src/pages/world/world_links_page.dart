import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../lore_providers.dart';
import '../../models/world.dart';
import '../../partner_providers.dart';
import '../../theme/tera_theme.dart';
import '../../widgets/link_sheet.dart';
import '../../widgets/partner_widgets.dart';
import '../../world_providers.dart';
import '../lore/lore_hub_page.dart' show ScopeBadge;

/// "See All" lists — `/world/:id/partners` and `/world/:id/lore`.
class WorldLinksPage extends ConsumerStatefulWidget {
  const WorldLinksPage({
    super.key,
    required this.worldId,
    required this.showPartners,
  });

  final int worldId;

  /// True → partners list; false → lore list.
  final bool showPartners;

  @override
  ConsumerState<WorldLinksPage> createState() => _WorldLinksPageState();
}

class _WorldLinksPageState extends ConsumerState<WorldLinksPage> {
  World? get _world => ref
      .read(worldsProvider)
      .where((world) => world.id == widget.worldId)
      .firstOrNull;

  Future<void> _linkMore(World world) async {
    final notifier = ref.read(worldsProvider.notifier);
    final partners = ref.read(partnersProvider);
    final lores = ref.read(loresProvider);
    final currentPartners = {
      for (final p in partnersInWorld(partners, world)) p.id,
    };
    final currentLores = {for (final l in loresInWorld(lores, world)) l.id};

    if (widget.showPartners) {
      final selected = await showLinkSheet(
        context: context,
        title: 'Link Partners',
        searchHint: 'Search partners...',
        initiallySelected: currentPartners,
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
        notifier.saveWithLinks(
          world,
          partnerIds: selected,
          loreIds: currentLores,
        );
        setState(() {});
      }
    } else {
      final selected = await showLinkSheet(
        context: context,
        title: 'Link Lore',
        searchHint: 'Search lore...',
        initiallySelected: currentLores,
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
        notifier.saveWithLinks(
          world,
          partnerIds: currentPartners,
          loreIds: selected,
        );
        setState(() {});
      }
    }
  }

  void _confirmUnlink(
    World world, {
    required String name,
    required VoidCallback unlink,
  }) {
    final message = widget.showPartners
        ? 'Unlink $name from ${world.name}? They will become worldless.'
        : 'Unlink "$name" from ${world.name}? It will become freestanding.';
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              unlink();
              setState(() {});
            },
            child: const Text('Unlink'),
          ),
        ],
      ),
    );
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
    ref.watch(worldsProvider);
    final notifier = ref.read(worldsProvider.notifier);
    final partners = widget.showPartners
        ? partnersInWorld(ref.watch(partnersProvider), world)
        : null;
    final lores = widget.showPartners
        ? null
        : loresInWorld(ref.watch(loresProvider), world);
    final count = partners?.length ?? lores!.length;
    final kind = widget.showPartners ? 'Partners' : 'Lore';

    return Scaffold(
      appBar: AppBar(title: Text(world.name)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  '$kind in ${world.name}',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: colors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$count entries',
                  style: TextStyle(fontSize: 13, color: colors.textMuted),
                ),
                const SizedBox(height: 16),
                if (widget.showPartners)
                  for (final partner in partners!)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: PartnerAvatar(
                          partner: partner,
                          size: 44,
                          radius: 10,
                        ),
                        title: Text(
                          partner.variantName != null
                              ? '${partner.name} — ${partner.variantName}'
                              : partner.name,
                        ),
                        subtitle: Text(
                          [
                            if (partner.race != null) partner.race!,
                            if (partner.pronouns != null) partner.pronouns!,
                            partner.isAlt ? 'Alt' : 'Base',
                          ].join(' • '),
                        ),
                        trailing: TextButton(
                          onPressed: () => _confirmUnlink(
                            world,
                            name: partner.name,
                            unlink: () =>
                                notifier.unlinkPartner(world, partner),
                          ),
                          child: const Text('Unlink'),
                        ),
                        onTap: () => context.push('/partner/${partner.id}'),
                      ),
                    )
                else
                  for (final lore in lores!)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text(
                          lore.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: ScopeBadge(scope: lore.scope),
                          ),
                        ),
                        trailing: TextButton(
                          onPressed: () => _confirmUnlink(
                            world,
                            name: lore.title,
                            unlink: () => notifier.unlinkLore(world, lore),
                          ),
                          child: const Text('Unlink'),
                        ),
                        onTap: () => context.push('/lore/${lore.id}'),
                      ),
                    ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => _linkMore(world),
                  child: Text('+ Link More $kind'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
