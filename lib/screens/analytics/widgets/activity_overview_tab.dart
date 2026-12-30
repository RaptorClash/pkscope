import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/pkscope_core.dart';
import '../../../i18n/strings.g.dart';
import '../../../theme/pkscope_theme_builder.dart';

/// Activity analytics tab with 12-Month Bar Chart <-> Calendar Heatmap toggle,
/// method & game breakdowns, and recent milestones.
class ActivityOverviewTab extends StatefulWidget {
  final GlobalActivityStats stats;
  final DateTime referenceDate;

  const ActivityOverviewTab({
    super.key,
    required this.stats,
    required this.referenceDate,
  });

  @override
  State<ActivityOverviewTab> createState() => _ActivityOverviewTabState();
}

class _ActivityOverviewTabState extends State<ActivityOverviewTab> {
  bool _showHeatmap = false;

  static const _monthNamesDe = [
    'Jan', 'Feb', 'Mär', 'Apr', 'Mai', 'Jun',
    'Jul', 'Aug', 'Sep', 'Okt', 'Nov', 'Dez',
  ];
  static const _monthNamesEn = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String _monthLabel(int month) {
    final isDe = LocaleSettings.currentLocale.languageCode == 'de';
    final names = isDe ? _monthNamesDe : _monthNamesEn;
    return names[(month - 1).clamp(0, 11)];
  }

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

