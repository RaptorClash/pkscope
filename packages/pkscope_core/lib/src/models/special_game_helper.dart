/// Metadata for a canonical Pokémon game edition used to filter
/// `trades_dex` and `gifts_dex` entries consistently across DE and EN databases.
class SpecialGameDefinition {
  final String key;
  final int generation;
  final String regionKey;
  final String labelEn;
  final String labelDe;

  const SpecialGameDefinition({
    required this.key,
    required this.generation,
    required this.regionKey,
    required this.labelEn,
    required this.labelDe,
  });

  String label(String language) => language == 'de' ? labelDe : labelEn;
}

/// Pure-Dart normalization and filtering helpers for in-game trade and gift Pokémon.
class SpecialGameHelper {
  SpecialGameHelper._();

  /// Canonical ordered list of Pokémon game groups across Generations 1–9.
  static const List<SpecialGameDefinition> allGames = [
    SpecialGameDefinition(
      key: 'rby',
      generation: 1,
      regionKey: 'kanto',
      labelEn: 'Red / Blue / Yellow',
      labelDe: 'Rot / Blau / Gelb',
    ),
    SpecialGameDefinition(
      key: 'frlg',
      generation: 1,
      regionKey: 'kanto',
      labelEn: 'FireRed / LeafGreen',
      labelDe: 'Feuerrot / Blattgrün',
    ),
    SpecialGameDefinition(
      key: 'lgpe',
      generation: 1,
      regionKey: 'kanto',
      labelEn: "Let's Go Pikachu / Eevee",
      labelDe: "Let's Go Pikachu / Evoli",
    ),
    SpecialGameDefinition(
      key: 'gsc',
      generation: 2,
      regionKey: 'johto',
      labelEn: 'Gold / Silver / Crystal',
      labelDe: 'Gold / Silber / Kristall',
    ),
    SpecialGameDefinition(
      key: 'hgss',
      generation: 2,
      regionKey: 'johto',
      labelEn: 'HeartGold / SoulSilver',
      labelDe: 'HeartGold / SoulSilver',
    ),
    SpecialGameDefinition(
      key: 'rse',
      generation: 3,
      regionKey: 'hoenn',
      labelEn: 'Ruby / Sapphire / Emerald',
      labelDe: 'Rubin / Saphir / Smaragd',
    ),
    SpecialGameDefinition(
      key: 'oras',
      generation: 3,
      regionKey: 'hoenn',
      labelEn: 'Omega Ruby / Alpha Sapphire',
      labelDe: 'Omega Rubin / Alpha Saphir',
    ),
    SpecialGameDefinition(
      key: 'orre',
      generation: 3,
      regionKey: 'hoenn',
      labelEn: 'Colosseum & XD',
      labelDe: 'Colosseum & XD',
    ),
    SpecialGameDefinition(
      key: 'dppt',
      generation: 4,
      regionKey: 'sinnoh',
      labelEn: 'Diamond / Pearl / Platinum',
      labelDe: 'Diamant / Perl / Platin',
    ),
    SpecialGameDefinition(
      key: 'bdsp',
      generation: 4,
      regionKey: 'sinnoh',
      labelEn: 'Brilliant Diamond / Shining Pearl',
      labelDe: 'Strahlender Diamant / Leuchtende Perle',
    ),
    SpecialGameDefinition(
      key: 'bw',
      generation: 5,
      regionKey: 'unova',
      labelEn: 'Black / White',
      labelDe: 'Schwarz / Weiß',
    ),
    SpecialGameDefinition(
      key: 'b2w2',
      generation: 5,
      regionKey: 'unova',
      labelEn: 'Black 2 / White 2',
      labelDe: 'Schwarz 2 / Weiß 2',
    ),
    SpecialGameDefinition(
      key: 'xy',
      generation: 6,
      regionKey: 'kalos',
      labelEn: 'X / Y',
      labelDe: 'X / Y',
    ),
    SpecialGameDefinition(
      key: 'sm',
      generation: 7,
      regionKey: 'alola',
      labelEn: 'Sun / Moon',
      labelDe: 'Sonne / Mond',
    ),
    SpecialGameDefinition(
      key: 'usum',
      generation: 7,
      regionKey: 'alola',
      labelEn: 'Ultra Sun / Ultra Moon',
      labelDe: 'Ultrasonne / Ultramond',
    ),
    SpecialGameDefinition(
      key: 'swsh',
      generation: 8,
      regionKey: 'galar',
      labelEn: 'Sword / Shield',
      labelDe: 'Schwert / Schild',
    ),
    SpecialGameDefinition(
      key: 'la',
      generation: 8,
      regionKey: 'hisui',
      labelEn: 'Legends: Arceus',
      labelDe: 'Legenden: Arceus',
    ),
    SpecialGameDefinition(
      key: 'sv',
      generation: 9,
      regionKey: 'paldea',
      labelEn: 'Scarlet / Violet',
      labelDe: 'Karmesin / Purpur',
    ),
    SpecialGameDefinition(
      key: 'za',
      generation: 9,
      regionKey: 'lumiose',
      labelEn: 'Legends: Z-A',
      labelDe: 'Legenden: Z-A',
    ),
  ];

