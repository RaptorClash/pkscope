/// Renders aligned plain-text or ANSI-colored CLI tables.
class CliTable {
  CliTable._();

  static String render({
    required List<String> headers,
    required List<List<String>> rows,
    required bool useColor,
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

    final sb = StringBuffer();

    // Header row
    final headerLine = List<String>.generate(
      headers.length,
      (i) => headers[i].padRight(widths[i]),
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
        return i == headers.length - 1 ? cell : cell.padRight(widths[i]);
      }).join('  ');
      sb.writeln(line);
    }

    return sb.toString().trimRight();
  }
}
