import 'package:pokevault_core/pokevault_core.dart';
import 'tui_view_context.dart';

class SettingsView {
  SettingsView._();

  static void paint(
    TuiViewContext ctx, {
    required int y,
    required int h,
    required CliConfig config,
    required int selectedRow,
    required bool isLiveConnected,
    DbUpdateLocalState dbState = const DbUpdateLocalState(),
    required void Function(int row) onActivateRow,
  }) {
    final buf = ctx.buffer;
    final theme = ctx.theme;
    final w = buf.width;
    final uiLang = config.uiLanguage;

    buf.fillRect(0, y, w, h, bg: theme.surfaceBg);
    buf.drawBox(
      0,
      y,
      w,
      h,
      theme: theme,
      title: CoreI18n.tr(uiLang, 'nav_settings'),
      borderColor: theme.borderFocus,
      bg: theme.surfaceBg,
    );

    final hasExtraTags =
        dbState.isPinned ||
        dbState.pendingResetToBundled ||
        dbState.pendingVersion != null;
    final dbTags = <String>[
      'Auto: ${dbState.autoUpdateEnabled ? 'ON' : 'OFF'}',
      if (dbState.isPinned) 'PIN: ${dbState.pinnedVersion}',
      if (dbState.pendingResetToBundled)
        'PENDING: bundled'
      else if (dbState.pendingVersion != null)
        'PENDING: ${dbState.pendingVersion}',
    ].join(' · ');

    final hasPendingUpdate =
        dbState.pendingVersion != null && dbState.pendingVersion!.isNotEmpty;
    final dbActionHint = hasPendingUpdate
        ? ' — [Enter] Apply'
        : (hasExtraTags ? '' : ' — [Enter] Update');

    final rows = [
      (
        CoreI18n.tr(uiLang, 'settings_style'),
        '◂ ${config.tuiStyle.id} ▸  (modern | purist | classic | high-contrast)',
        theme.gold,
      ),
      (
        CoreI18n.tr(uiLang, 'settings_mouse'),
        config.tuiMouseEnabled ? '[● ON]' : '[○ OFF]',
        config.tuiMouseEnabled ? theme.success : theme.muted,
      ),
      (
        CoreI18n.tr(uiLang, 'settings_pixel_art'),
        '◂ ${config.tuiPixelArtMode.id} ▸  (off | emblem | sprites)',
        theme.gold,
      ),
      (
        CoreI18n.tr(uiLang, 'settings_ui_lang'),
        '◂ ${config.uiLanguage.toUpperCase()} ▸',
        theme.fg,
      ),
      (
        CoreI18n.tr(uiLang, 'settings_poke_lang'),
        '◂ ${config.pokemonLanguage.toUpperCase()} (eff: ${ctx.pokeLanguage.toUpperCase()}) ▸',
        theme.fg,
      ),
      (
        CoreI18n.tr(uiLang, 'settings_cloud_sync'),
        isLiveConnected ? '● GUI Live — [Enter] Sync' : '○ Offline',
        isLiveConnected ? theme.success : theme.muted,
      ),
      (
        CoreI18n.tr(uiLang, 'settings_pokedex_db'),
        '${dbState.activeVersion} ($dbTags)$dbActionHint',
        dbState.isPinned ? theme.gold : theme.success,
      ),
    ];

    for (var i = 0; i < rows.length && y + 2 + i < y + h - 2; i++) {
      final sel = i == selectedRow;
      final rowY = y + 2 + i;
      final rowBg = sel ? theme.selectionBg : theme.surfaceBg;
      final rowIndex = i;
      ctx.addHitbox(
        TuiHitbox(2, rowY, (w - 4).clamp(1, w), 1, () => onActivateRow(rowIndex)),
      );
      buf.fillRect(2, rowY, (w - 4).clamp(1, w), 1, bg: rowBg);
      final label = '${sel ? '▸' : ' '} ${rows[i].$1}:';
      buf.drawText(
        2,
        rowY,
        label,
        fg: sel ? theme.fg : theme.muted,
        bg: rowBg,
        bold: sel,
        maxWidth: 23,
      );
      buf.drawText(
        26,
        rowY,
        rows[i].$2,
        fg: rows[i].$3,
        bg: rowBg,
        bold: sel,
        maxWidth: (w - 28).clamp(0, w),
      );
    }

    if (y + 11 < y + h - 1) {
      final aliasText = config.aliases.isEmpty
          ? 'none'
          : config.aliases.entries.map((e) => '${e.key}->${e.value}').join(', ');
      buf.drawText(
        2,
        y + 11,
        '${CoreI18n.tr(uiLang, 'settings_aliases')}: $aliasText',
        fg: theme.gold,
        bg: theme.surfaceBg,
        maxWidth: w - 4,
      );
    }
  }
}