    final hasAnyActivity = widget.stats.recentMilestones.isNotEmpty ||
        widget.stats.methodBreakdown.isNotEmpty ||
        widget.stats.dailyEventCounts.isNotEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Activity Chart / Heatmap Card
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
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          t.analytics_activity_title.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildModeBtn(
                                key: const Key('analytics_mode_months_btn'),
                                label: t.analytics_activity_months,
                                active: !_showHeatmap,
                                onTap: () => setState(() => _showHeatmap = false),
                              ),
                              _buildModeBtn(
                                key: const Key('analytics_mode_heatmap_btn'),
                                label: t.analytics_activity_heatmap,
                                active: _showHeatmap,
                                onTap: () => setState(() => _showHeatmap = true),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (!_showHeatmap)
                      _buildMonthlyChart(context, sem.shiny, cs.onSurfaceVariant)
                    else
                      _buildCalendarHeatmap(context, sem.shiny, borderColor),
                    const SizedBox(height: 10),
                    Text(
                      _showHeatmap
                          ? t.analytics_activity_heatmap_subtitle
                          : t.analytics_activity_months_subtitle,
                      style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              if (!hasAnyActivity)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: borderColor),
                  ),
                  child: Text(
                    t.analytics_no_activity_yet,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                )
              else ...[
                if (widget.stats.methodBreakdown.isNotEmpty) ...[
                  _buildGroupCard(
                    context,
                    title: t.analytics_method_breakdown,
                    cardBg: cardBg,
                    borderColor: borderColor,
                    rows: widget.stats.methodBreakdown
                        .take(8)
                        .map(
                          (m) => (
                            title: m.name,
                            value:
                                '${t.analytics_hunts_count(count: '${m.completedHunts}')} · ${t.analytics_avg_enc_short(count: '${m.averageEncounters.round()}')}',
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 14),
                ],
                if (widget.stats.gameBreakdown.isNotEmpty) ...[
                  _buildGroupCard(
                    context,
                    title: t.analytics_game_breakdown,
                    cardBg: cardBg,
                    borderColor: borderColor,
                    rows: widget.stats.gameBreakdown
                        .take(8)
                        .map(
                          (g) => (
                            title: g.name,
                            value:
                                '${t.analytics_hunts_count(count: '${g.completedHunts}')} · ${t.analytics_avg_enc_short(count: '${g.averageEncounters.round()}')}',
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 14),
                ],
                if (widget.stats.recentMilestones.isNotEmpty)
                  _buildRecentMilestonesCard(context, cardBg, borderColor, sem),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeBtn({
    required Key key,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? cs.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: active ? cs.onPrimary : cs.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildMonthlyChart(BuildContext context, Color barColor, Color muted) {
    final buckets = widget.stats.monthlyBuckets;
    final maxEvents = buckets.fold<int>(
      1,
      (maxV, b) => math.max(maxV, b.totalEvents),
    );

    return SizedBox(
      key: const Key('analytics_monthly_chart'),
      height: 132,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: buckets.map((b) {
          final hasEvents = b.totalEvents > 0;
          final heightFactor = hasEvents
              ? (b.totalEvents / maxEvents).clamp(0.14, 1.0)
              : 0.05;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    hasEvents ? '${b.totalEvents}' : '',
                    style: TextStyle(fontSize: 9, color: muted),
                  ),
                  const SizedBox(height: 3),
                  Flexible(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: heightFactor,
                        child: Container(
                          width: double.infinity,
                          constraints: const BoxConstraints(maxWidth: 26, minHeight: 4),
                          decoration: BoxDecoration(
                            color: hasEvents
                                ? barColor
                                : barColor.withValues(alpha: 0.16),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(5),
                              bottom: Radius.circular(2),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _monthLabel(b.month),
                      style: TextStyle(fontSize: 9, color: muted),
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCalendarHeatmap(
    BuildContext context,
    Color baseColor,
    Color borderColor,
  ) {
    final t = Translations.of(context);
    final cs = Theme.of(context).colorScheme;
    final emptyColor = cs.surfaceContainerHighest.withValues(alpha: 0.45);
    final todayUtc = DateTime.utc(
      widget.referenceDate.year,
      widget.referenceDate.month,
      widget.referenceDate.day,
    );
    const totalDays = GlobalAnalyticsCalculator.heatmapDayCount;
    final startUtc = todayUtc.subtract(const Duration(days: totalDays - 1));
    final maxDaily = widget.stats.dailyEventCounts.values.fold<int>(
      1,
      math.max,
    );

    Color cellColor(int count) {
      if (count <= 0) return emptyColor;
      final ratio = count / maxDaily;
      if (ratio <= 0.25) return baseColor.withValues(alpha: 0.30);
      if (ratio <= 0.50) return baseColor.withValues(alpha: 0.55);
      if (ratio <= 0.75) return baseColor.withValues(alpha: 0.80);
      return baseColor;
    }

    const weeks = totalDays ~/ 7;
    return Column(
      key: const Key('analytics_calendar_heatmap'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: List.generate(weeks, (weekIdx) {
              return Padding(
                padding: const EdgeInsets.only(right: 3),
                child: Column(
                  children: List.generate(7, (dayIdx) {
                    final dt = startUtc.add(Duration(days: weekIdx * 7 + dayIdx));
                    final key =
                        '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
                    final count = widget.stats.dailyEventCounts[key] ?? 0;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Tooltip(
                        message: '$key: $count',
                        child: Container(
                          width: 13,
                          height: 13,
                          decoration: BoxDecoration(
                            color: cellColor(count),
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(
                              color: borderColor,
                              width: 0.5,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              t.analytics_heatmap_less,
              style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
            ),
            const SizedBox(width: 4),
            for (final alpha in [0.0, 0.30, 0.55, 0.80, 1.0]) ...[
              Container(
                width: 11,
                height: 11,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(
                  color: alpha == 0.0 ? emptyColor : baseColor.withValues(alpha: alpha),
                  borderRadius: BorderRadius.circular(2.5),
                ),
              ),
            ],
            const SizedBox(width: 4),
            Text(
              t.analytics_heatmap_more,
              style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildGroupCard(
    BuildContext context, {
    required String title,
    required Color cardBg,
    required Color borderColor,
    required List<({String title, String value})> rows,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Container(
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
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: borderColor),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      rows[i].title,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      rows[i].value,
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      textAlign: TextAlign.end,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecentMilestonesCard(
    BuildContext context,
    Color cardBg,
    Color borderColor,
    PkScopeSemanticColors sem,
  ) {
    final t = Translations.of(context);
    final cs = Theme.of(context).colorScheme;
    final items = widget.stats.recentMilestones;
    return Container(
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
            t.analytics_recent_milestones.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 1, color: borderColor),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  Icon(
                    items[i].isPhase ? Icons.layers_outlined : Icons.auto_awesome,
                    size: 16,
                    color: items[i].isPhase ? Colors.purpleAccent : sem.shiny,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      items[i].isPhase && items[i].phaseNumber != null
                          ? '${t.analytics_phase_label(phase: '${items[i].phaseNumber}')}: ${items[i].pokemonName}'
                          : items[i].pokemonName,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      [
                        '${items[i].encounters}',
                        if (items[i].oddsRatio != null)
                          '${items[i].oddsRatio!.toStringAsFixed(2)}x',
                        '${items[i].timestamp.day.toString().padLeft(2, '0')}.${items[i].timestamp.month.toString().padLeft(2, '0')}.${items[i].timestamp.year}',
                      ].join(' · '),
                      style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                      textAlign: TextAlign.end,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