  static final Map<String, SpecialGameDefinition> _byKey = {
    for (final game in allGames) game.key: game,
  };

  /// Returns all canonical game keys in display order.
  static List<String> get allGameKeys =>
      allGames.map((g) => g.key).toList(growable: false);

  /// Looks up a [SpecialGameDefinition] by canonical key.
  static SpecialGameDefinition? definitionFor(String key) => _byKey[key];

  /// Normalizes a raw DE or EN `special_obtainable.game_version` string to a
  /// canonical game key (e.g. `'sv'`, `'lgpe'`, `'b2w2'`, `'orre'`, `'za'`).
  ///
  /// Checks longer/more specific titles before shorter base titles to avoid
  /// substring collisions (e.g. `Z-A` / `XD` vs `X/Y`, `HeartGold` vs `Gold`).
  static String normalizeGameKey(String gameVersion) {
    final g = gameVersion.toLowerCase().replaceAll('’', "'").trim();
    if (g.isEmpty) return 'unknown';

    if (g.contains('z-a')) return 'za';
    if (g.contains('colosseum') ||
        g.contains('gale of darkness') ||
        g.contains('dunkle sturm') ||
        RegExp(r'\bxd\b').hasMatch(g)) {
      return 'orre';
    }
    if (g.contains('arceus') || g.contains('hisui')) return 'la';
    if (g.contains("let's go") ||
        g.contains('pikachu') ||
        g.contains('eevee') ||
        g.contains('evoli')) {
      return 'lgpe';
    }
    if (g.contains('heartgold') || g.contains('soulsilver')) return 'hgss';
    if (g.contains('firered') ||
        g.contains('leafgreen') ||
        g.contains('feuerrot') ||
        g.contains('blattgrün') ||
        g.contains('blattgruen')) {
      return 'frlg';
    }
    if (g.contains('black 2') ||
        g.contains('white 2') ||
        g.contains('schwarz 2') ||
        g.contains('weiß 2') ||
        g.contains('weiss 2') ||
        g.contains('b2/w2') ||
        g.contains('b2w2')) {
      return 'b2w2';
    }
    if (g.contains('ultra sun') ||
        g.contains('ultra moon') ||
        g.contains('ultrasonne') ||
        g.contains('ultramond') ||
        g.contains('us/um') ||
        g.contains('usum')) {
      return 'usum';
    }
    if (g.contains('brilliant diamond') ||
        g.contains('shining pearl') ||
        g.contains('strahlender') ||
        g.contains('leuchtende') ||
        g.contains('bd/sp') ||
        g.contains('bdsp')) {
      return 'bdsp';
    }
    if (g.contains('omega') ||
        g.contains('alpha') ||
        g.contains('or/as') ||
        g.contains('oras')) {
      return 'oras';
    }
    if (g.contains('red') ||
        g.contains('blue') ||
        g.contains('yellow') ||
        g.contains('rot') ||
        g.contains('blau') ||
        g.contains('gelb')) {
      return 'rby';
    }
    if (g.contains('gold') ||
        g.contains('silver') ||
        g.contains('crystal') ||
        g.contains('silber') ||
        g.contains('kristall')) {
      return 'gsc';
    }
    if (g.contains('ruby') ||
        g.contains('sapphire') ||
        g.contains('emerald') ||
        g.contains('rubin') ||
        g.contains('saphir') ||
        g.contains('smaragd')) {
      return 'rse';
    }
    if (g.contains('diamond') ||
        g.contains('pearl') ||
        g.contains('platinum') ||
        g.contains('diamant') ||
        g.contains('perl') ||
        g.contains('platin')) {
      return 'dppt';
    }
    if (g.contains('black') ||
        g.contains('white') ||
        g.contains('schwarz') ||
        g.contains('weiß') ||
        g.contains('weiss')) {
      return 'bw';
    }
    if (g.contains('x and y') ||
        g.contains('x und y') ||
        g.contains('x/y') ||
        RegExp(r'\bxy\b').hasMatch(g)) {
      return 'xy';
    }
    if (g.contains('sun') ||
        g.contains('moon') ||
        g.contains('sonne') ||
        g.contains('mond')) {
      return 'sm';
    }
    if (g.contains('sword') ||
        g.contains('shield') ||
        g.contains('schwert') ||
        g.contains('schild')) {
      return 'swsh';
    }
    if (g.contains('scarlet') ||
        g.contains('violet') ||
        g.contains('karmesin') ||
        g.contains('purpur')) {
      return 'sv';
    }

    return 'unknown';
  }

