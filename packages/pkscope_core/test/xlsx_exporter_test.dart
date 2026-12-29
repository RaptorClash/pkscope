import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:pkscope_core/pkscope_core.dart';
import 'package:test/test.dart';

/// Minimal ZIP parser for verifying Pure-Dart OOXML (.xlsx) output without
/// external dependencies. Validates local headers, central directory, EOCD,
/// CRC32 checksums, and decompresses DEFLATE (method 8) / STORE (method 0).
Map<String, String> _readZipEntriesAsUtf8(Uint8List bytes) {
  final bd = ByteData.sublistView(bytes);
  expect(bytes.length, greaterThanOrEqualTo(22));
  expect(bytes[0], 0x50); // 'P'
  expect(bytes[1], 0x4B); // 'K'
  expect(bytes[2], 0x03);
  expect(bytes[3], 0x04);

  // Locate EOCD (PK\x05\x06) near end of buffer
  var eocdOffset = -1;
  for (var i = bytes.length - 22; i >= 0 && i >= bytes.length - 65557; i--) {
    if (bytes[i] == 0x50 &&
        bytes[i + 1] == 0x4B &&
        bytes[i + 2] == 0x05 &&
        bytes[i + 3] == 0x06) {
      eocdOffset = i;
      break;
    }
  }
  expect(eocdOffset, greaterThan(0), reason: 'Missing ZIP EOCD signature');

  final totalEntries = bd.getUint16(eocdOffset + 10, Endian.little);
  final cdOffset = bd.getUint32(eocdOffset + 16, Endian.little);

  final entries = <String, String>{};
  var cursor = cdOffset;
  for (var idx = 0; idx < totalEntries; idx++) {
    expect(bd.getUint32(cursor, Endian.little), 0x02014B50);
    final method = bd.getUint16(cursor + 10, Endian.little);
    final expectedCrc = bd.getUint32(cursor + 16, Endian.little);
    final compSize = bd.getUint32(cursor + 20, Endian.little);
    final nameLen = bd.getUint16(cursor + 28, Endian.little);
    final extraLen = bd.getUint16(cursor + 30, Endian.little);
    final commentLen = bd.getUint16(cursor + 32, Endian.little);
    final localOffset = bd.getUint32(cursor + 42, Endian.little);
    final name = utf8.decode(
      bytes.sublist(cursor + 46, cursor + 46 + nameLen),
    );
    cursor += 46 + nameLen + extraLen + commentLen;

    // Read from local header
    expect(bd.getUint32(localOffset, Endian.little), 0x04034B50);
    final localNameLen = bd.getUint16(localOffset + 26, Endian.little);
    final localExtraLen = bd.getUint16(localOffset + 28, Endian.little);
    final dataStart = localOffset + 30 + localNameLen + localExtraLen;
    final payload = bytes.sublist(dataStart, dataStart + compSize);

    final List<int> rawBytes;
    if (method == 0) {
      rawBytes = payload;
    } else if (method == 8) {
      rawBytes = ZLibDecoder(raw: true).convert(payload);
    } else {
      fail('Unsupported compression method: $method');
    }

    expect(_crc32(rawBytes), expectedCrc, reason: 'CRC32 mismatch for $name');
    entries[name] = utf8.decode(rawBytes);
  }
  return entries;
}

int _crc32(List<int> data) {
  var crc = 0xFFFFFFFF;
  for (final byte in data) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      final mask = -(crc & 1);
      crc = (crc >>> 1) ^ (0xEDB88320 & mask);
    }
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

