import '../models/pokemon_unique_id.dart';
import '../models/user_dex.dart';

/// Represents a user's Dex that contains a specific Pokémon species/form,
/// together with its live tracking statuses and link relationship to a current Dex.
class CrossDexMembership {
  final UserDex dex;
  final String resolvedUniqueId;
  final bool isCaught;
  final bool isShiny;
  final bool isAlpha;
  final bool isLinkedFromCurrent;
  final bool isLinkedToCurrent;

  const CrossDexMembership({
    required this.dex,
    required this.resolvedUniqueId,
    required this.isCaught,
    required this.isShiny,
    required this.isAlpha,
    this.isLinkedFromCurrent = false,
    this.isLinkedToCurrent = false,
  });

  bool get isBidirectional => isLinkedFromCurrent && isLinkedToCurrent;
  bool get isLinked => isLinkedFromCurrent || isLinkedToCurrent;
}

/// Pure-Dart cross-Dex species resolution and status lookup helpers.
class CrossDexLookup {
  CrossDexLookup._();

  /// Returns whether [uniqueId] carries a gender suffix (`_m`, `_f`, `_male`, `_female`).
  static bool isGenderVariantId(String uniqueId) {
    final clean = getPokemonBaseId(uniqueId).toLowerCase();
    return clean.endsWith('_m') ||
        clean.endsWith('_f') ||
        clean.endsWith('_male') ||
        clean.endsWith('_female');
  }

  /// Strips a trailing gender suffix (`_m`, `_f`, `_male`, `_female`), if present.
  static String stripGenderSuffix(String uniqueId) {
    final clean = getPokemonBaseId(uniqueId);
    final lower = clean.toLowerCase();
    for (final suffix in const ['_female', '_male', '_f', '_m']) {
      if (lower.endsWith(suffix)) {
        return clean.substring(0, clean.length - suffix.length);
      }
    }
    return clean;
  }

  /// Extracts the numeric national Pokédex ID prefix from [uniqueId], or `null`.
  static int? extractPokemonNumber(String uniqueId) {
    final base = getPokemonBaseId(uniqueId);
    if (base.isEmpty ||
        base.startsWith('move_') ||
        base.startsWith('ability_') ||
        base.contains('_special_')) {
      return null;
    }
    final first = base.split('_').first;
    return int.tryParse(first);
  }

  /// Resolves which `uniqueId` corresponds to [sourceUniqueId] inside [dex].
  ///
  /// Matching rules:
  /// 1. Exact ID match inside [dex.customBoxes] (if custom boxes define the slot).
  /// 2. Species must exist in [regionPokemonIds] (or in `dex.customBoxes`).
  /// 3. Regional/Mega/GMax/Other forms require matching flags on [dex] unless
  ///    [matchBaseSpeciesForForms] is `true`, in which case it falls back to
  ///    `'${pokemonId}_normal'`.
  /// 4. Gender-specific IDs (`25_normal_f`, `25_f`, `25_female`) automatically
  ///    fall back to the base form (`25_normal`) when [dex.includeGenders] is `false`.
  ///
  /// Returns `null` if the Pokémon/form is not part of [dex].
  static String? resolveUniqueIdInDex({
    required UserDex dex,
    required String sourceUniqueId,
    required List<int> regionPokemonIds,
    bool matchBaseSpeciesForForms = false,
  }) {
    final clean = getPokemonBaseId(sourceUniqueId);
    if (clean.isEmpty || isPlaceholderUniqueId(clean)) return null;

    // 1. Check custom boxes directly for exact match or base match
    if (dex.customBoxes.isNotEmpty) {
      for (final box in dex.customBoxes) {
        for (final id in box.pokemonIds) {
          if (isPlaceholderUniqueId(id)) continue;
          if (id == sourceUniqueId || getPokemonBaseId(id) == clean) {
            return id;
          }
        }
      }
      // If gender variant and custom box has base form
      if (isGenderVariantId(clean)) {
        final noGender = stripGenderSuffix(clean);
        final numId = extractPokemonNumber(noGender);
        for (final box in dex.customBoxes) {
          for (final id in box.pokemonIds) {
            if (isPlaceholderUniqueId(id)) continue;
            final b = getPokemonBaseId(id);
            if (b == noGender || (numId != null && b == '${numId}_normal')) {
              return id;
            }
          }
        }
      }
      if (matchBaseSpeciesForForms) {
        final withoutGender =
            isGenderVariantId(clean) ? stripGenderSuffix(clean) : clean;
        if (isSecondaryPokemonForm(withoutGender)) {
          final numId = extractPokemonNumber(withoutGender);
          if (numId != null) {
            for (final box in dex.customBoxes) {
              for (final id in box.pokemonIds) {
                if (isPlaceholderUniqueId(id)) continue;
                final b = getPokemonBaseId(id);
                if (b == '${numId}_normal' || b == '$numId') {
                  return id;
                }
              }
            }
          }
        }
      }
    }

    final pokemonId = extractPokemonNumber(clean);
    if (pokemonId == null) return null;

    final inRegion = regionPokemonIds.contains(pokemonId);
    if (!inRegion) return null;

    final isGender = isGenderVariantId(clean);
    final withoutGender = isGender ? stripGenderSuffix(clean) : clean;
    final hasSecondaryForm = isSecondaryPokemonForm(withoutGender);

    // Special/secondary form (e.g. regional, mega, gmax, other)
    if (hasSecondaryForm) {
      final formPart = withoutGender.contains('_')
          ? withoutGender.substring(withoutGender.indexOf('_') + 1).toLowerCase()
          : '';
      final isMega = formPart.startsWith('mega');
      final isGMax = formPart.contains('gmax');
      final isRegional = formPart.contains('alola') ||
          formPart.contains('galar') ||
          formPart.contains('hisui') ||
          formPart.contains('paldea');

      final targetSupportsForm = (isMega && (dex.includeMega || dex.region == 'mega_dex')) ||
          (isGMax && dex.includeGMax) ||
          (isRegional && dex.includeRegional) ||
          (!isMega && !isGMax && !isRegional && dex.includeOther);

      if (targetSupportsForm) {
        if (isGender && dex.includeGenders) {
          return clean;
        }
        return withoutGender;
      }

      if (matchBaseSpeciesForForms) {
        return '${pokemonId}_normal';
      }
      return null;
    }

    // Standard base form (with optional gender suffix)
    if (isGender) {
      if (dex.includeGenders) {
        return clean;
      }
      return '${pokemonId}_normal';
    }

    return '${pokemonId}_normal';
  }

