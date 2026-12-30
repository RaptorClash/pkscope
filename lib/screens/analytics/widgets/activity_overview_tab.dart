import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/pkscope_core.dart';
import '../../../i18n/strings.g.dart';
import '../../../theme/pkscope_theme_builder.dart';
import 'analytics_line_chart.dart';

enum _ActivityViewMode { bars, line, heatmap }

/// Activity analytics tab with navigable Week/Month/Year/All-Time period controls,
/// Bars <-> Line <-> Calendar Heatmap toggle, All-Time cumulative growth line chart,
/// method & game breakdowns, and recent milestones.
class ActivityOverviewTab extends StatefulWidget {
  final GlobalActivityStats stats;
  final List<ShinyHunt> hunts;
  final DateTime referenceDate;

  const ActivityOverviewTab({
    super.key,
    required this.stats,
    required this.hunts,
    required this.referenceDate,
  });

  @override
  State<ActivityOverviewTab> createState() => _ActivityOverviewTabState();
}

class _ActivityOverviewTabState extends State<ActivityOverviewTab> {
  ActivityPeriodGranularity _granularity = ActivityPeriodGranularity.year;
  int _offset = 0;
  _ActivityViewMode _viewMode = _ActivityViewMode.bars;

  void _setGranularity(ActivityPeriodGranularity next) {
    if (_granularity == next) return;
    setState(() {
      _granularity = next;
      _offset = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final currentLocale = LocaleSettings.currentLocale;
    final localeTag = currentLocale.scriptCode != null
        ? '${currentLocale.languageCode}-${currentLocale.scriptCode}'
        : currentLocale.languageCode;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final sem = PkScopeSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF13161C) : Colors.white;
    final borderColor =
        isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.08);

    final series = GlobalAnalyticsCalculator.buildActivitySeries(
      widget.hunts,
      granularity: _granularity,
      offset: _offset,
      now: widget.referenceDate,
      localeCode: localeTag,
    );
    final allTimeSeries = GlobalAnalyticsCalculator.buildActivitySeries(
      widget.hunts,
      granularity: ActivityPeriodGranularity.allTime,
      now: widget.referenceDate,
      localeCode: localeTag,
    );

    final hasAnyActivity = widget.stats.recentMilestones.isNotEmpty ||
        widget.stats.methodBreakdown.isNotEmpty ||
        widget.stats.dailyEventCounts.isNotEmpty ||
        allTimeSeries.buckets.isNotEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Activity Chart / Line / Heatmap Card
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
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Container(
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
                                  key: const Key('analytics_mode_bars_btn'),
                                  label: t.analytics_view_bars,
                                  active: _viewMode == _ActivityViewMode.bars,
                                  onTap: () => setState(() => _viewMode = _ActivityViewMode.bars),
                                ),
                                _buildModeBtn(
                                  key: const Key('analytics_mode_line_btn'),
                                  label: t.analytics_view_line,
                                  active: _viewMode == _ActivityViewMode.line,
                                  onTap: () => setState(() => _viewMode = _ActivityViewMode.line),
                                ),
                                _buildModeBtn(
                                  key: const Key('analytics_mode_heatmap_btn'),
                                  label: t.analytics_activity_heatmap,
                                  active: _viewMode == _ActivityViewMode.heatmap,
                                  onTap: () => setState(() => _viewMode = _ActivityViewMode.heatmap),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),

                    if (_viewMode != _ActivityViewMode.heatmap) ...[
                      const SizedBox(height: 12),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildPeriodChip(
                              key: const Key('analytics_period_week'),
                              label: t.analytics_period_week,
                              active: _granularity == ActivityPeriodGranularity.week,
                              onTap: () => _setGranularity(ActivityPeriodGranularity.week),
                            ),
                            const SizedBox(width: 6),
                            _buildPeriodChip(
                              key: const Key('analytics_period_month'),
                              label: t.analytics_period_month,
                              active: _granularity == ActivityPeriodGranularity.month,
                              onTap: () => _setGranularity(ActivityPeriodGranularity.month),
                            ),
                            const SizedBox(width: 6),
                            _buildPeriodChip(
                              key: const Key('analytics_period_year'),
                              label: t.analytics_period_year,
                              active: _granularity == ActivityPeriodGranularity.year,
                              onTap: () => _setGranularity(ActivityPeriodGranularity.year),
                            ),
                            const SizedBox(width: 6),
                            _buildPeriodChip(
                              key: const Key('analytics_period_all_time'),
                              label: t.analytics_period_all_time,
                              active: _granularity == ActivityPeriodGranularity.allTime,
                              onTap: () => _setGranularity(ActivityPeriodGranularity.allTime),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (_granularity != ActivityPeriodGranularity.allTime)
                            IconButton(
                              key: const Key('analytics_period_prev_btn'),
                              visualDensity: VisualDensity.compact,
                              iconSize: 20,
                              onPressed: series.canGoPrevious
                                  ? () => setState(() => _offset -= 1)
                                  : null,
                              icon: const Icon(Icons.chevron_left),
                            ),
                          Expanded(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 2,
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  series.windowLabel,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  t.analytics_window_events_badge(
                                    count: '${series.windowTotalEvents}',
                                  ),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_offset < 0 && _granularity != ActivityPeriodGranularity.allTime)
                            TextButton(
                              key: const Key('analytics_period_today_btn'),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                minimumSize: Size.zero,
                              ),
                              onPressed: () => setState(() => _offset = 0),
                              child: Text(
                                t.analytics_period_today,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          if (_granularity != ActivityPeriodGranularity.allTime)
                            IconButton(
                              key: const Key('analytics_period_next_btn'),
                              visualDensity: VisualDensity.compact,
                              iconSize: 20,
                              onPressed: series.canGoNext
                                  ? () => setState(() => _offset += 1)
                                  : null,
                              icon: const Icon(Icons.chevron_right),
                            ),
                        ],
                      ),
                    ],

                    const SizedBox(height: 12),
                    if (_viewMode == _ActivityViewMode.bars)
                      _buildBarChart(context, series, sem.shiny, cs.onSurfaceVariant)
                    else if (_viewMode == _ActivityViewMode.line)
                      _buildLineChart(context, series, sem.shiny)
                    else
                      _buildCalendarHeatmap(context, sem.shiny, borderColor),
                    const SizedBox(height: 10),
                    Text(
                      _viewMode == _ActivityViewMode.heatmap
                          ? t.analytics_activity_heatmap_subtitle
                          : t.analytics_activity_months_subtitle,
                      style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // All-Time Cumulative Growth Line Chart Card
              if (allTimeSeries.buckets.isNotEmpty) ...[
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
                              t.analytics_all_time_growth_title.toUpperCase(),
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
                          Text(
                            '${allTimeSeries.buckets.last.cumulativeEvents}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: sem.shiny,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      AnalyticsLineChart(
                        key: const Key('analytics_all_time_growth_chart'),
                        height: 155,
                        lineColor: cs.primary,
                        integerYAxis: true,
                        yLabelFormatter: (v) => v.round().toString(),
                        showPoints: allTimeSeries.buckets.length <= 28,
                        points: allTimeSeries.buckets
                            .map(
                              (b) => AnalyticsChartPoint(
                                label: b.label,
                                value: b.cumulativeEvents.toDouble(),
                                pointColor: b.totalEvents > 0 ? sem.shiny : cs.primary,
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        t.analytics_all_time_growth_subtitle,
                        style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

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
                  _buildRecentMilestonesCard(context, cardBg, borderColor, sem, localeTag),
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
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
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

  Widget _buildPeriodChip({
    required Key key,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(99),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: active
              ? cs.primary.withValues(alpha: 0.18)
              : cs.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: active ? cs.primary : cs.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? cs.primary : cs.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildBarChart(
    BuildContext context,
    ActivityTimeSeries series,
    Color barColor,
    Color muted,
  ) {
    final buckets = series.buckets;
    if (buckets.isEmpty) {
      return SizedBox(
        key: const Key('analytics_bar_chart'),
        height: 132,
        child: Center(
          child: Text(
            Translations.of(context).analytics_no_activity_yet,
            style: TextStyle(fontSize: 12, color: muted),
          ),
        ),
      );
    }
    final maxEvents = buckets.fold<int>(
      1,
      (maxV, b) => math.max(maxV, b.totalEvents),
    );
    final showEveryNthLabel = buckets.length > 14 ? (buckets.length / 7).ceil() : 1;

    return SizedBox(
      key: const Key('analytics_bar_chart'),
      height: 140,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < buckets.length; i++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: buckets.length > 20 ? 1 : 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      buckets[i].totalEvents > 0 && buckets.length <= 16
                          ? '${buckets[i].totalEvents}'
                          : '',
                      style: TextStyle(fontSize: 9, color: muted),
                    ),
                    const SizedBox(height: 3),
                    Flexible(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: buckets[i].totalEvents > 0
                              ? (buckets[i].totalEvents / maxEvents).clamp(0.14, 1.0)
                              : 0.05,
                          child: Container(
                            width: double.infinity,
                            constraints: const BoxConstraints(maxWidth: 26, minHeight: 4),
                            decoration: BoxDecoration(
                              color: buckets[i].totalEvents > 0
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
                    SizedBox(
                      height: 13,
                      child: (i % showEveryNthLabel == 0 || i == buckets.length - 1)
                          ? FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                buckets[i].label,
                                style: TextStyle(fontSize: 9, color: muted),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLineChart(
    BuildContext context,
    ActivityTimeSeries series,
    Color lineColor,
  ) {
    final buckets = series.buckets;
    if (buckets.isEmpty) {
      return SizedBox(
        key: const Key('analytics_line_chart'),
        height: 150,
        child: Center(
          child: Text(
            Translations.of(context).analytics_no_activity_yet,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return AnalyticsLineChart(
      key: const Key('analytics_line_chart'),
      height: 155,
      lineColor: lineColor,
      integerYAxis: true,
      yLabelFormatter: (v) => v.round().toString(),
      points: buckets
          .map(
            (b) => AnalyticsChartPoint(
              label: b.label,
              value: b.totalEvents.toDouble(),
              pointColor: b.totalEvents > 0 ? lineColor : lineColor.withValues(alpha: 0.35),
            ),
          )
          .toList(),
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
    String localeTag,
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
                        GlobalAnalyticsCalculator.formatShortDate(
                          items[i].timestamp,
                          localeCode: localeTag,
                        ),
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
