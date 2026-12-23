import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/services/scanner_core/engine/scanner_dex_filter_helper.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';

Pokemon _makePokemon(int id, {bool hasMega = false}) {
  return Pokemon(
    id: id,
    nameDe: 'Mon$id',
    nameEn: 'Mon$id',
    hasGenderDifferences: false,
    genderRate: -1,
    captureRate: 255,
    evolutionChainId: -1,
    eggGroups: const [],
    weight: 10.0,
    speed: 50,
    forms: hasMega
        ? [
            PokemonForm(
              name: 'normal',
              formType: 'normal',
              minGen: 1,
              imageId: id,
              types: const ['normal'],
              exclusiveRegions: const [],
            ),
            PokemonForm(
              name: 'mega',
              formType: 'mega',
              minGen: 6,
              imageId: 10000 + id,
              types: const ['normal'],
              exclusiveRegions: const [],
            ),
          ]
        : const [],
  );
}

UserDex _makeDex(String region, {List<CustomBoxState>? customBoxes}) {
  return UserDex(
    id: 'dex_$region',
    title: 'Dex $region',
    region: region,
    includeGenders: false,
    includeRegional: false,
    includeMega: false,
    includeGMax: false,
    includeOther: false,
    isShinyDex: false,
    customBoxes: customBoxes,
  );
}

