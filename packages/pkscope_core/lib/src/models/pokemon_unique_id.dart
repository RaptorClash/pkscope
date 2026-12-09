import 'user_dex.dart';

/// Builds the canonical Pokémon `uniqueId` used across Local API, CLI, and Dex storage.
///
/// When [omitNormalSuffix] is `true` and [form] resolves to `'normal'` without a
/// [gender], returns `'${pokemonId}'` instead of `'${pokemonId}_normal'`.
String buildPokemonUniqueId({
  required int pokemonId,
  String form = 'normal',
  String? gender,
  bool omitNormalSuffix = false,
}) {
  final normForm = form.trim().isEmpty ? 'normal' : form.trim();
  final normGender = gender?.trim();
  if (normGender != null && normGender.isNotEmpty) {
    return '${pokemonId}_${normForm}_$normGender';
  }
  if (omitNormalSuffix && normForm == 'normal') {
    return '$pokemonId';
  }
  return '${pokemonId}_$normForm';
}

/// Canonical single-base form names that couple with bare species IDs
/// (e.g. `'1_normal'` <-> `'1'`, `'487_altered'` <-> `'487'`) for legacy compatibility.
const Set<String> canonicalBaseFormNames = {
  'normal',
  'altered',
  'incarnate',
  'land',
  'ordinary',
  'aria',
  'shield',
  'standard',
  'solo',
  'disguised',
  'amped',
  'midday',
  'baile',
  'single-strike',
  '50',
  'full-belly',
  'zero',
  'two-segment',
  'family-of-four',
};

/// Extracts the base ID from a potentially composite instance ID,
/// stripping optional `shiny:` prefixes and `__...` instance suffixes.
String getPokemonBaseId(String uniqueId) {
  if (uniqueId.isEmpty) return '';
  var clean = uniqueId;
  if (clean.startsWith('shiny:')) {
    clean = clean.substring(6);
  }
  final separatorIndex = clean.indexOf('__');
  if (separatorIndex != -1) {
    return clean.substring(0, separatorIndex);
  }
  return clean;
}

/// Checks whether [uniqueId] represents a fixed placeholder slot.
bool isPlaceholderUniqueId(String? uniqueId) {
  if (uniqueId == null || uniqueId.isEmpty) return false;
  var clean = uniqueId;
  if (clean.startsWith('shiny:')) {
    clean = clean.substring(6);
  }
  return clean == 'placeholder' ||
      clean.startsWith('placeholder__') ||
      clean.startsWith('placeholder') ||
      clean == 'empty_placeholder' ||
      clean.startsWith('empty_placeholder');
}

/// Checks whether the form suffix in [uniqueId] represents an independent
/// non-default form rather than a canonical base form.
bool isSecondaryPokemonForm(String uniqueId) {
  final clean = getPokemonBaseId(uniqueId);
  if (!clean.contains('_')) return false;
  final formName = clean.substring(clean.indexOf('_') + 1).toLowerCase();
  return !canonicalBaseFormNames.contains(formName);
}

/// Normalizes [uniqueId] to its canonical tracking key so dual representations
/// of the same base species (e.g. `'1_normal'` and `'1'`, or `'487_altered'`
/// and `'487'`) deduplicate to a single entry while secondary, gender, special,
/// move, and ability IDs remain distinct.
String normalizeCanonicalPokemonId(String uniqueId) {
  final baseId = getPokemonBaseId(uniqueId);
  if (baseId.isEmpty) return '';
  if (baseId.startsWith('move_') ||
      baseId.startsWith('ability_') ||
      baseId.contains('_special_')) {
    return baseId;
  }
  final isGenderVariant = baseId.endsWith('_m') || baseId.endsWith('_f');
  if (!isSecondaryPokemonForm(baseId) && !isGenderVariant) {
    return baseId.split('_').first;
  }
  return baseId;
}

/// Returns whether [uniqueId] is ignored in [dex], matching canonical base
/// aliases (e.g. `'1_normal'` <-> `'1'`) without ignoring secondary forms.
bool isCanonicalEntryIgnored(UserDex dex, String uniqueId) {
  if (uniqueId.isEmpty || dex.ignoredIds.isEmpty) return false;
  final baseId = getPokemonBaseId(uniqueId);
  if (dex.ignoredIds.contains(uniqueId) || dex.ignoredIds.contains(baseId)) {
    return true;
  }
  final isGenderVariant = baseId.endsWith('_m') || baseId.endsWith('_f');
  if (!isSecondaryPokemonForm(baseId) &&
      !isGenderVariant &&
      !baseId.startsWith('move_') &&
      !baseId.startsWith('ability_') &&
      !baseId.contains('_special_')) {
    final canonical = normalizeCanonicalPokemonId(baseId);
    for (final ignored in dex.ignoredIds) {
      if (normalizeCanonicalPokemonId(ignored) == canonical) {
        return true;
      }
    }
  }
  return false;
}

