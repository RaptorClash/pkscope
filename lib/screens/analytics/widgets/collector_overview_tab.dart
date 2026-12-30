import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/pkscope_core.dart';
import '../../../i18n/strings.g.dart';
import '../../../theme/pkscope_theme_builder.dart';

/// Collector overview tab displaying deduplicated cross-Dex species, shiny, form, and alpha metrics.
class CollectorOverviewTab extends StatelessWidget {
  final GlobalCollectorStats stats;

  const CollectorOverviewTab({super.key, required this.stats});

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final sem = PkScopeSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF13161C) : Colors.white;
    final tileBg = cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.35 : 0.5);
    final borderColor =
        isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.08);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Hero Coverage Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            t.analytics_species_coverage.toUpperCase(),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.7,
                              color: cs.onSurfaceVariant,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: sem.caught.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: sem.caught.withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            '${stats.speciesCompletionPercent.toStringAsFixed(1)}%',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: sem.caught,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '${stats.uniqueCaughtSpeciesCount}',
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (stats.totalCatalogSpeciesCount > 0) ...[
                              const SizedBox(width: 6),
                              Text(
                                '/ ${stats.totalCatalogSpeciesCount} ${t.analytics_species_unit}',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: cs.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ],
                        ),
                        Text(
                          '${t.analytics_shiny_species}: ${stats.uniqueShinySpeciesCount} (${stats.shinySpeciesCompletionPercent.toStringAsFixed(1)}%)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: sem.shiny,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: stats.totalCatalogSpeciesCount > 0
                            ? (stats.uniqueCaughtSpeciesCount /
                                      stats.totalCatalogSpeciesCount)
                                  .clamp(0.0, 1.0)
                            : 0.0,
                        minHeight: 10,
                        backgroundColor: tileBg,
                        valueColor: AlwaysStoppedAnimation<Color>(sem.caught),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: stats.totalCatalogSpeciesCount > 0
                            ? (stats.uniqueShinySpeciesCount /
                                      stats.totalCatalogSpeciesCount)
                                  .clamp(0.0, 1.0)
                            : 0.0,
                        minHeight: 6,
                        backgroundColor: tileBg,
                        valueColor: AlwaysStoppedAnimation<Color>(sem.shiny),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      t.analytics_species_note,
                      style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // KPI Grid
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 560 ? 4 : 2;
                  const spacing = 10.0;
                  final itemW = (constraints.maxWidth - spacing * (cols - 1)) / cols;
                  final items = [
                    (
                      label: t.analytics_unique_forms,
                      value: '${stats.uniqueCaughtFormsCount}',
                      color: cs.onSurface,
                    ),
                    (
                      label: t.analytics_shiny_forms,
                      value: '${stats.uniqueShinyFormsCount}',
                      color: sem.shiny,
                    ),
                    (
                      label: t.analytics_alphas,
                      value: '${stats.uniqueAlphaCount}',
                      color: sem.alpha,
                    ),
                    (
                      label: t.analytics_active_dexes,
                      value: '${stats.totalDexCount}',
                      color: cs.primary,
                    ),
                  ];
                  return Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: items.map((item) {
                      return SizedBox(
                        width: itemW,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: borderColor),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.label,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: cs.onSurfaceVariant,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                item.value,
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: item.color,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const SizedBox(height: 14),

              // Top Dexes Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.analytics_top_dexes.toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (stats.topDexSummaries.isEmpty)
                      Text(
                        t.analytics_no_dexes_yet,
                        style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                      )
                    else
                      for (var i = 0; i < stats.topDexSummaries.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: borderColor),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              Icon(
                                stats.topDexSummaries[i].isShinyDex
                                    ? Icons.auto_awesome
                                    : Icons.book_outlined,
                                size: 18,
                                color: stats.topDexSummaries[i].isShinyDex
                                    ? sem.shiny
                                    : cs.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  stats.topDexSummaries[i].title,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                stats.totalCatalogSpeciesCount > 0
                                    ? '${stats.topDexSummaries[i].caughtCount} (${(stats.topDexSummaries[i].caughtCount / stats.totalCatalogSpeciesCount * 100).clamp(0, 100).toStringAsFixed(1)}%)'
                                    : '${stats.topDexSummaries[i].caughtCount}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: stats.topDexSummaries[i].isShinyDex
                                      ? sem.shiny
                                      : cs.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
