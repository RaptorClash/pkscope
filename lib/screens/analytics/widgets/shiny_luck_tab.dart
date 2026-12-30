import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/pkscope_core.dart';
import '../../../i18n/strings.g.dart';
import '../../../theme/pkscope_theme_builder.dart';
import 'analytics_line_chart.dart';

/// Shiny Luck analytics tab displaying overall weighted ratio, distribution, KPIs, and records.
class ShinyLuckTab extends StatelessWidget {
  final GlobalShinyLuckStats stats;

  const ShinyLuckTab({super.key, required this.stats});

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final sem = PkScopeSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF13161C) : Colors.white;
    final borderColor =
        isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.08);

    if (stats.completedHuntCount == 0 && stats.activeHuntCount == 0 && stats.pausedHuntCount == 0) {
      return _buildEmptyMessage(context, t.analytics_no_completed_hunts, cardBg, borderColor);
    }

    if (stats.completedHuntCount == 0) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildEmptyMessage(context, t.analytics_no_completed_hunts, cardBg, borderColor),
                const SizedBox(height: 14),
                _buildKpiGrid(context, cardBg, borderColor),
              ],
            ),
          ),
        ),
      );
    }

    final ratio = stats.overallLuckRatio;
    final ratioColor = ratio == null
        ? cs.onSurfaceVariant
        : ratio < 1.0
            ? const Color(0xFF4CAF50)
            : ratio <= 2.0
                ? const Color(0xFFFFB300)
                : const Color(0xFFE53935);
    final ratioBadge = ratio == null
        ? '—'
        : ratio < 1.0
            ? t.analytics_luck_under_odds
            : ratio <= 2.0
                ? t.analytics_luck_at_odds
                : t.analytics_luck_over_odds;

    final totalEvaluated = stats.evaluatedHuntCount;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Overall Luck Ratio Card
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
                            t.analytics_overall_luck.toUpperCase(),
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
                            color: ratioColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: ratioColor.withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            ratioBadge,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: ratioColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          ratio != null ? '${ratio.toStringAsFixed(2)}x' : '—',
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: ratioColor,
                          ),
                        ),
                        if (ratio != null)
                          Text(
                            t.analytics_luck_rolls_summary(
                              actual: '${stats.totalRollsCompleted}',
                              expected: '${stats.totalExpectedRollsCompleted.round()}',
                              count: '${stats.evaluatedHuntCount}',
                            ),
                            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                          ),
                      ],
                    ),
                    if (totalEvaluated > 0) ...[
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: SizedBox(
                          height: 12,
                          child: Row(
                            children: [
                              if (stats.underOddsCount > 0)
                                Expanded(
                                  flex: stats.underOddsCount,
                                  child: Container(color: const Color(0xFF4CAF50)),
                                ),
                              if (stats.atOddsCount > 0)
                                Expanded(
                                  flex: stats.atOddsCount,
                                  child: Container(color: const Color(0xFFFFB300)),
                                ),
                              if (stats.overOddsCount > 0)
                                Expanded(
                                  flex: stats.overOddsCount,
                                  child: Container(color: const Color(0xFFE53935)),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          Text(
                            '● ${t.analytics_luck_under_odds}: ${stats.underOddsCount}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF4CAF50),
                            ),
                          ),
                          Text(
                            '● ${t.analytics_luck_at_odds}: ${stats.atOddsCount}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFFFB300),
                            ),
                          ),
                          Text(
                            '● ${t.analytics_luck_over_odds}: ${stats.overOddsCount}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFE53935),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Luck Ratio Trend Line Chart Card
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
                      t.analytics_luck_trend_title.toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (stats.luckTrendPoints.length >= 2) ...[
                      AnalyticsLineChart(
                        key: const Key('analytics_luck_trend_chart'),
                        height: 165,
                        lineColor: ratioColor,
                        referenceValue: 1.0,
                        referenceLabel: '1.0x',
                        yLabelFormatter: (v) => '${v.toStringAsFixed(1)}x',
                        points: stats.luckTrendPoints.map((p) {
                          final dotColor = p.huntRatio < 1.0
                              ? const Color(0xFF4CAF50)
                              : p.huntRatio <= 2.0
                                  ? const Color(0xFFFFB300)
                                  : const Color(0xFFE53935);
                          final label =
                              '${p.completedAt.month.toString().padLeft(2, '0')}/${(p.completedAt.year % 100).toString().padLeft(2, '0')}';
                          return AnalyticsChartPoint(
                            label: label,
                            value: p.cumulativeRatio,
                            pointColor: dotColor,
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        t.analytics_luck_trend_subtitle,
                        style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                      ),
                    ] else
                      Text(
                        t.analytics_luck_trend_min_points,
                        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // KPI Grid
              _buildKpiGrid(context, cardBg, borderColor),
              const SizedBox(height: 14),

              // Records Card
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
                      t.analytics_records_title.toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (stats.fastestByEncounters != null)
                      _buildRecordRow(
                        icon: Icons.bolt,
                        iconColor: sem.caught,
                        label: t.analytics_record_fastest_enc,
                        value:
                            '${stats.fastestByEncounters!.pokemonName} · ${stats.fastestByEncounters!.totalEncounters}',
                        borderColor: borderColor,
                      ),
                    if (stats.longestByEncounters != null)
                      _buildRecordRow(
                        icon: Icons.trending_up,
                        iconColor: sem.alpha,
                        label: t.analytics_record_longest_enc,
                        value:
                            '${stats.longestByEncounters!.pokemonName} · ${stats.longestByEncounters!.totalEncounters}',
                        borderColor: borderColor,
                      ),
                    if (stats.fastestByDuration != null)
                      _buildRecordRow(
                        icon: Icons.timer_outlined,
                        iconColor: sem.caught,
                        label: t.analytics_record_fastest_time,
                        value:
                            '${stats.fastestByDuration!.pokemonName} · ${ShinyHunt.formatElapsedDuration(stats.fastestByDuration!.totalTimeSeconds)}',
                        borderColor: borderColor,
                      ),
                    if (stats.longestByDuration != null)
                      _buildRecordRow(
                        icon: Icons.hourglass_bottom,
                        iconColor: sem.shiny,
                        label: t.analytics_record_longest_time,
                        value:
                            '${stats.longestByDuration!.pokemonName} · ${ShinyHunt.formatElapsedDuration(stats.longestByDuration!.totalTimeSeconds)}',
                        borderColor: borderColor,
                      ),
                    if (stats.luckiestHunt?.oddsRatio != null)
                      _buildRecordRow(
                        icon: Icons.star_rounded,
                        iconColor: const Color(0xFF4CAF50),
                        label: t.analytics_record_luckiest,
                        value:
                            '${stats.luckiestHunt!.pokemonName} · ${stats.luckiestHunt!.oddsRatio!.toStringAsFixed(2)}x',
                        valueColor: const Color(0xFF4CAF50),
                        borderColor: borderColor,
                      ),
                    if (stats.unluckiestHunt?.oddsRatio != null)
                      _buildRecordRow(
                        icon: Icons.warning_amber_rounded,
                        iconColor: const Color(0xFFE53935),
                        label: t.analytics_record_unluckiest,
                        value:
                            '${stats.unluckiestHunt!.pokemonName} · ${stats.unluckiestHunt!.oddsRatio!.toStringAsFixed(2)}x',
                        valueColor: const Color(0xFFE53935),
                        borderColor: borderColor,
                        showDivider: false,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyMessage(
    BuildContext context,
    String text,
    Color cardBg,
    Color borderColor,
  ) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_awesome_outlined, size: 42, color: cs.onSurfaceVariant),
              const SizedBox(height: 12),
              Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKpiGrid(BuildContext context, Color cardBg, Color borderColor) {
    final t = Translations.of(context);
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 560 ? 4 : 2;
        const spacing = 10.0;
        final itemW = (constraints.maxWidth - spacing * (cols - 1)) / cols;
        final items = [
          (
            label: t.analytics_avg_hunt_ratio,
            value: stats.averageHuntLuckRatio != null
                ? '${stats.averageHuntLuckRatio!.toStringAsFixed(2)}x'
                : '—',
          ),
          (
            label: t.analytics_avg_enc_per_phase,
            value: stats.averageEncountersPerPhase != null
                ? '${stats.averageEncountersPerPhase!.round()}'
                : '—',
          ),
          (
            label: t.analytics_total_encounters,
            value: '${stats.totalEncountersAllHunts}',
          ),
          (
            label: t.analytics_total_hunt_time,
            value: ShinyHunt.formatElapsedDuration(stats.totalHuntTimeSeconds),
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
                      style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.value,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildRecordRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    required Color borderColor,
    Color? valueColor,
    bool showDivider = true,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              Icon(icon, size: 17, color: iconColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: valueColor,
                  ),
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        if (showDivider) Divider(height: 1, color: borderColor),
      ],
    );
  }
}
