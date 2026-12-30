import 'dart:math' as math;
import 'package:pkscope_core/pkscope_core.dart';
import '../render/tui_theme.dart';
import 'tui_view_context.dart';

/// Responsive Terminal UI view for Global Collector & Shiny-Luck Analytics.
class AnalyticsView {
  AnalyticsView._();

  static void paint(
    TuiViewContext ctx, {
    required int y,
    required int h,
    required GlobalAnalyticsSnapshot snapshot,
  }) {
    final buf = ctx.buffer;
    final theme = ctx.theme;
    final w = buf.width;
    if (h < 4 || w < 20) return;

    buf.fillRect(0, y, w, h, bg: theme.bg);
    final title = CoreI18n.tr(ctx.uiLanguage, 'nav_analytics');

    if (snapshot.isEmpty) {
      buf.drawBox(1, y, (w - 2).clamp(2, w), h, theme: theme, title: title);
      final msg = CoreI18n.tr(ctx.uiLanguage, 'analytics_empty');
      buf.drawText(
        3,
        y + (h ~/ 2),
        msg,
        fg: theme.muted,
        bg: theme.bg,
        maxWidth: (w - 6).clamp(0, w),
      );
      return;
    }

    final isWide = w >= 84 && h >= 14;
    if (isWide) {
      final topH = (h * 0.56).round().clamp(8, h - 5);
      final botH = (h - topH).clamp(4, h);
      final halfW = (w - 3) ~/ 2;
      final rightX = 1 + halfW + 1;
      final rightW = (w - rightX - 1).clamp(10, w);

      _paintCollectorBox(ctx, 1, y, halfW, topH, snapshot.collector);
      _paintShinyLuckBox(ctx, rightX, y, rightW, topH, snapshot.shinyLuck);
      _paintActivityBox(ctx, 1, y + topH, w - 2, botH, snapshot.activity);
    } else {
      final cH = math.max(5, h ~/ 2);
      final lH = (h - cH).clamp(4, h);
      _paintCollectorBox(ctx, 1, y, (w - 2).clamp(4, w), cH, snapshot.collector);
      _paintShinyLuckBox(
        ctx,
        1,
        y + cH,
        (w - 2).clamp(4, w),
        lH,
        snapshot.shinyLuck,
      );
    }
  }

  static void _paintCollectorBox(
    TuiViewContext ctx,
    int x,
    int y,
    int w,
    int h,
    GlobalCollectorStats c,
  ) {
    final buf = ctx.buffer;
    final theme = ctx.theme;
    final title = CoreI18n.tr(ctx.uiLanguage, 'analytics_collector');
    buf.drawBox(x, y, w, h, theme: theme, title: title, borderColor: theme.accent);

    final innerX = x + 2;
    final innerW = (w - 4).clamp(1, w);
    var row = y + 1;
    final maxRow = y + h - 2;
    if (row > maxRow) return;

    final speciesWord = CoreI18n.tr(ctx.uiLanguage, 'analytics_species');
    final shiniesWord = CoreI18n.tr(ctx.uiLanguage, 'analytics_shinies');
    final formsWord = CoreI18n.tr(ctx.uiLanguage, 'analytics_forms');
    final topDexesWord = CoreI18n.tr(ctx.uiLanguage, 'analytics_top_dexes');

    final spLabel = c.totalCatalogSpeciesCount > 0
        ? '$speciesWord: ${c.uniqueCaughtSpeciesCount} / ${c.totalCatalogSpeciesCount} (${c.speciesCompletionPercent.toStringAsFixed(1)}%)'
        : '$speciesWord: ${c.uniqueCaughtSpeciesCount}';
    buf.drawText(innerX, row, spLabel, fg: theme.fg, bg: theme.bg, bold: true, maxWidth: innerW);
    row++;
    if (row <= maxRow && c.totalCatalogSpeciesCount > 0) {
      buf.drawProgressBar(
        innerX,
        row,
        innerW.clamp(4, 34),
        c.speciesCompletionPercent / 100.0,
        fillFg: theme.success,
        emptyFg: theme.muted,
        bg: theme.bg,
      );
      row++;
    }
    if (row <= maxRow) {
      final shLabel = c.totalCatalogSpeciesCount > 0
          ? '$shiniesWord: ${c.uniqueShinySpeciesCount} / ${c.totalCatalogSpeciesCount} (${c.shinySpeciesCompletionPercent.toStringAsFixed(1)}%)'
          : '$shiniesWord: ${c.uniqueShinySpeciesCount}';
      buf.drawText(innerX, row, shLabel, fg: theme.gold, bg: theme.bg, maxWidth: innerW);
      row++;
    }
    if (row <= maxRow && c.totalCatalogSpeciesCount > 0) {
      buf.drawProgressBar(
        innerX,
        row,
        innerW.clamp(4, 34),
        c.shinySpeciesCompletionPercent / 100.0,
        fillFg: theme.gold,
        emptyFg: theme.muted,
        bg: theme.bg,
      );
      row++;
    }
    if (row <= maxRow) {
      buf.drawText(
        innerX,
        row,
        '$formsWord: ${c.uniqueCaughtFormsCount}  ${CoreI18n.tr(ctx.uiLanguage, 'status_shiny')}: ${c.uniqueShinyFormsCount}  ${CoreI18n.tr(ctx.uiLanguage, 'status_alpha')}: ${c.uniqueAlphaCount}',
        fg: theme.muted,
        bg: theme.bg,
        maxWidth: innerW,
      );
      row++;
    }
    if (row <= maxRow && c.topDexSummaries.isNotEmpty) {
      buf.drawText(
        innerX,
        row,
        '$topDexesWord (${c.totalDexCount}):',
        fg: theme.fg,
        bg: theme.bg,
        bold: true,
        maxWidth: innerW,
      );
      row++;
      for (final d in c.topDexSummaries) {
        if (row > maxRow) break;
        final badge = d.isShinyDex ? '★ ' : '';
        buf.drawText(
          innerX,
          row,
          '• $badge${d.title}: ${d.caughtCount}',
          fg: d.isShinyDex ? theme.gold : theme.fg,
          bg: theme.bg,
          maxWidth: innerW,
        );
        row++;
      }
    }
  }