bool _isCanonicalSlotCaught(UserDex dex, String uniqueId) {
  if (uniqueId.isEmpty || isPlaceholderUniqueId(uniqueId)) return false;
  if (dex.caughtIds.contains(uniqueId)) return true;
  final cleanId = uniqueId.startsWith('shiny:') ? uniqueId.substring(6) : uniqueId;
  if (dex.caughtIds.contains(cleanId)) return true;

  final isComposite = cleanId.contains('__');
  final baseId = getPokemonBaseId(cleanId);
  final rawNumber = cleanId.split('_').first;
  final isGenderVariant = cleanId.endsWith('_m') || cleanId.endsWith('_f');

  if (!isComposite) {
    if (!isSecondaryPokemonForm(cleanId) &&
        !isGenderVariant &&
        (dex.caughtIds.contains(rawNumber) ||
            dex.caughtIds.contains('${rawNumber}_normal'))) {
      return true;
    }
    if (!cleanId.contains('_') &&
        dex.caughtIds.any((id) => id == cleanId || id.startsWith('${cleanId}_'))) {
      return true;
    }
    final prefix = '${cleanId}__';
    if (dex.caughtIds.any((id) => id.startsWith(prefix))) {
      return true;
    }
    if (!isSecondaryPokemonForm(cleanId) && !isGenderVariant) {
      final legacyPrefix = '${rawNumber}__';
      if (dex.caughtIds.any((id) => id.startsWith(legacyPrefix))) {
        return true;
      }
    }
    return false;
  }

  final rawBaseNumber = baseId.split('_').first;
  final isBaseGenderVariant = baseId.endsWith('_m') || baseId.endsWith('_f');
  final bool hasBaseCaught = dex.caughtIds.contains(baseId) ||
      (!isSecondaryPokemonForm(baseId) &&
          !isBaseGenderVariant &&
          (dex.caughtIds.contains(rawBaseNumber) ||
              dex.caughtIds.contains('${rawBaseNumber}_normal'))) ||
      (!baseId.contains('_') &&
          dex.caughtIds.any((id) => id == baseId || id.startsWith('${baseId}_')));

  if (!hasBaseCaught) {
    return false;
  }

  final prefix = '${baseId}__';
  if (dex.caughtIds.any((id) => id.startsWith(prefix))) {
    return false;
  }
  if (!isSecondaryPokemonForm(baseId) && !isBaseGenderVariant) {
    final legacyPrefix = '${rawBaseNumber}__';
    if (dex.caughtIds.any((id) => id.startsWith(legacyPrefix))) {
      return false;
    }
  }

  if (dex.customBoxes.isNotEmpty) {
    final allInstancesOfBase = dex.customBoxes
        .expand((b) => b.pokemonIds)
        .where((id) {
          if (isPlaceholderUniqueId(id)) return false;
          final b = getPokemonBaseId(id);
          final rawB = b.split('_').first;
          return b == baseId ||
              (rawB == rawBaseNumber &&
                  !isSecondaryPokemonForm(baseId) &&
                  !isSecondaryPokemonForm(b) &&
                  !isBaseGenderVariant &&
                  !(b.endsWith('_m') || b.endsWith('_f')));
        })
        .toList();

    if (allInstancesOfBase.isNotEmpty) {
      return allInstancesOfBase.first == cleanId;
    }
  }

  return true;
}

/// Pure-Dart caught count for [dex], deduplicating dual canonical IDs,
/// handling `moves_dex` / `abilities_dex`, ignoring `ignoredIds`, and
/// evaluating `customBoxes` slots consistently with `DexLogicHelper.getCaughtCount`.
int countUniqueDexCaught(UserDex dex) {
  if (dex.region == 'moves_dex') {
    return dex.caughtIds
        .where((id) => id.startsWith('move_') && !isCanonicalEntryIgnored(dex, id))
        .toSet()
        .length;
  }
  if (dex.region == 'abilities_dex') {
    return dex.caughtIds
        .where((id) => id.startsWith('ability_') && !isCanonicalEntryIgnored(dex, id))
        .toSet()
        .length;
  }
  if (dex.customBoxes.isNotEmpty) {
    return dex.customBoxes
        .expand((b) => b.pokemonIds)
        .where(
          (id) =>
              id.isNotEmpty &&
              !isPlaceholderUniqueId(id) &&
              !isCanonicalEntryIgnored(dex, id) &&
              _isCanonicalSlotCaught(dex, id),
        )
        .length;
  }
  return dex.caughtIds
      .map(normalizeCanonicalPokemonId)
      .where(
        (id) =>
            id.isNotEmpty &&
            !isPlaceholderUniqueId(id) &&
            !isCanonicalEntryIgnored(dex, id),
      )
      .toSet()
      .length;
}
