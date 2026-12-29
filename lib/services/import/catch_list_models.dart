import '../../models/dex_view_models.dart';

/// Detected input format for catch-list imports.
enum CatchListFormat {
  csv,
  showdown,
  homeJson,
  plainList,
  unknown,
}

/// How imported catches are applied to an existing Dex.
enum CatchListImportMode {
  /// Only adds newly caught entries (preserves existing catches). Default.
  merge,

  /// Mirrors the imported list exactly (unchecks entries absent from the import).
  overwrite,
}

/// Single parsed entry from an imported CSV, Showdown paste, JSON, or text list.
class ParsedCatchRecord {
  final String rawLine;
  final int? dexNumber;
  final String? uniqueId;
  final String? name;
  final String? formHint;
  final bool isCaught;
  final bool isShiny;
  final bool isAlpha;

  const ParsedCatchRecord({
    required this.rawLine,
    this.dexNumber,
    this.uniqueId,
    this.name,
    this.formHint,
    this.isCaught = true,
    this.isShiny = false,
    this.isAlpha = false,
  });
}

/// Result returned by [CatchListParser.parse].
class CatchListParseResult {
  final CatchListFormat format;
  final List<ParsedCatchRecord> records;

  const CatchListParseResult({
    required this.format,
    required this.records,
  });
}

/// Dry-run preview produced before mutating any user Dex state.
class CatchListPreview {
  final CatchListFormat detectedFormat;
  final List<DexDisplayEntry> newlyMatched;
  final List<DexDisplayEntry> alreadyCaught;
  final List<DexDisplayEntry> toUncheckInOverwrite;
  final List<DexDisplayEntry> skippedShinyLocked;
  final List<String> unmatchedLines;
  final Map<String, ParsedCatchRecord> matchedRecordsByUniqueId;

  const CatchListPreview({
    required this.detectedFormat,
    required this.newlyMatched,
    required this.alreadyCaught,
    required this.toUncheckInOverwrite,
    required this.skippedShinyLocked,
    required this.unmatchedLines,
    required this.matchedRecordsByUniqueId,
  });

  bool get hasAnyChanges =>
      newlyMatched.isNotEmpty || toUncheckInOverwrite.isNotEmpty;
}
