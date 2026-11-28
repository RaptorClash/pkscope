import 'package:pokevault_core/pokevault_core.dart';
import '../render/input_parser.dart';
import '../render/terminal_buffer.dart';
import '../render/tui_theme.dart';

enum TuiModalKind {
  createDex,
  createFolder,
  renameDex,
  confirmDelete,
  createHunt,
  pickCalcPokemon,
}

class TuiModalAction {
  final bool confirmed;
  const TuiModalAction({required this.confirmed});
}

class TuiModalState {
  final TuiModalKind kind;
  final String title;
  String inputText;
  int selectedOptionIndex;
  int selectedPresetIndex;
  final String? targetId;
  final String? targetLabel;
  final String? deleteTargetType; // 'dex' | 'folder' | 'hunt'

  static const List<String> dexRegions = [
    'national_overall',
    'kanto_regional',
    'johto_regional',
    'hoenn_regional',
    'sinnoh_regional',
    'unova_regional',
    'kalos_regional',
    'alola_regional',
    'galar_regional',
    'paldea_regional',
  ];

  static const List<(String, String, double, double)> huntPresets = [
    ('Wild (1:4096)', 'Scarlet', 9.0, 4096.0),
    ('Masuda + Charm (1:512)', 'Scarlet', 9.0, 512.0),
    ('Outbreak + Charm (1:512)', 'Scarlet', 9.0, 512.0),
    ('Soft Reset (1:8192)', 'Platinum', 4.0, 8192.0),
  ];

  TuiModalState({
    required this.kind,
    required this.title,
    this.inputText = '',
    this.selectedOptionIndex = 0,
    this.selectedPresetIndex = 0,
    this.targetId,
    this.targetLabel,
    this.deleteTargetType,
  });

  List<Pokemon> filterCatalog(List<Pokemon> catalog, String pokeLang) {
    final source = catalog.isNotEmpty
        ? catalog
        : [
            Pokemon(
              id: 25,
              nameDe: 'Pikachu',
              nameEn: 'Pikachu',
              hasGenderDifferences: true,
              genderRate: 4,
              captureRate: 190,
              evolutionChainId: 10,
              eggGroups: const ['field'],
              weight: 6.0,
              speed: 90,
              forms: const [],
            ),
          ];
    final q = inputText.trim().toLowerCase();
    if (q.isEmpty) return source.take(30).toList();
    return source
        .where(
          (p) =>
              '${p.id}' == q ||
              p.getName(pokeLang).toLowerCase().contains(q) ||
              p.names.values.any((n) => n.toLowerCase().contains(q)),
        )
        .take(30)
        .toList();
  }

  /// Handles keyboard input inside the active modal.
  /// Returns `TuiModalAction` if the modal should close, or `null` to stay open.
  TuiModalAction? handleKey(
    TuiInputEvent ev, {
    required List<Pokemon> catalog,
    required String pokeLang,
  }) {
    if (ev.key == TuiKey.escape) {
      return const TuiModalAction(confirmed: false);
    }
    if (ev.key == TuiKey.enter) {
      return const TuiModalAction(confirmed: true);
    }

    if (kind == TuiModalKind.confirmDelete) {
      if (ev.char == 'y' || ev.char == 'j') {
        return const TuiModalAction(confirmed: true);
      }
      if (ev.char == 'n') {
        return const TuiModalAction(confirmed: false);
      }
      return null;
    }

    if (kind == TuiModalKind.createDex) {
      if (ev.key == TuiKey.left) {
        selectedOptionIndex =
            (selectedOptionIndex - 1 + dexRegions.length) % dexRegions.length;
        return null;
      }
      if (ev.key == TuiKey.right) {
        selectedOptionIndex = (selectedOptionIndex + 1) % dexRegions.length;
        return null;
      }
    }

    if (kind == TuiModalKind.createHunt || kind == TuiModalKind.pickCalcPokemon) {
      final matches = filterCatalog(catalog, pokeLang);
      if (ev.key == TuiKey.down && matches.isNotEmpty) {
        selectedOptionIndex = (selectedOptionIndex + 1).clamp(0, matches.length - 1);
        return null;
      }
      if (ev.key == TuiKey.up && matches.isNotEmpty) {
        selectedOptionIndex = (selectedOptionIndex - 1).clamp(0, matches.length - 1);
        return null;
      }
      if (kind == TuiModalKind.createHunt) {
        if (ev.key == TuiKey.left) {
          selectedPresetIndex =
              (selectedPresetIndex - 1 + huntPresets.length) % huntPresets.length;
          return null;
        }
        if (ev.key == TuiKey.right) {
          selectedPresetIndex = (selectedPresetIndex + 1) % huntPresets.length;
          return null;
        }
      }
    }

    if (ev.key == TuiKey.backspace) {
      if (inputText.isNotEmpty) {
        inputText = inputText.substring(0, inputText.length - 1);
        if (kind == TuiModalKind.createHunt || kind == TuiModalKind.pickCalcPokemon) {
          selectedOptionIndex = 0;
        }
      }
      return null;
    }

    if (ev.char != null && ev.char!.isNotEmpty) {
      inputText += ev.char!;
      if (kind == TuiModalKind.createHunt || kind == TuiModalKind.pickCalcPokemon) {
        selectedOptionIndex = 0;
      }
    }
    return null;
  }

