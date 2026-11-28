import 'package:pokevault_core/pokevault_core.dart';
import '../app/tui_dex_entry.dart';
import '../render/pixel_art_renderer.dart';
import '../render/sprite_pixel_decoder.dart';
import '../render/terminal_buffer.dart';
import 'tui_view_context.dart';

enum DexFilterMode {
  all,
  caught,
  missing,
  shiny;

  DexFilterMode next() =>
      DexFilterMode.values[(index + 1) % DexFilterMode.values.length];
}

class DexView {
  DexView._();

  static void paint(
    TuiViewContext ctx, {
    required int y,
    required int h,
    required UserDex? dex,
    required int dexCount,
    required List<TuiDexEntry> allDexEntries,
    required List<TuiDexEntry> filteredEntries,
    required int selectedSlotIndex,
    required bool isBoxView,
    required DexFilterMode dexFilter,
    required String searchQuery,
    required TuiPixelArtMode pixelArtMode,
    required String databaseDirectory,
    required bool forceOffline,
    required void Function(int delta) onSwitchDex,
    required void Function(DexFilterMode mode) onSetFilter,
    required void Function() onToggleView,
    required void Function() onClearSearch,
    required void Function(int idx) onSelectSlot,
    required void Function(TuiDexEntry entry, {bool toggleCaught, bool toggleShiny}) onToggleEntry,
    required void Function() onRequestRedraw,
  }) {
    final buf = ctx.buffer;
    final theme = ctx.theme;
    final w = buf.width;

    if (dex == null) {
      buf.fillRect(0, y, w, h, bg: theme.surfaceBg);
      buf.drawBox(0, y, w, h, theme: theme, title: 'Pokédex', bg: theme.surfaceBg);
      buf.drawText(
        2,
        y + 2,
        CoreI18n.tr(ctx.uiLanguage, 'no_dexes'),
        fg: theme.muted,
        bg: theme.surfaceBg,
        maxWidth: w - 4,
      );
      return;
    }

    final splitDetail = w >= 72;
    final leftW = splitDetail ? (w * 2 ~/ 3) : w;
    final safeIdx =
        filteredEntries.isEmpty ? 0 : selectedSlotIndex.clamp(0, filteredEntries.length - 1);

    final totalBoxes = filteredEntries.isEmpty ? 1 : ((filteredEntries.length - 1) ~/ 30) + 1;
    final currentBox = filteredEntries.isEmpty ? 1 : (safeIdx ~/ 30) + 1;
    final modeStr = isBoxView ? 'Box $currentBox/$totalBoxes' : 'List';
    final dexNav = dexCount > 1 ? '◂ ${dex.title} ▸' : dex.title;

    buf.fillRect(0, y, leftW, h, bg: theme.surfaceBg);
    buf.drawBox(
      0,
      y,
      leftW,
      h,
      theme: theme,
      title: '$dexNav · $modeStr',
      borderColor: theme.borderFocus,
      bg: theme.surfaceBg,
    );

    if (dexCount > 1) {
      ctx.addHitbox(TuiHitbox(2, y, 3, 1, () => onSwitchDex(-1)));
      final rightArrowX = (3 + TerminalBuffer.textDisplayWidth(dex.title) + 1).clamp(4, leftW - 4);
      ctx.addHitbox(TuiHitbox(rightArrowX, y, 3, 1, () => onSwitchDex(1)));
    }

    // Filter chips & search reset badge (y + 1)
    if (h >= 5) {
      var fx = 2;
      final filters = [
        (DexFilterMode.all, CoreI18n.tr(ctx.uiLanguage, 'filter_all')),
        (DexFilterMode.caught, CoreI18n.tr(ctx.uiLanguage, 'filter_caught')),
        (DexFilterMode.missing, CoreI18n.tr(ctx.uiLanguage, 'filter_missing')),
        (DexFilterMode.shiny, '★ ${CoreI18n.tr(ctx.uiLanguage, 'filter_shiny')}'),
      ];
      for (final (mode, label) in filters) {
        final active = mode == dexFilter;
        final chipW = TerminalBuffer.textDisplayWidth(label) + 2;
        if (fx + chipW < leftW - 14) {
          ctx.addHitbox(TuiHitbox(fx, y + 1, chipW, 1, () => onSetFilter(mode)));
          buf.drawBadge(
            fx,
            y + 1,
            label,
            fg: active ? theme.fg : theme.muted,
            bg: active ? theme.selectionBg : theme.surfaceAltBg,
            bold: active,
            maxWidth: leftW - 2 - fx,
          );
          fx += chipW + 1;
        }
      }

      final viewLabel = isBoxView ? '[v] List' : '[v] Box';
      final viewW = TerminalBuffer.textDisplayWidth(viewLabel) + 2;
      final vx = (leftW - 2 - viewW).clamp(2, leftW);
      if (vx + viewW <= leftW - 1) {
        ctx.addHitbox(TuiHitbox(vx, y + 1, viewW, 1, onToggleView));
        buf.drawBadge(vx, y + 1, viewLabel, fg: theme.fg, bg: theme.surfaceAltBg);
      }

      if (searchQuery.trim().isNotEmpty) {
        final qLabel = 'Search: "$searchQuery" (${filteredEntries.length}) [×]';
        final qW = TerminalBuffer.textDisplayWidth(qLabel) + 2;
        if (fx + qW < vx) {
          ctx.addHitbox(TuiHitbox(fx, y + 1, qW, 1, onClearSearch));
          buf.drawBadge(
            fx,
            y + 1,
            qLabel,
            fg: theme.bg,
            bg: theme.gold,
            maxWidth: vx - 1 - fx,
          );
        } else if (h >= 6 && qW < leftW - 28) {
          final qx = (leftW - 2 - qW).clamp(2, leftW);
          ctx.addHitbox(TuiHitbox(qx, y + 2, qW, 1, onClearSearch));
          buf.drawBadge(
            qx,
            y + 2,
            qLabel,
            fg: theme.bg,
            bg: theme.gold,
            maxWidth: leftW - 2 - qx,
          );
        }
      }
    }

    // Progress bar row (y + 2)
    final totalCount = allDexEntries.length;
    final caughtCount = allDexEntries.where((e) => e.isCaughtIn(dex)).length;
    final shinyCount = allDexEntries.where((e) => e.isShinyIn(dex)).length;
    final ratio = totalCount > 0 ? caughtCount / totalCount : 0.0;
    if (h >= 6) {
      final barW = ((leftW - 28).clamp(8, 24));
      buf.drawProgressBar(
        2,
        y + 2,
        barW,
        ratio,
        fillFg: theme.success,
        emptyFg: theme.border,
        bg: theme.surfaceBg,
      );
      final pct = (ratio * 100).round();
      buf.drawText(
        2 + barW + 1,
        y + 2,
        '$pct% ($caughtCount/$totalCount) ★$shinyCount',
        fg: theme.muted,
        bg: theme.surfaceBg,
        maxWidth: (leftW - 4 - barW).clamp(0, leftW),
      );
    }

    final contentY = y + (h >= 6 ? 3 : 1);
    final contentH = (y + h - 1 - contentY).clamp(1, h);

    if (filteredEntries.isEmpty) {
      buf.drawText(
        2,
        contentY + 1,
        'No entries match filter.',
        fg: theme.muted,
        bg: theme.surfaceBg,
        maxWidth: leftW - 4,
      );
    } else if (isBoxView) {
      final boxIdx = safeIdx ~/ 30;
      final start = boxIdx * 30;
      final cellW = ((leftW - 4) ~/ 6).clamp(5, 18);
      final cellH = contentH >= 11 ? 2 : 1;

      for (var slot = 0; slot < 30; slot++) {
        final idx = start + slot;
        final row = slot ~/ 6;
        final col = slot % 6;
        final drawY = contentY + row * cellH;
        if (drawY >= y + h - 1) break;
        if (idx >= filteredEntries.length) break;

        final entry = filteredEntries[idx];
        final caught = entry.isCaughtIn(dex);
        final shiny = entry.isShinyIn(dex);
        final selected = idx == safeIdx;
        final mark = shiny ? '★' : (caught ? '✓' : '·');
        final drawX = 2 + col * cellW;
        final innerCellW = (cellW - 1).clamp(4, 17);
        final cellBg = selected ? theme.selectionBg : theme.surfaceAltBg;
        final cellFg = shiny ? theme.gold : (caught ? theme.success : theme.muted);

        ctx.addHitbox(
          TuiHitbox(drawX, drawY, innerCellW, cellH, () {
            if (selectedSlotIndex == idx) {
              onToggleEntry(entry, toggleCaught: true);
            } else {
              onSelectSlot(idx);
            }
          }),
        );

        if (cellH == 2 && drawY + 1 < y + h - 1) {
          final idStr = '#${entry.pokemon.id.toString().padLeft(3, '0')}';
          final padLen = (innerCellW - idStr.length - 1).clamp(0, innerCellW);
          final topLine = '$idStr${' ' * padLen}$mark';
          buf.fillRect(drawX, drawY, innerCellW, 2, bg: cellBg);
          buf.drawText(
            drawX,
            drawY,
            topLine,
            fg: selected ? theme.fg : cellFg,
            bg: cellBg,
            bold: selected,
            maxWidth: innerCellW,
          );
          buf.drawText(
            drawX,
            drawY + 1,
            entry.displayName(ctx.pokeLanguage),
            fg: selected ? theme.fg : cellFg,
            bg: cellBg,
            bold: selected,
            maxWidth: innerCellW,
          );
        } else {
          final label = '#${entry.pokemon.id}$mark';
          buf.drawText(
            drawX,
            drawY,
            label.padRight(innerCellW),
            fg: cellFg,
            bg: cellBg,
            bold: selected,
            maxWidth: innerCellW,
          );
        }
      }
    } else {
      final visibleRows = contentH;
      final start = (safeIdx - visibleRows ~/ 2).clamp(
        0,
        (filteredEntries.length - visibleRows).clamp(0, filteredEntries.length),
      );
      for (var i = 0; i < visibleRows && start + i < filteredEntries.length; i++) {
        final idx = start + i;
        final entry = filteredEntries[idx];
        final caught = entry.isCaughtIn(dex);
        final shiny = entry.isShinyIn(dex);
        final selected = idx == safeIdx;
        final mark = '${caught ? '[✓]' : '[ ]'} ${shiny ? '★' : ' '}';
        final line =
            '$mark #${entry.pokemon.id.toString().padLeft(4, '0')} ${entry.displayName(ctx.pokeLanguage)}';
        final rowY = contentY + i;
        final rowBg = selected ? theme.selectionBg : theme.surfaceBg;

        ctx.addHitbox(
          TuiHitbox(2, rowY, leftW - 4, 1, () {
            if (selectedSlotIndex == idx) {
              onToggleEntry(entry, toggleCaught: true);
            } else {
              onSelectSlot(idx);
            }
          }),
        );

        buf.fillRect(2, rowY, (leftW - 4).clamp(0, leftW), 1, bg: rowBg);
        buf.drawText(
          2,
          rowY,
          line,
          fg: selected ? theme.fg : (shiny ? theme.gold : (caught ? theme.success : theme.muted)),
          bg: rowBg,
          bold: selected,
          maxWidth: (leftW - 18).clamp(8, leftW - 4),
        );

        if (entry.types.isNotEmpty && leftW >= 42) {
          final t = entry.types.first;
          final badgeW = t.length + 2;
          buf.drawBadge(
            leftW - 2 - badgeW,
            rowY,
            t.toUpperCase(),
            fg: theme.typeFgColor(t),
            bg: theme.typeColor(t),
          );
        }
      }
    }

    if (splitDetail && filteredEntries.isNotEmpty) {
      final rightW = w - leftW;
      final entry = filteredEntries[safeIdx];
      final poke = entry.pokemon;
      final caught = entry.isCaughtIn(dex);
      final shiny = entry.isShinyIn(dex);
      final alpha = entry.isAlphaIn(dex);

      buf.fillRect(leftW, y, rightW, h, bg: theme.surfaceBg);
      buf.drawBox(
        leftW,
        y,
        rightW,
        h,
        theme: theme,
        title: '#${poke.id} ${entry.displayName(ctx.pokeLanguage)}',
        bg: theme.surfaceBg,
      );
      var dy = y + 2;

      if (pixelArtMode == TuiPixelArtMode.sprites) {
        SpritePixelDecoder.prefetchSpriteIfNeeded(
          dbDir: databaseDirectory,
          pokemonId: entry.spriteId,
          shiny: shiny,
          forceOffline: forceOffline,
          onReady: onRequestRedraw,
        );
      }

      final artGrid = PixelArtRenderer.renderColoredArt(
        pokemonId: entry.spriteId,
        types: entry.types,
        shiny: shiny,
        theme: theme,
        mode: pixelArtMode,
        databaseDirectory: databaseDirectory,
        width: (rightW - 6).clamp(8, 16),
        height: 5,
      );

      for (final row in artGrid) {
        if (dy >= y + h - 6) break;
        for (var col = 0; col < row.length && col < rightW - 4; col++) {
          final cell = row[col];
          buf.setCell(
            leftW + 2 + col,
            dy,
            cell.glyph,
            fg: cell.fg ?? theme.fg,
            bg: cell.bg ?? theme.surfaceBg,
          );
        }
        dy++;
      }
      if (artGrid.isNotEmpty) dy++;

      if (dy < y + h - 3) {
        var bx = leftW + 2;
        if (entry.types.isEmpty) {
          buf.drawText(bx, dy, 'Types: —', fg: theme.muted, bg: theme.surfaceBg);
        } else {
          for (final t in entry.types) {
            final bw = buf.drawBadge(
              bx,
              dy,
              t.toUpperCase(),
              fg: theme.typeFgColor(t),
              bg: theme.typeColor(t),
              maxWidth: (leftW + rightW - 2 - bx).clamp(0, rightW),
            );
            bx += bw + 1;
          }
        }
        dy += 2;
      }

      if (dy < y + h - 2) {
        buf.drawText(
          leftW + 2,
          dy++,
          '${CoreI18n.tr(ctx.uiLanguage, 'status_caught')}: ${caught ? '✓' : '—'} | ★: ${shiny ? 'Yes' : 'No'} | α: ${alpha ? 'Yes' : 'No'}',
          fg: caught ? theme.success : theme.muted,
          bg: theme.surfaceBg,
          maxWidth: rightW - 4,
        );
      }
      if (dy < y + h - 2) {
        buf.drawText(
          leftW + 2,
          dy++,
          'Catch Rate: ${poke.captureRate} / 255',
          fg: theme.fg,
          bg: theme.surfaceBg,
          maxWidth: rightW - 4,
        );
      }
      if (dy < y + h - 2) {
        buf.drawText(
          leftW + 2,
          dy,
          'Eggs: ${poke.eggGroups.isEmpty ? '—' : poke.eggGroups.join(', ')}',
          fg: theme.muted,
          bg: theme.surfaceBg,
          maxWidth: rightW - 4,
        );
      }

      if (h >= 12) {
        final btnY = y + h - 2;
        var ax = leftW + 2;
        final cLabel = '[Space] ${CoreI18n.tr(ctx.uiLanguage, 'hint_mark')}';
        final cW = TerminalBuffer.textDisplayWidth(cLabel) + 2;
        if (ax + cW < leftW + rightW - 1) {
          ctx.addHitbox(
            TuiHitbox(ax, btnY, cW, 1, () => onToggleEntry(entry, toggleCaught: true)),
          );
          buf.drawBadge(
            ax,
            btnY,
            cLabel,
            fg: caught ? theme.bg : theme.fg,
            bg: caught ? theme.success : theme.surfaceAltBg,
          );
          ax += cW + 1;
        }
        const sLabel = '[s] ★';
        final sW = TerminalBuffer.textDisplayWidth(sLabel) + 2;
        if (ax + sW < leftW + rightW - 1) {
          ctx.addHitbox(
            TuiHitbox(ax, btnY, sW, 1, () => onToggleEntry(entry, toggleShiny: true)),
          );
          buf.drawBadge(
            ax,
            btnY,
            sLabel,
            fg: shiny ? theme.bg : theme.gold,
            bg: shiny ? theme.gold : theme.surfaceAltBg,
          );
        }
      }
    }
  }
}
