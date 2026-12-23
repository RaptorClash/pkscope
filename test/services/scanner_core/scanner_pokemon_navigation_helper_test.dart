import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/scanner_pokemon_navigation_helper.dart';

Pokemon _makePokemon(
  int id,
  String nameDe,
  String nameEn, {
  bool hasGenderDifferences = false,
  List<PokemonForm> forms = const [],
}) {
  return Pokemon(
    id: id,
    nameDe: nameDe,
    nameEn: nameEn,
    hasGenderDifferences: hasGenderDifferences,
    genderRate: 4,
    captureRate: 190,
    evolutionChainId: id,
    eggGroups: const ['field'],
    weight: 10.0,
    speed: 60,
    forms: forms,
  );
}

ScannerEvent _makeEvent({
  required int? pokemonId,
  String matchedName = 'Vulpix',
  String? formName,
  bool isShiny = false,
  ScannerEventType type = ScannerEventType.encounter,
}) {
  return ScannerEvent(
    type: type,
    pokemonId: pokemonId,
    rawText: matchedName,
    matchedName: matchedName,
    formName: formName,
    isShiny: isShiny,
    timestamp: DateTime(2026, 12, 23, 12, 0),
  );
}

UserDex _makeDex({
  String id = 'nat_dex',
  String title = 'Nationaldex',
  String region = 'national_overall',
  bool includeRegional = true,
  bool includeGenders = false,
  bool includeMega = false,
  bool includeGMax = false,
  bool includeOther = false,
  bool isShinyDex = false,
}) {
  return UserDex(
    id: id,
    title: title,
    region: region,
    includeGenders: includeGenders,
    includeRegional: includeRegional,
    includeMega: includeMega,
    includeGMax: includeGMax,
    includeOther: includeOther,
    isShinyDex: isShinyDex,
  );
}

