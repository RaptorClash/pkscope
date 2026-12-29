import 'dart:convert';
import 'dart:typed_data';

import 'package:universal_io/io.dart';

import '../models/pokemon_unique_id.dart';
import '../models/shiny_hunt.dart';
import '../models/user_dex.dart';

/// Zero-dependency Pure-Dart OOXML (.xlsx) workbook generator.
///
/// Builds a standard ZIP archive containing `[Content_Types].xml`, `_rels/.rels`,
/// `xl/workbook.xml`, `xl/_rels/workbook.xml.rels`, `xl/styles.xml`, and three
/// worksheets (`Dexes`, `Caught Entries`, `Shiny Hunts`).
class XlsxExporter {
  const XlsxExporter._();

  static final List<int> _crcTable = _buildCrc32Table();

  /// Generates a valid `.xlsx` workbook as raw bytes for the given [dexes] and [hunts].
  ///
  /// When [caughtCountResolver] is provided, it overrides the default
  /// pure-Dart [countUniqueDexCaught] calculation for each Dex's `caught_count`.
  static Uint8List buildBackupWorkbook({
    required List<UserDex> dexes,
    required List<ShinyHunt> hunts,
    int Function(UserDex dex)? caughtCountResolver,
    bool includeMetadata = false,
  }) {
    final dexRows = <List<Object?>>[
      const [
        'dex_id',
        'title',
        'region',
        'mode',
        'caught_count',
        'shiny_count',
        'alpha_count',
      ],
      for (final d in dexes)
        [
          d.id,
          d.title,
          d.region,
          d.isShinyDex ? 'shiny' : 'standard',
          caughtCountResolver?.call(d) ?? countUniqueDexCaught(d),
          d.shinyIds.length,
          d.alphaIds.length,
        ],
    ];

    final entryRows = <List<Object?>>[
      [
        'dex_id',
        'dex_title',
        'pokemon_id',
        'caught',
        'shiny',
        'alpha',
        if (includeMetadata) ...const ['ball', 'caught_date', 'origin_game', 'notes'],
      ],
    ];
    for (final d in dexes) {
      final caughtSet = d.caughtIds.toSet();
      final shinySet = d.shinyIds.toSet();
      final alphaSet = d.alphaIds.toSet();
      final allIds = <String>{
        ...caughtSet,
        ...shinySet,
        ...alphaSet,
        if (includeMetadata) ...d.entryMetadata.keys,
      }.toList()
        ..sort();
      for (final uid in allIds) {
        final meta = includeMetadata ? d.entryMetadata[uid] : null;
        entryRows.add([
          d.id,
          d.title,
          uid,
          caughtSet.contains(uid) ? 1 : 0,
          shinySet.contains(uid) ? 1 : 0,
          alphaSet.contains(uid) ? 1 : 0,
          if (includeMetadata) ...[
            meta?.ball ?? '',
            meta?.caughtDate ?? '',
            meta?.originGame ?? '',
            meta?.notes ?? '',
          ],
        ]);
      }
    }

    final huntRows = <List<Object?>>[
      const [
        'hunt_id',
        'pokemon_id',
        'pokemon_name',
        'method',
        'encounters',
        'status',
        'phases_count',
        'created_at',
      ],
      for (final h in hunts)
        [
          h.id,
          h.pokemonId,
          h.pokemonName,
          h.method,
          h.totalEncounters,
          h.status,
          h.phaseHistory.length,
          h.createdAt.toUtc().toIso8601String(),
        ],
    ];

    final files = <String, List<int>>{
      '[Content_Types].xml': utf8.encode(_contentTypesXml),
      '_rels/.rels': utf8.encode(_rootRelsXml),
      'xl/workbook.xml': utf8.encode(_workbookXml),
      'xl/_rels/workbook.xml.rels': utf8.encode(_workbookRelsXml),
      'xl/styles.xml': utf8.encode(_stylesXml),
      'xl/worksheets/sheet1.xml': utf8.encode(_buildWorksheetXml(dexRows)),
      'xl/worksheets/sheet2.xml': utf8.encode(_buildWorksheetXml(entryRows)),
      'xl/worksheets/sheet3.xml': utf8.encode(_buildWorksheetXml(huntRows)),
    };

    return _buildZip(files);
  }

  static String _buildWorksheetXml(List<List<Object?>> rows) {
    final buf = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write(
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
      )
      ..write('<sheetData>');

    for (var r = 0; r < rows.length; r++) {
      final rowNum = r + 1;
      final isHeader = r == 0;
      buf.write('<row r="$rowNum">');
      final row = rows[r];
      for (var c = 0; c < row.length; c++) {
        final ref = '${_columnLetters(c)}$rowNum';
        final styleAttr = isHeader ? ' s="1"' : '';
        final val = row[c];
        if (val is num) {
          buf.write('<c r="$ref"$styleAttr t="n"><v>$val</v></c>');
        } else {
          final safe = _escapeXml(_stripInvalidXmlChars('${val ?? ''}'));
          buf.write(
            '<c r="$ref"$styleAttr t="inlineStr"><is><t xml:space="preserve">$safe</t></is></c>',
          );
        }
      }
      buf.write('</row>');
    }

    buf.write('</sheetData></worksheet>');
    return buf.toString();
  }

  static String _columnLetters(int zeroBasedIndex) {
    var n = zeroBasedIndex + 1;
    final chars = <int>[];
    while (n > 0) {
      final rem = (n - 1) % 26;
      chars.add(65 + rem);
      n = (n - 1) ~/ 26;
    }
    return String.fromCharCodes(chars.reversed);
  }

