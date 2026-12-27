import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';

UserDex _makeDex({
  String id = 'test_dex',
  String region = 'national',
  List<String>? caughtIds,
  List<String>? shinyIds,
  List<String>? alphaIds,
  List<String>? ignoredIds,
  List<CustomBoxState>? customBoxes,
}) {
  return UserDex(
    id: id,
    title: 'Test Dex',
    region: region,
    includeGenders: true,
    includeRegional: true,
    includeMega: true,
    includeGMax: true,
    includeOther: true,
    isShinyDex: false,
    caughtIds: caughtIds ?? [],
    shinyIds: shinyIds ?? [],
    alphaIds: alphaIds ?? [],
    ignoredIds: ignoredIds ?? [],
    customBoxes: customBoxes ?? [],
  );
}

void main() {
  group('DexStatusIndex equivalence & volume tests (TDD)', () {
    void assertParity(UserDex dex, List<String> candidates) {
      final index = DexStatusIndex.fromDex(dex);
      for (final id in candidates) {
        expect(
          index.isCaught(id),
          equals(DexLogicHelper.isPokemonCaught(dex, id)),
          reason: 'isCaught mismatch for "$id"',
        );
        expect(
          DexLogicHelper.isPokemonCaught(dex, id, statusIndex: index),
          equals(DexLogicHelper.isPokemonCaught(dex, id)),
          reason: 'isPokemonCaught(statusIndex:) mismatch for "$id"',
        );
        expect(
          index.isShiny(id),
          equals(DexLogicHelper.isPokemonShiny(dex, id)),
          reason: 'isShiny mismatch for "$id"',
        );
        expect(
          DexLogicHelper.isPokemonShiny(dex, id, statusIndex: index),
          equals(DexLogicHelper.isPokemonShiny(dex, id)),
          reason: 'isPokemonShiny(statusIndex:) mismatch for "$id"',
        );
        expect(
          index.isAlpha(id),
          equals(DexLogicHelper.isPokemonAlpha(dex, id)),
          reason: 'isAlpha mismatch for "$id"',
        );
        expect(
          DexLogicHelper.isPokemonAlpha(dex, id, statusIndex: index),
          equals(DexLogicHelper.isPokemonAlpha(dex, id)),
          reason: 'isAlpha(statusIndex:) mismatch for "$id"',
        );
        expect(
          index.isIgnored(id),
          equals(DexLogicHelper.isEntryIgnored(dex, id)),
          reason: 'isIgnored mismatch for "$id"',
        );
        expect(
          DexLogicHelper.isEntryIgnored(dex, id, statusIndex: index),
          equals(DexLogicHelper.isEntryIgnored(dex, id)),
          reason: 'isEntryIgnored(statusIndex:) mismatch for "$id"',
        );
      }
    }

    test('matches empty, placeholder, shiny prefix, legacy raw, canonical base, gender, and secondary forms', () {
      final dex = _makeDex(
        caughtIds: [
          '1',
          '487_altered',
          '25_m',
          '25_alola',
          '6_mega-x',
          '201_b',
          '133_normal',
        ],
        shinyIds: [
          '1_normal',
          '25_f',
          '150',
          '6_mega-y',
        ],
        alphaIds: [
          '448',
          '448_normal',
          '493_normal',
          '201_a',
        ],
        ignoredIds: [
          '10',
          '16_normal',
          '25_f',
          '25_alola',
          'move_1',
          'ability_2',
          '52_special_trade_kanto',
        ],
      );

      final candidates = [
        '',
        'placeholder',
        'placeholder__1',
        'empty_placeholder',
        'shiny:placeholder',
        'shiny:1',
        'shiny:1_normal',
        'shiny:25',
        'shiny:25_normal',
        'shiny:25_alola',
        'shiny:999_normal',
        '1',
        '1_normal',
        '1_m',
        '1_f',
        '1_mega',
        '487',
        '487_altered',
        '487_origin',
        '25',
        '25_normal',
        '25_m',
        '25_f',
        '25_alola',
        '25_gmax',
        '6',
        '6_normal',
        '6_mega-x',
        '6_mega-y',
        '201',
        '201_a',
        '201_b',
        '133',
        '133_normal',
        '133_gmax',
        '150',
        '150_normal',
        '150_mega-x',
        '448',
        '448_normal',
        '448_mega',
        '493',
        '493_normal',
        '493_fire',
        '10',
        '10_normal',
        '10_m',
        '10_f',
        '16',
        '16_normal',
        '16_mega',
        'move_1',
        'move_2',
        'ability_2',
        'ability_3',
        '52_special_trade_kanto',
        '52_special_gift_kanto',
        '52_normal',
        '999',
        '999_normal',
      ];

      assertParity(dex, candidates);

      // Spot-check key semantics explicitly
      final index = DexStatusIndex.fromDex(dex);
      expect(index.isCaught('1_normal'), isTrue);
      expect(index.isCaught('487'), isTrue);
      expect(index.isCaught('487_origin'), isFalse);
      expect(index.isCaught('25_alola'), isTrue);
      expect(index.isCaught('25_normal'), isFalse);
      expect(index.isCaught('25_f'), isFalse);
      expect(index.isCaught('6_normal'), isFalse);
      expect(index.isCaught('6_mega-x'), isTrue);
      expect(index.isShiny('shiny:999_normal'), isTrue);
      expect(index.isIgnored('10_normal'), isTrue);
      expect(index.isIgnored('16'), isTrue);
      expect(index.isIgnored('16_mega'), isFalse);
      expect(index.isIgnored('25_m'), isFalse);
      expect(index.isIgnored('move_1'), isTrue);
      expect(index.isIgnored('52_special_trade_kanto'), isTrue);
      expect(index.isIgnored('52_special_gift_kanto'), isFalse);
    });

    test('matches composite instance IDs and custom box primary-instance inheritance', () {
      final dex = _makeDex(
        caughtIds: [
          '1_normal', // base only -> ONLY first custom box instance inherits
          '4_normal',
          '4_normal__100_1', // explicit instance -> ONLY explicit instance is caught
          '25_alola', // secondary base only -> ONLY first 25_alola instance inherits
          '25_m', // gender variant -> ONLY first 25_m instance inherits
          '7', // raw legacy number -> ONLY first canonical non-gender 7 instance inherits
          '10__200_0', // explicit legacy instance
        ],
        shinyIds: [
          '1_normal',
          '4_normal__100_1',
          '25_alola',
        ],
        alphaIds: [
          '1_normal',
          '25_m',
        ],
        customBoxes: [
          CustomBoxState(
            title: 'Box 1',
            pokemonIds: [
              'placeholder__0',
              '1_normal__100_0', // primary for 1_normal -> caught
              '1_normal__100_1', // duplicate for 1_normal -> NOT caught
              '1__100_2', // duplicate canonical raw 1 -> NOT caught
              '4_normal__100_0', // NOT caught because 4_normal__100_1 is explicit
              '4_normal__100_1', // caught
              '25_alola__100_0', // primary for 25_alola -> caught
              '25_alola__100_1', // duplicate for 25_alola -> NOT caught
              '25_m__100_0', // primary for 25_m -> caught
              '25_m__100_1', // duplicate for 25_m -> NOT caught
              '25_f__100_0', // different gender -> NOT caught
              '7_normal__100_0', // primary for raw 7 -> caught
              '7_normal__100_1', // duplicate for raw 7 -> NOT caught
              '10_normal__200_1', // explicit 10__200_0 exists -> NOT caught
            ],
            regionKey: 'national',
          ),
        ],
      );

      final candidates = [
        'placeholder__0',
        '1',
        '1_normal',
        '1_normal__100_0',
        '1_normal__100_1',
        '1__100_2',
        '1_normal__999_not_in_box',
        '4',
        '4_normal',
        '4_normal__100_0',
        '4_normal__100_1',
        '25_alola',
        '25_alola__100_0',
        '25_alola__100_1',
        '25_m',
        '25_m__100_0',
        '25_m__100_1',
        '25_f',
        '25_f__100_0',
        '7',
        '7_normal',
        '7_normal__100_0',
        '7_normal__100_1',
        '10',
        '10_normal',
        '10__200_0',
        '10_normal__200_1',
        'shiny:1_normal__100_0',
        'shiny:1_normal__100_1',
      ];

      assertParity(dex, candidates);

      final index = DexStatusIndex.fromDex(dex);
      expect(index.isCaught('1_normal__100_0'), isTrue);
      expect(index.isCaught('1_normal__100_1'), isFalse);
      expect(index.isCaught('1__100_2'), isFalse);
      expect(index.isCaught('4_normal__100_0'), isFalse);
      expect(index.isCaught('4_normal__100_1'), isTrue);
      expect(index.isCaught('25_alola__100_0'), isTrue);
      expect(index.isCaught('25_alola__100_1'), isFalse);
      expect(index.isCaught('25_m__100_0'), isTrue);
      expect(index.isCaught('25_m__100_1'), isFalse);
      expect(index.isCaught('7_normal__100_0'), isTrue);
      expect(index.isCaught('7_normal__100_1'), isFalse);
      expect(index.isCaught('10_normal'), isTrue);
      expect(index.isCaught('10_normal__200_1'), isFalse);
    });

    test('volume test: 2000 entries and 2000 custom box slots evaluate accurately and quickly', () {
      const count = 2000;
      final caughtIds = <String>[];
      final shinyIds = <String>[];
      final ignoredIds = <String>[];
      final slotIds = <String>[];

      for (int i = 1; i <= count; i++) {
        final instanceId = '${i}_normal__1000_$i';
        slotIds.add(instanceId);
        if (i % 2 == 0) {
          caughtIds.add(instanceId);
        }
        if (i % 10 == 0) {
          shinyIds.add(instanceId);
        }
        if (i % 25 == 0) {
          ignoredIds.add('${i}_normal');
        }
      }

      final dex = _makeDex(
        caughtIds: caughtIds,
        shinyIds: shinyIds,
        ignoredIds: ignoredIds,
        customBoxes: [
          CustomBoxState(
            title: 'Mega Box',
            pokemonIds: slotIds,
            regionKey: 'national',
          ),
        ],
      );

      final sw = Stopwatch()..start();
      final index = DexStatusIndex.fromDex(dex);
      int caughtCount = 0;
      int shinyCount = 0;
      int ignoredCount = 0;
      for (final slot in slotIds) {
        if (index.isIgnored(slot)) {
          ignoredCount++;
          continue;
        }
        if (index.isCaught(slot)) caughtCount++;
        if (index.isShiny(slot)) shinyCount++;
      }
      sw.stop();

      expect(ignoredCount, equals(80));
      expect(caughtCount, equals(960)); // 1000 even - 40 multiples of 50
      expect(shinyCount, equals(160)); // 200 multiples of 10 - 40 multiples of 50
      expect(sw.elapsedMilliseconds, lessThan(2000));

      final progress = DexLogicHelper.computeDexProgress(
        dex,
        allPokemon: const <Pokemon>[],
      );
      expect(progress.totalCount, equals(1920));
      expect(progress.caughtCount, equals(960));
    });

    test('DexProvider.getStatusIndex caches per UserDex and invalidates properly', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final provider = DexProvider(databaseService: DatabaseService.instance);
      addTearDown(provider.dispose);
      final dex = _makeDex(id: 'cache_dex', caughtIds: ['1_normal']);

      final idx1 = provider.getStatusIndex(dex);
      final idx2 = provider.getStatusIndex(dex);
      expect(identical(idx1, idx2), isTrue);
      expect(idx1.isCaught('1_normal'), isTrue);
      expect(idx1.isCaught('25_normal'), isFalse);

      // notifyListeners() clears cache
      provider.notifyListeners();
      final idx3 = provider.getStatusIndex(dex);
      expect(identical(idx1, idx3), isFalse);

      // In-place length change without notifyListeners() is caught by length guard
      dex.caughtIds.add('25_normal');
      final idx4 = provider.getStatusIndex(dex);
      expect(identical(idx3, idx4), isFalse);
      expect(idx4.isCaught('25_normal'), isTrue);

      // Replace-in-place with same length requires explicit invalidateStatusIndex
      dex.caughtIds[0] = '4_normal';
      final idxStillCached = provider.getStatusIndex(dex);
      expect(identical(idx4, idxStillCached), isTrue);

      provider.invalidateStatusIndex(dex.id);
      final idxAfterInvalidate = provider.getStatusIndex(dex);
      expect(identical(idx4, idxAfterInvalidate), isFalse);
      expect(idxAfterInvalidate.isCaught('1_normal'), isFalse);
      expect(idxAfterInvalidate.isCaught('4_normal'), isTrue);
    });
  });
}
