import 'package:pokevault_core/pokevault_core.dart';
import '../render/terminal_buffer.dart';
import 'tui_view_context.dart';

class ToolsView {
  ToolsView._();

  static void paint(
    TuiViewContext ctx, {
    required int y,
    required int h,
    required int subMode, // 0: Catch, 1: Odds, 2: Breed
    required Pokemon calcPokemon,
    required String ballName,
    required double ballMultiplier,
    required int hpPercent,
    required String statusName,
    required double statusMultiplier,
    required double oddsBase,
    required int oddsRolls,
    required Pokemon breedStart,
    required Pokemon breedTarget,
    required List<Pokemon> catalog,
    required int selectedGuideIndex,
    required void Function(int mode) onSetSubMode,
    required void Function(String ch) onActionChar,
    required void Function(int guideIdx) onSelectGuide,
  }) {
    final buf = ctx.buffer;
    final theme = ctx.theme;
    final w = buf.width;
    final split = w >= 74;
    final leftW = split ? (w ~/ 2) : w;

    final modeTitle = switch (subMode) {
      1 => 'Shiny Odds Calculator',
      2 => 'Breeding Chain Finder',
      _ => 'Catch Calculator',
    };

    buf.fillRect(0, y, leftW, h, bg: theme.surfaceBg);
    buf.drawBox(
      0,
      y,
      leftW,
      h,
      theme: theme,
      title: 'Tools — $modeTitle',
      borderColor: theme.borderFocus,
      bg: theme.surfaceBg,
    );

    if (h >= 5) {
      var mx = 2;
      const modes = [(0, 'Catch'), (1, 'Odds'), (2, 'Breed')];
      for (final (idx, label) in modes) {
        final active = idx == subMode;
        final mw = TerminalBuffer.textDisplayWidth(label) + 2;
        if (mx + mw < leftW - 2) {
          ctx.addHitbox(TuiHitbox(mx, y + 1, mw, 1, () => onSetSubMode(idx)));
          buf.drawBadge(
            mx,
            y + 1,
            label,
            fg: active ? theme.fg : theme.muted,
            bg: active ? theme.selectionBg : theme.surfaceAltBg,
            bold: active,
          );
          mx += mw + 1;
        }
      }
      buf.drawText(
        mx + 1,
        y + 1,
        '[m] Mode',
        fg: theme.muted,
        bg: theme.surfaceBg,
        maxWidth: (leftW - mx - 3).clamp(0, leftW),
      );
    }

    if (subMode == 0) {
      final chance = CoreCalculators.estimateCatchChancePercent(
        pokemon: calcPokemon,
        ballMultiplier: ballMultiplier,
        hpPercent: hpPercent.toDouble(),
        statusMultiplier: statusMultiplier,
      );
      final lines = [
        'Pokémon: #${calcPokemon.id} ${calcPokemon.getName(ctx.pokeLanguage)} (Rate: ${calcPokemon.captureRate})',
        'Ball: $ballName (${ballMultiplier}x) | Status: $statusName (${statusMultiplier}x)',
        'HP: $hpPercent% => Catch Chance: ${chance.toStringAsFixed(2)}%',
      ];
      for (var i = 0; i < lines.length && y + 3 + i < y + h - 2; i++) {
        buf.drawText(
          2,
          y + 3 + i,
          lines[i],
          fg: i == 2 ? theme.success : theme.gold,
          bg: theme.surfaceBg,
          bold: i == 2,
          maxWidth: leftW - 4,
        );
      }
      if (h >= 10) {
        buf.drawProgressBar(
          2,
          y + 6,
          (leftW - 6).clamp(8, 28),
          chance / 100.0,
          fillFg: theme.success,
          emptyFg: theme.border,
          bg: theme.surfaceBg,
        );
      }
      if (h >= 11) {
        var bx = 2;
        const btns = [
          ('[p] Pokémon', 'p'),
          ('[b] Ball', 'b'),
          ('[t] Status', 't'),
          ('[-]', '-'),
          ('[+]', '+'),
        ];
        for (final (label, ch) in btns) {
          final bw = TerminalBuffer.textDisplayWidth(label) + 2;
          if (bx + bw >= leftW - 1) break;
          ctx.addHitbox(TuiHitbox(bx, y + 8, bw, 1, () => onActionChar(ch)));
          buf.drawBadge(bx, y + 8, label, fg: theme.fg, bg: theme.surfaceAltBg);
          bx += bw + 1;
        }
      }
    } else if (subMode == 1) {
      final prob = CoreCalculators.shinyProbability(oddsBase, oddsRolls);
      final pct = (prob * 100.0).toStringAsFixed(2);
      if (y + 3 < y + h - 2) {
        buf.drawText(
          2,
          y + 3,
          'Base Odds: 1:${oddsBase.round()}  ([o] Cycle)',
          fg: theme.gold,
          bg: theme.surfaceBg,
          maxWidth: leftW - 4,
        );
      }
      if (y + 4 < y + h - 2) {
        buf.drawText(
          2,
          y + 4,
          'Encounters / Rolls: $oddsRolls  ([+/-] Adjust)',
          fg: theme.fg,
          bg: theme.surfaceBg,
          maxWidth: leftW - 4,
        );
      }
      if (y + 5 < y + h - 2) {
        buf.drawText(
          2,
          y + 5,
          'Cumulative Shiny Chance: $pct%',
          fg: theme.success,
          bg: theme.surfaceBg,
          bold: true,
          maxWidth: leftW - 4,
        );
      }
      if (h >= 10) {
        buf.drawProgressBar(
          2,
          y + 7,
          (leftW - 6).clamp(8, 28),
          prob,
          fillFg: theme.gold,
          emptyFg: theme.border,
          bg: theme.surfaceBg,
        );
      }
      if (h >= 12) {
        var bx = 2;
        const btns = [('[o] Odds', 'o'), ('[-]', '-'), ('[+]', '+')];
        for (final (label, ch) in btns) {
          final bw = TerminalBuffer.textDisplayWidth(label) + 2;
          if (bx + bw >= leftW - 1) break;
          ctx.addHitbox(TuiHitbox(bx, y + 9, bw, 1, () => onActionChar(ch)));
          buf.drawBadge(bx, y + 9, label, fg: theme.fg, bg: theme.surfaceAltBg);
          bx += bw + 1;
        }
      }
    } else {
      final paths = CoreCalculators.findBreedingPaths(
        startId: breedStart.id,
        targetId: breedTarget.id,
        allPokemon: catalog,
      );
      if (y + 3 < y + h - 2) {
        buf.drawText(
          2,
          y + 3,
          'Start: #${breedStart.id} ${breedStart.getName(ctx.pokeLanguage)} ([p])',
          fg: theme.gold,
          bg: theme.surfaceBg,
          maxWidth: leftW - 4,
        );
      }
      if (y + 4 < y + h - 2) {
        buf.drawText(
          2,
          y + 4,
          'Target: #${breedTarget.id} ${breedTarget.getName(ctx.pokeLanguage)} ([t])',
          fg: theme.gold,
          bg: theme.surfaceBg,
          maxWidth: leftW - 4,
        );
      }
      if (paths.isEmpty && y + 6 < y + h - 2) {
        buf.drawText(
          2,
          y + 6,
          'No compatible egg-group path found.',
          fg: theme.muted,
          bg: theme.surfaceBg,
          maxWidth: leftW - 4,
        );
      } else {
        for (var i = 0; i < paths.length && i < 4 && y + 6 + i < y + h - 3; i++) {
          final chain = paths[i].map((id) => '#$id').join(' -> ');
          buf.drawText(
            2,
            y + 6 + i,
            chain,
            fg: theme.success,
            bg: theme.surfaceBg,
            maxWidth: leftW - 4,
          );
        }
      }
      if (h >= 12) {
        var bx = 2;
        const btns = [('[p] Start', 'p'), ('[t] Target', 't')];
        for (final (label, ch) in btns) {
          final bw = TerminalBuffer.textDisplayWidth(label) + 2;
          if (bx + bw >= leftW - 1) break;
          ctx.addHitbox(TuiHitbox(bx, y + h - 2, bw, 1, () => onActionChar(ch)));
          buf.drawBadge(bx, y + h - 2, label, fg: theme.fg, bg: theme.surfaceAltBg);
          bx += bw + 1;
        }
      }
    }

    // Right pane: Shiny Hunting Guides with multi-line word-wrap
    final guides = CoreCalculators.shinyGuides;
    final gx = split ? leftW : 0;
    final gw = split ? (w - leftW) : w;
    final gy = split ? y : (y + 10);
    final gh = split ? h : (h - 10).clamp(3, h);

    if (split) {
      buf.fillRect(gx, gy, gw, gh, bg: theme.surfaceBg);
      buf.drawBox(gx, gy, gw, gh, theme: theme, title: 'Shiny Hunting Guides', bg: theme.surfaceBg);
    }

    final activeGuide = guides[selectedGuideIndex.clamp(0, guides.length - 1)];
    final wrappedSummary = TerminalBuffer.wrapText(
      activeGuide['summary'] ?? '',
      (gw - 4).clamp(8, gw),
    );
    final summaryRows = wrappedSummary.length.clamp(1, (gh ~/ 2).clamp(1, 5));
    final listLimitY = gy + gh - 1 - summaryRows;

    for (var i = 0; i < guides.length && gy + 1 + i < listLimitY; i++) {
      final g = guides[i];
      final sel = i == selectedGuideIndex;
      final rowY = gy + 1 + i;
      final rowBg = sel ? theme.selectionBg : theme.surfaceBg;
      ctx.addHitbox(TuiHitbox(gx + 1, rowY, gw - 2, 1, () => onSelectGuide(i)));
      buf.fillRect(gx + 1, rowY, (gw - 2).clamp(1, gw), 1, bg: rowBg);
      buf.drawText(
        gx + 2,
        rowY,
        '${sel ? '▸' : ' '} ${g['title']} (${g['odds']})',
        fg: sel ? theme.fg : theme.muted,
        bg: rowBg,
        bold: sel,
        maxWidth: gw - 4,
      );
    }

    if (gh > 5) {
      final summaryStartY = (gy + gh - 1 - summaryRows).clamp(gy + 1, gy + gh - 2);
      for (var i = 0; i < summaryRows && summaryStartY + i < gy + gh - 1; i++) {
        buf.drawText(
          gx + 2,
          summaryStartY + i,
          wrappedSummary[i],
          fg: theme.accent,
          bg: theme.surfaceBg,
          maxWidth: gw - 4,
        );
      }
    }
  }
}
