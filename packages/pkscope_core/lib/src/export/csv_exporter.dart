import '../models/pokemon_unique_id.dart';
import '../models/user_dex.dart';

/// Pure-Dart CSV exporter with spreadsheet formula-injection neutralization
/// (OWASP CSV Injection defense-in-depth).
class CsvExporter {
  const CsvExporter._();

  /// Neutralizes leading characters that spreadsheet applications (Excel,
  /// LibreOffice Calc, Google Sheets) interpret as formula or command triggers:
  /// `=`, `+`, `-`, `@`, `\t`, `\r` (including leading whitespace before
  /// `=`, `+`, `-`, `@`).
  static String sanitizeCell(String value) {
    if (value.isEmpty) return value;
    final first = value.codeUnitAt(0);
    final startsWithControlTrigger =
        first == 0x09 /* \t */ || first == 0x0D /* \r */;
    final trimmed = value.trimLeft();
    final startsWithFormulaChar =
        trimmed.isNotEmpty && _isFormulaChar(trimmed.codeUnitAt(0));
    if (startsWithControlTrigger || startsWithFormulaChar) {
      return "'$value";
    }
    return value;
  }

  /// Sanitizes and RFC-4180 formats a single CSV string cell.
  static String formatCell(String value, {bool alwaysQuote = false}) {
    final sanitized = sanitizeCell(value);
    final needsQuotes =
        alwaysQuote ||
        sanitized.contains(',') ||
        sanitized.contains('"') ||
        sanitized.contains('\n') ||
        sanitized.contains('\r');
    if (!needsQuotes) return sanitized;
    final escaped = sanitized.replaceAll('"', '""');
    return '"$escaped"';
  }

  /// Builds the Dex summary CSV used by both the live Local API and offline CLI.
  static String buildDexSummaryCsv({
    required List<UserDex> dexes,
    int Function(UserDex dex)? caughtCountResolver,
  }) {
    final buf = StringBuffer('dex_id,title,region,caught_count,shiny_count\n');
    for (final d in dexes) {
      final id = formatCell(d.id);
      final title = formatCell(d.title, alwaysQuote: true);
      final region = formatCell(d.region);
      final caughtCount =
          caughtCountResolver?.call(d) ?? countUniqueDexCaught(d);
      buf.writeln('$id,$title,$region,$caughtCount,${d.shinyIds.length}');
    }
    return buf.toString();
  }

  static bool _isFormulaChar(int codeUnit) =>
      codeUnit == 0x3D /* = */ ||
      codeUnit == 0x2B /* + */ ||
      codeUnit == 0x2D /* - */ ||
      codeUnit == 0x40 /* @ */;
}
