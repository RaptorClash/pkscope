import 'tui_theme.dart';

class TerminalCell {
  String char;
  RgbColor? fg;
  RgbColor? bg;
  bool bold;
  bool dim;
  bool isContinuation;

  TerminalCell({
    this.char = ' ',
    this.fg,
    this.bg,
    this.bold = false,
    this.dim = false,
    this.isContinuation = false,
  });

  TerminalCell copy() => TerminalCell(
    char: char,
    fg: fg,
    bg: bg,
    bold: bold,
    dim: dim,
    isContinuation: isContinuation,
  );

  @override
  bool operator ==(Object other) =>
      other is TerminalCell &&
      other.char == char &&
      other.fg == fg &&
      other.bg == bg &&
      other.bold == bold &&
      other.dim == dim &&
      other.isContinuation == isContinuation;

  @override
  int get hashCode => Object.hash(char, fg, bg, bold, dim, isContinuation);
}

/// Double-buffered 2D terminal cell grid with wide-glyph tracking and flicker-free ANSI diff emission.
class TerminalBuffer {
  int width;
  int height;

  late List<TerminalCell> _back;
  late List<TerminalCell> _front;

  TerminalBuffer({required int width, required int height})
    : width = width < 1 ? 1 : width,
      height = height < 1 ? 1 : height {
    _allocate();
  }

  /// Returns terminal column display width (0 for combining/zero-width marks, 2 for CJK/Hangul/Emoji/Fullwidth glyphs, 1 otherwise).
  static int runeDisplayWidth(int r) {
    // Combining marks, zero-width characters, and variation selectors
    if ((r >= 0x0300 && r <= 0x036F) ||
        (r >= 0x1AB0 && r <= 0x1AFF) ||
        (r >= 0x1DC0 && r <= 0x1DFF) ||
        (r >= 0x200B && r <= 0x200F) ||
        (r >= 0x20D0 && r <= 0x20FF) ||
        (r >= 0xFE00 && r <= 0xFE0F) ||
        (r >= 0xFE20 && r <= 0xFE2F) ||
        r == 0xFEFF ||
        (r >= 0xE0100 && r <= 0xE01EF)) {
      return 0;
    }
    // Common wide emoji/symbol codepoints in BMP (e.g. ✨, ⭐, ✅, ❌, ⚡)
    if (r == 0x26A1 ||
        r == 0x2705 ||
        r == 0x2728 ||
        r == 0x274C ||
        r == 0x274E ||
        r == 0x2757 ||
        r == 0x2B50 ||
        r == 0x2B55) {
      return 2;
    }
    if (r < 0x1100) return 1;
    if ((r >= 0x1100 && r <= 0x115F) ||
        r == 0x2329 ||
        r == 0x232A ||
        (r >= 0x2E80 && r <= 0x303E) ||
        (r >= 0x3040 && r <= 0x33FF) ||
        (r >= 0x3400 && r <= 0x4DBF) ||
        (r >= 0x4E00 && r <= 0xA4CF) ||
        (r >= 0xAC00 && r <= 0xD7A3) ||
        (r >= 0xF900 && r <= 0xFAFF) ||
        (r >= 0xFE10 && r <= 0xFE6F) ||
        (r >= 0xFF01 && r <= 0xFF60) ||
        (r >= 0xFFE0 && r <= 0xFFE6) ||
        (r >= 0x1F300 && r <= 0x1FAFF) ||
        (r >= 0x20000 && r <= 0x3FFFF)) {
      return 2;
    }
    return 1;
  }

  /// Computes total terminal column width of [text].
  static int textDisplayWidth(String text) {
    var total = 0;
    for (final r in text.runes) {
      total += runeDisplayWidth(r);
    }
    return total;
  }

  /// Wraps [text] cleanly onto lines not exceeding [maxWidth] display columns.
  static List<String> wrapText(String text, int maxWidth) {
    if (maxWidth <= 0) return const [];
    final lines = <String>[];
    for (final paragraph in text.split('\n')) {
      final trimmed = paragraph.trim();
      if (trimmed.isEmpty) {
        lines.add('');
        continue;
      }
      final words = trimmed.split(RegExp(r'\s+'));
      final current = StringBuffer();
      var currentW = 0;

      for (final word in words) {
        final wordW = textDisplayWidth(word);
        if (currentW == 0) {
          if (wordW <= maxWidth) {
            current.write(word);
            currentW = wordW;
          } else {
            // Split oversized word cleanly by rune width
            var chunk = StringBuffer();
            var chunkW = 0;
            for (final r in word.runes) {
              final rw = runeDisplayWidth(r);
              if (chunkW + rw > maxWidth && chunkW > 0) {
                lines.add(chunk.toString());
                chunk = StringBuffer();
                chunkW = 0;
              }
              chunk.writeCharCode(r);
              chunkW += rw;
            }
            if (chunkW > 0) {
              current.write(chunk.toString());
              currentW = chunkW;
            }
          }
        } else if (currentW + 1 + wordW <= maxWidth) {
          current.write(' ');
          current.write(word);
          currentW += 1 + wordW;
        } else {
          lines.add(current.toString());
          current.clear();
          if (wordW <= maxWidth) {
            current.write(word);
            currentW = wordW;
          } else {
            var chunk = StringBuffer();
            var chunkW = 0;
            for (final r in word.runes) {
              final rw = runeDisplayWidth(r);
              if (chunkW + rw > maxWidth && chunkW > 0) {
                lines.add(chunk.toString());
                chunk = StringBuffer();
                chunkW = 0;
              }
              chunk.writeCharCode(r);
              chunkW += rw;
            }
            currentW = chunkW;
            current.write(chunk.toString());
          }
        }
      }
      if (current.isNotEmpty) {
        lines.add(current.toString());
      }
    }
    return lines;
  }

