import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope_core/pkscope_core.dart' as core;
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';

void main() {
  group('DexLogicHelper Tests', () {
    test('getMaxGenForDex gibt die richtige Maximal-Generation zurück', () {
      expect(DexLogicHelper.getMaxGenForDex('kanto'), equals(1));
      expect(DexLogicHelper.getMaxGenForDex('johto'), equals(2));
      expect(DexLogicHelper.getMaxGenForDex('galar'), equals(8));
      expect(DexLogicHelper.getMaxGenForDex('paldea'), equals(9));
      expect(DexLogicHelper.getMaxGenForDex('national_overall'), equals(99));
    });

    test('chunkList teilt lange Listen korrekt in Boxen auf', () {
      final list = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10];

      final chunks3 = DexLogicHelper.chunkList(list, 3);

      expect(chunks3.length, equals(4));
      expect(chunks3.first.length, equals(3));
      expect(chunks3.last.length, equals(1));
      expect(chunks3.last.first, equals(10));

      final chunks5 = DexLogicHelper.chunkList(list, 5);
      expect(chunks5.length, equals(2)); // Genau 2 Boxen
      expect(chunks5.first, equals([1, 2, 3, 4, 5]));
    });

    test('getFormDisplayName verarbeitet Strings richtig (Fallback-Test)', () {
      expect(DexLogicHelper.getFormDisplayName('mega'), equals('Mega'));
      expect(DexLogicHelper.getFormDisplayName('alola'), equals('Alola'));
      expect(DexLogicHelper.getFormDisplayName(''), equals(''));
    });

    group('getBaseId Tests', () {
      test('getBaseId returns empty string for empty input', () {
        expect(DexLogicHelper.getBaseId(''), equals(''));
      });

      test('getBaseId returns same string when no separator is present', () {
        expect(DexLogicHelper.getBaseId('1_normal'), equals('1_normal'));
        expect(DexLogicHelper.getBaseId('pikachu'), equals('pikachu'));
      });

      test('getBaseId extracts base ID correctly when __ suffix is present', () {
        expect(DexLogicHelper.getBaseId('1_normal__1728412345_123_0'), equals('1_normal'));
        expect(DexLogicHelper.getBaseId('25_pikachu__timestamp_hash_4'), equals('25_pikachu'));
      });
    });

    group('isPokemonCaught Normalization Tests', () {
      UserDex createTestDex({
        List<String> caughtIds = const [],
        List<String> shinyIds = const [],
        List<String> alphaIds = const [],
      }) {
        return UserDex(
          id: 'test_dex',
          title: 'Test Dex',
          region: 'kanto',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          caughtIds: List.from(caughtIds),
          shinyIds: List.from(shinyIds),
          alphaIds: List.from(alphaIds),
        );
      }

      test('isPokemonCaught returns false for empty uniqueId', () {
        final dex = createTestDex(caughtIds: ['1_normal']);
        expect(DexLogicHelper.isPokemonCaught(dex, ''), isFalse);
      });

      test('isPokemonCaught returns true when base ID matches directly in caughtIds', () {
        final dex = createTestDex(caughtIds: ['1_normal']);
        expect(DexLogicHelper.isPokemonCaught(dex, '1_normal'), isTrue);
      });

      test('isPokemonCaught returns true for primary composite instance ID when base ID is caught', () {
        final dex = createTestDex(caughtIds: ['1_normal']);
        expect(DexLogicHelper.isPokemonCaught(dex, '1_normal__1728412345_123_0'), isTrue);
      });

      test('isPokemonCaught returns true for composite instance ID when exact instance ID is in caughtIds', () {
        final dex = createTestDex(caughtIds: ['1_normal__1728412345_123_0']);
        expect(DexLogicHelper.isPokemonCaught(dex, '1_normal__1728412345_123_0'), isTrue);
      });

      test('isPokemonCaught returns true for base ID when only composite instance ID is in caughtIds', () {
        final dex = createTestDex(caughtIds: ['1_normal__1728412345_123_0']);
        expect(DexLogicHelper.isPokemonCaught(dex, '1_normal'), isTrue);
      });

      test('isPokemonCaught returns false when Pokémon is not caught', () {
        final dex = createTestDex(caughtIds: ['4_normal', '7_normal']);
        expect(DexLogicHelper.isPokemonCaught(dex, '1_normal'), isFalse);
        expect(DexLogicHelper.isPokemonCaught(dex, '1_normal__1728412345_123_0'), isFalse);
      });

      test('isPokemonShiny normalizes base IDs and composite instance IDs', () {
        final dex = createTestDex(shinyIds: ['25_normal']);
        expect(DexLogicHelper.isPokemonShiny(dex, ''), isFalse);
        expect(DexLogicHelper.isPokemonShiny(dex, '25_normal'), isTrue);
        expect(DexLogicHelper.isPokemonShiny(dex, '25_normal__999_888_0'), isTrue);
        expect(DexLogicHelper.isPokemonShiny(dex, '1_normal'), isFalse);

        final dexWithInstance = createTestDex(shinyIds: ['133_normal__inst1']);
        expect(DexLogicHelper.isPokemonShiny(dexWithInstance, '133_normal'), isTrue);
        expect(DexLogicHelper.isPokemonShiny(dexWithInstance, '133_normal__inst1'), isTrue);
        // An un-shined instance of the same Pokemon remains normal
        expect(DexLogicHelper.isPokemonShiny(dexWithInstance, '133_normal__inst2'), isFalse);
      });

      test('isPokemonAlpha normalizes base IDs and composite instance IDs', () {
        final dex = createTestDex(alphaIds: ['150_normal']);
        expect(DexLogicHelper.isPokemonAlpha(dex, ''), isFalse);
        expect(DexLogicHelper.isPokemonAlpha(dex, '150_normal'), isTrue);
        expect(DexLogicHelper.isPokemonAlpha(dex, '150_normal__777_666_0'), isTrue);
        expect(DexLogicHelper.isPokemonAlpha(dex, '1_normal'), isFalse);

        final dexWithInstance = createTestDex(alphaIds: ['151_normal__inst2']);
        expect(DexLogicHelper.isPokemonAlpha(dexWithInstance, '151_normal'), isTrue);
        expect(DexLogicHelper.isPokemonAlpha(dexWithInstance, '151_normal__inst2'), isTrue);
      });

      test('in custom boxes, distinct instances of the same species are independent and do not inherit caught status from baseId', () {
        final dex = createTestDex(caughtIds: ['1_normal', '1_normal__inst1']);
        dex.customBoxes = [
          CustomBoxState(title: 'Box 1', pokemonIds: ['1_normal__inst1', '1_normal__inst2']),
        ];

        expect(DexLogicHelper.isPokemonCaught(dex, '1_normal__inst1'), isTrue);
        expect(DexLogicHelper.isPokemonCaught(dex, '1_normal__inst2'), isFalse);
        expect(DexLogicHelper.isPokemonCaught(dex, '1_normal'), isTrue);
      });

      test('in custom boxes, primary instance is caught when baseId is caught, but duplicate instance is not caught', () {
        final dex = createTestDex(caughtIds: ['25_normal']);
        dex.customBoxes = [
          CustomBoxState(title: 'Box 1', pokemonIds: ['25_normal__inst1', '25_normal__inst2']),
        ];

        expect(DexLogicHelper.isPokemonCaught(dex, '25_normal__inst1'), isTrue);
        expect(DexLogicHelper.isPokemonCaught(dex, '25_normal__inst2'), isFalse);
        expect(DexLogicHelper.isPokemonCaught(dex, '25_normal'), isTrue);
      });

      test('in custom boxes, shiny and alpha instances are evaluated independently', () {
        final dex = createTestDex(
          shinyIds: ['1_normal', '1_normal__inst1'],
          alphaIds: ['1_normal', '1_normal__inst1'],
        );
        dex.customBoxes = [
          CustomBoxState(title: 'Box 1', pokemonIds: ['1_normal__inst1', '1_normal__inst2']),
        ];

        expect(DexLogicHelper.isPokemonShiny(dex, '1_normal__inst1'), isTrue);
        expect(DexLogicHelper.isPokemonShiny(dex, '1_normal__inst2'), isFalse);

        expect(DexLogicHelper.isPokemonAlpha(dex, '1_normal__inst1'), isTrue);
        expect(DexLogicHelper.isPokemonAlpha(dex, '1_normal__inst2'), isFalse);
      });

      test('preserves existing dex with 680 caught base IDs and composite instance IDs in custom boxes', () {
        final caught = List.generate(680, (i) => '${i + 1}_normal');
        final boxSlots = List.generate(1020, (i) => '${i + 1}_normal__timestamp_$i');
        final dex = createTestDex(caughtIds: caught);
        dex.customBoxes = [
          CustomBoxState(title: 'Box 1', pokemonIds: boxSlots),
        ];

        // Caught count matches exactly 680
        expect(DexLogicHelper.getCaughtCount(dex), equals(680));
        // Caught items evaluate to true
        expect(DexLogicHelper.isPokemonCaught(dex, boxSlots[0]), isTrue);
        expect(DexLogicHelper.isPokemonCaught(dex, boxSlots[679]), isTrue);
        // Uncaught items evaluate to false
        expect(DexLogicHelper.isPokemonCaught(dex, boxSlots[680]), isFalse);
        expect(DexLogicHelper.isPokemonCaught(dex, boxSlots[1019]), isFalse);
      });
    });

    group('Issue #135: Bare-ID matching, sub-region forms, lumiose origin & enforceAutoFlow', () {
      UserDex createIssue135Dex({
        List<String>? caughtIds,
        List<String>? shinyIds,
        List<String>? alphaIds,
      }) => UserDex(
        id: 'issue135_dex',
        title: 'Issue 135 Dex',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: true,
        includeMega: true,
        includeGMax: true,
        includeOther: true,
        isShinyDex: false,
        caughtIds: caughtIds,
        shinyIds: shinyIds,
        alphaIds: alphaIds,
      );

      test('bare species ID does not false-positive when only mega, gmax, regional, gender or special form is marked (fallback & DexStatusIndex)', () {
        final dex = createIssue135Dex(
          caughtIds: ['6_mega-x', '6_gmax', '25_f', '25_alola', '6_special_trade_kanto_normal', '6_mega-y__123'],
          shinyIds: ['6_mega-x', '6_gmax', '25_f'],
          alphaIds: ['6_mega-x', '6_gmax', '25_f'],
        );
        final statusIndex = DexStatusIndex.fromDex(dex);

        // Fallback path
        expect(DexLogicHelper.isPokemonCaught(dex, '6'), isFalse);
        expect(DexLogicHelper.isPokemonShiny(dex, '6'), isFalse);
        expect(DexLogicHelper.isPokemonAlpha(dex, '6'), isFalse);
        expect(DexLogicHelper.isPokemonCaught(dex, '25'), isFalse);
        expect(DexLogicHelper.isPokemonShiny(dex, '25'), isFalse);
        expect(DexLogicHelper.isPokemonAlpha(dex, '25'), isFalse);

        // Composite instance of bare ID must also not false-positive
        expect(DexLogicHelper.isPokemonCaught(dex, '6__999'), isFalse);
        expect(DexLogicHelper.isPokemonShiny(dex, '6__999'), isFalse);
        expect(DexLogicHelper.isPokemonAlpha(dex, '6__999'), isFalse);

        // Indexed path
        expect(DexLogicHelper.isPokemonCaught(dex, '6', statusIndex: statusIndex), isFalse);
        expect(DexLogicHelper.isPokemonShiny(dex, '6', statusIndex: statusIndex), isFalse);
        expect(DexLogicHelper.isPokemonAlpha(dex, '6', statusIndex: statusIndex), isFalse);
        expect(DexLogicHelper.isPokemonCaught(dex, '25', statusIndex: statusIndex), isFalse);
        expect(DexLogicHelper.isPokemonCaught(dex, '6__999', statusIndex: statusIndex), isFalse);

        // Secondary forms themselves still evaluate true
        expect(DexLogicHelper.isPokemonCaught(dex, '6_mega-x', statusIndex: statusIndex), isTrue);
        expect(DexLogicHelper.isPokemonCaught(dex, '6_mega-y', statusIndex: statusIndex), isTrue);
      });

      test('bare species ID matches canonical base forms and their custom-box instances', () {
        final dex = createIssue135Dex(
          caughtIds: ['6_normal', '487_altered', '1_normal__100', '25__200'],
          shinyIds: ['6_normal__300', '487_altered'],
          alphaIds: ['6_normal', '487_altered__400'],
        );
        final statusIndex = DexStatusIndex.fromDex(dex);

        for (final idx in [null, statusIndex]) {
          expect(DexLogicHelper.isPokemonCaught(dex, '6', statusIndex: idx), isTrue);
          expect(DexLogicHelper.isPokemonCaught(dex, '487', statusIndex: idx), isTrue);
          expect(DexLogicHelper.isPokemonCaught(dex, '1', statusIndex: idx), isTrue);
          expect(DexLogicHelper.isPokemonCaught(dex, '25', statusIndex: idx), isTrue);
          expect(DexLogicHelper.isPokemonShiny(dex, '6', statusIndex: idx), isTrue);
          expect(DexLogicHelper.isPokemonShiny(dex, '487', statusIndex: idx), isTrue);
          expect(DexLogicHelper.isPokemonAlpha(dex, '6', statusIndex: idx), isTrue);
          expect(DexLogicHelper.isPokemonAlpha(dex, '487', statusIndex: idx), isTrue);
        }
      });

      test('getEntryCategoryId treats native regional forms as base in Alola, Galar and Paldea sub-regions', () {
        Pokemon makeRegionalPokemon(int id, String regionalFormName) => Pokemon(
          id: id,
          nameDe: 'Poke $id',
          nameEn: 'Poke $id',
          hasGenderDifferences: false,
          genderRate: 4,
          captureRate: 45,
          evolutionChainId: 1,
          eggGroups: const ['monster'],
          weight: 10.0,
          speed: 50,
          forms: [
            PokemonForm(
              name: 'normal',
              formType: 'normal',
              minGen: 1,
              imageId: id,
              types: const ['normal'],
              exclusiveRegions: const [],
            ),
            PokemonForm(
              name: regionalFormName,
              formType: 'regional',
              minGen: 7,
              imageId: id + 10000,
              types: const ['ice'],
              exclusiveRegions: const [],
            ),
          ],
        );

        final alolanVulpix = makeRegionalPokemon(37, 'alola');
        final alolanEntry = DexDisplayEntry(pokemon: alolanVulpix, uniqueId: '37_alola', displaySuffix: 'Alola', imageUrl: '');
        for (final region in [
          'melemele_regional',
          'akala_regional',
          'ulaula_regional',
          'poni_regional',
          'updated_melemele_regional',
          'updated_akala_regional',
          'updated_ulaula_regional',
          'updated_poni_regional',
        ]) {
          expect(
            DexLogicHelper.getEntryCategoryId(alolanEntry, region),
            equals('base'),
            reason: 'Alolan form should be native base in $region',
          );
        }

        final galarianSlowpoke = makeRegionalPokemon(79, 'galar');
        final galarianEntry = DexDisplayEntry(pokemon: galarianSlowpoke, uniqueId: '79_galar', displaySuffix: 'Galar', imageUrl: '');
        for (final region in ['isle_of_armor_regional', 'crown_tundra_regional']) {
          expect(
            DexLogicHelper.getEntryCategoryId(galarianEntry, region),
            equals('base'),
            reason: 'Galarian form should be native base in $region',
          );
        }

        final paldeanWooper = makeRegionalPokemon(194, 'paldea');
        final paldeanEntry = DexDisplayEntry(pokemon: paldeanWooper, uniqueId: '194_paldea', displaySuffix: 'Paldea', imageUrl: '');
        for (final region in ['kitakami_regional', 'blueberry_regional']) {
          expect(
            DexLogicHelper.getEntryCategoryId(paldeanEntry, region),
            equals('base'),
            reason: 'Paldean form should be native base in $region',
          );
        }
      });

      test('getOriginGeneration returns 9.0 for lumiose special entries', () {
        expect(
          DexLogicHelper.getOriginGeneration('25_special_101_trade_lumiose_normal'),
          equals(9.0),
        );
      });

      test('enforceAutoFlow computes sequential non-overlapping range titles based on capacity', () {
        final dex = createIssue135Dex();
        dex.customBoxes = [
          CustomBoxState(
            title: 'Kanto 1 (1-30)',
            pokemonIds: List.generate(10, (i) => '${i + 1}_normal'),
            columns: 6,
            rows: 5,
            autoFlow: true,
          ),
          CustomBoxState(
            title: 'Kanto 2 (31-60)',
            pokemonIds: [],
            columns: 6,
            rows: 5,
            autoFlow: true,
          ),
          CustomBoxState(
            title: 'Kanto 3 (61-90)',
            pokemonIds: [],
            columns: 6,
            rows: 5,
            autoFlow: true,
          ),
        ];

        DexLogicHelper.enforceAutoFlow(dex);

        expect(dex.customBoxes[0].title, equals('Kanto 1 (1-30)'));
        expect(dex.customBoxes[1].title, equals('Kanto 2 (31-60)'));
        expect(dex.customBoxes[2].title, equals('Kanto 3 (61-90)'));
      });
    });

    group('Issue #143: Batched custom-box init & migration status writes', () {
      DexDisplayEntry makeEntry(String uniqueId, int id) => DexDisplayEntry(
            pokemon: Pokemon(
              id: id,
              nameDe: 'P$id',
              nameEn: 'P$id',
              hasGenderDifferences: false,
              genderRate: -1,
              captureRate: 45,
              evolutionChainId: -1,
              eggGroups: const [],
              weight: 1.0,
              speed: 50,
              forms: const [],
            ),
            uniqueId: uniqueId,
            displaySuffix: '',
            imageUrl: '',
          );

      test('initializeCustomBoxesFromEntries emits single merged batch write (flat list)', () async {
        final dex = UserDex(
          id: 'batch-dex-1',
          title: 'Batch 1',
          region: 'kanto',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          caughtIds: ['1_normal', '4_normal'],
          shinyIds: ['1_normal'],
          alphaIds: ['1_normal', '7_normal'],
        );
        final entries = [
          makeEntry('1_normal', 1),
          makeEntry('4_normal', 4),
          makeEntry('7_normal', 7),
          makeEntry('10_normal', 10),
        ];

        final calls = <(String, List<core.PokemonStatusBatchItem>)>[];
        final boxes = DexLogicHelper.initializeCustomBoxesFromEntries(
          dex,
          entries,
          saveStatusBatch: (dexId, items) async {
            calls.add((dexId, items));
          },
        );
        await Future<void>.delayed(Duration.zero);

        expect(boxes, hasLength(1));
        expect(calls, hasLength(1));
        expect(calls.first.$1, equals('batch-dex-1'));
        expect(calls.first.$2, hasLength(3));

        final item1 = calls.first.$2.firstWhere((e) => e.uniqueId.startsWith('1_normal__'));
        expect(item1.isCaught, isTrue);
        expect(item1.isShiny, isTrue);
        expect(item1.isAlpha, isTrue);

        final item4 = calls.first.$2.firstWhere((e) => e.uniqueId.startsWith('4_normal__'));
        expect(item4.isCaught, isTrue);
        expect(item4.isShiny, isNull);
        expect(item4.isAlpha, isNull);

        final item7 = calls.first.$2.firstWhere((e) => e.uniqueId.startsWith('7_normal__'));
        expect(item7.isCaught, isNull);
        expect(item7.isShiny, isNull);
        expect(item7.isAlpha, isTrue);
      });

      test('initializeCustomBoxesFromEntries emits single merged batch write (explicit boxes) and 0 calls when clean', () async {
        final dex = UserDex(
          id: 'batch-dex-2',
          title: 'Batch 2',
          region: 'kanto',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          caughtIds: ['25_normal'],
          shinyIds: ['25_normal'],
        );
        final boxesInput = [
          BoxData('Box 1', 'kanto', [makeEntry('25_normal', 25)], 6),
        ];

        final calls = <(String, List<core.PokemonStatusBatchItem>)>[];
        DexLogicHelper.initializeCustomBoxesFromEntries(
          dex,
          const [],
          boxes: boxesInput,
          saveStatusBatch: (dexId, items) async {
            calls.add((dexId, items));
          },
        );
        await Future<void>.delayed(Duration.zero);

        expect(calls, hasLength(1));
        expect(calls.first.$2, hasLength(1));
        expect(calls.first.$2.first.isCaught, isTrue);
        expect(calls.first.$2.first.isShiny, isTrue);
        expect(calls.first.$2.first.isAlpha, isNull);

        // No status matches -> 0 batch calls
        final emptyCalls = <(String, List<core.PokemonStatusBatchItem>)>[];
        final cleanDex = UserDex(
          id: 'batch-dex-clean',
          title: 'Clean',
          region: 'kanto',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        );
        DexLogicHelper.initializeCustomBoxesFromEntries(
          cleanDex,
          [makeEntry('1_normal', 1)],
          saveStatusBatch: (dexId, items) async {
            emptyCalls.add((dexId, items));
          },
        );
        await Future<void>.delayed(Duration.zero);
        expect(emptyCalls, isEmpty);
      });

      test('migrateCustomBoxInstances emits single merged batch write and 0 calls when no statuses migrate', () async {
        final dex = UserDex(
          id: 'batch-mig-1',
          title: 'Mig 1',
          region: 'kanto',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          caughtIds: ['1_normal', '4_normal'],
          shinyIds: ['1_normal'],
          alphaIds: ['1_normal'],
          customBoxes: [
            CustomBoxState(title: 'Box 1', pokemonIds: ['1_normal', '4_normal', '7_normal']),
          ],
        );

        final calls = <(String, List<core.PokemonStatusBatchItem>)>[];
        final migrated = DexLogicHelper.migrateCustomBoxInstances(
          dex,
          saveStatusBatch: (dexId, items) async {
            calls.add((dexId, items));
          },
        );
        await Future<void>.delayed(Duration.zero);

        expect(migrated, isTrue);
        expect(calls, hasLength(1));
        expect(calls.first.$1, equals('batch-mig-1'));
        expect(calls.first.$2, hasLength(2));

        final item1 = calls.first.$2.firstWhere((e) => e.uniqueId.startsWith('1_normal__'));
        expect(item1.isCaught, isTrue);
        expect(item1.isShiny, isTrue);
        expect(item1.isAlpha, isTrue);

        // Second run: already migrated -> 0 batch writes
        final secondCalls = <(String, List<core.PokemonStatusBatchItem>)>[];
        DexLogicHelper.migrateCustomBoxInstances(
          dex,
          saveStatusBatch: (dexId, items) async {
            secondCalls.add((dexId, items));
          },
        );
        await Future<void>.delayed(Duration.zero);
        expect(secondCalls, isEmpty);
      });
    });
  });
}