  static void _paintShinyLuckBox(
    TuiViewContext ctx,
    int x,
    int y,
    int w,
    int h,
    GlobalShinyLuckStats l,
  ) {
    final buf = ctx.buffer;
    final theme = ctx.theme;
    final luckTitle = CoreI18n.tr(ctx.uiLanguage, 'analytics_shiny_luck');
    buf.drawBox(x, y, w, h, theme: theme, title: luckTitle, borderColor: theme.gold);

    final innerX = x + 2;
    final innerW = (w - 4).clamp(1, w);
    var row = y + 1;
    final maxRow = y + h - 2;
    if (row > maxRow) return;

    final ratio = l.overallLuckRatio;
    final ratioText = ratio != null ? '${ratio.toStringAsFixed(2)}x' : 'n/a';
    final RgbColor ratioColor = ratio == null
        ? theme.muted
        : (ratio < 1.0 ? theme.success : (ratio <= 2.0 ? theme.gold : theme.danger));
    buf.drawText(
      innerX,
      row,
      '${CoreI18n.tr(ctx.uiLanguage, 'analytics_luck_ratio')}: $ratioText',
      fg: ratioColor,
      bg: theme.bg,
      bold: true,
      maxWidth: innerW,
    );
    row++;
    if (row <= maxRow) {
      buf.drawText(
        innerX,
        row,
        'Under ${l.underOddsCount} | At ${l.atOddsCount} | Over ${l.overOddsCount}',
        fg: theme.muted,
        bg: theme.bg,
        maxWidth: innerW,
      );
      row++;
    }
    if (row <= maxRow) {
      final avgPhase = l.averageEncountersPerPhase != null
          ? '${l.averageEncountersPerPhase!.round()}'
          : 'n/a';
      buf.drawText(
        innerX,
        row,
        'Hunts: ${l.completedHuntCount} done · ${l.activeHuntCount} act · Ø/Ph: $avgPhase',
        fg: theme.fg,
        bg: theme.bg,
        maxWidth: innerW,
      );
      row++;
    }
    if (row <= maxRow) {
      buf.drawText(
        innerX,
        row,
        'Total: ${l.totalEncountersAllHunts} enc · ${ShinyHunt.formatElapsedDuration(l.totalHuntTimeSeconds)}',
        fg: theme.muted,
        bg: theme.bg,
        maxWidth: innerW,
      );
      row++;
    }
    if (row <= maxRow && l.fastestByEncounters != null) {
      buf.drawText(
        innerX,
        row,
        '${CoreI18n.tr(ctx.uiLanguage, 'analytics_fastest')}: ${l.fastestByEncounters!.pokemonName} (${l.fastestByEncounters!.totalEncounters} enc)',
        fg: theme.success,
        bg: theme.bg,
        maxWidth: innerW,
      );
      row++;
    }
    if (row <= maxRow && l.longestByEncounters != null) {
      buf.drawText(
        innerX,
        row,
        '${CoreI18n.tr(ctx.uiLanguage, 'analytics_longest')}: ${l.longestByEncounters!.pokemonName} (${l.longestByEncounters!.totalEncounters} enc)',
        fg: theme.danger,
        bg: theme.bg,
        maxWidth: innerW,
      );
      row++;
    }
    if (row <= maxRow && l.luckiestHunt?.oddsRatio != null) {
      buf.drawText(
        innerX,
        row,
        '${CoreI18n.tr(ctx.uiLanguage, 'analytics_luckiest')}: ${l.luckiestHunt!.pokemonName} (${l.luckiestHunt!.oddsRatio!.toStringAsFixed(2)}x)',
        fg: theme.gold,
        bg: theme.bg,
        maxWidth: innerW,
      );
    }
  }

