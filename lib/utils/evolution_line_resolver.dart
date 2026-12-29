import '../models/dex_view_models.dart';

/// Resolves evolution lines from in-memory [DexDisplayEntry] lists using
/// `pokemon.evolutionChainId` and smart form-family matching.
class EvolutionLineResolver {
  const EvolutionLineResolver._();

  static const Set<String> _regionalFamilies = {
    'alola',
    'galar',
    'hisui',
    'paldea',
  };

  /// Classifies a [DexDisplayEntry] into a form family token:
  /// `'alola'`, `'galar'`, `'hisui'`, `'paldea'`, `'mega'`, `'gmax'`, or `'base'`.
  static String classifyFormFamily(DexDisplayEntry entry) {
    final uid = entry.uniqueId.split('__').first.toLowerCase();
    final formName = (entry.resolvedForm?.name ?? '').toLowerCase();
    final formType = (entry.resolvedForm?.formType ?? '').toLowerCase();
    final suffix = entry.displaySuffix.toLowerCase();
    final combined = '$uid $formName $formType $suffix';

    for (final region in _regionalFamilies) {
      if (combined.contains(region)) return region;
    }
    if (formType == 'mega' ||
        uid.contains('_mega') ||
        formName.contains('mega') ||
        suffix.contains('mega')) {
      return 'mega';
    }
    if (formType == 'gmax' ||
        uid.contains('_gmax') ||
        formName.contains('gmax') ||
        combined.contains('gigantamax')) {
      return 'gmax';
    }
    return 'base';
  }

  /// Resolves the evolution line belonging to [seed] within [allDexEntries].
  ///
  /// - Standard seeds resolve all standard (`base`) entries in the chain.
  /// - Regional seeds (`alola`/`galar`/`hisui`/`paldea`) resolve matching
  ///   regional entries PLUS base-form members of the chain that do not have
  ///   an entry in that regional family (e.g. Pichu → Pikachu → Alolan Raichu).
  /// - Mega/Gmax seeds resolve the base line plus the seed itself.
  static List<DexDisplayEntry> resolveEvolutionLine(
    DexDisplayEntry seed,
    List<DexDisplayEntry> allDexEntries,
  ) {
    if (seed.uniqueId.isEmpty || seed.isPlaceholder) {
      return const [];
    }

    final chainId = seed.pokemon.evolutionChainId;
    if (chainId <= 0) {
      return [seed];
    }

    final chainEntries = allDexEntries
        .where(
          (e) =>
              e.uniqueId.isNotEmpty &&
              !e.isPlaceholder &&
              e.pokemon.evolutionChainId == chainId,
        )
        .toList();

    if (chainEntries.isEmpty) {
      return [seed];
    }

    final seedFamily = classifyFormFamily(seed);
    final result = <DexDisplayEntry>[];
    final seenIds = <String>{};

    void addUnique(DexDisplayEntry entry) {
      if (seenIds.add(entry.uniqueId)) {
        result.add(entry);
      }
    }

    if (_regionalFamilies.contains(seedFamily)) {
      final speciesWithRegional = <int>{};
      for (final e in chainEntries) {
        if (classifyFormFamily(e) == seedFamily) {
          speciesWithRegional.add(e.pokemon.id);
        }
      }

      for (final e in chainEntries) {
        final fam = classifyFormFamily(e);
        if (fam == seedFamily) {
          addUnique(e);
        } else if (fam == 'base' && !speciesWithRegional.contains(e.pokemon.id)) {
          addUnique(e);
        }
      }
    } else if (seedFamily == 'mega' || seedFamily == 'gmax') {
      for (final e in chainEntries) {
        if (classifyFormFamily(e) == 'base' || e.uniqueId == seed.uniqueId) {
          addUnique(e);
        }
      }
    } else {
      for (final e in chainEntries) {
        if (classifyFormFamily(e) == 'base') {
          addUnique(e);
        }
      }
    }

    if (result.isEmpty) {
      addUnique(seed);
    }

    return result;
  }

  /// Computes the deduplicated union of evolution lines for all [selected] entries.
  static List<DexDisplayEntry> resolveForSelection(
    Iterable<DexDisplayEntry> selected,
    List<DexDisplayEntry> allDexEntries,
  ) {
    final result = <DexDisplayEntry>[];
    final seenIds = <String>{};
    for (final seed in selected) {
      for (final entry in resolveEvolutionLine(seed, allDexEntries)) {
        if (seenIds.add(entry.uniqueId)) {
          result.add(entry);
        }
      }
    }
    return result;
  }
}