  void _allocate() {
    final len = width * height;
    _back = List.generate(len, (_) => TerminalCell());
    _front = List.generate(len, (_) => TerminalCell(char: '\x00'));
  }

  void resize(int newWidth, int newHeight) {
    final w = newWidth < 1 ? 1 : newWidth;
    final h = newHeight < 1 ? 1 : newHeight;
    if (w == width && h == height) return;
    width = w;
    height = h;
    _allocate();
  }

  void clear({RgbColor? bg}) {
    for (final cell in _back) {
      cell.char = ' ';
      cell.fg = null;
      cell.bg = bg;
      cell.bold = false;
      cell.dim = false;
      cell.isContinuation = false;
    }
  }

  TerminalCell cellAt(int x, int y) {
    if (x < 0 || y < 0 || x >= width || y >= height) return TerminalCell();
    return _back[y * width + x];
  }

  void setCell(
    int x,
    int y,
    String ch, {
    RgbColor? fg,
    RgbColor? bg,
    bool bold = false,
    bool dim = false,
    bool isContinuation = false,
  }) {
    if (x < 0 || y < 0 || x >= width || y >= height) return;
    final idx = y * width + x;
    final cell = _back[idx];
    cell.char = isContinuation ? '' : (ch.isEmpty ? ' ' : ch);
    cell.fg = fg;
    cell.bg = bg;
    cell.bold = bold;
    cell.dim = dim;
    cell.isContinuation = isContinuation;
  }

  void drawText(
    int x,
    int y,
    String text, {
    RgbColor? fg,
    RgbColor? bg,
    bool bold = false,
    bool dim = false,
    int? maxWidth,
  }) {
    if (y < 0 || y >= height) return;
    final limit = maxWidth != null ? (x + maxWidth).clamp(0, width) : width;
    var col = x;
    int? lastWrittenCol;
    for (final rune in text.runes) {
      final w = runeDisplayWidth(rune);
      if (w == 0) {
        if (lastWrittenCol != null && lastWrittenCol >= 0 && lastWrittenCol < width) {
          _back[y * width + lastWrittenCol].char += String.fromCharCode(rune);
        }
        continue;
      }
      if (col + w > limit) break;
      if (col >= 0) {
        setCell(
          col,
          y,
          String.fromCharCode(rune),
          fg: fg,
          bg: bg,
          bold: bold,
          dim: dim,
        );
        lastWrittenCol = col;
        if (w == 2 && col + 1 < limit) {
          setCell(
            col + 1,
            y,
            '',
            fg: fg,
            bg: bg,
            bold: bold,
            dim: dim,
            isContinuation: true,
          );
        }
      }
      col += w;
    }
  }

  void fillRect(
    int x,
    int y,
    int w,
    int h, {
    RgbColor? bg,
    RgbColor? fg,
    String char = ' ',
  }) {
    for (var row = y; row < y + h; row++) {
      for (var col = x; col < x + w; col++) {
        setCell(col, row, char, fg: fg, bg: bg);
      }
    }
  }

  void drawHorizontalLine(
    int x,
    int y,
    int w, {
    String char = '─',
    RgbColor? fg,
    RgbColor? bg,
  }) {
    if (y < 0 || y >= height || w <= 0) return;
    for (var col = x; col < x + w; col++) {
      setCell(col, y, char, fg: fg, bg: bg);
    }
  }

  void drawProgressBar(
    int x,
    int y,
    int barWidth,
    double ratio, {
    required RgbColor fillFg,
    required RgbColor emptyFg,
    RgbColor? bg,
  }) {
    if (barWidth <= 0 || y < 0 || y >= height) return;
    final clamped = ratio.clamp(0.0, 1.0);
    final filled = (clamped * barWidth).round().clamp(0, barWidth);
    for (var i = 0; i < barWidth; i++) {
      final isFill = i < filled;
      setCell(
        x + i,
        y,
        isFill ? '█' : '░',
        fg: isFill ? fillFg : emptyFg,
        bg: bg,
      );
    }
  }

