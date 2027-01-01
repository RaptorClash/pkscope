import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/ribbon.dart';
import 'package:pkscope/utils/ribbons_logic_helper.dart';

Ribbon _createRibbon({
  required String id,
  int isMark = 0,
  int minGen = 3,
  List<String> availableGames = const [],
}) {
  return Ribbon(
    id: id,
    nameEn: id,
    nameDe: id,
    descEn: 'Desc $id',
    descDe: 'Desc $id',
    titleDe: 'Title $id',
    locationDe: 'Loc $id',
    imageUrl: 'https://example.com/$id.png',
    isMark: isMark,
    minGen: minGen,
    availableGames: availableGames,
  );
}

Pokemon _createPoke({required int id, String name = 'Pikachu'}) {
  return Pokemon(
    id: id,
    nameDe: name,
    nameEn: name,
    hasGenderDifferences: false,
    genderRate: 4,
    captureRate: 45,
    evolutionChainId: 1,
    eggGroups: ['field'],
    weight: 6.0,
    speed: 90,
    forms: [],
  );
}

void main() {
  group('RibbonLogicHelper Tests', () {
    test('mapPokeApiToRibbonGames maps all recognized game groups correctly', () {
      final input = [
        'sword-shield',
        'brilliant-diamond-and-shining-pearl',
        'legends-arceus',
        'scarlet-violet',
        'sun-moon',
        'ultra-sun-ultra-moon',
        'x-y',
        'omega-ruby-alpha-sapphire',
        'diamond-pearl',
        'platinum',
        'heartgold-soulsilver',
        'ruby-sapphire',
        'emerald',
        'firered-leafgreen',
        'colosseum',
        'xd',
        'unknown-game-group',
      ];

      final mapped = RibbonLogicHelper.mapPokeApiToRibbonGames(input);

      expect(mapped, containsAll([
        'sw', 'sh',
        'bd', 'sp',
        'pla',
        'scar', 'vio',
        'sun', 'moon',
        'usun', 'umoon',
        'x', 'y',
        'or', 'as',
        'diamond', 'pearl',
        'platinum',
        'heartgold', 'soulsilver', 'hg', 'ss',
        'ruby', 'sapphire',
        'emerald',
        'firered', 'leafgreen', 'fr', 'lg', 'fr-switch', 'lg-switch',
        'colosseum',
        'xd', 'xd-nso',
      ]));
      expect(mapped.contains('unknown-game-group'), isFalse);
    });

    test('getValidRibbonsForPokemon filters Alpha mark correctly (only in PLA)', () {
      final alphaMark = _createRibbon(id: 'alpha-mark', isMark: 1);
      final poke = _createPoke(id: 25);

      // In SwSh only -> should not have alpha mark
      final resultSwSh = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        [alphaMark],
        ['sword-shield'],
      );
      expect(resultSwSh, isEmpty);

      // In Legends Arceus -> should have alpha mark
      final resultPLA = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        [alphaMark],
        ['legends-arceus'],
      );
      expect(resultPLA, contains(alphaMark));
    });

    test('getValidRibbonsForPokemon filters Curry mark correctly (only in SwSh)', () {
      final curryMark = _createRibbon(id: 'curry-mark', isMark: 1);
      final poke = _createPoke(id: 25);

      // In SV only -> false
      final resultSV = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        [curryMark],
        ['scarlet-violet'],
      );
      expect(resultSV, isEmpty);

      // In SwSh -> true
      final resultSwSh = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        [curryMark],
        ['sword-shield'],
      );
      expect(resultSwSh, contains(curryMark));
    });

    test('getValidRibbonsForPokemon filters SV-exclusive marks correctly', () {
      final marks = [
        _createRibbon(id: 'itemfinder-mark', isMark: 1),
        _createRibbon(id: 'partner-mark', isMark: 1),
        _createRibbon(id: 'gourmand-mark', isMark: 1),
        _createRibbon(id: 'titan-mark', isMark: 1),
        _createRibbon(id: 'mightiest-mark', isMark: 1),
        _createRibbon(id: 'jumbo-mark', isMark: 1),
        _createRibbon(id: 'mini-mark', isMark: 1),
        _createRibbon(id: 'once-in-a-lifetime-mark', isMark: 1),
        _createRibbon(id: 'destiny-mark', isMark: 1),
      ];
      final poke = _createPoke(id: 25);

      final resultSwSh = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        marks,
        ['sword-shield'],
      );
      expect(resultSwSh, isEmpty);

      final resultSV = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        marks,
        ['scarlet-violet'],
      );
      expect(resultSV, hasLength(9));
    });

    test('getValidRibbonsForPokemon restricts marks on mythical Pokémon to party marks', () {
      final mew = _createPoke(id: 151, name: 'Mew'); // 151 is in _mythicalIds
      final lunchMark = _createRibbon(id: 'lunchtime-mark', isMark: 1);
      final destinyMark = _createRibbon(id: 'destiny-mark', isMark: 1);
      final curryMark = _createRibbon(id: 'curry-mark', isMark: 1);
      final fishingMark = _createRibbon(id: 'fishing-mark', isMark: 1);
      final jumboMark = _createRibbon(id: 'jumbo-mark', isMark: 1);
      final miniMark = _createRibbon(id: 'mini-mark', isMark: 1);
      final itemfinderMark = _createRibbon(id: 'itemfinder-mark', isMark: 1);
      final partnerMark = _createRibbon(id: 'partner-mark', isMark: 1);
      final gourmandMark = _createRibbon(id: 'gourmand-mark', isMark: 1);
      final onceInALifetimeMark = _createRibbon(id: 'once-in-a-lifetime-mark', isMark: 1);

      final swShResults = RibbonLogicHelper.getValidRibbonsForPokemon(
        mew,
        151,
        [lunchMark, destinyMark, curryMark, fishingMark],
        ['sword-shield'],
      );

      expect(swShResults, contains(curryMark));
      expect(swShResults, isNot(contains(lunchMark)));
      expect(swShResults, isNot(contains(destinyMark)));
      expect(swShResults, isNot(contains(fishingMark)));

      final svResults = RibbonLogicHelper.getValidRibbonsForPokemon(
        mew,
        151,
        [
          jumboMark,
          miniMark,
          itemfinderMark,
          partnerMark,
          gourmandMark,
          onceInALifetimeMark,
          destinyMark,
          lunchMark,
        ],
        ['scarlet-violet'],
      );

      expect(
        svResults,
        containsAll([
          jumboMark,
          miniMark,
          itemfinderMark,
          partnerMark,
          gourmandMark,
        ]),
      );
      expect(svResults, isNot(contains(onceInALifetimeMark)));
      expect(svResults, isNot(contains(destinyMark)));
      expect(svResults, isNot(contains(lunchMark)));
    });

    test('SV-only mythical receives SV size marks and excludes non-party/SwSh marks', () {
      final pecharunt = _createPoke(id: 1025, name: 'Pecharunt');
      final jumboMark = _createRibbon(id: 'jumbo-mark', isMark: 1);
      final miniMark = _createRibbon(id: 'mini-mark', isMark: 1);
      final onceInALifetimeMark = _createRibbon(id: 'once-in-a-lifetime-mark', isMark: 1);
      final destinyMark = _createRibbon(id: 'destiny-mark', isMark: 1);
      final curryMark = _createRibbon(id: 'curry-mark', isMark: 1);
      final fishingMark = _createRibbon(id: 'fishing-mark', isMark: 1);

      final results = RibbonLogicHelper.getValidRibbonsForPokemon(
        pecharunt,
        1025,
        [
          jumboMark,
          miniMark,
          onceInALifetimeMark,
          destinyMark,
          curryMark,
          fishingMark,
        ],
        ['scarlet-violet'],
      );

      expect(results, containsAll([jumboMark, miniMark]));
      expect(results, isNot(contains(onceInALifetimeMark)));
      expect(results, isNot(contains(destinyMark)));
      expect(results, isNot(contains(curryMark)));
      expect(results, isNot(contains(fishingMark)));
    });

    test('SwSh-only mythical receives curry-mark and excludes SV/wild marks', () {
      final zarude = _createPoke(id: 893, name: 'Zarude');
      final curryMark = _createRibbon(id: 'curry-mark', isMark: 1);
      final jumboMark = _createRibbon(id: 'jumbo-mark', isMark: 1);
      final miniMark = _createRibbon(id: 'mini-mark', isMark: 1);
      final onceInALifetimeMark = _createRibbon(id: 'once-in-a-lifetime-mark', isMark: 1);
      final destinyMark = _createRibbon(id: 'destiny-mark', isMark: 1);
      final fishingMark = _createRibbon(id: 'fishing-mark', isMark: 1);

      final results = RibbonLogicHelper.getValidRibbonsForPokemon(
        zarude,
        893,
        [
          curryMark,
          jumboMark,
          miniMark,
          onceInALifetimeMark,
          destinyMark,
          fishingMark,
        ],
        ['sword-shield'],
      );

      expect(results, contains(curryMark));
      expect(results, isNot(contains(jumboMark)));
      expect(results, isNot(contains(miniMark)));
      expect(results, isNot(contains(onceInALifetimeMark)));
      expect(results, isNot(contains(destinyMark)));
      expect(results, isNot(contains(fishingMark)));
    });

    test('SwSh-only non-mythical receives SwSh marks and excludes SV-only marks', () {
      final yamper = _createPoke(id: 835, name: 'Yamper');
      final curryMark = _createRibbon(id: 'curry-mark', isMark: 1);
      final fishingMark = _createRibbon(id: 'fishing-mark', isMark: 1);
      final jumboMark = _createRibbon(id: 'jumbo-mark', isMark: 1);
      final miniMark = _createRibbon(id: 'mini-mark', isMark: 1);
      final onceInALifetimeMark = _createRibbon(id: 'once-in-a-lifetime-mark', isMark: 1);
      final destinyMark = _createRibbon(id: 'destiny-mark', isMark: 1);

      final results = RibbonLogicHelper.getValidRibbonsForPokemon(
        yamper,
        835,
        [
          curryMark,
          fishingMark,
          jumboMark,
          miniMark,
          onceInALifetimeMark,
          destinyMark,
        ],
        ['sword-shield'],
      );

      expect(results, containsAll([curryMark, fishingMark]));
      expect(results, isNot(contains(jumboMark)));
      expect(results, isNot(contains(miniMark)));
      expect(results, isNot(contains(onceInALifetimeMark)));
      expect(results, isNot(contains(destinyMark)));
    });

    test('SV-only non-mythical receives SV marks and excludes SwSh-only marks', () {
      final sprigatito = _createPoke(id: 906, name: 'Sprigatito');
      final jumboMark = _createRibbon(id: 'jumbo-mark', isMark: 1);
      final miniMark = _createRibbon(id: 'mini-mark', isMark: 1);
      final onceInALifetimeMark = _createRibbon(id: 'once-in-a-lifetime-mark', isMark: 1);
      final destinyMark = _createRibbon(id: 'destiny-mark', isMark: 1);
      final curryMark = _createRibbon(id: 'curry-mark', isMark: 1);
      final fishingMark = _createRibbon(id: 'fishing-mark', isMark: 1);

      final results = RibbonLogicHelper.getValidRibbonsForPokemon(
        sprigatito,
        906,
        [
          jumboMark,
          miniMark,
          onceInALifetimeMark,
          destinyMark,
          curryMark,
          fishingMark,
        ],
        ['scarlet-violet'],
      );

      expect(
        results,
        containsAll([jumboMark, miniMark, onceInALifetimeMark, destinyMark]),
      );
      expect(results, isNot(contains(curryMark)));
      expect(results, isNot(contains(fishingMark)));
    });

    test('originGen 9 excludes SwSh-only marks while keeping SV-only marks', () {
      final poke = _createPoke(id: 25);
      final curryMark = _createRibbon(id: 'curry-mark', isMark: 1, minGen: 8);
      final fishingMark = _createRibbon(id: 'fishing-mark', isMark: 1, minGen: 8);
      final jumboMark = _createRibbon(
        id: 'jumbo-mark',
        isMark: 1,
        minGen: 9,
        availableGames: ['scar', 'vio'],
      );
      final miniMark = _createRibbon(
        id: 'mini-mark',
        isMark: 1,
        minGen: 9,
        availableGames: ['scar', 'vio'],
      );
      final onceInALifetimeMark = _createRibbon(
        id: 'once-in-a-lifetime-mark',
        isMark: 1,
        minGen: 9,
        availableGames: ['scar', 'vio'],
      );
      final destinyMark = _createRibbon(
        id: 'destiny-mark',
        isMark: 1,
        minGen: 9,
      );

      final results = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        [
          curryMark,
          fishingMark,
          jumboMark,
          miniMark,
          onceInALifetimeMark,
          destinyMark,
        ],
        ['sword-shield', 'scarlet-violet'],
        originGen: 9,
      );

      expect(results, isNot(contains(curryMark)));
      expect(results, isNot(contains(fishingMark)));
      expect(
        results,
        containsAll([jumboMark, miniMark, onceInALifetimeMark, destinyMark]),
      );
    });

    test('getValidRibbonsForPokemon filters standard ribbons by availableGames', () {
      final sinnohChampRibbon = _createRibbon(
        id: 'sinnoh-champ-ribbon',
        isMark: 0,
        availableGames: ['diamond', 'pearl', 'platinum', 'bd', 'sp'],
      );
      final poke = _createPoke(id: 25);

      // If available games is only scarlet-violet, sinnoh champ ribbon is incompatible
      final resultSV = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        [sinnohChampRibbon],
        ['scarlet-violet'],
      );
      expect(resultSV, isEmpty);

      // If available games includes brilliant-diamond-and-shining-pearl, it matches 'bd'/'sp'
      final resultBDSP = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        [sinnohChampRibbon],
        ['brilliant-diamond-and-shining-pearl'],
      );
      expect(resultBDSP, contains(sinnohChampRibbon));
    });

    test('Event ribbons (classic, premier, event) bypass game compatibility checks', () {
      final classicRibbon = _createRibbon(
        id: 'classic-ribbon',
        isMark: 0,
        availableGames: ['diamond'], // Incompatible with SV
      );
      final premierRibbon = _createRibbon(
        id: 'premier-ribbon',
        isMark: 0,
        availableGames: ['ruby'],
      );
      final eventRibbon = _createRibbon(
        id: 'special-event-ribbon',
        isMark: 0,
        availableGames: ['x'],
      );
      final poke = _createPoke(id: 25);

      final results = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        [classicRibbon, premierRibbon, eventRibbon],
        ['scarlet-violet'], // None match the availableGames directly
      );

      expect(results, containsAll([classicRibbon, premierRibbon, eventRibbon]));
    });

    test('Ribbons with empty availableGames are included by default', () {
      final genericRibbon = _createRibbon(
        id: 'generic-ribbon',
        isMark: 0,
        availableGames: [],
      );
      final poke = _createPoke(id: 25);

      final results = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        [genericRibbon],
        ['sword-shield'],
      );

      expect(results, contains(genericRibbon));
    });

    test('Standard marks require SwSh or SV compatibility and exclude pre-Gen 8 games', () {
      final rareMark = _createRibbon(id: 'rare-mark', isMark: 1);
      final poke = _createPoke(id: 25);

      // In Sun/Moon only (Gen 7) -> marks did not exist yet, so false
      final resultGen7 = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        [rareMark],
        ['sun-moon'],
      );
      expect(resultGen7, isEmpty);

      // In SwSh (Gen 8) -> true
      final resultSwSh = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        [rareMark],
        ['sword-shield'],
      );
      expect(resultSwSh, contains(rareMark));
    });

    test('getGameGeneration handles short SQLite game codes for Gen 3 and Gen 4', () {
      expect(RibbonLogicHelper.getGameGeneration('fr'), 3);
      expect(RibbonLogicHelper.getGameGeneration('lg'), 3);
      expect(RibbonLogicHelper.getGameGeneration('fr-switch'), 3);
      expect(RibbonLogicHelper.getGameGeneration('lg-switch'), 3);
      expect(RibbonLogicHelper.getGameGeneration('xd-nso'), 3);
      expect(RibbonLogicHelper.getGameGeneration('hg'), 4);
      expect(RibbonLogicHelper.getGameGeneration('ss'), 4);
    });

    test('getValidRibbonsForPokemon matches short SQLite game codes (hg/ss, fr/lg, xd-nso)', () {
      final poke = _createPoke(id: 25);
      final legendRibbon = _createRibbon(
        id: 'legend-ribbon',
        availableGames: ['hg', 'ss'],
      );
      final championRibbon = _createRibbon(
        id: 'champion-ribbon',
        availableGames: ['fr', 'lg', 'fr-switch', 'lg-switch'],
      );
      final nationalRibbon = _createRibbon(
        id: 'national-ribbon',
        availableGames: ['xd-nso'],
      );

      final resultHgSs = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        [legendRibbon],
        ['heartgold-soulsilver'],
      );
      expect(resultHgSs, contains(legendRibbon));

      final resultDp = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        [legendRibbon],
        ['diamond-pearl'],
      );
      expect(resultDp, isEmpty);

      final resultFrLg = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        [championRibbon],
        ['firered-leafgreen'],
      );
      expect(resultFrLg, contains(championRibbon));

      final resultXd = RibbonLogicHelper.getValidRibbonsForPokemon(
        poke,
        25,
        [nationalRibbon],
        ['xd'],
      );
      expect(resultXd, contains(nationalRibbon));
    });
  });
}
