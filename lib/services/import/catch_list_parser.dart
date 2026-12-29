import 'dart:convert';
import 'catch_list_models.dart';

/// Pure-Dart parser for Pokémon HOME/Tracker JSON, Showdown pastes, CSV/TSV
/// exports, and plain text catch lists.
class CatchListParser {
  const CatchListParser._();

  static const Set<String> _knownFormTokens = {
    'alola',
    'alolan',
    'galar',
    'galarian',
    'hisui',
    'hisuian',
    'paldea',
    'paldean',
    'mega',
    'mega-x',
    'mega-y',
    'gmax',
    'gigantamax',
    'primal',
    'origin',
    'therian',
    'incarnate',
    'bloodmoon',
    'ash',
    'eternal',
    'female',
    'male',
  };

  static const Set<String> _truthyTokens = {
    'true',
    '1',
    'yes',
    'y',
    'x',
    'ja',
    'j',
    'caught',
    'owned',
    'checked',
    '✓',
    '✔',
  };

  static const Set<String> _falsyTokens = {
    'false',
    '0',
    'no',
    'n',
    'nein',
    'missing',
    'uncaught',
    'unowned',
    '',
  };

  /// Detects the most likely [CatchListFormat] from raw text.
  static CatchListFormat detectFormat(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return CatchListFormat.unknown;

    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      return CatchListFormat.homeJson;
    }

    final lower = trimmed.toLowerCase();
    if (RegExp(r'^(ability|evs|ivs|shiny|tera type|nature):', multiLine: true)
            .hasMatch(lower) ||
        lower.contains(' level: ') ||
        RegExp(r'^[a-z0-9.\- ()]+@\s*.+$', multiLine: true).hasMatch(lower)) {
      return CatchListFormat.showdown;
    }

    final firstLine = trimmed.split(RegExp(r'\r?\n')).first;
    final hasDelim = firstLine.contains(',') ||
        firstLine.contains(';') ||
        firstLine.contains('\t');
    if (hasDelim) {
      final headerLower = firstLine.toLowerCase();
      if (RegExp(r'\b(id|dex|dex_number|number|nr|#|name|pokemon|pokémon|species|form|caught|owned|shiny|alpha)\b')
          .hasMatch(headerLower)) {
        return CatchListFormat.csv;
      }
      // Also treat multi-line delimited data with 2+ columns as CSV.
      if (trimmed.split(RegExp(r'\r?\n')).length >= 2) {
        return CatchListFormat.csv;
      }
    }

