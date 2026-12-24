import '../models/offline_image_models.dart';
import '../models/pokemon.dart';
import '../models/user_dex.dart';
import '../utils/dex_entry_builder.dart';
import 'offline_image_store.dart';

/// Builds deduplicated offline image catalogs and calibrated size estimates.
class OfflineImageCatalog {
  static const String _base = OfflineImageStore.pokeApiSpritesPrefix;

  // Measured real PokeAPI sprite averages (HEAD sampled against pokedex.sqlite v33).
  static const int defaultBytesOfficialArtwork = 129740; // ~126.7 KB
  static const int defaultBytesOfficialArtworkShiny = 139366; // ~136.1 KB
  static const int defaultBytesHomeArtwork = 104755; // ~102.3 KB
  static const int defaultBytesPixelSprite = 1434; // ~1.4 KB
  static const int defaultBytesItemSprite = 307; // ~0.3 KB

  /// Item sprites used in Catch Rate calculator, ball selectors, and special strategies.
  static const List<String> itemSpriteIds = [
    'poke-ball',
    'great-ball',
    'ultra-ball',
    'master-ball',
    'safari-ball',
    'fast-ball',
    'level-ball',
    'lure-ball',
    'heavy-ball',
    'love-ball',
    'friend-ball',
    'moon-ball',
    'sport-ball',
    'net-ball',
    'dive-ball',
    'nest-ball',
    'timer-ball',
    'repeat-ball',
    'luxury-ball',
    'dusk-ball',
    'heal-ball',
    'quick-ball',
    'dream-ball',
    'beast-ball',
    'premier-ball',
    'leaden-ball',
    'gigaton-ball',
    'feather-ball',
    'wing-ball',
    'jet-ball',
    'origin-ball',
    'razz-berry',
    'silver-razz-berry',
    'golden-razz-berry',
  ];

  static void _addEntry(
    Map<String, OfflineImageEntry> out,
    String url, {
    String? fallbackUrl,
  }) {
    final rel = OfflineImageStore.urlToRelativePath(url);
    if (rel == null || out.containsKey(rel)) return;
    out[rel] = OfflineImageEntry(
      url: url,
      fallbackUrl: fallbackUrl,
      relativePath: rel,
      category: OfflineImageStore.classifyRelativePath(rel),
    );
  }

  /// Collects all unique artwork, form, gender, pixel sprite, and item URLs.
  static List<OfflineImageEntry> collectAll(
    List<Pokemon> allPokemon, {
    List<Map<String, dynamic>> specialObtainables = const [],
  }) {
    final map = <String, OfflineImageEntry>{};
    for (final cat in OfflineImageCategory.values) {
      for (final e in collectForCategory(
        cat,
        allPokemon,
        specialObtainables: specialObtainables,
      )) {
        map.putIfAbsent(e.relativePath, () => e);
      }
    }
    return map.values.toList(growable: false);
  }

  /// Collects deduplicated entries for a single [category].
  static List<OfflineImageEntry> collectForCategory(
    OfflineImageCategory category,
    List<Pokemon> allPokemon, {
    List<Map<String, dynamic>> specialObtainables = const [],
  }) {
    final map = <String, OfflineImageEntry>{};
    switch (category) {
      case OfflineImageCategory.normalArtwork:
        _collectArtwork(map, allPokemon, isShiny: false);
        break;
      case OfflineImageCategory.shinyArtwork:
        _collectArtwork(map, allPokemon, isShiny: true);
        break;
      case OfflineImageCategory.pixelSpritesAndItems:
        _collectPixelSpritesAndItems(map, allPokemon);
        break;
    }
    return map.values.toList(growable: false);
  }

