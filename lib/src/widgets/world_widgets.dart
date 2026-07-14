import 'package:flutter/material.dart';

import '../models/world.dart';
import '../theme/tera_theme.dart';
import 'partner_widgets.dart';

/// Gradient placeholder when a world has no cover — a possibility, not a box.
class WorldCoverPlaceholder extends StatelessWidget {
  const WorldCoverPlaceholder({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Container(
      decoration: BoxDecoration(
        color: colors.background,
        gradient: RadialGradient(
          center: const Alignment(0.3, 0.7),
          radius: 0.9,
          colors: [
            colors.primary.withValues(alpha: 0.08),
            colors.surface.withValues(alpha: 0),
          ],
        ),
      ),
      child: Center(
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : '?',
          style: TextStyle(
            fontSize: 48,
            fontWeight: FontWeight.w200,
            color: colors.primary.withValues(alpha: 0.2),
          ),
        ),
      ),
    );
  }
}

/// 2:1 cover area used by cards, the form, and the detail page.
class WorldCover extends StatelessWidget {
  const WorldCover({super.key, required this.world, this.radius = 12});

  final World world;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: world.coverImage != null
          ? 'Cover image for ${world.name}.'
          : 'No cover image set.',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: AspectRatio(
          aspectRatio: 2,
          child: world.coverImage != null
              ? Image.memory(
                  world.coverImage!,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                )
              : WorldCoverPlaceholder(name: world.name),
        ),
      ),
    );
  }
}

class WorldBadge extends StatelessWidget {
  const WorldBadge(this.label, {super.key, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label, style: TextStyle(fontSize: 11, color: colors.text)),
    );
  }
}

/// The atlas entry. Counts are passed in because membership is derived
/// from partner/lore records.
class WorldCard extends StatelessWidget {
  const WorldCard({
    super.key,
    required this.world,
    required this.partnerCount,
    required this.loreCount,
    required this.onTap,
    this.onLongPress,
  });

  final World world;
  final int partnerCount;
  final int loreCount;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final hasLinks = partnerCount > 0 || loreCount > 0;
    return Semantics(
      button: true,
      label:
          '${world.name}.'
          '${world.subtitle != null ? ' ${world.subtitle}.' : ''}'
          '${world.worldType != null ? ' ${world.worldType}.' : ''}'
          ' $partnerCount partners, $loreCount lore. Double-tap to open.',
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: hasLinks ? colors.secondary : colors.border,
            width: hasLinks ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WorldCover(world: world),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (world.isPinned) ...[
                      Icon(Icons.push_pin, size: 17, color: colors.primary),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        world.name,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: colors.text,
                        ),
                      ),
                    ),
                    if (world.shorthand != null)
                      Text(
                        world.shorthand!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.1,
                          color: colors.textMuted,
                        ),
                      ),
                  ],
                ),
                if (world.subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    world.subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: colors.textMuted),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (world.worldType != null)
                      WorldBadge(world.worldType!, color: colors.primary),
                    if (world.creator != null)
                      WorldBadge(world.creator!, color: colors.secondary),
                    if (world.age != null)
                      WorldBadge('Age: ${world.age}', color: colors.accent),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '$partnerCount partners • $loreCount lore',
                  style: TextStyle(fontSize: 12, color: colors.textMuted),
                ),
                if (world.tags.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [for (final tag in world.tags) TagPill(tag)],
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
