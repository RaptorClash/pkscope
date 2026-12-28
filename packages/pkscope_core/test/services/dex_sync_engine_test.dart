import 'package:pkscope_core/pkscope_core.dart';
import 'package:test/test.dart';

void main() {
  UserDex makeDex({
    required String id,
    String title = '',
    String region = 'national_overall',
    bool isShinyDex = false,
    bool includeGenders = false,
    bool includeRegional = false,
    bool includeMega = false,
    bool includeGMax = false,
    bool includeOther = false,
    List<String>? caughtIds,
    List<String>? shinyIds,
    List<String>? alphaIds,
    List<DexSyncLink>? syncLinks,
    List<CustomBoxState>? customBoxes,
  }) {
    return UserDex(
      id: id,
      title: title.isEmpty ? id : title,
      region: region,
      includeGenders: includeGenders,
      includeRegional: includeRegional,
      includeMega: includeMega,
      includeGMax: includeGMax,
      includeOther: includeOther,
      isShinyDex: isShinyDex,
      caughtIds: caughtIds,
      shinyIds: shinyIds,
      alphaIds: alphaIds,
      syncLinks: syncLinks,
      customBoxes: customBoxes,
    );
  }

  /// Simple deterministic dex-order membership resolver for unit tests.
  String? resolveFromOrders(
    Map<String, List<int>> orders,
    UserDex targetDex,
    String sourceUniqueId, {
    required bool matchBaseSpeciesForForms,
  }) {
    final ids = orders[targetDex.region] ?? const <int>[];
    return CrossDexLookup.resolveUniqueIdInDex(
      dex: targetDex,
      sourceUniqueId: sourceUniqueId,
      regionPokemonIds: ids,
      matchBaseSpeciesForForms: matchBaseSpeciesForForms,
    );
  }

  group('DexSyncEngine.computePropagation', () {
    final orders = <String, List<int>>{
      'national_overall': [1, 4, 7, 19, 25, 150, 252, 384],
      'hoenn': [25, 252, 384],
      'kanto': [1, 4, 7, 19, 25, 150],
      'paldea': [25],
      'sinnoh': [25],
      'johto': [25],
    };

    test('one-way link propagates A -> B but not B -> A', () {
      final hoenn = makeDex(
        id: 'hoenn',
        region: 'hoenn',
        syncLinks: const [DexSyncLink(targetDexId: 'nat')],
      );
      final nat = makeDex(id: 'nat', region: 'national_overall');
      final all = [hoenn, nat];

      final fromHoenn = DexSyncEngine.computePropagation(
        sourceDexId: 'hoenn',
        sourceUniqueId: '25_normal',
        allDexes: all,
        isCaught: true,
        resolver: (t, uid, {required matchBaseSpeciesForForms}) =>
            resolveFromOrders(orders, t, uid,
                matchBaseSpeciesForForms: matchBaseSpeciesForForms),
      );
      expect(fromHoenn.length, 1);
      expect(fromHoenn.first.dexId, 'nat');
      expect(fromHoenn.first.isCaught, isTrue);

      final fromNat = DexSyncEngine.computePropagation(
        sourceDexId: 'nat',
        sourceUniqueId: '25_normal',
        allDexes: all,
        isCaught: true,
        resolver: (t, uid, {required matchBaseSpeciesForForms}) =>
            resolveFromOrders(orders, t, uid,
                matchBaseSpeciesForForms: matchBaseSpeciesForForms),
      );
      expect(fromNat, isEmpty);
    });

    test('bidirectional link A <-> B syncs both ways without infinite loop', () {
      final a = makeDex(
        id: 'a',
        region: 'hoenn',
        syncLinks: const [DexSyncLink(targetDexId: 'b')],
      );
      final b = makeDex(
        id: 'b',
        region: 'national_overall',
        syncLinks: const [DexSyncLink(targetDexId: 'a')],
      );

      final mutations = DexSyncEngine.computePropagation(
        sourceDexId: 'a',
        sourceUniqueId: '25_normal',
        allDexes: [a, b],
        isCaught: true,
        resolver: (t, uid, {required matchBaseSpeciesForForms}) =>
            resolveFromOrders(orders, t, uid,
                matchBaseSpeciesForForms: matchBaseSpeciesForForms),
      );
      expect(mutations.map((m) => m.dexId).toList(), ['b']);
    });

    test('propagates transitively across 5-dex chain A -> B -> C -> D -> E', () {
      final dexes = [
        makeDex(id: 'A', region: 'hoenn', syncLinks: const [DexSyncLink(targetDexId: 'B')]),
        makeDex(id: 'B', region: 'national_overall', syncLinks: const [DexSyncLink(targetDexId: 'C')]),
        makeDex(id: 'C', region: 'kanto', syncLinks: const [DexSyncLink(targetDexId: 'D')]),
        makeDex(id: 'D', region: 'paldea', syncLinks: const [DexSyncLink(targetDexId: 'E')]),
        makeDex(id: 'E', region: 'sinnoh'),
      ];

      final mutations = DexSyncEngine.computePropagation(
        sourceDexId: 'A',
        sourceUniqueId: '25_normal',
        allDexes: dexes,
        isCaught: true,
        resolver: (t, uid, {required matchBaseSpeciesForForms}) =>
            resolveFromOrders(orders, t, uid,
                matchBaseSpeciesForForms: matchBaseSpeciesForForms),
      );
      expect(mutations.map((m) => m.dexId).toList(), ['B', 'C', 'D', 'E']);
    });

    test('cyclic graph A -> B -> C -> A terminates cleanly', () {
      final dexes = [
        makeDex(id: 'A', region: 'hoenn', syncLinks: const [DexSyncLink(targetDexId: 'B')]),
        makeDex(id: 'B', region: 'national_overall', syncLinks: const [DexSyncLink(targetDexId: 'C')]),
        makeDex(id: 'C', region: 'kanto', syncLinks: const [DexSyncLink(targetDexId: 'A')]),
      ];

      final mutations = DexSyncEngine.computePropagation(
        sourceDexId: 'A',
        sourceUniqueId: '25_normal',
        allDexes: dexes,
        isCaught: true,
        resolver: (t, uid, {required matchBaseSpeciesForForms}) =>
            resolveFromOrders(orders, t, uid,
                matchBaseSpeciesForForms: matchBaseSpeciesForForms),
      );
      expect(mutations.map((m) => m.dexId).toList(), ['B', 'C']);
    });

    test('species absent from target dex is skipped without breaking downstream chain if not present', () {
      // Treecko (#252) is in Hoenn and National, NOT in Kanto.
      // Hoenn -> National -> Kanto -> Paldea (if 252 not in Kanto, stops at Kanto)
      final hoenn = makeDex(id: 'hoenn', region: 'hoenn', syncLinks: const [DexSyncLink(targetDexId: 'nat')]);
      final nat = makeDex(id: 'nat', region: 'national_overall', syncLinks: const [DexSyncLink(targetDexId: 'kanto')]);
      final kanto = makeDex(id: 'kanto', region: 'kanto');

      final mutations = DexSyncEngine.computePropagation(
        sourceDexId: 'hoenn',
        sourceUniqueId: '252_normal',
        allDexes: [hoenn, nat, kanto],
        isCaught: true,
        resolver: (t, uid, {required matchBaseSpeciesForForms}) =>
            resolveFromOrders(orders, t, uid,
                matchBaseSpeciesForForms: matchBaseSpeciesForForms),
      );
      expect(mutations.map((m) => m.dexId).toList(), ['nat']);
    });

    test('Shiny-Dex safety guard: normal catch does NOT mark Shiny-Dex, shiny catch DOES', () {
      final normal = makeDex(
        id: 'normal',
        region: 'hoenn',
        syncLinks: const [DexSyncLink(targetDexId: 'shiny')],
      );
      final shinyDex = makeDex(
        id: 'shiny',
        region: 'national_overall',
        isShinyDex: true,
      );

      final plainCatch = DexSyncEngine.computePropagation(
        sourceDexId: 'normal',
        sourceUniqueId: '25_normal',
        allDexes: [normal, shinyDex],
        isCaught: true,
        resolver: (t, uid, {required matchBaseSpeciesForForms}) =>
            resolveFromOrders(orders, t, uid,
                matchBaseSpeciesForForms: matchBaseSpeciesForForms),
      );
      expect(plainCatch, isEmpty);

      final shinyCatch = DexSyncEngine.computePropagation(
        sourceDexId: 'normal',
        sourceUniqueId: '25_normal',
        allDexes: [normal, shinyDex],
        isShiny: true,
        resolver: (t, uid, {required matchBaseSpeciesForForms}) =>
            resolveFromOrders(orders, t, uid,
                matchBaseSpeciesForForms: matchBaseSpeciesForForms),
      );
      expect(shinyCatch.length, 1);
      expect(shinyCatch.first.dexId, 'shiny');
      expect(shinyCatch.first.isCaught, isTrue);
      expect(shinyCatch.first.isShiny, isTrue);
    });

    test('catching in Shiny-Dex propagates both caught and shiny to linked normal dex', () {
      final shinyDex = makeDex(
        id: 'shiny',
        region: 'national_overall',
        isShinyDex: true,
        syncLinks: const [DexSyncLink(targetDexId: 'normal')],
      );
      final normal = makeDex(id: 'normal', region: 'hoenn');

      final mutations = DexSyncEngine.computePropagation(
        sourceDexId: 'shiny',
        sourceUniqueId: '25_normal',
        allDexes: [shinyDex, normal],
        isCaught: true,
        resolver: (t, uid, {required matchBaseSpeciesForForms}) =>
            resolveFromOrders(orders, t, uid,
                matchBaseSpeciesForForms: matchBaseSpeciesForForms),
      );
      expect(mutations.length, 1);
      expect(mutations.first.dexId, 'normal');
      expect(mutations.first.isCaught, isTrue);
      expect(mutations.first.isShiny, isTrue);
    });

    test('unmark respects syncUnmark flag', () {
      final a = makeDex(
        id: 'a',
        region: 'hoenn',
        syncLinks: const [
          DexSyncLink(targetDexId: 'b_yes', syncUnmark: true),
          DexSyncLink(targetDexId: 'b_no', syncUnmark: false),
        ],
      );
      final bYes = makeDex(id: 'b_yes', region: 'national_overall');
      final bNo = makeDex(id: 'b_no', region: 'kanto');

      final mutations = DexSyncEngine.computePropagation(
        sourceDexId: 'a',
        sourceUniqueId: '25_normal',
        allDexes: [a, bYes, bNo],
        isCaught: false,
        resolver: (t, uid, {required matchBaseSpeciesForForms}) =>
            resolveFromOrders(orders, t, uid,
                matchBaseSpeciesForForms: matchBaseSpeciesForForms),
      );
      expect(mutations.map((m) => m.dexId).toList(), ['b_yes']);
      expect(mutations.first.isCaught, isFalse);
    });

    test('gender variant falls back to base species when target has includeGenders=false', () {
      final withGenders = makeDex(
        id: 'g',
        region: 'paldea',
        includeGenders: true,
        syncLinks: const [DexSyncLink(targetDexId: 'nat')],
      );
      final noGenders = makeDex(
        id: 'nat',
        region: 'national_overall',
        includeGenders: false,
      );

      final mutations = DexSyncEngine.computePropagation(
        sourceDexId: 'g',
        sourceUniqueId: '25_normal_f',
        allDexes: [withGenders, noGenders],
        isCaught: true,
        resolver: (t, uid, {required matchBaseSpeciesForForms}) =>
            resolveFromOrders(orders, t, uid,
                matchBaseSpeciesForForms: matchBaseSpeciesForForms),
      );
      expect(mutations.length, 1);
      expect(mutations.first.dexId, 'nat');
      expect(mutations.first.targetUniqueId, '25_normal');
    });

    test('regional form requires exact match unless matchBaseSpeciesForForms=true', () {
      final src = makeDex(
        id: 'src',
        region: 'national_overall',
        includeRegional: true,
        syncLinks: const [
          DexSyncLink(targetDexId: 'exact', matchBaseSpeciesForForms: false),
          DexSyncLink(targetDexId: 'fallback', matchBaseSpeciesForForms: true),
        ],
      );
      final exact = makeDex(id: 'exact', region: 'kanto', includeRegional: false);
      final fallback = makeDex(id: 'fallback', region: 'kanto', includeRegional: false);

      final mutations = DexSyncEngine.computePropagation(
        sourceDexId: 'src',
        sourceUniqueId: '19_alola',
        allDexes: [src, exact, fallback],
        isCaught: true,
        resolver: (t, uid, {required matchBaseSpeciesForForms}) =>
            resolveFromOrders(orders, t, uid,
                matchBaseSpeciesForForms: matchBaseSpeciesForForms),
      );
      expect(mutations.map((m) => m.dexId).toList(), ['fallback']);
      expect(mutations.first.targetUniqueId, '19_normal');
    });

    test('computeBackfill computes additive mutations and skips already caught & shiny-dex plain catches', () {
      final src = makeDex(
        id: 'src',
        region: 'hoenn',
        caughtIds: ['25_normal', '252_normal'],
        shinyIds: ['252_normal'],
        alphaIds: ['25_normal'],
        syncLinks: const [
          DexSyncLink(targetDexId: 'nat'),
          DexSyncLink(targetDexId: 'shiny'),
        ],
      );
      final nat = makeDex(
        id: 'nat',
        region: 'national_overall',
        caughtIds: ['25_normal'], // already caught, missing alpha
      );
      final shinyDex = makeDex(
        id: 'shiny',
        region: 'national_overall',
        isShinyDex: true,
      );

      final mutations = DexSyncEngine.computeBackfill(
        sourceDexId: 'src',
        allDexes: [src, nat, shinyDex],
        resolver: (t, uid, {required matchBaseSpeciesForForms}) =>
            resolveFromOrders(orders, t, uid,
                matchBaseSpeciesForForms: matchBaseSpeciesForForms),
      );

      // nat gets 25_normal alpha=true and 252_normal caught=true, shiny=true
      final nat25 = mutations.where((m) => m.dexId == 'nat' && m.targetUniqueId == '25_normal').toList();
      expect(nat25.any((m) => m.isAlpha == true), isTrue);

      final nat252 = mutations.where((m) => m.dexId == 'nat' && m.targetUniqueId == '252_normal').toList();
      expect(nat252.any((m) => m.isCaught == true && m.isShiny == true), isTrue);

      // shiny dex only gets 252_normal (shiny), NOT 25_normal (plain catch)
      expect(mutations.where((m) => m.dexId == 'shiny' && m.targetUniqueId == '25_normal'), isEmpty);
      expect(mutations.where((m) => m.dexId == 'shiny' && m.targetUniqueId == '252_normal' && m.isShiny == true), isNotEmpty);
    });

    test('computeBackfill returns empty list for empty source dex', () {
      final src = makeDex(
        id: 'src',
        region: 'hoenn',
        syncLinks: const [DexSyncLink(targetDexId: 'nat')],
      );
      final nat = makeDex(id: 'nat', region: 'national_overall');

      final mutations = DexSyncEngine.computeBackfill(
        sourceDexId: 'src',
        allDexes: [src, nat],
        resolver: (t, uid, {required matchBaseSpeciesForForms}) =>
            resolveFromOrders(orders, t, uid,
                matchBaseSpeciesForForms: matchBaseSpeciesForForms),
      );
      expect(mutations, isEmpty);
    });
  });

  group('CrossDexLookup.resolveUniqueIdInDex edge cases', () {
    test('mega_dex accepts mega forms only and rejects gmax/regional forms', () {
      final megaDex = makeDex(
        id: 'mega',
        region: 'mega_dex',
        includeMega: false,
        includeGMax: false,
        includeRegional: false,
      );

      expect(
        CrossDexLookup.resolveUniqueIdInDex(
          dex: megaDex,
          sourceUniqueId: '6_mega-x',
          regionPokemonIds: const [6, 25],
          matchBaseSpeciesForForms: false,
        ),
        '6_mega-x',
      );
      expect(
        CrossDexLookup.resolveUniqueIdInDex(
          dex: megaDex,
          sourceUniqueId: '6_gmax',
          regionPokemonIds: const [6, 25],
          matchBaseSpeciesForForms: false,
        ),
        isNull,
      );
      expect(
        CrossDexLookup.resolveUniqueIdInDex(
          dex: megaDex,
          sourceUniqueId: '25_alola',
          regionPokemonIds: const [6, 25],
          matchBaseSpeciesForForms: false,
        ),
        isNull,
      );
    });

    test('custom-box dex supports matchBaseSpeciesForForms fallback to base entry', () {
      final customDex = makeDex(
        id: 'custom',
        region: 'custom',
        customBoxes: [
          CustomBoxState(title: 'Box 1', pokemonIds: const ['25_normal']),
        ],
      );

      expect(
        CrossDexLookup.resolveUniqueIdInDex(
          dex: customDex,
          sourceUniqueId: '25_alola',
          regionPokemonIds: const [],
          matchBaseSpeciesForForms: false,
        ),
        isNull,
      );
      expect(
        CrossDexLookup.resolveUniqueIdInDex(
          dex: customDex,
          sourceUniqueId: '25_alola',
          regionPokemonIds: const [],
          matchBaseSpeciesForForms: true,
        ),
        '25_normal',
      );
    });
  });
}
