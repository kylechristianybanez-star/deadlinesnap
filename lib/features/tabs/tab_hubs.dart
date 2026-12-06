import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/glass_card.dart';
import '../../data/repositories/app_repositories.dart';

/// Hub tile helper for cleanly grouping modules inside each of the 5 tabs.
class HubMenuTile {
  const HubMenuTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.route,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final String route;
}

class TabHubGrid extends ConsumerWidget {
  const TabHubGrid({
    super.key,
    required this.title,
    required this.tiles,
    this.header,
  });

  final String title;
  final List<HubMenuTile> tiles;
  final Widget? header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final crossAxisCount = width >= 960 ? 3 : (width >= 600 ? 2 : 1);
    final animate = !ref.watch(preferencesProvider).performanceMode;

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (header != null) ...[header!, const SizedBox(height: 16)],
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              mainAxisExtent: width < 380 ? 102 : 96,
            ),
            itemCount: tiles.length,
            itemBuilder: (context, i) {
              final tile = tiles[i];
              return AnimatedReveal(
                index: i.clamp(0, 6),
                enabled: animate,
                child: GlassCard(
                  onTap: () => context.push(tile.route),
                  borderColor: tile.color.withValues(alpha: 0.30),
                  glowColor: tile.color,
                  semanticLabel: tile.title,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: tile.color.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: tile.color.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Icon(tile.icon, color: tile.color),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tile.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tile.subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: tile.color.withValues(alpha: 0.8),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