  int drawBadge(
    int x,
    int y,
    String text, {
    required RgbColor fg,
    required RgbColor bg,
    bool bold = true,
    int? maxWidth,
  }) {
    final padded = ' $text ';
    drawText(x, y, padded, fg: fg, bg: bg, bold: bold, maxWidth: maxWidth);
    final drawn = textDisplayWidth(padded);
    return maxWidth != null ? drawn.clamp(0, maxWidth) : drawn;
  }

  void drawBox(
    int x,
    int y,
    int w,
    int h, {
    required TuiTheme theme,
    String? title,
    RgbColor? borderColor,
    RgbColor? bg,
  }) {
    if (w < 2 || h < 2) return;
    final bColor = borderColor ?? theme.border;
    setCell(x, y, theme.topLeft, fg: bColor, bg: bg);
    setCell(x + w - 1, y, theme.topRight, fg: bColor, bg: bg);
    setCell(x, y + h - 1, theme.bottomLeft, fg: bColor, bg: bg);
    setCell(x + w - 1, y + h - 1, theme.bottomRight, fg: bColor, bg: bg);

    for (var col = x + 1; col < x + w - 1; col++) {
      setCell(col, y, theme.horizontal, fg: bColor, bg: bg);
      setCell(col, y + h - 1, theme.horizontal, fg: bColor, bg: bg);
    }
    for (var row = y + 1; row < y + h - 1; row++) {
      setCell(x, row, theme.vertical, fg: bColor, bg: bg);
      setCell(x + w - 1, row, theme.vertical, fg: bColor, bg: bg);
    }

    if (title != null && title.isNotEmpty && w > 4) {
      drawText(
        x + 2,
        y,
        ' $title ',
        fg: theme.accent,
        bg: bg,
        bold: true,
        maxWidth: w - 4,
      );
    }
  }

  /// Renders the current back buffer to plain text lines (ideal for headless tests).
  String toPlainText() {
    final sb = StringBuffer();
    for (var row = 0; row < height; row++) {
      for (var col = 0; col < width; col++) {
        final cell = _back[row * width + col];
        if (!cell.isContinuation) {
          sb.write(cell.char);
        }
      }
      if (row < height - 1) sb.writeln();
    }
    return sb.toString();
  }

  /// Produces minimal ANSI escape sequences updating only cells changed since the last flush.
  String flushDiff({
    bool forceFullRedraw = false,
    bool useColor = true,
    bool useTrueColor = true,
  }) {
    final out = StringBuffer();
    if (forceFullRedraw) {
      out.write('\x1b[2J\x1b[H');
    }

    int? lastX;
    int? lastY;
    RgbColor? activeFg;
    RgbColor? activeBg;
    var activeBold = false;
    var activeDim = false;
    var styleDirty = true;

    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final idx = y * width + x;
        final next = _back[idx];
        final prev = _front[idx];

        if (!forceFullRedraw && next == prev) continue;
        if (next.isContinuation) {
          _front[idx] = next.copy();
          continue;
        }

        if (lastY != y || lastX != x - 1) {
          out.write('\x1b[${y + 1};${x + 1}H');
        }

        if (styleDirty ||
            next.fg != activeFg ||
            next.bg != activeBg ||
            next.bold != activeBold ||
            next.dim != activeDim) {
          out.write('\x1b[0m');
          if (useColor) {
            if (next.bold) out.write('\x1b[1m');
            if (next.dim) out.write('\x1b[2m');
            if (next.fg != null) {
              out.write(
                useTrueColor
                    ? '\x1b[38;2;${next.fg!.r};${next.fg!.g};${next.fg!.b}m'
                    : '\x1b[${next.fg!.ansi16Code}m',
              );
            }
            if (next.bg != null) {
              out.write(
                useTrueColor
                    ? '\x1b[48;2;${next.bg!.r};${next.bg!.g};${next.bg!.b}m'
                    : '\x1b[${next.bg!.ansi16Code + 10}m',
              );
            }
          }
          activeFg = next.fg;
          activeBg = next.bg;
          activeBold = next.bold;
          activeDim = next.dim;
          styleDirty = false;
        }

        out.write(next.char);
        _front[idx] = next.copy();
        final cellWidth = next.char.runes.isEmpty
            ? 1
            : runeDisplayWidth(next.char.runes.first);
        lastX = x + cellWidth - 1;
        lastY = y;
      }
    }

    if (out.isNotEmpty) {
      out.write('\x1b[0m');
    }
    return out.toString();
  }
}