void main() {
  late Pokemon bulbasaur;
  late Pokemon pikachu;
  late Pokemon vulpix;
  late Pokemon meowth;
  late List<Pokemon> allPokemon;

  setUp(() {
    bulbasaur = _makePokemon(1, 'Bisasam', 'Bulbasaur');
    pikachu = _makePokemon(25, 'Pikachu', 'Pikachu', hasGenderDifferences: true);
    vulpix = _makePokemon(
      37,
      'Vulpix',
      'Vulpix',
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 37,
          types: const ['fire'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'alola',
          formType: 'regional',
          minGen: 7,
          imageId: 10103,
          types: const ['ice'],
          exclusiveRegions: const [],
        ),
      ],
    );
    meowth = _makePokemon(52, 'Mauzi', 'Meowth');
    allPokemon = [bulbasaur, pikachu, vulpix, meowth];
  });

  group('ScannerPokemonNavigationHelper.resolveNavigationTarget', () {
    test('resolves exact regional form entry inside activeDex with full swipeable list', () {
      final dex = _makeDex(includeRegional: true);
      final event = _makeEvent(
        pokemonId: 37,
        matchedName: 'Vulpix',
        formName: 'alola',
      );

      final target = ScannerPokemonNavigationHelper.resolveNavigationTarget(
        event: event,
        activeDex: dex,
        allPokemon: allPokemon,
        activeDexPokemonList: allPokemon,
        languageCode: 'de',
      );

      expect(target, isNotNull);
      expect(target!.isFallbackSingleEntry, isFalse);
      expect(target.dexId, dex.id);
      expect(target.entries.length, greaterThan(1));
      expect(target.entries.any((e) => e.isPlaceholder), isFalse);
      expect(target.entries[target.initialIndex].uniqueId, '37_alola');
      expect(target.entries[target.initialIndex].pokemon.id, 37);
      expect(target.initialShiny, isNull);
    });

    test('resolves base species entry when event form is disabled in activeDex', () {
      final dex = _makeDex(includeRegional: false);
      final event = _makeEvent(
        pokemonId: 37,
        matchedName: 'Vulpix',
        formName: 'alola',
      );

      final target = ScannerPokemonNavigationHelper.resolveNavigationTarget(
        event: event,
        activeDex: dex,
        allPokemon: allPokemon,
        activeDexPokemonList: allPokemon,
        languageCode: 'de',
      );

      expect(target, isNotNull);
      expect(target!.isFallbackSingleEntry, isFalse);
      expect(target.dexId, dex.id);
      expect(target.entries[target.initialIndex].pokemon.id, 37);
      expect(target.entries[target.initialIndex].uniqueId, '37_normal');
    });

    test('falls back to single entry preserving form and shiny when Pokémon is not in regional dex', () {
      final kantoWithoutVulpix = [bulbasaur, pikachu];
      final dex = _makeDex(
        id: 'regional_custom',
        title: 'Mini-Dex',
        region: 'kanto',
        includeRegional: true,
      );
      final event = _makeEvent(
        pokemonId: 37,
        matchedName: 'Vulpix',
        formName: 'alola',
        isShiny: true,
      );

      final target = ScannerPokemonNavigationHelper.resolveNavigationTarget(
        event: event,
        activeDex: dex,
        allPokemon: allPokemon,
        activeDexPokemonList: kantoWithoutVulpix,
        languageCode: 'de',
      );

      expect(target, isNotNull);
      expect(target!.isFallbackSingleEntry, isTrue);
      expect(target.dexId, dex.id);
      expect(target.entries, hasLength(1));
      expect(target.initialIndex, 0);
      expect(target.entries.first.pokemon.id, 37);
      expect(target.entries.first.uniqueId, '37_alola');
      expect(target.entries.first.form?.name, 'alola');
      expect(target.entries.first.imageUrl, isNotEmpty);
      expect(target.initialShiny, isTrue);
    });

    test('falls back to single entry with national_overall when activeDex is null', () {
      final event = _makeEvent(
        pokemonId: 25,
        matchedName: 'Pikachu',
        isShiny: true,
      );

      final target = ScannerPokemonNavigationHelper.resolveNavigationTarget(
        event: event,
        activeDex: null,
        allPokemon: allPokemon,
        languageCode: 'en',
      );

      expect(target, isNotNull);
      expect(target!.isFallbackSingleEntry, isTrue);
      expect(target.dexId, 'national_overall');
      expect(target.entries, hasLength(1));
      expect(target.initialIndex, 0);
      expect(target.entries.first.pokemon.id, 25);
      expect(target.entries.first.uniqueId, '25');
      expect(target.initialShiny, isTrue);
    });

    test('sets initialShiny true for shiny events and null for non-shiny events', () {
      final dex = _makeDex();

      final shinyTarget = ScannerPokemonNavigationHelper.resolveNavigationTarget(
        event: _makeEvent(pokemonId: 1, matchedName: 'Bisasam', isShiny: true),
        activeDex: dex,
        allPokemon: allPokemon,
        activeDexPokemonList: allPokemon,
      );
      final normalTarget = ScannerPokemonNavigationHelper.resolveNavigationTarget(
        event: _makeEvent(pokemonId: 1, matchedName: 'Bisasam', isShiny: false),
        activeDex: dex,
        allPokemon: allPokemon,
        activeDexPokemonList: allPokemon,
      );

      expect(shinyTarget?.initialShiny, isTrue);
      expect(normalTarget?.initialShiny, isNull);
    });

    test('returns null for null, zero, negative, or unknown pokemonId', () {
      final dex = _makeDex();

      for (final invalidId in [null, 0, -1, 9999]) {
        final target = ScannerPokemonNavigationHelper.resolveNavigationTarget(
          event: _makeEvent(pokemonId: invalidId, matchedName: '???'),
          activeDex: dex,
          allPokemon: allPokemon,
          activeDexPokemonList: allPokemon,
        );
        expect(target, isNull, reason: 'Expected null for pokemonId=$invalidId');
      }
    });

    test('filters out placeholder entries from activeDex entry list', () {
      final dex = _makeDex(id: 'custom_dex', region: 'custom_empty');
      dex.customBoxes.add(
        CustomBoxState(
          title: 'Box 1',
          pokemonIds: ['1__1_0', 'placeholder_1__1_1', '25__1_2'],
        ),
      );
      final event = _makeEvent(pokemonId: 25, matchedName: 'Pikachu');

      final target = ScannerPokemonNavigationHelper.resolveNavigationTarget(
        event: event,
        activeDex: dex,
        allPokemon: allPokemon,
        activeDexPokemonList: allPokemon,
      );

      expect(target, isNotNull);
      expect(target!.isFallbackSingleEntry, isFalse);
      expect(target.entries.any((e) => e.isPlaceholder), isFalse);
      expect(target.entries[target.initialIndex].pokemon.id, 25);
    });
  });
}