  static void _collectArtwork(
    Map<String, OfflineImageEntry> map,
    List<Pokemon> allPokemon, {
    required bool isShiny,
  }) {
    final shinyPath = isShiny ? 'shiny/' : '';
    final femalePath = isShiny ? 'shiny/female' : 'female';

    for (final p in allPokemon) {
      final fallback = '${_base}pokemon/$shinyPath${p.id}.png';
      _addEntry(
        map,
        '${_base}pokemon/other/official-artwork/$shinyPath${p.id}.png',
        fallbackUrl: fallback,
      );

      if (p.hasGenderDifferences) {
        final hasExplicitMale = p.forms.any((f) => f.name == 'male');
        final hasExplicitFemale = p.forms.any((f) => f.name == 'female');
        _addEntry(
          map,
          '${_base}pokemon/other/home/$shinyPath${p.id}${hasExplicitMale ? '-male' : ''}.png',
          fallbackUrl: fallback,
        );
        _addEntry(
          map,
          '${_base}pokemon/other/home/$femalePath/${p.id}.png',
          fallbackUrl: fallback,
        );
        if (hasExplicitFemale) {
          _addEntry(
            map,
            '${_base}pokemon/other/home/$shinyPath${p.id}-female.png',
            fallbackUrl: '${_base}pokemon/$shinyPath${p.id}-female.png',
          );
        }
      }

      for (final form in p.forms) {
        if (p.id == 172 && form.name == 'spiky-eared') {
          _addEntry(
            map,
            '${_base}pokemon/other/official-artwork/$shinyPath${p.id}-${form.name}.png',
            fallbackUrl: fallback,
          );
        }
        if (form.imageId > 0 && form.imageId != p.id) {
          final formFallback = '${_base}pokemon/$shinyPath${form.imageId}.png';
          _addEntry(
            map,
            '${_base}pokemon/other/official-artwork/$shinyPath${form.imageId}.png',
            fallbackUrl: formFallback,
          );
        }
        if (DexEntryBuilder.useHomeSpritesIds.contains(p.id) &&
            form.name.isNotEmpty &&
            form.name != 'normal') {
          var formSuffix = '-${form.name}';
          if (p.id == 774 && form.name.contains('meteor')) formSuffix = '-meteor';
          if (p.id == 718 && form.name.contains('10')) formSuffix = '-10';
          if (p.id == 718 && form.name.contains('complete')) formSuffix = '-complete';
          if (p.id == 201 && form.name == 'a') formSuffix = '';
          _addEntry(
            map,
            '${_base}pokemon/other/home/$shinyPath${p.id}$formSuffix.png',
            fallbackUrl: fallback,
          );
        }
      }
    }
  }

  static void _collectPixelSpritesAndItems(
    Map<String, OfflineImageEntry> map,
    List<Pokemon> allPokemon,
  ) {
    for (final p in allPokemon) {
      _addEntry(map, '${_base}pokemon/${p.id}.png');
      _addEntry(map, '${_base}pokemon/shiny/${p.id}.png');
      if (p.hasGenderDifferences) {
        final hasExplicitFemale = p.forms.any((f) => f.name == 'female');
        if (hasExplicitFemale) {
          _addEntry(map, '${_base}pokemon/${p.id}-female.png');
          _addEntry(map, '${_base}pokemon/shiny/${p.id}-female.png');
        } else {
          _addEntry(map, '${_base}pokemon/female/${p.id}.png');
          _addEntry(map, '${_base}pokemon/shiny/female/${p.id}.png');
        }
      }
      for (final form in p.forms) {
        if (form.imageId > 0 && form.imageId != p.id) {
          _addEntry(map, '${_base}pokemon/${form.imageId}.png');
          _addEntry(map, '${_base}pokemon/shiny/${form.imageId}.png');
        }
      }
    }
    for (final itemId in itemSpriteIds) {
      _addEntry(map, '${_base}items/$itemId.png');
    }
  }

