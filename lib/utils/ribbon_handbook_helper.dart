import '../models/ribbon.dart';

/// Represents a resolved destination page in Athi's Ribbon Handbook.
class RibbonHandbookTarget {
  /// Subpage slug under [RibbonHandbookHelper.baseUrl] (e.g. `hoenn`, `paldea`, `home`).
  final String slug;

  /// Full URL pointing to the handbook page.
  final String url;

  /// Localization key for the human-readable region name (empty for `home`).
  final String regionKey;

  const RibbonHandbookTarget({
    required this.slug,
    required this.url,
    required this.regionKey,
  });

  bool get isHome => slug == 'home';
}

class _HandbookRegionDef {
  final String slug;
  final String regionKey;
  final int minGen;
  final Set<String> gameCodes;

  const _HandbookRegionDef({
    required this.slug,
    required this.regionKey,
    required this.minGen,
    required this.gameCodes,
  });

  RibbonHandbookTarget toTarget() => RibbonHandbookTarget(
        slug: slug,
        url: '${RibbonHandbookHelper.baseUrl}/$slug',
        regionKey: regionKey,
      );
}

/// Pure helper resolving deep links into Athi's Ribbon Handbook and
/// formatting ribbon/mark metadata for display.
class RibbonHandbookHelper {
  static const String baseUrl = 'https://sites.google.com/view/athis-ribbon-handbook';

  static const RibbonHandbookTarget homeTarget = RibbonHandbookTarget(
    slug: 'home',
    url: '$baseUrl/home',
    regionKey: '',
  );

  /// Chronological order of all game-region pages in Athi's Ribbon Handbook.
  static const List<_HandbookRegionDef> _regions = [
    _HandbookRegionDef(
      slug: 'orre',
      regionKey: 'ribbon_region_orre',
      minGen: 3,
      gameCodes: {'colosseum', 'xd', 'xd-nso'},
    ),
    _HandbookRegionDef(
      slug: 'hoenn',
      regionKey: 'ribbon_region_hoenn',
      minGen: 3,
      gameCodes: {'ruby', 'sapphire', 'emerald', 'fr', 'lg', 'fr-switch', 'lg-switch', 'firered', 'leafgreen'},
    ),
    _HandbookRegionDef(
      slug: 'sinnoh',
      regionKey: 'ribbon_region_sinnoh',
      minGen: 4,
      gameCodes: {'diamond', 'pearl', 'platinum'},
    ),
    _HandbookRegionDef(
      slug: 'johto-remake',
      regionKey: 'ribbon_region_johto_remake',
      minGen: 4,
      gameCodes: {'hg', 'ss', 'heartgold', 'soulsilver'},
    ),
    _HandbookRegionDef(
      slug: 'kalos',
      regionKey: 'ribbon_region_kalos',
      minGen: 6,
      gameCodes: {'x', 'y'},
    ),
    _HandbookRegionDef(
      slug: 'hoenn-remake',
      regionKey: 'ribbon_region_hoenn_remake',
      minGen: 6,
      gameCodes: {'or', 'as'},
    ),
    _HandbookRegionDef(
      slug: 'alola',
      regionKey: 'ribbon_region_alola',
      minGen: 7,
      gameCodes: {'sun', 'moon', 'usun', 'umoon'},
    ),
    _HandbookRegionDef(
      slug: 'galar',
      regionKey: 'ribbon_region_galar',
      minGen: 8,
      gameCodes: {'sw', 'sh'},
    ),
    _HandbookRegionDef(
      slug: 'sinnoh-remake',
      regionKey: 'ribbon_region_sinnoh_remake',
      minGen: 8,
      gameCodes: {'bd', 'sp'},
    ),
    _HandbookRegionDef(
      slug: 'hisui',
      regionKey: 'ribbon_region_hisui',
      minGen: 8,
      gameCodes: {'pla'},
    ),
    _HandbookRegionDef(
      slug: 'paldea',
      regionKey: 'ribbon_region_paldea',
      minGen: 9,
      gameCodes: {'scar', 'vio'},
    ),
  ];