    return CatchListFormat.plainList;
  }

  /// Auto-detects format and parses [input] safely without throwing.
  static CatchListParseResult parse(String input) {
    final format = detectFormat(input);
    switch (format) {
      case CatchListFormat.unknown:
        return const CatchListParseResult(
          format: CatchListFormat.unknown,
          records: [],
        );
      case CatchListFormat.homeJson:
        return CatchListParseResult(
          format: format,
          records: _parseJson(input),
        );
      case CatchListFormat.showdown:
        return CatchListParseResult(
          format: format,
          records: _parseShowdown(input),
        );
      case CatchListFormat.csv:
        return CatchListParseResult(
          format: format,
          records: _parseCsv(input),
        );
      case CatchListFormat.plainList:
        return CatchListParseResult(
          format: format,
          records: _parsePlainList(input),
        );
    }
  }

  static List<ParsedCatchRecord> _parseJson(String input) {
    try {
      final decoded = jsonDecode(input.trim());
      if (decoded is List) {
        return _parseJsonList(decoded);
      }
      if (decoded is Map) {
        final records = <ParsedCatchRecord>[];
        for (final key in const ['caught', 'captures', 'pokemon', 'entries', 'items', 'data']) {
          final val = decoded[key];
          if (val is List) {
            records.addAll(_parseJsonList(val));
            if (records.isNotEmpty) return records;
          } else if (val is Map) {
            val.forEach((k, v) {
              final caught = _parseBool(v, defaultValue: false);
              if (caught) {
                records.add(_recordFromToken(k.toString()));
              }
            });
            if (records.isNotEmpty) return records;
          }
        }
        // Fallback: Supereffective/generic map of { "0001": { "caught": true }, ... }
        decoded.forEach((k, v) {
          if (v is Map) {
            final caught = v.containsKey('caught')
                ? _parseBool(v['caught'], defaultValue: true)
                : (v.containsKey('owned')
                    ? _parseBool(v['owned'], defaultValue: true)
                    : true);
            final shiny = _parseBool(v['shiny'], defaultValue: false);
            final alpha = _parseBool(v['alpha'], defaultValue: false);
            final form = (v['form'] ?? v['variant'])?.toString();
            final dexNum = int.tryParse(k.toString().replaceAll(RegExp(r'[^0-9]'), ''));
            if (dexNum != null && dexNum > 0) {
              records.add(
                ParsedCatchRecord(
                  rawLine: k.toString(),
                  dexNumber: dexNum,
                  formHint: _normalizeFormHint(form),
                  isCaught: caught,
                  isShiny: shiny,
                  isAlpha: alpha,
                ),
              );
            }
          }
        });
        return records;
      }
    } catch (_) {
      return const [];
    }
    return const [];
  }

  static List<ParsedCatchRecord> _parseJsonList(List<dynamic> list) {
    final records = <ParsedCatchRecord>[];
    for (final item in list) {
      if (item is int || item is String) {
        records.add(_recordFromToken(item.toString()));
      } else if (item is Map) {
        final rawId = item['uniqueId'] ?? item['unique_id'] ?? item['id'] ?? item['dex'] ?? item['number'] ?? item['dex_number'];
        final rawName = item['name'] ?? item['species'] ?? item['pokemon'];
        final rawForm = item['form'] ?? item['variant'];
        final isCaught = item.containsKey('caught')
            ? _parseBool(item['caught'], defaultValue: true)
            : (item.containsKey('owned')
                ? _parseBool(item['owned'], defaultValue: true)
                : true);
        final isShiny = _parseBool(item['shiny'], defaultValue: false);
        final isAlpha = _parseBool(item['alpha'], defaultValue: false);

        String? uniqueId;
        int? dexNum;
        String? formHint = _normalizeFormHint(rawForm?.toString());

        if (rawId != null) {
          final idStr = rawId.toString().trim();
          if (idStr.contains('_')) {
            uniqueId = idStr;
            final parts = idStr.split('_');
            dexNum = int.tryParse(parts.first);
            formHint ??= _normalizeFormHint(parts.sublist(1).join('_'));
          } else {
            dexNum = int.tryParse(idStr.replaceFirst(RegExp(r'^#'), ''));
          }
        }

        final name = rawName?.toString().trim();
        if (dexNum == null && uniqueId == null && (name == null || name.isEmpty)) {
          continue;
        }
        records.add(
          ParsedCatchRecord(
            rawLine: rawId?.toString() ?? name ?? '',
            dexNumber: dexNum,
            uniqueId: uniqueId,
            name: name?.isEmpty == true ? null : name,
            formHint: formHint,
            isCaught: isCaught,
            isShiny: isShiny,
            isAlpha: isAlpha,
          ),
        );
      }
    }
    return records;
  }

  static List<ParsedCatchRecord> _parseShowdown(String input) {
    final blocks = input.split(RegExp(r'\r?\n\s*\r?\n'));
    final records = <ParsedCatchRecord>[];

    for (final block in blocks) {
      final lines = block
          .split(RegExp(r'\r?\n'))
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      if (lines.isEmpty) continue;

      final firstLine = lines.first;
      bool isShiny = false;
      for (final line in lines.skip(1)) {
        final lower = line.toLowerCase();
        if (lower.startsWith('shiny:')) {
          final val = lower.substring(6).trim();
          isShiny = _truthyTokens.contains(val);
        }
      }

      // Remove held item suffix (`@ Item`)
      String header = firstLine.split('@').first.trim();
      // Remove trailing gender markers `(M)` / `(F)`
      header = header.replaceAll(RegExp(r'\s*\((M|F)\)\s*$', caseSensitive: false), '').trim();

      // Extract species from `Nickname (Species)` if present
      final nickMatch = RegExp(r'\(([^()]+)\)\s*$').firstMatch(header);
      String speciesPart = nickMatch != null ? nickMatch.group(1)!.trim() : header;

      if (speciesPart.isEmpty) continue;

      String name = speciesPart;
      String? formHint;
      final lowerSpecies = speciesPart.toLowerCase();

      // Preserve literal Nidoran-F / Nidoran-M names
      if (lowerSpecies != 'nidoran-f' &&
          lowerSpecies != 'nidoran-m' &&
          lowerSpecies != 'ho-oh' &&
          lowerSpecies != 'porygon-z' &&
          lowerSpecies != 'jangmo-o' &&
          lowerSpecies != 'hakamo-o' &&
          lowerSpecies != 'kommo-o' &&
          speciesPart.contains('-')) {
        final parts = speciesPart.split('-');
        final suffix = parts.sublist(1).join('-').toLowerCase();
        if (_knownFormTokens.contains(suffix) || suffix.startsWith('mega')) {
          name = parts.first.trim();
          formHint = _normalizeFormHint(suffix);
        }
      }

      records.add(
        ParsedCatchRecord(
          rawLine: firstLine,
          name: name,
          formHint: formHint,
          isCaught: true,
          isShiny: isShiny,
        ),
      );
    }

    return records;
  }

  static List<ParsedCatchRecord> _parseCsv(String input) {
    final lines = input
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trimRight())
        .where((l) => l.trim().isNotEmpty)
        .toList();
    if (lines.isEmpty) return const [];

    final firstLine = lines.first;
    final delimiter = _detectDelimiter(firstLine);
    final headerCells = _splitCsvLine(firstLine, delimiter)
        .map((c) => c.trim().toLowerCase())
        .toList();

    int idCol = -1;
    int nameCol = -1;
    int formCol = -1;
    int caughtCol = -1;
    int shinyCol = -1;
    int alphaCol = -1;

    for (int i = 0; i < headerCells.length; i++) {
      final h = headerCells[i];
      if (idCol == -1 && const {'id', 'dex', 'dex_number', 'number', 'nr', '#', 'national_dex', 'unique_id', 'uniqueid'}.contains(h)) {
        idCol = i;
      } else if (nameCol == -1 && const {'name', 'pokemon', 'pokémon', 'species'}.contains(h)) {
        nameCol = i;
      } else if (formCol == -1 && const {'form', 'variant', 'form_name'}.contains(h)) {
        formCol = i;
      } else if (caughtCol == -1 && const {'caught', 'owned', 'status', 'gefangen', 'obtained'}.contains(h)) {
        caughtCol = i;
      } else if (shinyCol == -1 && const {'shiny', 'is_shiny'}.contains(h)) {
        shinyCol = i;
      } else if (alphaCol == -1 && const {'alpha', 'is_alpha'}.contains(h)) {
        alphaCol = i;
      }
    }

    final hasHeader = idCol != -1 ||
        nameCol != -1 ||
        formCol != -1 ||
        caughtCol != -1 ||
        shinyCol != -1 ||
        alphaCol != -1;

    final dataLines = hasHeader ? lines.skip(1) : lines;
    final records = <ParsedCatchRecord>[];

    for (final line in dataLines) {
      final cells = _splitCsvLine(line, delimiter);
      if (cells.isEmpty) continue;

      if (!hasHeader) {
        records.add(_recordFromToken(cells.first.trim()));
        continue;
      }

      String? rawId = idCol >= 0 && idCol < cells.length ? cells[idCol].trim() : null;
      String? name = nameCol >= 0 && nameCol < cells.length ? cells[nameCol].trim() : null;
      String? form = formCol >= 0 && formCol < cells.length ? cells[formCol].trim() : null;
      final isCaught = caughtCol >= 0 && caughtCol < cells.length
          ? _parseBool(cells[caughtCol], defaultValue: false)
          : true;
      final isShiny = shinyCol >= 0 && shinyCol < cells.length
          ? _parseBool(cells[shinyCol], defaultValue: false)
          : false;
      final isAlpha = alphaCol >= 0 && alphaCol < cells.length
          ? _parseBool(cells[alphaCol], defaultValue: false)
          : false;

      int? dexNum;
      String? uniqueId;
      if (rawId != null && rawId.isNotEmpty) {
        if (rawId.contains('_')) {
          uniqueId = rawId;
          final parts = rawId.split('_');
          dexNum = int.tryParse(parts.first);
          form = form?.isNotEmpty == true ? form : parts.sublist(1).join('_');
        } else {
          dexNum = int.tryParse(rawId.replaceFirst(RegExp(r'^#'), ''));
        }
      }

      if (dexNum == null && uniqueId == null && (name == null || name.isEmpty)) {
        continue;
      }

      records.add(
        ParsedCatchRecord(
          rawLine: line,
          dexNumber: dexNum,
          uniqueId: uniqueId,
          name: name?.isEmpty == true ? null : name,
          formHint: _normalizeFormHint(form),
          isCaught: isCaught,
          isShiny: isShiny,
          isAlpha: isAlpha,
        ),
      );
    }

    return records;
  }

  static List<ParsedCatchRecord> _parsePlainList(String input) {
    final lines = input
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    return lines.map(_recordFromToken).toList();
  }

  static ParsedCatchRecord _recordFromToken(String token) {
    final clean = token.trim();
    if (clean.contains('_')) {
      final parts = clean.split('_');
      final dexNum = int.tryParse(parts.first.replaceFirst(RegExp(r'^#'), ''));
      if (dexNum != null) {
        return ParsedCatchRecord(
          rawLine: clean,
          dexNumber: dexNum,
          uniqueId: clean.replaceFirst(RegExp(r'^#'), ''),
          formHint: _normalizeFormHint(parts.sublist(1).join('_')),
          isCaught: true,
        );
      }
    }

    final numOnly = int.tryParse(clean.replaceFirst(RegExp(r'^#'), ''));
    if (numOnly != null && numOnly > 0) {
      return ParsedCatchRecord(
        rawLine: clean,
        dexNumber: numOnly,
        isCaught: true,
      );
    }

    // Handle `Vulpix-Alola` in plain lists too
    final lower = clean.toLowerCase();
    if (clean.contains('-') &&
        lower != 'nidoran-f' &&
        lower != 'nidoran-m' &&
        lower != 'ho-oh' &&
        lower != 'porygon-z') {
      final parts = clean.split('-');
      final suffix = parts.sublist(1).join('-').toLowerCase();
      if (_knownFormTokens.contains(suffix) || suffix.startsWith('mega')) {
        return ParsedCatchRecord(
          rawLine: clean,
          name: parts.first.trim(),
          formHint: _normalizeFormHint(suffix),
          isCaught: true,
        );
      }
    }

    return ParsedCatchRecord(
      rawLine: clean,
      name: clean,
      isCaught: true,
    );
  }

  static String _detectDelimiter(String headerLine) {
    final commas = ','.allMatches(headerLine).length;
    final semis = ';'.allMatches(headerLine).length;
    final tabs = '\t'.allMatches(headerLine).length;
    if (tabs >= semis && tabs >= commas && tabs > 0) return '\t';
    if (semis >= commas && semis > 0) return ';';
    return ',';
  }

  static List<String> _splitCsvLine(String line, String delimiter) {
    final result = <String>[];
    final buf = StringBuffer();
    bool inQuotes = false;

    for (int i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == delimiter && !inQuotes) {
        result.add(buf.toString());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    result.add(buf.toString());
    return result;
  }

  static bool _parseBool(dynamic value, {required bool defaultValue}) {
    if (value == null) return defaultValue;
    if (value is bool) return value;
    if (value is num) return value != 0;
    final lower = value.toString().trim().toLowerCase();
    if (_truthyTokens.contains(lower)) return true;
    if (_falsyTokens.contains(lower)) return false;
    return defaultValue;
  }

  static String? _normalizeFormHint(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim().toLowerCase();
    if (clean.isEmpty || clean == 'normal' || clean == 'standard' || clean == 'default') {
      return null;
    }
    if (clean == 'alolan') return 'alola';
    if (clean == 'galarian') return 'galar';
    if (clean == 'hisuian') return 'hisui';
    if (clean == 'paldean') return 'paldea';
    if (clean == 'gigantamax') return 'gmax';
    if (clean == 'f') return 'female';
    if (clean == 'm') return 'male';
    return clean;
  }
}
