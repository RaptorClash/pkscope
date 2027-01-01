import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/scanner_core/engine/location_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/engine/location_fuzzy_matcher_worker.dart';

void main() {
  group('LocationFuzzyMatcher', () {
    late LocationFuzzyMatcher matcher;

    setUp(() {
      matcher = LocationFuzzyMatcher.fromLanguageMap({
        'Route 1': {
          'en': 'Route 1',
          'de': 'Route 1',
          'fr': 'Route 1',
          'es': 'Ruta 1',
          'es-419': 'Ruta 1',
          'it': 'Percorso 1',
          'ja': '1ばんどうろ',
          'ko': '1번도로',
          'zh-Hans': '1号道路',
          'zh-Hant': '1號道路',
        },
        'Unova Route 1': {
          'en': 'Unova Route 1',
          'de': 'Route 1',
          'fr': 'Route 1',
          'es': 'Ruta 1',
          'es-419': 'Ruta 1',
          'it': 'Percorso 1',
          'ja': '1ばんどうろ',
          'ko': '1번도로',
          'zh-Hans': '1号道路',
          'zh-Hant': '1號道路',
        },
        'Route 2': {
          'en': 'Route 2',
          'de': 'Route 2',
          'fr': 'Route 2',
          'es': 'Ruta 2',
          'es-419': 'Ruta 2',
          'it': 'Percorso 2',
          'ja': '2ばんどうろ',
          'ko': '2번도로',
          'zh-Hans': '2号道路',
          'zh-Hant': '2號道路',
        },
        'Route 10': {
          'en': 'Route 10',
          'de': 'Route 10',
          'fr': 'Route 10',
          'es': 'Ruta 10',
          'es-419': 'Ruta 10',
          'it': 'Percorso 10',
          'ja': '10ばんどうろ',
          'ko': '10번도로',
          'zh-Hans': '10号道路',
          'zh-Hant': '10號道路',
        },
        'Route 11': {
          'en': 'Route 11',
          'de': 'Route 11',
          'fr': 'Route 11',
          'es': 'Ruta 11',
          'es-419': 'Ruta 11',
          'it': 'Percorso 11',
          'ja': '11ばんどうろ',
          'ko': '11번도로',
          'zh-Hans': '11号道路',
          'zh-Hant': '11號道路',
        },
        'Viridian Forest': {
          'en': 'Viridian Forest',
          'de': 'Vertania-Wald',
          'fr': 'Forêt de Jade',
          'es': 'Bosque Verde',
          'es-419': 'Bosque Verde',
          'it': 'Bosco Smeraldo',
          'ja': 'トキワのもり',
          'ko': '상록숲',
          'zh-Hans': '常青森林',
          'zh-Hant': '常磐森林',
        },
        'Canalave City': {
          'en': 'Canalave City',
          'de': 'Fleetburg',
          'fr': 'Joliberges',
          'es': 'Ciudad Canal',
          'es-419': 'Ciudad Canal',
          'it': 'Canalipoli',
          'ja': 'ミオシティ',
          'ko': '운하시티',
          'zh-Hans': '水脉市',
          'zh-Hant': '水脈市',
        },
      });
    });

    test('matches exact location names across all 10 franchise languages', () {
      const samples = <(String text, String lang, String expectedKey)>[
        ('Viridian Forest', 'en', 'Viridian Forest'),
        ('Vertania-Wald', 'de', 'Viridian Forest'),
        ('Forêt de Jade', 'fr', 'Viridian Forest'),
        ('Bosque Verde', 'es', 'Viridian Forest'),
        ('Ciudad Canal', 'es-419', 'Canalave City'),
        ('Percorso 10', 'it', 'Route 10'),
        ('1ばんどうろ', 'ja', 'Route 1'),
        ('상록숲', 'ko', 'Viridian Forest'),
        ('常青森林', 'zh-Hans', 'Viridian Forest'),
        ('常磐森林', 'zh-Hant', 'Viridian Forest'),
      ];

      for (final (text, lang, expectedKey) in samples) {
        final match = matcher.match(
          text,
          activeLanguage: lang,
          allowedCanonicalKeys: const {'Route 1', 'Route 2', 'Route 10', 'Route 11', 'Viridian Forest', 'Canalave City'},
        );
        expect(match, isNotNull, reason: 'Expected match for "$text" ($lang)');
        expect(match!.canonicalLocation, expectedKey, reason: 'Wrong key for "$text"');
      }
    });

    test('tolerates OCR typos and leading zeros', () {
      final r1 = matcher.match(
        'R0ute 1',
        allowedCanonicalKeys: const {'Route 1', 'Route 2', 'Route 10'},
      );
      expect(r1?.canonicalLocation, 'Route 1');

      final r01 = matcher.match(
        'Route 01',
        allowedCanonicalKeys: const {'Route 1', 'Route 10'},
      );
      expect(r01?.canonicalLocation, 'Route 1');

      final vf = matcher.match('Vertania-WaId');
      expect(vf?.canonicalLocation, 'Viridian Forest');

      final r10 = matcher.match('R0ute 10');
      expect(r10?.canonicalLocation, 'Route 10');
    });

    test('ADVERSARIAL: Route 1 never matches Route 10, Route 11, or Route 2', () {
      final onlyOtherRoutes = {'Route 2', 'Route 10', 'Route 11'};
      expect(
        matcher.match('Route 1', allowedCanonicalKeys: onlyOtherRoutes),
        isNull,
      );
      expect(
        matcher.match('Ruta 1', allowedCanonicalKeys: onlyOtherRoutes),
        isNull,
      );
      expect(
        matcher.match('Percorso 1', allowedCanonicalKeys: onlyOtherRoutes),
        isNull,
      );
      expect(
        matcher.match('Route 1', allowedCanonicalKeys: const {'Route 10'}),
        isNull,
      );
      expect(
        matcher.match('Route 10', allowedCanonicalKeys: const {'Route 1'}),
        isNull,
      );
      expect(
        matcher.match('Route 2', allowedCanonicalKeys: const {'Route 1'}),
        isNull,
      );
    });

    test('ADVERSARIAL: rejects battle text, noise, empty, and short strings', () {
      const noiseInputs = [
        '',
        '   \n\t  ',
        'A',
        'Lv. 5',
        'Ein wildes Taubsi erscheint!',
        'What will Pikachu do?',
        'Pikachu setzt Donnerblitz ein!',
        'Kampf Beutel Pokémon Flucht',
        'Wild Pidgey appeared!',
        '123456',
      ];

      for (final text in noiseInputs) {
        expect(
          matcher.match(text, passiveMode: true),
          isNull,
          reason: 'Expected null for noise "$text"',
        );
        expect(
          matcher.match(text, passiveMode: false),
          isNull,
          reason: 'Expected null in Zone C for noise "$text"',
        );
      }
    });

    test('disambiguates shared route names using allowedCanonicalKeys', () {
      final kantoMatch = matcher.match(
        'Route 1',
        allowedCanonicalKeys: const {'Route 1', 'Route 2'},
      );
      expect(kantoMatch?.canonicalLocation, 'Route 1');

      final unovaMatch = matcher.match(
        'Route 1',
        allowedCanonicalKeys: const {'Unova Route 1'},
      );
      expect(unovaMatch?.canonicalLocation, 'Unova Route 1');
    });

    test('passiveMode uses stricter threshold than dedicated Zone C', () {
      // Slightly noisy banner that might pass Zone C (0.80) but not overly noisy text
      final passive = matcher.match(
        'Viridian F0rest',
        passiveMode: true,
      );
      final zoneC = matcher.match(
        'Viridian F0rest',
        passiveMode: false,
      );
      expect(zoneC?.canonicalLocation, 'Viridian Forest');
      // Still clean enough after 0->O normalization
      expect(passive?.canonicalLocation, 'Viridian Forest');

      // Heavy extra dialogue line should be rejected in passive mode
      expect(
        matcher.match(
          'Hallo willkommen im tollen Spiel und so weiter Fleetburg',
          passiveMode: true,
        ),
        isNull,
      );
    });

    test('searchLocations supports manual fuzzy search and filtering', () {
      final hits = matcher.searchLocations(
        'vertania',
        displayLanguage: 'de',
      );
      expect(hits, isNotEmpty);
      expect(hits.first.canonicalLocation, 'Viridian Forest');
      expect(hits.first.displayName, 'Vertania-Wald');

      final filtered = matcher.searchLocations(
        'route',
        allowedCanonicalKeys: const {'Route 1', 'Route 10'},
      );
      expect(
        filtered.map((e) => e.canonicalLocation).toSet(),
        {'Route 1', 'Route 10'},
      );

      expect(matcher.searchLocations('').length, greaterThanOrEqualTo(5));
    });

    test('activeLanguage auto resolves displayName to matched language instead of English fallback', () {
      final exact = matcher.match(
        'Vertania-Wald',
        activeLanguage: 'auto',
      );
      expect(exact, isNotNull);
      expect(exact!.canonicalLocation, 'Viridian Forest');
      expect(exact.matchedLanguage, 'de');
      expect(exact.displayName, 'Vertania-Wald');

      final fuzzy = matcher.match(
        'Vertania-WaId',
        activeLanguage: 'auto',
      );
      expect(fuzzy, isNotNull);
      expect(fuzzy!.canonicalLocation, 'Viridian Forest');
      expect(fuzzy.matchedLanguage, 'de');
      expect(fuzzy.displayName, 'Vertania-Wald');
    });

    test('ADVERSARIAL: preserves internal zeros in 3-digit routes while stripping leading zeros', () {
      final threeDigitMatcher = LocationFuzzyMatcher.fromLanguageMap({
        'Route 1': {
          'en': 'Route 1',
          'de': 'Route 1',
          'ja': '1ばんどうろ',
        },
        'Route 10': {
          'en': 'Route 10',
          'de': 'Route 10',
          'ja': '10ばんどうろ',
        },
        'Route 11': {
          'en': 'Route 11',
          'de': 'Route 11',
          'ja': '11ばんどうろ',
        },
        'Route 21': {
          'en': 'Route 21',
          'de': 'Route 21',
          'ja': '21ばんどうろ',
        },
        'Route 100': {
          'en': 'Route 100',
          'de': 'Route 100',
        },
        'Hoenn Route 101': {
          'en': 'Route 101',
          'de': 'Route 101',
          'ja': '101ばんどうろ',
        },
        'Sinnoh Route 201': {
          'en': 'Route 201',
          'de': 'Route 201',
          'ja': '201ばんどうろ',
        },
      });

      // Internal zeros must NOT be stripped
      expect(
        threeDigitMatcher.match('Route 100')?.canonicalLocation,
        'Route 100',
      );
      expect(
        threeDigitMatcher.match('Route 101')?.canonicalLocation,
        'Hoenn Route 101',
      );
      expect(
        threeDigitMatcher.match('Route 201')?.canonicalLocation,
        'Sinnoh Route 201',
      );
      expect(
        threeDigitMatcher.match('101ばんどうろ')?.canonicalLocation,
        'Hoenn Route 101',
      );
      expect(
        threeDigitMatcher.match('201ばんどうろ')?.canonicalLocation,
        'Sinnoh Route 201',
      );

      // Leading zeros must still normalize
      expect(
        threeDigitMatcher.match('Route 01')?.canonicalLocation,
        'Route 1',
      );
      expect(
        threeDigitMatcher.match('01ばんどうろ')?.canonicalLocation,
        'Route 1',
      );
    });

    test('normalizes OCR O↔0 confusion adjacent to digits in route numbers', () {
      final ocrMatcher = LocationFuzzyMatcher.fromLanguageMap({
        'Route 1': {'en': 'Route 1', 'de': 'Route 1'},
        'Route 10': {'en': 'Route 10', 'de': 'Route 10'},
        'Hoenn Route 101': {'en': 'Route 101', 'de': 'Route 101'},
        'Viridian Forest': {'en': 'Viridian Forest', 'de': 'Vertania-Wald'},
      });

      expect(ocrMatcher.match('Route O1')?.canonicalLocation, 'Route 1');
      expect(ocrMatcher.match('Route 1O')?.canonicalLocation, 'Route 10');
      expect(ocrMatcher.match('Route 1O1')?.canonicalLocation, 'Hoenn Route 101');
      expect(
        ocrMatcher.match('Viridian Forest')?.canonicalLocation,
        'Viridian Forest',
      );
    });

    test('Issue #143: pre-filtered auto-language matching stays fast and accurate across 500x10 entries', () {
      final largeMap = <String, Map<String, String>>{};
      for (int i = 1; i <= 500; i++) {
        largeMap['Loc $i'] = {
          'en': 'Amber Harbor Sector $i',
          'de': 'Bernstein Hafen Sektor $i',
          'fr': 'Port Ambre Secteur $i',
          'es': 'Puerto Ambar Sector $i',
          'es-419': 'Puerto Ambar Sector $i',
          'it': 'Porto Ambra Settore $i',
          'ja': 'コハクみなとエリア$i',
          'ko': '호박항구구역$i',
          'zh-Hans': '琥珀港区域$i',
          'zh-Hant': '琥珀港區域$i',
        };
      }
      largeMap['Viridian Forest'] = {
        'en': 'Viridian Forest',
        'de': 'Vertania-Wald',
        'fr': 'Forêt de Jade',
        'es': 'Bosque Verde',
        'es-419': 'Bosque Verde',
        'it': 'Bosco Smeraldo',
        'ja': 'トキワのもり',
        'ko': '상록숲',
        'zh-Hans': '常青森林',
        'zh-Hant': '常磐森林',
      };

      final bigMatcher = LocationFuzzyMatcher.fromLanguageMap(largeMap);
      final sw = Stopwatch()..start();
      final hit = bigMatcher.match(
        'Vertania-WaId',
        activeLanguage: 'auto',
        passiveMode: true,
      );
      final miss = bigMatcher.match(
        'Unrelated Menu Option Here',
        activeLanguage: 'auto',
        passiveMode: true,
      );
      final numHit = bigMatcher.match(
        'Bernstein Hafen Sekt0r 347',
        activeLanguage: 'auto',
        passiveMode: true,
      );
      sw.stop();

      expect(hit?.canonicalLocation, equals('Viridian Forest'));
      expect(miss, isNull);
      expect(numHit?.canonicalLocation, equals('Loc 347'));
      expect(sw.elapsedMilliseconds, lessThan(200));
    });

    test('Issue #143: LocationFuzzyMatcherWorker matches off-main-thread, handles concurrency, and disposes cleanly', () async {
      final worker = LocationFuzzyMatcherWorker(matcher);
      addTearDown(worker.dispose);

      final results = await Future.wait([
        worker.matchAsync('Vertania-WaId', activeLanguage: 'auto', passiveMode: true),
        worker.matchAsync('R0ute 10', activeLanguage: 'auto', passiveMode: false),
        worker.matchAsync('Ein wildes Taubsi erscheint!', activeLanguage: 'auto', passiveMode: true),
      ]);

      expect(results[0]?.canonicalLocation, equals('Viridian Forest'));
      expect(results[1]?.canonicalLocation, equals('Route 10'));
      expect(results[2], isNull);

      await worker.dispose();
      // Safe fallback after dispose
      final afterDispose = await worker.matchAsync('Viridian Forest');
      expect(afterDispose, isNull);
    });

    test('matches exact 0.80 similarity boundary for lengths divisible by 5 (IEEE-754 floor)', () {
      final boundaryMatcher = LocationFuzzyMatcher.fromLanguageMap({
        'PalletTown': {'en': 'PalletTown'},
        'Kanto': {'en': 'Kanto'},
      });

      // maxLen = 10, dist = 2 -> 1 - 2/10 = 0.80 exactly
      final hit10 = boundaryMatcher.match('PallefTowx', passiveMode: false);
      expect(hit10?.canonicalLocation, equals('PalletTown'));
      expect(hit10?.confidence, closeTo(0.80, 1e-9));

      // maxLen = 5, dist = 1 -> 1 - 1/5 = 0.80 exactly
      final hit5 = boundaryMatcher.match('Kantx', passiveMode: false);
      expect(hit5?.canonicalLocation, equals('Kanto'));
      expect(hit5?.confidence, closeTo(0.80, 1e-9));
    });

    test('LocationFuzzyMatcherWorker resolves promptly without hanging when disposed during startup', () async {
      final worker = LocationFuzzyMatcherWorker(matcher);
      final sw = Stopwatch()..start();
      final pending = worker.matchAsync('Viridian Forest', passiveMode: true);
      await worker.dispose();
      final result = await pending;
      sw.stop();

      expect(result, isNull);
      expect(sw.elapsedMilliseconds, lessThan(1000));
    });
  });
}