  static String _stripInvalidXmlChars(String input) {
    final codes = <int>[];
    for (final rune in input.runes) {
      final valid =
          rune == 0x09 ||
          rune == 0x0A ||
          rune == 0x0D ||
          (rune >= 0x20 && rune <= 0xD7FF) ||
          (rune >= 0xE000 && rune <= 0xFFFD) ||
          (rune >= 0x10000 && rune <= 0x10FFFF);
      if (valid) codes.add(rune);
    }
    return String.fromCharCodes(codes);
  }

  static String _escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static Uint8List _buildZip(Map<String, List<int>> files) {
    final out = BytesBuilder(copy: false);
    final centralDir = BytesBuilder(copy: false);
    var entryCount = 0;

    for (final entry in files.entries) {
      final nameBytes = utf8.encode(entry.key);
      final rawBytes = entry.value;
      final crc = _crc32(rawBytes);

      var method = 8; // DEFLATE
      List<int> payload;
      try {
        payload = ZLibEncoder(raw: true).convert(rawBytes);
      } catch (_) {
        method = 0; // STORE fallback
        payload = rawBytes;
      }

      final localOffset = out.length;

      // Local file header (30 bytes + filename)
      final lh = ByteData(30);
      lh.setUint32(0, 0x04034B50, Endian.little);
      lh.setUint16(4, 20, Endian.little); // version needed: 2.0
      lh.setUint16(6, 0x0800, Endian.little); // UTF-8 filename flag
      lh.setUint16(8, method, Endian.little);
      lh.setUint16(10, 0, Endian.little);
      lh.setUint16(12, 0x5421, Endian.little);
      lh.setUint32(14, crc, Endian.little);
      lh.setUint32(18, payload.length, Endian.little);
      lh.setUint32(22, rawBytes.length, Endian.little);
      lh.setUint16(26, nameBytes.length, Endian.little);
      lh.setUint16(28, 0, Endian.little);

      out.add(lh.buffer.asUint8List());
      out.add(nameBytes);
      out.add(payload);

      // Central directory file header (46 bytes + filename)
      final cd = ByteData(46);
      cd.setUint32(0, 0x02014B50, Endian.little);
      cd.setUint16(4, 20, Endian.little);
      cd.setUint16(6, 20, Endian.little);
      cd.setUint16(8, 0x0800, Endian.little);
      cd.setUint16(10, method, Endian.little);
      cd.setUint16(12, 0, Endian.little);
      cd.setUint16(14, 0x5421, Endian.little);
      cd.setUint32(16, crc, Endian.little);
      cd.setUint32(20, payload.length, Endian.little);
      cd.setUint32(24, rawBytes.length, Endian.little);
      cd.setUint16(28, nameBytes.length, Endian.little);
      cd.setUint16(30, 0, Endian.little);
      cd.setUint16(32, 0, Endian.little);
      cd.setUint16(34, 0, Endian.little);
      cd.setUint16(36, 0, Endian.little);
      cd.setUint32(38, 0, Endian.little);
      cd.setUint32(42, localOffset, Endian.little);

      centralDir.add(cd.buffer.asUint8List());
      centralDir.add(nameBytes);
      entryCount++;
    }

    final cdBytes = centralDir.takeBytes();
    final cdOffset = out.length;
    out.add(cdBytes);

    // End of central directory record (22 bytes)
    final eocd = ByteData(22);
    eocd.setUint32(0, 0x06054B50, Endian.little);
    eocd.setUint16(4, 0, Endian.little);
    eocd.setUint16(6, 0, Endian.little);
    eocd.setUint16(8, entryCount, Endian.little);
    eocd.setUint16(10, entryCount, Endian.little);
    eocd.setUint32(12, cdBytes.length, Endian.little);
    eocd.setUint32(16, cdOffset, Endian.little);
    eocd.setUint16(20, 0, Endian.little);
    out.add(eocd.buffer.asUint8List());

    return out.takeBytes();
  }

  static List<int> _buildCrc32Table() {
    final table = List<int>.filled(256, 0);
    for (var i = 0; i < 256; i++) {
      var c = i;
      for (var k = 0; k < 8; k++) {
        c = ((c & 1) != 0) ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
      }
      table[i] = c & 0xFFFFFFFF;
    }
    return table;
  }

  static int _crc32(List<int> data) {
    var crc = 0xFFFFFFFF;
    for (final byte in data) {
      crc = _crcTable[(crc ^ byte) & 0xFF] ^ (crc >>> 8);
    }
    return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }

  static const String _contentTypesXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
      '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
      '<Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
      '<Override PartName="/xl/worksheets/sheet3.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
      '</Types>';

  static const String _rootRelsXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '</Relationships>';

  static const String _workbookXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<sheets>'
      '<sheet name="Dexes" sheetId="1" r:id="rId1"/>'
      '<sheet name="Caught Entries" sheetId="2" r:id="rId2"/>'
      '<sheet name="Shiny Hunts" sheetId="3" r:id="rId3"/>'
      '</sheets>'
      '</workbook>';

  static const String _workbookRelsXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>'
      '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet3.xml"/>'
      '<Relationship Id="rId4" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '</Relationships>';

  static const String _stylesXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<fonts count="2">'
      '<font><sz val="11"/><name val="Calibri"/></font>'
      '<font><b/><sz val="11"/><name val="Calibri"/></font>'
      '</fonts>'
      '<fills count="2">'
      '<fill><patternFill patternType="none"/></fill>'
      '<fill><patternFill patternType="gray125"/></fill>'
      '</fills>'
      '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="2">'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
      '</cellXfs>'
      '</styleSheet>';
}
