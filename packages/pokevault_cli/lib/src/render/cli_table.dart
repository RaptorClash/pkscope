import 'package:universal_io/io.dart';

/// Renders aligned plain-text or ANSI-colored CLI tables with optional width truncation.
class CliTable {
  CliTable._();

  static int? _detectTerminalWidth() {
    try {
      if (stdout.hasTerminal && stdout.terminalColumns > 0) {
        return stdout.terminalColumns;
      }
    } catch (_) {}
    return null;
  }

  static String render({
    required List<String> headers,
    required List<List<String>> rows,
    required bool useColor,
    int? maxWidth,
  }) {
    if (headers.isEmpty) return '';
    final widths = List<int>.generate(
      headers.length,
      (i) => headers[i].length,
    );
    for (final row in rows) {
      for (var i = 0; i < headers.length && i < row.length; i++) {
        if (row[i].length > widths[i]) {
          widths[i] = row[i].length;
        }
      }
    }

    final effectiveMaxWidth = maxWidth ?? _detectTerminalWidth();
    if (effectiveMaxWidth != null && effectiveMaxWidth > 0) {
      _constrainWidths(widths, effectiveMaxWidth);
    }

    final sb = StringBuffer();

    // Header row
    final headerLine = List<String>.generate(
      headers.length,
      (i) => _fitCell(headers[i], widths[i], pad: true),
    ).join('  ');
    if (useColor) {
      sb.writeln('\x1b[1;36m$headerLine\x1b[0m');
    } else {
      sb.writeln(headerLine);
    }

    // Separator row
    final sepLine = List<String>.generate(
      headers.length,
      (i) => '─' * widths[i],
    ).join('  ');
    if (useColor) {
      sb.writeln('\x1b[90m$sepLine\x1b[0m');
    } else {
      sb.writeln(sepLine);
    }

    // Data rows
    for (final row in rows) {
      final line = List<String>.generate(headers.length, (i) {
        final cell = i < row.length ? row[i] : '';
        return _fitCell(cell, widths[i], pad: i != headers.length - 1);
      }).join('  ');
      sb.writeln(line);
    }

    return sb.toString().trimRight();
  }

  static void _constrainWidths(List<int> widths, int maxWidth) {
    final gapTotal = (widths.length - 1) * 2;
    final budget = (maxWidth - gapTotal).clamp(widths.length, maxWidth);
    const minColWidth = 4;

    int total() => widths.fold(0, (a, b) => a + b);
    while (total() > budget) {
      var widestIdx = -1;
      var widestVal = 0;
      for (var i = 0; i < widths.length; i++) {
        if (widths[i] > widestVal && widths[i] > minColWidth) {
          widestVal = widths[i];
          widestIdx = i;
        }
      }
      if (widestIdx == -1) {
        // Fallback if even minColWidth=4 exceeds extremely narrow maxWidth
        for (var i = 0; i < widths.length; i++) {
          if (widths[i] > widestVal && widths[i] > 1) {
            widestVal = widths[i];
            widestIdx = i;
          }
        }
        if (widestIdx == -1) break;
      }
      widths[widestIdx] -= 1;
    }
  }

  static String _fitCell(String text, int width, {required bool pad}) {
    if (width <= 0) return '';
    if (text.length > width) {
      if (width == 1) return '…';
      return '${text.substring(0, width - 1)}…';
    }
    return pad ? text.padRight(width) : text;
  }
}
