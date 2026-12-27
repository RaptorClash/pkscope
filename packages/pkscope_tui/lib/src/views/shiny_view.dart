import 'package:pkscope_core/pkscope_core.dart';
import '../render/pixel_art_renderer.dart';
import '../render/terminal_buffer.dart';
import 'tui_view_context.dart';

class ShinyView {
  ShinyView._();

  static void paint(
    TuiViewContext ctx, {
    required int y,
    required int h,
    required List<ShinyHunt> hunts,
    required int selectedHuntIndex,
    required ShinyHunt? activeHunt,
    required void Function(int idx) onSelectHunt,
    required void Function() onNewHunt,
    required void Function(String key) onActionChar,
  }) {
    final buf = ctx.buffer;
    final theme = ctx.theme;
    final w = buf.width;
    final split = w >= 68;
    final sideW = split ? (w ~/ 3).clamp(22, 34) : 0;
    final mainX = split ? sideW : 0;
    final mainW = w - mainX;

    if (split) {
      buf.fillRect(0, y, sideW, h, bg: theme.surfaceBg);
      buf.drawBox(
        0,
        y,
        sideW,
        h,
        theme: theme,
        title: 'Hunts (${hunts.length})',
        bg: theme.surfaceBg,
      );
      for (var i = 0; i < hunts.length && y + 1 + i < y + h - 2; i++) {
        final item = hunts[i];
        final sel = i == selectedHuntIndex;
        final rowY = y + 1 + i;
        final bg = sel ? theme.selectionBg : theme.surfaceBg;
        ctx.addHitbox(TuiHitbox(1, rowY, sideW - 2, 1, () => onSelectHunt(i)));
        buf.fillRect(1, rowY, sideW - 2, 1, bg: bg);
        final statusDot = item.isCompleted ? '✓' : (item.isPaused ? '⏸' : '●');
        final text = '${sel ? '▸' : ' '} $statusDot ${item.title} (${item.currentEncounters})';
        buf.drawText(
          2,
          rowY,
          text,
          fg: sel ? theme.fg : (item.isCompleted ? theme.success : theme.muted),
          bg: bg,
          bold: sel,
          maxWidth: sideW - 4,
        );
      }
      if (h >= 5) {
        const newLabel = '[n] New Hunt';
        final nw = TerminalBuffer.textDisplayWidth(newLabel) + 2;
        ctx.addHitbox(TuiHitbox(2, y + h - 2, nw, 1, onNewHunt));
        buf.drawBadge(2, y + h - 2, newLabel, fg: theme.bg, bg: theme.success);
      }
    }

    final hunt = activeHunt;
    buf.fillRect(mainX, y, mainW, h, bg: theme.surfaceBg);
    buf.drawBox(
      mainX,
      y,
      mainW,
      h,
      theme: theme,
      title: 'Shiny Hunt Counter',
      borderColor: theme.borderFocus,
      bg: theme.surfaceBg,
    );
    if (hunt == null) {
      buf.drawText(
        mainX + 2,
        y + 2,
        CoreI18n.tr(ctx.uiLanguage, 'no_hunts'),
        fg: theme.muted,
        bg: theme.surfaceBg,
        maxWidth: mainW - 4,
      );
      return;
    }

    final statusTag = hunt.status.toUpperCase();
    buf.drawText(
      mainX + 2,
      y + 1,
      '${hunt.title} — ${hunt.pokemonName} (#${hunt.pokemonId}) | ${hunt.game} · ${hunt.method} [$statusTag]',
      fg: theme.accent,
      bg: theme.surfaceBg,
      bold: true,
      maxWidth: mainW - 4,
    );

    final big = PixelArtRenderer.renderBigNumber(hunt.currentEncounters);
    for (var i = 0; i < big.length && y + 3 + i < y + h - 3; i++) {
      buf.drawText(
        mainX + 4,
        y + 3 + i,
        big[i],
        fg: theme.gold,
        bg: theme.surfaceBg,
        bold: true,
        maxWidth: mainW - 6,
      );
    }

    final prob = CoreCalculators.shinyProbability(hunt.baseOdds, hunt.currentPhaseRolls);
    final pct = (prob * 100.0).toStringAsFixed(2);
    final timeStr = ShinyHunt.formatElapsedDuration(hunt.effectiveTotalTimeSeconds());
    if (y + 7 < y + h - 2) {
      buf.drawText(
        mainX + 2,
        y + 7,
        'Phase: ${hunt.phase} | Time: $timeStr | Step: +${hunt.incrementStep} | Odds: 1:${hunt.baseOdds.round()} | Chance: $pct% | Total: ${hunt.totalEncounters}',
        fg: theme.success,
        bg: theme.surfaceBg,
        maxWidth: mainW - 4,
      );
    }
    if (y + 8 < y + h - 2 && mainW >= 32) {
      buf.drawProgressBar(
        mainX + 2,
        y + 8,
        (mainW - 6).clamp(10, 36),
        prob,
        fillFg: theme.gold,
        emptyFg: theme.border,
        bg: theme.surfaceBg,
      );
    }

    if (y + 10 < y + h - 3 && hunt.phaseHistory.isNotEmpty) {
      buf.drawText(
        mainX + 2,
        y + 10,
        'Phase History:',
        fg: theme.muted,
        bg: theme.surfaceBg,
        maxWidth: mainW - 4,
      );
      final recent = hunt.phaseHistory.reversed.take(4).toList();
      for (var i = 0; i < recent.length && y + 11 + i < y + h - 2; i++) {
        final ph = recent[i];
        buf.drawText(
          mainX + 3,
          y + 11 + i,
          'P${ph.phaseNumber}: ★ ${ph.caughtPokemonName ?? 'Shiny'} (${ph.encounters} enc.)',
          fg: theme.gold,
          bg: theme.surfaceBg,
          maxWidth: mainW - 5,
        );
      }
    }

    if (h >= 6) {
      final btnY = y + h - 2;
      var bx = mainX + 2;
      const stepOptions = [1, 2, 4, 5, 10];
      final stepIdx = stepOptions.indexOf(hunt.incrementStep);
      final nextStep = stepOptions[(stepIdx + 1) % stepOptions.length];
      final actions = [
        ('[+] +${hunt.incrementStep}', '+', theme.success),
        ('[-] -${hunt.incrementStep}', '-', theme.fg),
        ('[p] Phase', 'p', theme.gold),
        ('[s] Step +${hunt.incrementStep}->+$nextStep', 's', theme.fg),
        (hunt.isPaused ? '[P] Resume' : '[P] Pause', 'P', theme.accent),
        ('[c] Done', 'c', theme.success),
        ('[d] Del', 'd', theme.danger),
      ];
      for (final (label, key, color) in actions) {
        final bw = TerminalBuffer.textDisplayWidth(label) + 2;
        if (bx + bw >= mainX + mainW - 1) break;
        ctx.addHitbox(TuiHitbox(bx, btnY, bw, 1, () => onActionChar(key)));
        buf.drawBadge(bx, btnY, label, fg: color, bg: theme.surfaceAltBg);
        bx += bw + 1;
      }
    }
  }
}