  /// Checks whether [id] is effectively marked inside [idList], handling
  /// canonical aliases like `'25'` <-> `'25_normal'` without collapsing
  /// secondary forms or gender variants.
  static bool isStatusSet(List<String> idList, String uniqueId) {
    if (idList.isEmpty || uniqueId.isEmpty) return false;
    final clean = getPokemonBaseId(uniqueId);
    if (idList.contains(uniqueId) || idList.contains(clean)) return true;

    final isGender = isGenderVariantId(clean);
    if (!isSecondaryPokemonForm(clean) && !isGender) {
      final numPart = clean.split('_').first;
      if (idList.contains(numPart) || idList.contains('${numPart}_normal')) {
        return true;
      }
    }
    return false;
  }

  /// Finds all [UserDex] instances containing [sourceUniqueId] (or [pokemonId]).
  static List<CrossDexMembership> findMemberships({
    required List<UserDex> allDexes,
    required Map<String, List<int>> allDexOrders,
    required String sourceUniqueId,
    String? currentDexId,
    bool Function(UserDex dex, String uniqueId)? isCaughtFn,
    bool Function(UserDex dex, String uniqueId)? isShinyFn,
    bool Function(UserDex dex, String uniqueId)? isAlphaFn,
  }) {
    final currentDex = currentDexId == null
        ? null
        : allDexes.where((d) => d.id == currentDexId).firstOrNull;
    final outgoingTargets =
        currentDex?.syncLinks.map((l) => l.targetDexId).toSet() ?? const <String>{};

    final results = <CrossDexMembership>[];
    for (final dex in allDexes) {
      final regionIds = allDexOrders[dex.region] ?? const <int>[];
      final resolved = resolveUniqueIdInDex(
        dex: dex,
        sourceUniqueId: sourceUniqueId,
        regionPokemonIds: regionIds,
        matchBaseSpeciesForForms: false,
      );
      if (resolved == null) continue;

      final linkedFromCurrent = outgoingTargets.contains(dex.id);
      final linkedToCurrent = currentDexId != null &&
          dex.syncLinks.any((l) => l.targetDexId == currentDexId);

      results.add(
        CrossDexMembership(
          dex: dex,
          resolvedUniqueId: resolved,
          isCaught: isCaughtFn != null
              ? isCaughtFn(dex, resolved)
              : isStatusSet(dex.caughtIds, resolved),
          isShiny: isShinyFn != null
              ? isShinyFn(dex, resolved)
              : isStatusSet(dex.shinyIds, resolved),
          isAlpha: isAlphaFn != null
              ? isAlphaFn(dex, resolved)
              : isStatusSet(dex.alphaIds, resolved),
          isLinkedFromCurrent: linkedFromCurrent,
          isLinkedToCurrent: linkedToCurrent,
        ),
      );
    }
    return results;
  }
}