  static const Map<String, String> _gameLabelsEn = {
    'ruby': 'Ruby',
    'sapphire': 'Sapphire',
    'emerald': 'Emerald',
    'fr': 'FireRed',
    'lg': 'LeafGreen',
    'fr-switch': 'FireRed (Switch)',
    'lg-switch': 'LeafGreen (Switch)',
    'firered': 'FireRed',
    'leafgreen': 'LeafGreen',
    'colosseum': 'Colosseum',
    'xd': 'XD',
    'xd-nso': 'XD (NSO)',
    'diamond': 'Diamond',
    'pearl': 'Pearl',
    'platinum': 'Platinum',
    'hg': 'HeartGold',
    'ss': 'SoulSilver',
    'heartgold': 'HeartGold',
    'soulsilver': 'SoulSilver',
    'x': 'X',
    'y': 'Y',
    'or': 'Omega Ruby',
    'as': 'Alpha Sapphire',
    'sun': 'Sun',
    'moon': 'Moon',
    'usun': 'Ultra Sun',
    'umoon': 'Ultra Moon',
    'sw': 'Sword',
    'sh': 'Shield',
    'bd': 'Brilliant Diamond',
    'sp': 'Shining Pearl',
    'pla': 'Legends: Arceus',
    'scar': 'Scarlet',
    'vio': 'Violet',
  };

  static const Map<String, String> _gameLabelsDe = {
    'ruby': 'Rubin',
    'sapphire': 'Saphir',
    'emerald': 'Smaragd',
    'fr': 'Feuerrot',
    'lg': 'Blattgrün',
    'fr-switch': 'Feuerrot (Switch)',
    'lg-switch': 'Blattgrün (Switch)',
    'firered': 'Feuerrot',
    'leafgreen': 'Blattgrün',
    'colosseum': 'Colosseum',
    'xd': 'XD',
    'xd-nso': 'XD (NSO)',
    'diamond': 'Diamant',
    'pearl': 'Perl',
    'platinum': 'Platin',
    'hg': 'HeartGold',
    'ss': 'SoulSilver',
    'heartgold': 'HeartGold',
    'soulsilver': 'SoulSilver',
    'x': 'X',
    'y': 'Y',
    'or': 'Omega Rubin',
    'as': 'Alpha Saphir',
    'sun': 'Sonne',
    'moon': 'Mond',
    'usun': 'Ultrasonne',
    'umoon': 'Ultramond',
    'sw': 'Schwert',
    'sh': 'Schild',
    'bd': 'Strahlender Diamant',
    'sp': 'Leuchtende Perle',
    'pla': 'Legenden: Arceus',
    'scar': 'Karmesin',
    'vio': 'Purpur',
  };

  static String? _mapDexRegionToSlug(String dexRegion) {
    final key = dexRegion.trim().toLowerCase();
    if (key.isEmpty) return null;
    if (key == 'hoenn_regional') return 'hoenn';
    if (key == 'updated_hoenn_regional') return 'hoenn-remake';
    if (key == 'sinnoh_regional' || key == 'extended_sinnoh_regional') {
      return 'sinnoh';
    }
    if (key == 'johto_regional' || key == 'updated_johto_regional') {
      return 'johto-remake';
    }
    if (key.startsWith('kalos_') || key.startsWith('lumiose_')) {
      return 'kalos';
    }
    if (key.startsWith('alola_') ||
        key.startsWith('melemele_') ||
        key.startsWith('akala_') ||
        key.startsWith('ulaula_') ||
        key.startsWith('poni_') ||
        key.startsWith('updated_alola_') ||
        key.startsWith('updated_melemele_') ||
        key.startsWith('updated_akala_') ||
        key.startsWith('updated_ulaula_') ||
        key.startsWith('updated_poni_')) {
      return 'alola';
    }
    if (key == 'galar_regional' ||
        key == 'isle_of_armor_regional' ||
        key == 'crown_tundra_regional') {
      return 'galar';
    }
    if (key == 'hisui_regional') return 'hisui';
    if (key == 'paldea_regional' ||
        key == 'kitakami_regional' ||
        key == 'blueberry_regional') {
      return 'paldea';
    }
    return null;
  }

  static _HandbookRegionDef? _regionBySlug(String slug) {
    for (final region in _regions) {
      if (region.slug == slug) return region;
    }
    return null;
  }

  static bool _itemMatchesRegion(Ribbon item, _HandbookRegionDef region) {
    if (item.availableGames.isNotEmpty) {
      return item.availableGames.any(
        (g) => region.gameCodes.contains(g.trim().toLowerCase()),
      );
    }
    return item.minGen == region.minGen &&
        (region.slug == 'hoenn' ||
            region.slug == 'sinnoh' ||
            region.slug == 'kalos' ||
            region.slug == 'alola' ||
            region.slug == 'galar' ||
            region.slug == 'paldea');
  }

