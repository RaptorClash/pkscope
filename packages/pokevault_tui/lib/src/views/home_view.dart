import 'package:pokevault_core/pokevault_core.dart';
import '../render/terminal_buffer.dart';
import 'tui_view_context.dart';

class HomeTreeNode {
  final String id;
  final bool isFolder;
  final DexFolder? folder;
  final UserDex? dex;
  final int depth;
  final String prefix;
  final bool expanded;

  const HomeTreeNode({
    required this.id,
    required this.isFolder,
    this.folder,
    this.dex,
    required this.depth,
    required this.prefix,
    this.expanded = true,
  });
}

class HomeView {
  HomeView._();

  static void paint(
    TuiViewContext ctx, {
    required int y,
    required int h,
    required List<HomeTreeNode> nodes,
    required int selectedHomeIndex,
    required int scrollOffset,
    required void Function(int nextScroll) onUpdateScroll,
    required int Function(UserDex dex) totalEntriesForDex,
    required int Function(UserDex dex) caughtCountForDex,
    required void Function(int nodeIdx, HomeTreeNode node) onClickNode,
    required void Function() onCreateDex,
    required void Function() onCreateFolder,
    required void Function() onRenameSelected,
    required void Function() onDeleteSelected,
  }) {
    final buf = ctx.buffer;
    final theme = ctx.theme;
    final w = buf.width;

    buf.fillRect(0, y, w, h, bg: theme.surfaceBg);
    buf.drawBox(
      0,
      y,
      w,
      h,
      theme: theme,
      title: 'Folders & Pokédexes (Tree View)',
      borderColor: theme.borderFocus,
      bg: theme.surfaceBg,
    );

    if (nodes.isEmpty) {
      buf.drawText(
        2,
        y + 2,
        CoreI18n.tr(ctx.uiLanguage, 'no_dexes'),
        fg: theme.muted,
        bg: theme.surfaceBg,
        maxWidth: w - 4,
      );
    } else {
      final safeSel = selectedHomeIndex.clamp(0, nodes.length - 1);
      final visibleRows = (h - 4).clamp(1, h);
      var nextScroll = scrollOffset;
      if (safeSel < nextScroll) {
        nextScroll = safeSel;
      } else if (safeSel >= nextScroll + visibleRows) {
        nextScroll = safeSel - visibleRows + 1;
      }
      nextScroll = nextScroll.clamp(0, (nodes.length - visibleRows).clamp(0, nodes.length));
      onUpdateScroll(nextScroll);

      final labelColWidth = (w - 38).clamp(16, 44);

      for (var i = 0; i < visibleRows && nextScroll + i < nodes.length; i++) {
        final nodeIdx = nextScroll + i;
        final node = nodes[nodeIdx];
        final sel = nodeIdx == safeSel;
        final rowY = y + 1 + i;
        final rowBg = sel ? theme.selectionBg : theme.surfaceBg;

        ctx.addHitbox(
          TuiHitbox(2, rowY, (w - 4).clamp(1, w), 1, () => onClickNode(nodeIdx, node)),
        );

        buf.fillRect(2, rowY, (w - 4).clamp(1, w), 1, bg: rowBg);
        if (node.isFolder) {
          final icon = node.expanded ? '▾ [+]' : '▸ [+]';
          final line = '${sel ? '▸' : ' '} ${node.prefix}$icon ${node.folder!.title}';
          buf.drawText(
            2,
            rowY,
            line,
            fg: theme.gold,
            bg: rowBg,
            bold: true,
            maxWidth: w - 4,
          );
        } else {
          final d = node.dex!;
          final dexBadge = d.isShinyDex ? '★' : '•';
          final rawTitle = '${node.prefix}$dexBadge ${d.title}';
          final clippedTitle = rawTitle.length > labelColWidth
              ? '${rawTitle.substring(0, labelColWidth - 1)}…'
              : rawTitle.padRight(labelColWidth);
          final total = totalEntriesForDex(d);
          final caught = caughtCountForDex(d);
          final pct = total == 0 ? 0 : ((caught / total) * 100).round().clamp(0, 100);
          final filled = (pct ~/ 10).clamp(0, 10);
          final bar = '${'█' * filled}${'░' * (10 - filled)}';
          final line =
              '${sel ? '▸' : ' '} $clippedTitle [$bar] ${caught.toString().padLeft(4)}/$total ($pct%)';
          buf.drawText(
            2,
            rowY,
            line,
            fg: sel ? theme.fg : (d.isShinyDex ? theme.gold : theme.muted),
            bg: rowBg,
            bold: sel,
            maxWidth: w - 4,
          );
        }
      }
    }

    if (h >= 5) {
      final btnY = y + h - 2;
      var bx = 2;
      final actions = [
        ('[n] +Dex', onCreateDex, theme.success),
        ('[f] +Folder', onCreateFolder, theme.accent),
        ('[r] Rename', onRenameSelected, theme.gold),
        ('[d] Delete', onDeleteSelected, theme.danger),
      ];
      for (final (label, fn, color) in actions) {
        final bw = TerminalBuffer.textDisplayWidth(label) + 2;
        if (bx + bw >= w - 1) break;
        ctx.addHitbox(TuiHitbox(bx, btnY, bw, 1, fn));
        buf.drawBadge(bx, btnY, label, fg: color, bg: theme.surfaceAltBg);
        bx += bw + 1;
      }
    }
  }
}