  /// Collects the exact deduplicated images rendered for a single [UserDex].
  static List<OfflineImageEntry> collectForDex(
    UserDex dex,
    List<Pokemon> allPokemon,
    List<Map<String, dynamic>> specialObtainables,
  ) {
    if (allPokemon.isEmpty) return const [];
    final entries = DexEntryBuilder.buildDisplayEntries(
      dex,
      allPokemon,
      specialObtainables,
    );
    final shinyPath = dex.isShinyDex ? 'shiny/' : '';
    final map = <String, OfflineImageEntry>{};
    for (final e in entries) {
      final fallback = '${_base}pokemon/$shinyPath${e.pokemon.id}.png';
      _addEntry(map, e.imageUrl, fallbackUrl: fallback);
    }
    return map.values.toList(growable: false);
  }

  /// Collects all unique relative paths referenced by [allDexes] (for cleanup).
  static Set<String> collectReferencedPaths(
    List<UserDex> allDexes,
    List<Pokemon> allPokemon,
    List<Map<String, dynamic>> specialObtainables,
  ) {
    final paths = <String>{};
    for (final dex in allDexes) {
      for (final entry in collectForDex(dex, allPokemon, specialObtainables)) {
        paths.add(entry.relativePath);
        if (entry.fallbackUrl != null) {
          final fbRel = OfflineImageStore.urlToRelativePath(entry.fallbackUrl!);
          if (fbRel != null) paths.add(fbRel);
        }
      }
    }
    for (final itemId in itemSpriteIds) {
      paths.add('items/$itemId.png');
    }
    return paths;
  }

  /// Estimates missing count and calibrated byte size for [entries] given [store].
  static OfflineDownloadEstimate estimateDownload(
    List<OfflineImageEntry> entries,
    OfflineImageStore store, {
    OfflineStorageStats? stats,
  }) {
    if (entries.isEmpty) return OfflineDownloadEstimate.empty;
    int alreadyLocal = 0;
    int unavailable = 0;
    int missing = 0;
    double estimatedBytes = 0;

    final avgNormal = stats?.averageBytesFor(OfflineImageCategory.normalArtwork);
    final avgShiny = stats?.averageBytesFor(OfflineImageCategory.shinyArtwork);
    final avgSprite =
        stats?.averageBytesFor(OfflineImageCategory.pixelSpritesAndItems);

    for (final entry in entries) {
      if (store.hasRelativePath(entry.relativePath)) {
        alreadyLocal++;
        continue;
      }
      if (store.isUnavailable(entry.relativePath)) {
        unavailable++;
        continue;
      }
      missing++;
      estimatedBytes += _estimateEntryBytes(
        entry,
        avgNormal: avgNormal,
        avgShiny: avgShiny,
        avgSprite: avgSprite,
      );
    }

    return OfflineDownloadEstimate(
      totalCount: entries.length,
      alreadyLocalCount: alreadyLocal,
      unavailableCount: unavailable,
      missingCount: missing,
      estimatedMissingBytes: estimatedBytes.round(),
    );
  }

  static double _estimateEntryBytes(
    OfflineImageEntry entry, {
    double? avgNormal,
    double? avgShiny,
    double? avgSprite,
  }) {
    final rel = entry.relativePath.toLowerCase();
    switch (entry.category) {
      case OfflineImageCategory.normalArtwork:
        if (avgNormal != null && avgNormal > 0) return avgNormal;
        if (rel.contains('/other/home/')) return defaultBytesHomeArtwork.toDouble();
        return defaultBytesOfficialArtwork.toDouble();
      case OfflineImageCategory.shinyArtwork:
        if (avgShiny != null && avgShiny > 0) return avgShiny;
        if (rel.contains('/other/home/')) return defaultBytesHomeArtwork.toDouble();
        return defaultBytesOfficialArtworkShiny.toDouble();
      case OfflineImageCategory.pixelSpritesAndItems:
        if (avgSprite != null && avgSprite > 0) return avgSprite;
        if (rel.startsWith('items/')) return defaultBytesItemSprite.toDouble();
        return defaultBytesPixelSprite.toDouble();
    }
  }
}