  /// Resolves the best handbook page for a Pokémon inside a specific Dex.
  ///
  /// 1. If [dexRegion] maps to a handbook region and at least one item in
  ///    [validItems] is obtainable there, returns that region.
  /// 2. Otherwise returns the earliest chronological region across [validItems].
  /// 3. Falls back to [homeTarget] when no region matches.
  static RibbonHandbookTarget resolveHandbookTarget({
    required String dexRegion,
    required List<Ribbon> validItems,
  }) {
    if (validItems.isEmpty) return homeTarget;

    final preferredSlug = _mapDexRegionToSlug(dexRegion);
    if (preferredSlug != null) {
      final preferredDef = _regionBySlug(preferredSlug);
      if (preferredDef != null &&
          validItems.any((item) => _itemMatchesRegion(item, preferredDef))) {
        return preferredDef.toTarget();
      }
    }

    int? earliestIndex;
    for (final item in validItems) {
      final idx = _earliestRegionIndexForItem(item);
      if (idx != null && (earliestIndex == null || idx < earliestIndex)) {
        earliestIndex = idx;
      }
    }

    if (earliestIndex != null) {
      return _regions[earliestIndex].toTarget();
    }
    return homeTarget;
  }

  /// Resolves the earliest handbook region where a single ribbon/mark can be earned.
  static RibbonHandbookTarget resolveRibbonTarget(Ribbon ribbon) {
    final idx = _earliestRegionIndexForItem(ribbon);
    if (idx != null) {
      return _regions[idx].toTarget();
    }
    return homeTarget;
  }

  static int? _earliestRegionIndexForItem(Ribbon item) {
    if (item.availableGames.isNotEmpty) {
      final normalized = item.availableGames
          .map((g) => g.trim().toLowerCase())
          .where((g) => g.isNotEmpty)
          .toSet();
      for (int i = 0; i < _regions.length; i++) {
        if (normalized.any(_regions[i].gameCodes.contains)) {
          return i;
        }
      }
    }

    final fallbackSlug = switch (item.minGen) {
      3 => 'hoenn',
      4 => 'sinnoh',
      6 => 'kalos',
      7 => 'alola',
      8 => 'galar',
      9 => 'paldea',
      _ => null,
    };
    if (fallbackSlug == null) return null;
    for (int i = 0; i < _regions.length; i++) {
      if (_regions[i].slug == fallbackSlug) return i;
    }
    return null;
  }

  /// Cleans raw PokéWiki pipe artifacts from location strings while preserving line breaks.
  static String sanitizeLocationText(String raw) {
    if (raw.trim().isEmpty) return '';
    final lines = raw.split('\n');
    final cleanedLines = <String>[];

    for (final rawLine in lines) {
      var line = rawLine.trim();
      if (line.isEmpty) continue;

      // Normalize " | / | " -> " / "
      line = line.replaceAll(RegExp(r'\s*\|\s*/\s*\|\s*'), ' / ');

      // Normalize parenthesized game lists like "( | D | P | PT | )" -> "(D, P, PT)"
      line = line.replaceAllMapped(RegExp(r'\(([^)]*)\)'), (match) {
        final inner = match.group(1) ?? '';
        if (!inner.contains('|')) return match.group(0)!;
        final parts = inner
            .split('|')
            .map((p) => p.trim())
            .where((p) => p.isNotEmpty)
            .toList();
        if (parts.isEmpty) return '';
        return '(${parts.join(', ')})';
      });

      // Remove stray pipe before "("
      line = line.replaceAll(RegExp(r'\s*\|\s*\('), ' (');

      // Turn ") | NextLocation" into ") · NextLocation"
      line = line.replaceAll(RegExp(r'\)\s*\|\s*(?=\S)'), ') · ');

      // Collapse any remaining pipes into single spaces
      line = line.replaceAll(RegExp(r'\s*\|\s*'), ' ');
      line = line.replaceAll(RegExp(r'\s{2,}'), ' ').trim();

      if (line.isNotEmpty) {
        cleanedLines.add(line);
      }
    }

    return cleanedLines.join('\n');
  }

  /// Maps a SQLite game code (e.g. `scar`, `pla`, `fr-switch`) to a readable label.
  static String formatGameCode(String code, String lang) {
    final normalized = code.trim().toLowerCase();
    if (normalized.isEmpty) return '';
    final isDe = lang.trim().toLowerCase().startsWith('de');
    if (isDe) {
      return _gameLabelsDe[normalized] ?? _gameLabelsEn[normalized] ?? normalized.toUpperCase();
    }
    return _gameLabelsEn[normalized] ?? normalized.toUpperCase();
  }

  /// Returns `false` for empty strings and legacy `"No description available."` placeholders.
  static bool hasMeaningfulDescription(String desc) {
    final trimmed = desc.trim();
    if (trimmed.isEmpty) return false;
    return trimmed.toLowerCase() != 'no description available.';
  }
}