  static void _paintActivityBox(
    TuiViewContext ctx,
    int x,
    int y,
    int w,
    int h,
    GlobalActivityStats a,
  ) {
    final buf = ctx.buffer;
    final theme = ctx.theme;
    final title = CoreI18n.tr(ctx.uiLanguage, 'analytics_activity_12m');
    buf.drawBox(x, y, w, h, theme: theme, title: title);

    final innerX = x + 2;
    final innerW = (w - 4).clamp(1, w);
    final maxRow = y + h - 2;
    var row = y + 1;
    if (row > maxRow) return;

    final maxVal = a.monthlyBuckets.fold<int>(
      1,
      (m, b) => b.totalEvents > m ? b.totalEvents : m,
    );
    const blocks = ['▁', '▂', '▃', '▄', '▅', '▆', '▇', '█'];
    final spark = StringBuffer();
    for (final b in a.monthlyBuckets) {
      if (b.totalEvents <= 0) {
        spark.write('· ');
      } else {
        final idx = ((b.totalEvents / maxVal) * (blocks.length - 1))
            .round()
            .clamp(0, blocks.length - 1);
        spark.write('${blocks[idx]} ');
      }
    }
    buf.drawText(
      innerX,
      row,
      '12m: ${spark.toString().trimRight()}',
      fg: theme.gold,
      bg: theme.bg,
      maxWidth: innerW,
    );
    row++;
    if (row <= maxRow) {
      final monthLabels = a.monthlyBuckets
          .map((b) => b.month.toString().padLeft(2, '0'))
          .join(' ');
      buf.drawText(
        innerX,
        row,
        '     $monthLabels',
        fg: theme.muted,
        bg: theme.bg,
        maxWidth: innerW,
      );
      row++;
    }
    if (row <= maxRow && a.methodBreakdown.isNotEmpty) {
      final topMethods = a.methodBreakdown
          .take(3)
          .map((m) => '${m.name}: ${m.completedHunts} (Ø${m.averageEncounters.round()})')
          .join('  ·  ');
      buf.drawText(
        innerX,
        row,
        '${CoreI18n.tr(ctx.uiLanguage, 'analytics_methods')}: $topMethods',
        fg: theme.fg,
        bg: theme.bg,
        maxWidth: innerW,
      );
      row++;
    }
    if (row <= maxRow && a.recentMilestones.isNotEmpty) {
      final r = a.recentMilestones.first;
      final prefix = r.isPhase ? 'Phase ${r.phaseNumber ?? ''}: ' : 'Caught: ';
      buf.drawText(
        innerX,
        row,
        '${CoreI18n.tr(ctx.uiLanguage, 'analytics_latest')}: $prefix${r.pokemonName} (${r.encounters} enc · ${r.method})',
        fg: theme.muted,
        bg: theme.bg,
        maxWidth: innerW,
      );
    }
  }
}