void main() {
  group('XlsxExporter', () {
    test('builds valid OOXML ZIP with required files and 3 worksheets', () {
      final dexes = [
        UserDex(
          id: 'dex_1',
          title: 'Kanto Living Dex',
          region: 'kanto_regional',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          caughtIds: ['1', '25'],
          shinyIds: ['25'],
          alphaIds: ['1'],
        ),
      ];
      final hunts = [
        ShinyHunt(
          id: 'hunt_1',
          title: 'Pikachu Hunt',
          pokemonId: 25,
          pokemonName: 'Pikachu',
          game: 'FireRed',
          generation: 3.0,
          method: 'Random Encounter',
          baseOdds: 8192.0,
          currentEncounters: 342,
          status: 'active',
          phase: 2,
          phaseHistory: [
            ShinyPhaseEntry(
              phaseNumber: 1,
              encounters: 120,
              caughtPokemonId: 19,
              caughtPokemonName: 'Rattata',
              completedAt: DateTime.utc(2026, 1, 2),
            ),
          ],
          createdAt: DateTime.utc(2026, 1, 1),
          updatedAt: DateTime.utc(2026, 1, 2),
        ),
      ];

      final bytes = XlsxExporter.buildBackupWorkbook(dexes: dexes, hunts: hunts);
      final entries = _readZipEntriesAsUtf8(bytes);

      expect(
        entries.keys,
        containsAll([
          '[Content_Types].xml',
          '_rels/.rels',
          'xl/workbook.xml',
          'xl/_rels/workbook.xml.rels',
          'xl/styles.xml',
          'xl/worksheets/sheet1.xml',
          'xl/worksheets/sheet2.xml',
          'xl/worksheets/sheet3.xml',
        ]),
      );

      final workbookXml = entries['xl/workbook.xml']!;
      expect(workbookXml, contains('Dexes'));
      expect(workbookXml, contains('Caught Entries'));
      expect(workbookXml, contains('Shiny Hunts'));

      final sheet1 = entries['xl/worksheets/sheet1.xml']!;
      for (final col in [
        'dex_id',
        'title',
        'region',
        'mode',
        'caught_count',
        'shiny_count',
        'alpha_count',
      ]) {
        expect(sheet1, contains(col));
      }
      expect(sheet1, contains('dex_1'));
      expect(sheet1, contains('Kanto Living Dex'));

      final sheet2 = entries['xl/worksheets/sheet2.xml']!;
      for (final col in [
        'dex_id',
        'dex_title',
        'pokemon_id',
        'caught',
        'shiny',
        'alpha',
      ]) {
        expect(sheet2, contains(col));
      }
      expect(sheet2, contains('25'));

      final sheet3 = entries['xl/worksheets/sheet3.xml']!;
      for (final col in [
        'hunt_id',
        'pokemon_id',
        'pokemon_name',
        'method',
        'encounters',
        'status',
        'phases_count',
        'created_at',
      ]) {
        expect(sheet3, contains(col));
      }
      expect(sheet3, contains('hunt_1'));
      expect(sheet3, contains('Pikachu'));
      expect(sheet3, contains('Random Encounter'));
    });

    test('escapes XML special chars, strips illegal control chars, and preserves Unicode/Emoji', () {
      final dexes = [
        UserDex(
          id: 'dex_xml',
          title: 'Ash & Pikachu <100%> "Best" \'Run\' 🔥 ピカチュウ\x00\x0B',
          region: 'national',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: true,
          caughtIds: ['25'],
          shinyIds: ['25'],
        ),
      ];

      final bytes = XlsxExporter.buildBackupWorkbook(dexes: dexes, hunts: const []);
      final entries = _readZipEntriesAsUtf8(bytes);
      final sheet1 = entries['xl/worksheets/sheet1.xml']!;
      expect(sheet1, contains('&amp;'));
      expect(sheet1, contains('&lt;100%&gt;'));
      expect(sheet1, contains('&quot;Best&quot;'));
      expect(sheet1, contains('&apos;Run&apos;'));
      expect(sheet1, contains('🔥 ピカチュウ'));
      expect(sheet1, isNot(contains('\x00')));
      expect(sheet1, isNot(contains('\x0B')));
    });

    test('handles empty database and large 1,025-entry dataset cleanly', () {
      final emptyBytes = XlsxExporter.buildBackupWorkbook(
        dexes: const [],
        hunts: const [],
      );
      final emptyEntries = _readZipEntriesAsUtf8(emptyBytes);
      expect(emptyEntries['xl/worksheets/sheet1.xml'], contains('dex_id'));
      expect(emptyEntries['xl/worksheets/sheet2.xml'], contains('pokemon_id'));
      expect(emptyEntries['xl/worksheets/sheet3.xml'], contains('hunt_id'));

      final largeCaught = [for (var i = 1; i <= 1025; i++) '$i'];
      final bigDex = UserDex(
        id: 'dex_nat',
        title: 'National 1025',
        region: 'national',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: largeCaught,
      );
      final bigBytes = XlsxExporter.buildBackupWorkbook(
        dexes: [bigDex],
        hunts: const [],
      );
      final bigEntries = _readZipEntriesAsUtf8(bigBytes);
      expect(bigEntries['xl/worksheets/sheet2.xml'], contains('1025'));
    });

    test('deduplicates dual caughtIds by default and respects caughtCountResolver', () {
      final dex = UserDex(
        id: 'dex_dual',
        title: 'Dual IDs Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: ['1_normal', '1', '4_normal', '4'],
        shinyIds: ['1_normal'],
      );

      final defaultBytes = XlsxExporter.buildBackupWorkbook(
        dexes: [dex],
        hunts: const [],
      );
      final defaultEntries = _readZipEntriesAsUtf8(defaultBytes);
      final defaultSheet1 = defaultEntries['xl/worksheets/sheet1.xml']!;
      expect(defaultSheet1, contains('<c r="E2" t="n"><v>2</v></c>'));

      final resolvedBytes = XlsxExporter.buildBackupWorkbook(
        dexes: [dex],
        hunts: const [],
        caughtCountResolver: (_) => 42,
      );
      final resolvedEntries = _readZipEntriesAsUtf8(resolvedBytes);
      final resolvedSheet1 = resolvedEntries['xl/worksheets/sheet1.xml']!;
      expect(resolvedSheet1, contains('<c r="E2" t="n"><v>42</v></c>'));
    });

    test('keeps 6 columns by default and adds 4 metadata columns when includeMetadata is true', () {
      final dex = UserDex(
        id: 'dex_meta',
        title: 'Collector Dex',
        region: 'national',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: ['25'],
        entryMetadata: {
          '25': PokemonEntryMetadata(
            ball: 'moon_ball',
            caughtDate: '2026-08-14',
            originGame: 'emerald',
            notes: '6IV & <Ribbon> "Master"',
          ),
          '151': PokemonEntryMetadata(
            originGame: 'pokemon_bank',
            notes: 'Pending',
          ),
        },
      );

      final defaultBytes = XlsxExporter.buildBackupWorkbook(
        dexes: [dex],
        hunts: const [],
      );
      final defaultSheet2 = _readZipEntriesAsUtf8(defaultBytes)['xl/worksheets/sheet2.xml']!;
      expect(defaultSheet2, isNot(contains('caught_date')));
      expect(defaultSheet2, isNot(contains('origin_game')));
      expect(defaultSheet2, isNot(contains('moon_ball')));
      expect(defaultSheet2, isNot(contains('pokemon_bank')));

      final metaBytes = XlsxExporter.buildBackupWorkbook(
        dexes: [dex],
        hunts: const [],
        includeMetadata: true,
      );
      final metaSheet2 = _readZipEntriesAsUtf8(metaBytes)['xl/worksheets/sheet2.xml']!;
      for (final col in ['ball', 'caught_date', 'origin_game', 'notes']) {
        expect(metaSheet2, contains(col));
      }
      expect(metaSheet2, contains('moon_ball'));
      expect(metaSheet2, contains('2026-08-14'));
      expect(metaSheet2, contains('emerald'));
      expect(metaSheet2, contains('6IV &amp; &lt;Ribbon&gt; &quot;Master&quot;'));
      // Metadata-only entry (not in caughtIds) must also be exported
      expect(metaSheet2, contains('151'));
      expect(metaSheet2, contains('pokemon_bank'));
      expect(metaSheet2, contains('Pending'));
    });
  });

  group('Canonical Pure-Dart Dex Counting Helpers', () {
    test('normalizeCanonicalPokemonId normalizes base forms and preserves secondary/gender/special IDs', () {
      expect(normalizeCanonicalPokemonId('1_normal'), equals('1'));
      expect(normalizeCanonicalPokemonId('shiny:1_normal__123_0'), equals('1'));
      expect(normalizeCanonicalPokemonId('487_altered'), equals('487'));
      expect(normalizeCanonicalPokemonId('25_alola'), equals('25_alola'));
      expect(normalizeCanonicalPokemonId('25_m'), equals('25_m'));
      expect(normalizeCanonicalPokemonId('25_f'), equals('25_f'));
      expect(normalizeCanonicalPokemonId('move_10'), equals('move_10'));
      expect(normalizeCanonicalPokemonId('ability_5'), equals('ability_5'));
    });

    test('isCanonicalEntryIgnored matches legacy base IDs without ignoring secondary forms', () {
      final dex = UserDex(
        id: 'dex_ign',
        title: 'Ignored',
        region: 'kanto',
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        ignoredIds: ['25'],
      );

      expect(isCanonicalEntryIgnored(dex, '25_normal'), isTrue);
      expect(isCanonicalEntryIgnored(dex, '25'), isTrue);
      expect(isCanonicalEntryIgnored(dex, '25_alola'), isFalse);
      expect(isCanonicalEntryIgnored(dex, '25_f'), isFalse);
    });

    test('countUniqueDexCaught deduplicates dual IDs, handles moves/abilities, and counts customBoxes', () {
      final standardDex = UserDex(
        id: 'std',
        title: 'Std',
        region: 'kanto',
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: ['1_normal', '1', '487_altered', '487', '25_alola', '25_f'],
      );
      expect(countUniqueDexCaught(standardDex), equals(4));

      final movesDex = UserDex(
        id: 'moves',
        title: 'Moves',
        region: 'moves_dex',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: ['move_1', 'move_1', 'move_2', '1_normal'],
        ignoredIds: ['move_2'],
      );
      expect(countUniqueDexCaught(movesDex), equals(1));

      final abilitiesDex = UserDex(
        id: 'abilities',
        title: 'Abilities',
        region: 'abilities_dex',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: ['ability_1', 'ability_2', 'move_1'],
        ignoredIds: ['ability_2'],
      );
      expect(countUniqueDexCaught(abilitiesDex), equals(1));

      final boxDex = UserDex(
        id: 'box',
        title: 'Box',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: ['1_normal__a', '1_normal__b', '4_normal'],
        ignoredIds: ['4_normal'],
        customBoxes: [
          CustomBoxState(
            title: 'Box 1',
            pokemonIds: ['1_normal__a', '1_normal__b', 'placeholder__1', '4_normal__a', '25_normal__a', ''],
          ),
        ],
      );
      expect(countUniqueDexCaught(boxDex), equals(2));
    });
  });
}
