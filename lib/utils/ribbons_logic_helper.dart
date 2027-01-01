import '../models/pokemon.dart';
import '../models/ribbon.dart';

class RibbonLogicHelper {
  static const List<int> _mythicalIds = [
    151,
    251,
    385,
    386,
    489,
    490,
    491,
    492,
    493,
    494,
    647,
    648,
    649,
    719,
    720,
    721,
    801,
    802,
    807,
    808,
    809,
    893,
    898,
    1025,
  ];

  static const Set<String> _partyMarks = {
    'curry-mark',
    'itemfinder-mark',
    'partner-mark',
    'gourmand-mark',
    'jumbo-mark',
    'mini-mark',
  };

  static const Set<String> _swShOnlyMarks = {
    'curry-mark',
    'fishing-mark',
  };

  static const Set<String> _svOnlyMarks = {
    'itemfinder-mark',
    'partner-mark',
    'gourmand-mark',
    'titan-mark',
    'mightiest-mark',
    'jumbo-mark',
    'mini-mark',
    'once-in-a-lifetime-mark',
    'destiny-mark',
  };

  static List<String> mapPokeApiToRibbonGames(List<String> pokeApiGroups) {
    Set<String> mapped = {};
    for (String group in pokeApiGroups) {
      switch (group) {
        case 'sword-shield':
          mapped.addAll(['sw', 'sh']);
          break;
        case 'brilliant-diamond-and-shining-pearl':
          mapped.addAll(['bd', 'sp']);
          break;
        case 'legends-arceus':
          mapped.add('pla');
          break;
        case 'scarlet-violet':
          mapped.addAll(['scar', 'vio']);
          break;
        case 'sun-moon':
          mapped.addAll(['sun', 'moon']);
          break;
        case 'ultra-sun-ultra-moon':
          mapped.addAll(['usun', 'umoon']);
          break;
        case 'x-y':
          mapped.addAll(['x', 'y']);
          break;
        case 'omega-ruby-alpha-sapphire':
          mapped.addAll(['or', 'as']);
          break;
        case 'diamond-pearl':
          mapped.addAll(['diamond', 'pearl']);
          break;
        case 'platinum':
          mapped.add('platinum');
          break;
        case 'heartgold-soulsilver':
          mapped.addAll(['heartgold', 'soulsilver', 'hg', 'ss']);
          break;
        case 'ruby-sapphire':
          mapped.addAll(['ruby', 'sapphire']);
          break;
        case 'emerald':
          mapped.add('emerald');
          break;
        case 'firered-leafgreen':
          mapped.addAll([
            'firered',
            'leafgreen',
            'fr',
            'lg',
            'fr-switch',
            'lg-switch',
          ]);
          break;
        case 'colosseum':
          mapped.add('colosseum');
          break;
        case 'xd':
          mapped.addAll(['xd', 'xd-nso']);
          break;
      }
    }
    return mapped.toList();
  }

  static int getGameGeneration(String gameCode) {
    switch (gameCode.toLowerCase()) {
      case 'ruby':
      case 'sapphire':
      case 'emerald':
      case 'firered':
      case 'leafgreen':
      case 'fr':
      case 'lg':
      case 'fr-switch':
      case 'lg-switch':
      case 'colosseum':
      case 'xd':
      case 'xd-nso':
        return 3;
      case 'diamond':
      case 'pearl':
      case 'platinum':
      case 'heartgold':
      case 'soulsilver':
      case 'hg':
      case 'ss':
        return 4;
      case 'x':
      case 'y':
      case 'or':
      case 'as':
        return 6;
      case 'sun':
      case 'moon':
      case 'usun':
      case 'umoon':
        return 7;
      case 'sw':
      case 'sh':
      case 'bd':
      case 'sp':
      case 'pla':
        return 8;
      case 'scar':
      case 'vio':
        return 9;
      default:
        return 0;
    }
  }

  static List<Ribbon> getValidRibbonsForPokemon(
    Pokemon pokemon,
    int baseId,
    List<Ribbon> allRibbons,
    List<String> availablePokeApiGames, {
    num? originGen,
  }) {
    List<String> mappedGames = mapPokeApiToRibbonGames(availablePokeApiGames);
    if (originGen != null) {
      mappedGames = mappedGames
          .where((game) => getGameGeneration(game) >= originGen)
          .toList();
    }

    return allRibbons.where((ribbon) {
      if (originGen != null && ribbon.minGen < originGen) {
        if (ribbon.availableGames.isEmpty) {
          return false;
        }
        bool hasFutureGame = ribbon.availableGames.any(
          (game) => getGameGeneration(game) >= originGen,
        );
        if (!hasFutureGame) {
          return false;
        }
      }

      if (ribbon.isMark == 1 || ribbon.id.toLowerCase().contains('mark')) {
        if (originGen != null &&
            originGen > 8 &&
            _swShOnlyMarks.contains(ribbon.id)) {
          return false;
        }
        bool inSwSh = mappedGames.contains('sw') || mappedGames.contains('sh');
        bool inSV = mappedGames.contains('scar') || mappedGames.contains('vio');
        bool inPLA = mappedGames.contains('pla');

        if (ribbon.id == 'alpha-mark') {
          if (!inPLA) return false;
        } else if (_swShOnlyMarks.contains(ribbon.id)) {
          if (!inSwSh) return false;
        } else if (_svOnlyMarks.contains(ribbon.id)) {
          if (!inSV) return false;
        } else {
          if (!inSwSh && !inSV) return false;
        }

        if (_mythicalIds.contains(pokemon.id) &&
            !_partyMarks.contains(ribbon.id)) {
          return false;
        }

        return true;
      }

      if (ribbon.availableGames.isNotEmpty) {
        bool isGameCompatible = ribbon.availableGames.any(
          (game) => mappedGames.contains(game),
        );

        bool isEventRibbon =
            ribbon.id.contains('classic') ||
            ribbon.id.contains('premier') ||
            ribbon.id.contains('event');

        if (!isGameCompatible &&
            (!isEventRibbon || (originGen != null && ribbon.minGen < originGen))) {
          return false;
        }
      }

      return true;
    }).toList();
  }
}