  /// Renders the modal box and returns `(confirmRect, cancelRect)` for mouse hitboxes.
  ({
    (int x, int y, int w, int h) confirmRect,
    (int x, int y, int w, int h) cancelRect,
  }) render(
    TerminalBuffer buffer,
    TuiTheme theme, {
    required String uiLang,
    required String pokeLang,
    required List<Pokemon> catalog,
  }) {
    final w = buffer.width;
    final h = buffer.height;
    final bw = (w - 8).clamp(30, 60);
    final bh = switch (kind) {
      TuiModalKind.createHunt || TuiModalKind.pickCalcPokemon => (h - 4).clamp(11, 16),
      TuiModalKind.createDex => (h - 4).clamp(10, 12),
      _ => (h - 4).clamp(8, 10),
    };
    final bx = (w - bw) ~/ 2;
    final by = (h - bh) ~/ 2;

    buffer.fillRect(bx, by, bw, bh, bg: theme.surfaceBg);
    buffer.drawBox(
      bx,
      by,
      bw,
      bh,
      theme: theme,
      title: title,
      borderColor: theme.borderFocus,
      bg: theme.surfaceBg,
    );

    final innerW = bw - 4;
    switch (kind) {
      case TuiModalKind.createDex:
        buffer.drawText(bx + 2, by + 2, 'Name:', fg: theme.muted, bg: theme.surfaceBg);
        buffer.fillRect(bx + 2, by + 3, innerW, 1, bg: theme.bg);
        buffer.drawText(
          bx + 2,
          by + 3,
          ' ${inputText}_',
          fg: theme.fg,
          bg: theme.bg,
          maxWidth: innerW,
        );
        final reg = dexRegions[selectedOptionIndex % dexRegions.length];
        buffer.drawText(
          bx + 2,
          by + 5,
          'Region (←/→):',
          fg: theme.muted,
          bg: theme.surfaceBg,
        );
        buffer.drawText(
          bx + 2,
          by + 6,
          '◂ $reg ▸',
          fg: theme.gold,
          bg: theme.selectionBg,
          bold: true,
          maxWidth: innerW,
        );
      case TuiModalKind.createFolder || TuiModalKind.renameDex:
        buffer.drawText(bx + 2, by + 2, 'Title:', fg: theme.muted, bg: theme.surfaceBg);
        buffer.fillRect(bx + 2, by + 3, innerW, 1, bg: theme.bg);
        buffer.drawText(
          bx + 2,
          by + 3,
          ' ${inputText}_',
          fg: theme.fg,
          bg: theme.bg,
          maxWidth: innerW,
        );
      case TuiModalKind.confirmDelete:
        buffer.drawText(
          bx + 2,
          by + 2,
          'Delete "${targetLabel ?? targetId ?? ''}"?',
          fg: theme.danger,
          bg: theme.surfaceBg,
          bold: true,
          maxWidth: innerW,
        );
        buffer.drawText(
          bx + 2,
          by + 4,
          'This removes the item from your tracker.',
          fg: theme.muted,
          bg: theme.surfaceBg,
          maxWidth: innerW,
        );
      case TuiModalKind.createHunt || TuiModalKind.pickCalcPokemon:
        buffer.drawText(
          bx + 2,
          by + 2,
          'Search: ${inputText}_',
          fg: theme.fg,
          bg: theme.bg,
          maxWidth: innerW,
        );
        final matches = filterCatalog(catalog, pokeLang);
        final safeSel = matches.isEmpty ? 0 : selectedOptionIndex.clamp(0, matches.length - 1);
        final listRows = (bh - (kind == TuiModalKind.createHunt ? 8 : 6)).clamp(1, 7);
        final start = (safeSel - listRows ~/ 2).clamp(
          0,
          (matches.length - listRows).clamp(0, matches.length),
        );
        for (var i = 0; i < listRows && start + i < matches.length; i++) {
          final p = matches[start + i];
          final sel = start + i == safeSel;
          buffer.drawText(
            bx + 2,
            by + 4 + i,
            '${sel ? '▸' : ' '} #${p.id.toString().padLeft(4, '0')} ${p.getName(pokeLang)}'.padRight(innerW),
            fg: sel ? theme.fg : theme.muted,
            bg: sel ? theme.selectionBg : theme.surfaceBg,
            bold: sel,
            maxWidth: innerW,
          );
        }
        if (kind == TuiModalKind.createHunt && bh >= 12) {
          final preset = huntPresets[selectedPresetIndex % huntPresets.length];
          buffer.drawText(
            bx + 2,
            by + bh - 4,
            'Method (←/→): ◂ ${preset.$1} ▸',
            fg: theme.gold,
            bg: theme.surfaceBg,
            maxWidth: innerW,
          );
        }
    }

    final cancelLabel = '[Esc] ${CoreI18n.tr(uiLang, 'btn_cancel')}';
    final confirmLabel = '[Enter] ${CoreI18n.tr(uiLang, 'btn_confirm')}';
    final btnY = by + bh - 2;
    final confirmW = TerminalBuffer.textDisplayWidth(confirmLabel) + 2;
    final cancelW = TerminalBuffer.textDisplayWidth(cancelLabel) + 2;
    final confirmX = (bx + bw - 2 - confirmW).clamp(bx + 1, bx + bw - 2);
    final cancelX = (confirmX - 2 - cancelW).clamp(bx + 1, confirmX);

    buffer.drawBadge(
      cancelX,
      btnY,
      cancelLabel,
      fg: theme.muted,
      bg: theme.surfaceAltBg,
      bold: false,
    );
    buffer.drawBadge(
      confirmX,
      btnY,
      confirmLabel,
      fg: kind == TuiModalKind.confirmDelete ? theme.fg : theme.bg,
      bg: kind == TuiModalKind.confirmDelete ? theme.danger : theme.success,
      bold: true,
    );

    return (
      confirmRect: (confirmX, btnY, confirmW, 1),
      cancelRect: (cancelX, btnY, cancelW, 1),
    );
  }
}
