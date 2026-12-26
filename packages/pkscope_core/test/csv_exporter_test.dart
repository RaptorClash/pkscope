import 'package:pkscope_core/pkscope_core.dart';
import 'package:test/test.dart';

UserDex _makeDex({
  required String id,
  required String title,
  required String region,
  List<String> caughtIds = const [],
  List<String> shinyIds = const [],
}) {
  return UserDex(
    id: id,
    title: title,
    region: region,
    includeGenders: false,
    includeRegional: false,
    includeMega: false,
    includeGMax: false,
    includeOther: false,
    isShinyDex: false,
    caughtIds: caughtIds,
    shinyIds: shinyIds,
  );
}

void main() {
  group('CsvExporter.sanitizeCell', () {
    test('returns empty, normal, unicode, and whitespace-only strings unchanged', () {
      expect(CsvExporter.sanitizeCell(''), '');
      expect(CsvExporter.sanitizeCell('Kanto Living Dex'), 'Kanto Living Dex');
      expect(CsvExporter.sanitizeCell('normal-dex'), 'normal-dex');
      expect(CsvExporter.sanitizeCell('Pokémon ★'), 'Pokémon ★');
      expect(CsvExporter.sanitizeCell('   '), '   ');
    });

    test('prefixes leading spreadsheet formula and control triggers with apostrophe', () {
      expect(CsvExporter.sanitizeCell("=CMD|' /C calc'!A0"), "'=CMD|' /C calc'!A0");
      expect(CsvExporter.sanitizeCell('+1+1'), "'+1+1");
      expect(CsvExporter.sanitizeCell('-2+3'), "'-2+3");
      expect(CsvExporter.sanitizeCell('@SUM(1+1)'), "'@SUM(1+1)");
      expect(CsvExporter.sanitizeCell('\t=1+1'), "'\t=1+1");
      expect(CsvExporter.sanitizeCell('\r=1+1'), "'\r=1+1");
    });

    test('prefixes leading whitespace followed by formula characters', () {
      expect(CsvExporter.sanitizeCell('  =1+1'), "'  =1+1");
      expect(CsvExporter.sanitizeCell(' -SUM(A1)'), "' -SUM(A1)");
      expect(CsvExporter.sanitizeCell('   +2'), "'   +2");
      expect(CsvExporter.sanitizeCell('  @foo'), "'  @foo");
    });
  });

  group('CsvExporter.formatCell', () {
    test('quotes only when alwaysQuote is true or RFC-4180 special chars are present', () {
      expect(CsvExporter.formatCell('kanto'), 'kanto');
      expect(CsvExporter.formatCell('DualCsvDex', alwaysQuote: true), '"DualCsvDex"');
      expect(CsvExporter.formatCell('a,b'), '"a,b"');
      expect(CsvExporter.formatCell('a"b'), '"a""b"');
      expect(CsvExporter.formatCell('line1\nline2'), '"line1\nline2"');
      expect(CsvExporter.formatCell('line1\rline2'), '"line1\rline2"');
    });

    test('combines formula sanitization with RFC-4180 quoting and escaping', () {
      expect(
        CsvExporter.formatCell('=HYPERLINK("http://evil","click")'),
        '"\'=HYPERLINK(""http://evil"",""click"")"',
      );
      expect(CsvExporter.formatCell('+a,b'), '"\'+a,b"');
      expect(CsvExporter.formatCell('line1\n=1+1'), '"line1\n=1+1"');
      expect(CsvExporter.formatCell('\r=1+1'), '"\'\r=1+1"');
    });
  });

  group('CsvExporter.buildDexSummaryCsv', () {
    test('preserves backwards-compatible header and normal row formatting', () {
      final csv = CsvExporter.buildDexSummaryCsv(
        dexes: [
          _makeDex(
            id: 'dex_dual_csv',
            title: 'DualCsvDex',
            region: 'kanto',
            caughtIds: ['1_normal', '1'],
          ),
        ],
      );

      expect(
        csv,
        'dex_id,title,region,caught_count,shiny_count\n'
        'dex_dual_csv,"DualCsvDex",kanto,1,0\n',
      );
    });

    test('sanitizes and quotes formula-injection payloads in id, title, and region', () {
      final csv = CsvExporter.buildDexSummaryCsv(
        dexes: [
          _makeDex(
            id: '=bad',
            title: '=1+"x"',
            region: '+kanto,1',
            caughtIds: ['1'],
            shinyIds: ['1'],
          ),
          _makeDex(
            id: 'dex_ws',
            title: '  -SUM(A1)',
            region: '\tjohto',
          ),
        ],
      );

      expect(
        csv,
        'dex_id,title,region,caught_count,shiny_count\n'
        '\'=bad,"\'=1+""x""","\'+kanto,1",1,1\n'
        'dex_ws,"\'  -SUM(A1)",\'\tjohto,0,0\n',
      );
    });

    test('uses caughtCountResolver override when provided', () {
      final csv = CsvExporter.buildDexSummaryCsv(
        dexes: [
          _makeDex(
            id: 'dex_override',
            title: 'Override',
            region: 'sinnoh',
            caughtIds: ['1'],
          ),
        ],
        caughtCountResolver: (_) => 42,
      );

      expect(csv, contains('dex_override,"Override",sinnoh,42,0\n'));
    });
  });
}