void main() {
  group('ScannerDexFilterHelper', () {
    final allPokemon = <Pokemon>[
      _makePokemon(6, hasMega: true),
      _makePokemon(25),
      _makePokemon(151),
      _makePokemon(201),
      _makePokemon(215),
      _makePokemon(252),
      _makePokemon(494),
      _makePokemon(649),
      _makePokemon(650),
      _makePokemon(903),
    ];

    test('returns null when mode is off or targetDex is null', () {
      expect(
        ScannerDexFilterHelper.resolveAllowedPokemonIds(
          mode: ScannerDexFilterMode.off,
          targetDex: _makeDex('unova'),
          dexPokemonList: [_makePokemon(494)],
          allPokemon: allPokemon,
        ),
        isNull,
      );
      expect(
        ScannerDexFilterHelper.resolveAllowedPokemonIds(
          mode: ScannerDexFilterMode.targetDexOnly,
          targetDex: null,
          dexPokemonList: [_makePokemon(494)],
          allPokemon: allPokemon,
        ),
        isNull,
      );
    });

    test('returns null for national_overall, moves_dex, and abilities_dex in both active modes', () {
      for (final region in ['national_overall', 'moves_dex', 'abilities_dex']) {
        for (final mode in [
          ScannerDexFilterMode.targetDexOnly,
          ScannerDexFilterMode.upToTargetGeneration,
        ]) {
          expect(
            ScannerDexFilterHelper.resolveAllowedPokemonIds(
              mode: mode,
              targetDex: _makeDex(region),
              dexPokemonList: allPokemon,
              allPokemon: allPokemon,
            ),
            isNull,
            reason: '$region with $mode must allow all Pokémon',
          );
        }
      }
    });

    test('targetDexOnly returns exact regional dex IDs (fallback null if empty)', () {
      final unovaList = [_makePokemon(215), _makePokemon(494), _makePokemon(649)];
      expect(
        ScannerDexFilterHelper.resolveAllowedPokemonIds(
          mode: ScannerDexFilterMode.targetDexOnly,
          targetDex: _makeDex('unova'),
          dexPokemonList: unovaList,
          allPokemon: allPokemon,
        ),
        equals({215, 494, 649}),
      );
      expect(
        ScannerDexFilterHelper.resolveAllowedPokemonIds(
          mode: ScannerDexFilterMode.targetDexOnly,
          targetDex: _makeDex('unova'),
          dexPokemonList: const [],
          allPokemon: allPokemon,
        ),
        isNull,
      );
    });

    test('targetDexOnly handles custom_empty boxes and falls back to null when empty', () {
      final populated = _makeDex(
        'custom_empty',
        customBoxes: [
          CustomBoxState(
            title: 'Box 1',
            pokemonIds: ['25__123_0', '215_normal', '', 'placeholder'],
          ),
        ],
      );
      expect(
        ScannerDexFilterHelper.resolveAllowedPokemonIds(
          mode: ScannerDexFilterMode.targetDexOnly,
          targetDex: populated,
          dexPokemonList: allPokemon,
          allPokemon: allPokemon,
        ),
        equals({25, 215}),
      );

      final empty = _makeDex(
        'custom_empty',
        customBoxes: [
          CustomBoxState(title: 'Box 1', pokemonIds: ['', 'placeholder']),
        ],
      );
      expect(
        ScannerDexFilterHelper.resolveAllowedPokemonIds(
          mode: ScannerDexFilterMode.targetDexOnly,
          targetDex: empty,
          dexPokemonList: allPokemon,
          allPokemon: allPokemon,
        ),
        isNull,
      );
    });

    test('targetDexOnly handles glitch_dex, icognito_dex, and mega_dex', () {
      expect(
        ScannerDexFilterHelper.resolveAllowedPokemonIds(
          mode: ScannerDexFilterMode.targetDexOnly,
          targetDex: _makeDex('glitch_dex'),
          dexPokemonList: allPokemon,
          allPokemon: allPokemon,
        ),
        equals({151, 252, 253, 254, 255, 256, 257}),
      );
      expect(
        ScannerDexFilterHelper.resolveAllowedPokemonIds(
          mode: ScannerDexFilterMode.targetDexOnly,
          targetDex: _makeDex('icognito_dex'),
          dexPokemonList: allPokemon,
          allPokemon: allPokemon,
        ),
        equals({201}),
      );
      expect(
        ScannerDexFilterHelper.resolveAllowedPokemonIds(
          mode: ScannerDexFilterMode.targetDexOnly,
          targetDex: _makeDex('mega_dex'),
          dexPokemonList: allPokemon,
          allPokemon: allPokemon,
        ),
        equals({6}),
      );
    });

    test('upToTargetGeneration allows IDs <= maxId for Gen 5 and blocks Gen 6+/9', () {
      final allowed = ScannerDexFilterHelper.resolveAllowedPokemonIds(
        mode: ScannerDexFilterMode.upToTargetGeneration,
        targetDex: _makeDex('unova'),
        dexPokemonList: [_makePokemon(494)],
        allPokemon: allPokemon,
      );
      expect(allowed, isNotNull);
      expect(allowed, containsAll([6, 25, 151, 201, 215, 252, 494, 649]));
      expect(allowed, isNot(contains(650)));
      expect(allowed, isNot(contains(903)));
    });

    test('upToTargetGeneration falls back to 1..maxId when allPokemon is empty', () {
      final allowed = ScannerDexFilterHelper.resolveAllowedPokemonIds(
        mode: ScannerDexFilterMode.upToTargetGeneration,
        targetDex: _makeDex('unova'),
        dexPokemonList: const [],
        allPokemon: const [],
      );
      expect(allowed, isNotNull);
      expect(allowed!.length, 649);
      expect(allowed, contains(1));
      expect(allowed, contains(649));
      expect(allowed, isNot(contains(650)));
    });

    test('upToTargetGeneration returns null for cross-gen dexes', () {
      for (final region in ['mega_dex', 'icognito_dex', 'glitch_dex', 'custom_empty']) {
        expect(
          ScannerDexFilterHelper.resolveAllowedPokemonIds(
            mode: ScannerDexFilterMode.upToTargetGeneration,
            targetDex: _makeDex(region),
            dexPokemonList: allPokemon,
            allPokemon: allPokemon,
          ),
          isNull,
          reason: '$region is cross-gen and must return null',
        );
      }
    });

    test('resolveAllowedPokemonIdsForTarget delegates cleanly and handles exceptions', () {
      final unovaDex = _makeDex('unova');
      final dexEntries = [_makePokemon(494), _makePokemon(554)];

      final resolved = ScannerDexFilterHelper.resolveAllowedPokemonIdsForTarget(
        mode: ScannerDexFilterMode.targetDexOnly,
        targetDex: unovaDex,
        getPokemonListForDex: (dex) {
          expect(dex, same(unovaDex));
          return dexEntries;
        },
        allPokemon: allPokemon,
      );
      expect(resolved, equals({494, 554}));

      // Null targetDex returns null without invoking getPokemonListForDex
      var called = false;
      expect(
        ScannerDexFilterHelper.resolveAllowedPokemonIdsForTarget(
          mode: ScannerDexFilterMode.targetDexOnly,
          targetDex: null,
          getPokemonListForDex: (_) {
            called = true;
            return dexEntries;
          },
          allPokemon: allPokemon,
        ),
        isNull,
      );
      expect(called, isFalse);

      // mode.off returns null without invoking getPokemonListForDex
      expect(
        ScannerDexFilterHelper.resolveAllowedPokemonIdsForTarget(
          mode: ScannerDexFilterMode.off,
          targetDex: unovaDex,
          getPokemonListForDex: (_) {
            called = true;
            return dexEntries;
          },
          allPokemon: allPokemon,
        ),
        isNull,
      );
      expect(called, isFalse);

      // Exception thrown by getPokemonListForDex falls back safely to empty list -> null
      expect(
        ScannerDexFilterHelper.resolveAllowedPokemonIdsForTarget(
          mode: ScannerDexFilterMode.targetDexOnly,
          targetDex: unovaDex,
          getPokemonListForDex: (_) => throw StateError('db not ready'),
          allPokemon: allPokemon,
        ),
        isNull,
      );

      // Exception thrown in upToTargetGeneration still resolves using allPokemon
      final genResolved = ScannerDexFilterHelper.resolveAllowedPokemonIdsForTarget(
        mode: ScannerDexFilterMode.upToTargetGeneration,
        targetDex: unovaDex,
        getPokemonListForDex: (_) => throw StateError('db not ready'),
        allPokemon: allPokemon,
      );
      expect(genResolved, containsAll([6, 25, 494, 649]));
      expect(genResolved, isNot(contains(650)));
    });
  });
}
