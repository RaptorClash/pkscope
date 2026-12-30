import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:provider/provider.dart';
import '../../i18n/strings.g.dart';
import '../../providers/dex_provider.dart';
import '../../providers/shiny_hunt_provider.dart';
import 'widgets/activity_overview_tab.dart';
import 'widgets/collector_overview_tab.dart';
import 'widgets/shiny_luck_tab.dart';

/// Fullscreen dashboard presenting global cross-Dex collector stats,
/// Shiny Hunt luck ratios & records, and historical activity visualizations.
class GlobalAnalyticsScreen extends StatefulWidget {
  final int initialTabIndex;

  const GlobalAnalyticsScreen({super.key, this.initialTabIndex = 0});

  @override
  State<GlobalAnalyticsScreen> createState() => _GlobalAnalyticsScreenState();
}

class _GlobalAnalyticsScreenState extends State<GlobalAnalyticsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final dexProvider = context.watch<DexProvider>();
    final huntProvider = context.watch<ShinyHuntProvider>();
    final cs = Theme.of(context).colorScheme;

    final snapshot = GlobalAnalyticsCalculator.calculate(
      dexes: dexProvider.userDexes,
      hunts: huntProvider.hunts,
      catalog: dexProvider.allPokemon,
    );

    final totalHunts = snapshot.shinyLuck.completedHuntCount +
        snapshot.shinyLuck.activeHuntCount +
        snapshot.shinyLuck.pausedHuntCount;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.insights_rounded),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t.analytics_title,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          if (!snapshot.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  t.analytics_dexes_hunts_badge(
                    dexes: '${snapshot.collector.totalDexCount}',
                    hunts: '$totalHunts',
                  ),
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
              ),
            ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: false,
          tabs: [
            Tab(
              child: Text(
                t.analytics_tab_collector,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
            Tab(
              child: Text(
                t.analytics_tab_shiny_luck,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
            Tab(
              child: Text(
                t.analytics_tab_activity,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
          ],
        ),
      ),
      body: snapshot.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.insights_rounded,
                        size: 52,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        t.analytics_empty_title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        t.analytics_empty_subtitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: cs.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            )
          : TabBarView(
              controller: _tabController,
              children: [
                CollectorOverviewTab(stats: snapshot.collector),
                ShinyLuckTab(stats: snapshot.shinyLuck),
                ActivityOverviewTab(
                  stats: snapshot.activity,
                  hunts: huntProvider.hunts,
                  referenceDate: snapshot.generatedAt,
                ),
              ],
            ),
    );
  }
}
