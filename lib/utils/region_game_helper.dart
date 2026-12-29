import '../i18n/strings.g.dart';

/// Shared helper mapping Pokédex regions to game versions and generations.
/// Used by both [RouteTrackerScreen] and the live OCR Route Tracker.
class RegionGameHelper {
  RegionGameHelper._();

  static const List<String> allGames = [
    'red',
    'blue',
    'yellow',
    'gold',
    'silver',
    'crystal',
    'ruby',
    'sapphire',
    'emerald',
    'firered',
    'leafgreen',
    'diamond',
    'pearl',
    'platinum',
    'heartgold',
    'soulsilver',
    'black',
    'white',
    'black-2',
    'white-2',
    'x',
    'y',
    'omega-ruby',
    'alpha-sapphire',
    'sun',
    'moon',
    'ultra-sun',
    'ultra-moon',
    'lets-go-pikachu',
    'lets-go-eevee',
    'sword',
    'shield',
    'the-isle-of-armor-sword',
    'the-isle-of-armor-shield',
    'the-crown-tundra-sword',
    'the-crown-tundra-shield',
    'brilliant-diamond',
    'shining-pearl',
    'legends-arceus',
    'scarlet',
    'violet',
    'the-teal-mask-scarlet',
    'the-teal-mask-violet',
    'the-indigo-disk-scarlet',
    'the-indigo-disk-violet',
    'legends-z-a',
  ];

  /// Ordered origin game keys for collector metadata pickers, including
  /// spin-offs and transfer hubs alongside all mainline versions.
  static const List<String> collectorOriginGames = [
    ...allGames,
    'colosseum',
    'xd',
    'pokemon_go',
    'pokemon_bank',
    'pokemon_home',
  ];

  /// Returns the ordered list of game version keys belonging to [region].
  static List<String> getGamesForRegion(String region) {
    final reg = region.toLowerCase();

    if (reg.contains('national') ||
        reg.contains('mega') ||
        reg.contains('icognito')) {
      return List<String>.from(allGames);
    }

    if (reg.contains('kanto')) {
      return [
        'red',
        'blue',
        'yellow',
        'firered',
        'leafgreen',
        'lets-go-pikachu',
        'lets-go-eevee',
      ];
    }
    if (reg.contains('johto')) {
      return ['gold', 'silver', 'crystal', 'heartgold', 'soulsilver'];
    }
    if (reg.contains('hoenn')) {
      return ['ruby', 'sapphire', 'emerald', 'omega-ruby', 'alpha-sapphire'];
    }
    if (reg.contains('sinnoh')) {
      return [
        'diamond',
        'pearl',
        'platinum',
        'brilliant-diamond',
        'shining-pearl',
      ];
    }
    if (reg.contains('unova')) {
      return ['black', 'white', 'black-2', 'white-2'];
    }
    if (reg.contains('kalos') || reg.contains('lumiose')) {
      return ['x', 'y', 'legends-z-a'];
    }
    if (reg.contains('alola') ||
        reg.contains('melemele') ||
        reg.contains('akala') ||
        reg.contains('ulaula') ||
        reg.contains('poni')) {
      return ['sun', 'moon', 'ultra-sun', 'ultra-moon'];
    }
    if (reg.contains('galar') ||
        reg.contains('armor') ||
        reg.contains('tundra')) {
      return [
        'sword',
        'shield',
        'the-isle-of-armor-sword',
        'the-isle-of-armor-shield',
        'the-crown-tundra-sword',
        'the-crown-tundra-shield',
      ];
    }
    if (reg.contains('hisui')) return ['legends-arceus'];
    if (reg.contains('paldea') ||
        reg.contains('kitakami') ||
        reg.contains('blueberry')) {
      return [
        'scarlet',
        'violet',
        'the-teal-mask-scarlet',
        'the-teal-mask-violet',
        'the-indigo-disk-scarlet',
        'the-indigo-disk-violet',
      ];
    }

    return [];
  }

  /// Returns the generation number (`1`–`9`) for a given [game] key, or `0` if unknown.
  static int getGenForGame(String game) {
    if (const ['red', 'blue', 'yellow'].contains(game)) return 1;
    if (const ['gold', 'silver', 'crystal'].contains(game)) return 2;
    if (const [
      'ruby',
      'sapphire',
      'emerald',
      'firered',
      'leafgreen',
    ].contains(game)) {
      return 3;
    }
    if (const [
      'diamond',
      'pearl',
      'platinum',
      'heartgold',
      'soulsilver',
    ].contains(game)) {
      return 4;
    }
    if (const ['black', 'white', 'black-2', 'white-2'].contains(game)) return 5;
    if (const ['x', 'y', 'omega-ruby', 'alpha-sapphire'].contains(game)) {
      return 6;
    }
    if (const [
      'sun',
      'moon',
      'ultra-sun',
      'ultra-moon',
      'lets-go-pikachu',
      'lets-go-eevee',
    ].contains(game)) {
      return 7;
    }
    if (const [
      'sword',
      'shield',
      'the-isle-of-armor-sword',
      'the-isle-of-armor-shield',
      'the-crown-tundra-sword',
      'the-crown-tundra-shield',
      'brilliant-diamond',
      'shining-pearl',
      'legends-arceus',
    ].contains(game)) {
      return 8;
    }
    if (const [
      'scarlet',
      'violet',
      'the-teal-mask-scarlet',
      'the-teal-mask-violet',
      'the-indigo-disk-scarlet',
      'the-indigo-disk-violet',
      'legends-z-a',
    ].contains(game)) {
      return 9;
    }
    return 0;
  }

  /// Formats a human-readable fallback title for a kebab-case [game] key.
  static String formatFallbackGameName(String game) {
    return game
        .split('-')
        .map((s) => s.isNotEmpty ? s[0].toUpperCase() + s.substring(1) : '')
        .join(' ');
  }

  /// Returns the localized display name for a [game] key.
  ///
  /// Unknown custom free-text entries are returned verbatim instead of being
  /// reformatted as kebab-case keys.
  static String getTranslatedGameName(String game, {Translations? i18n}) {
    final bundle = i18n ?? t;
    final key = 'version_$game';
    final translated = bundle[key];
    if (translated is String && translated != key && translated.isNotEmpty) {
      return translated;
    }
    final underscoreKey = 'version_${game.replaceAll('-', '_')}';
    final translatedUnderscore = bundle[underscoreKey];
    if (translatedUnderscore is String &&
        translatedUnderscore != underscoreKey &&
        translatedUnderscore.isNotEmpty) {
      return translatedUnderscore;
    }
    if (collectorOriginGames.contains(game)) {
      return formatFallbackGameName(game);
    }
    return game;
  }
}