  /// Maps a canonical game key to its Pokédex region key.
  static String getRegionForGameKey(String gameKey) =>
      _byKey[gameKey]?.regionKey ?? 'unknown';

  /// Maps a raw DE or EN `game_version` string to its Pokédex region key.
  static String getRegionFromGame(String gameVersion) =>
      getRegionForGameKey(normalizeGameKey(gameVersion));

  /// Returns the canonical game keys allowed in [dexRegion] when `includeTrades`
  /// or `includeGifts` is enabled, or `null` when all games are allowed.
  static Set<String>? expectedGameKeysForDexRegion(String dexRegion) {
    final r = dexRegion.toLowerCase();
    if (r == 'national_overall' ||
        r == 'custom_empty' ||
        r == 'event_dex' ||
        r == 'trades_dex' ||
        r == 'gifts_dex') {
      return null;
    }
    if (r.contains('lgpe') || r.contains('lets_go') || r.contains('letsgo')) {
      return const {'lgpe'};
    }
    if (r.contains('kanto')) return const {'rby', 'frlg'};
    if (r.contains('updated_johto') || r.contains('hgss')) return const {'hgss'};
    if (r.contains('johto')) return const {'gsc'};
    if (r.contains('updated_hoenn') || r.contains('oras')) return const {'oras'};
    if (r.contains('hoenn')) return const {'rse'};
    if (r.contains('bdsp')) return const {'bdsp'};
    if (r.contains('sinnoh') || r.contains('platinum')) {
      return const {'dppt', 'bdsp'};
    }
    if (r.contains('updated_unova') || r.contains('b2w2')) return const {'b2w2'};
    if (r.contains('unova')) return const {'bw'};
    if (r.contains('lumiose') || r.contains('z-a') || r.contains('plza')) {
      return const {'za'};
    }
    if (r.contains('kalos')) return const {'xy'};
    if (r.contains('updated_alola') ||
        r.contains('usum') ||
        r.contains('ultra')) {
      return const {'usum'};
    }
    if (r.contains('alola') ||
        r.contains('melemele') ||
        r.contains('akala') ||
        r.contains('ulaula') ||
        r.contains('poni')) {
      return const {'sm'};
    }
    if (r.contains('hisui')) return const {'la'};
    if (r.contains('galar') ||
        r.contains('isle_of_armor') ||
        r.contains('crown_tundra')) {
      return const {'swsh'};
    }
    if (r.contains('paldea') ||
        r.contains('kitakami') ||
        r.contains('blueberry')) {
      return const {'sv'};
    }
    return null;
  }

  /// Checks whether a `special_obtainable` row from [gameVersion] belongs in [dexRegion].
  static bool doesSpecialObtainableMatchDexRegion(
    String gameVersion,
    String dexRegion,
  ) {
    final expected = expectedGameKeysForDexRegion(dexRegion);
    if (expected == null) return true;
    final key = normalizeGameKey(gameVersion);
    return expected.contains(key);
  }

  /// Checks whether a `special_obtainable` row from [gameVersion] matches the
  /// user's [selectedGames] filter (`[]` = all games allowed).
  static bool doesSpecialObtainableMatchGameFilter(
    String gameVersion,
    List<String> selectedGames,
  ) {
    if (selectedGames.isEmpty) return true;
    final key = normalizeGameKey(gameVersion);
    return selectedGames.contains(key);
  }

  /// Builds the stable deduplication key for a `special_obtainable` row using
  /// the canonical game key so DE/EN wiki duplicates merge cleanly while
  /// distinct editions in the same region remain separate.
  static String buildDedupKey({
    required int pokemonId,
    required String obtainType,
    required String form,
    required String specType,
    required String gameKey,
  }) => '$pokemonId-$obtainType-$form-$specType-$gameKey';

  /// Extracts distinct canonical game keys present for [obtainType] in [specialObtainables].
  static Set<String> availableGameKeysForObtainType(
    List<Map<String, dynamic>> specialObtainables,
    String obtainType,
  ) {
    final result = <String>{};
    for (final spec in specialObtainables) {
      if ((spec['obtain_type']?.toString() ?? '') != obtainType) continue;
      final key = normalizeGameKey(spec['game_version']?.toString() ?? '');
      if (key != 'unknown') result.add(key);
    }
    return result;
  }
}
