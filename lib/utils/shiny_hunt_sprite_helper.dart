import 'package:pkscope_core/pkscope_core.dart' show ShinyTargetOddsHelper;

import '../models/pokemon.dart';

/// Describes a single sprite image with an optional fallback URL.
class ShinyHuntSpriteDescriptor {
  final String primaryUrl;
  final String? fallbackUrl;

  const ShinyHuntSpriteDescriptor({
    required this.primaryUrl,
    this.fallbackUrl,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ShinyHuntSpriteDescriptor &&
          primaryUrl == other.primaryUrl &&
          fallbackUrl == other.fallbackUrl;

  @override
  int get hashCode => Object.hash(primaryUrl, fallbackUrl);
}

/// Resolves gender- and form-aware pixel/artwork sprite descriptors for Shiny Hunts.
class ShinyHuntSpriteHelper {
  ShinyHuntSpriteHelper._();

  static const String _base =
      'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon';

  static ShinyHuntSpriteDescriptor _spriteById(
    int spriteId, {
    bool isShiny = true,
    bool useArtwork = false,
  }) {
    final shinyPath = isShiny ? 'shiny/' : '';
    if (useArtwork) {
      return ShinyHuntSpriteDescriptor(
        primaryUrl: '$_base/other/official-artwork/$shinyPath$spriteId.png',
        fallbackUrl: '$_base/$shinyPath$spriteId.png',
      );
    }
    return ShinyHuntSpriteDescriptor(
      primaryUrl: '$_base/$shinyPath$spriteId.png',
      fallbackUrl: isShiny ? '$_base/$spriteId.png' : null,
    );
  }

  /// Resolves the male sprite descriptor for [pokemonId].
  static ShinyHuntSpriteDescriptor resolveMaleSprite(
    int pokemonId, {
    Pokemon? pokemon,
    bool isShiny = true,
    bool useArtwork = false,
  }) {
    final maleForm = pokemon?.forms
        .where((f) => f.name.trim().toLowerCase() == 'male')
        .firstOrNull;
    final maleId =
        (maleForm != null && maleForm.imageId > 0) ? maleForm.imageId : pokemonId;
    return _spriteById(maleId, isShiny: isShiny, useArtwork: useArtwork);
  }

  /// Resolves the female sprite descriptor for [pokemonId].
  ///
  /// Uses the separate form `imageId` when present (e.g. Meowstic #678 -> 10025),
  /// and otherwise uses PokéAPI's `female/` sprite path (e.g. Frillish #592, Unfezant #521).
  static ShinyHuntSpriteDescriptor resolveFemaleSprite(
    int pokemonId, {
    Pokemon? pokemon,
    bool isShiny = true,
    bool useArtwork = false,
  }) {
    final femaleForm = pokemon?.forms
        .where((f) => f.name.trim().toLowerCase() == 'female')
        .firstOrNull;
    if (femaleForm != null &&
        femaleForm.imageId > 0 &&
        femaleForm.imageId != pokemonId) {
      return _spriteById(
        femaleForm.imageId,
        isShiny: isShiny,
        useArtwork: useArtwork,
      );
    }
    final femalePath = isShiny ? 'shiny/female/' : 'female/';
    if (useArtwork) {
      return ShinyHuntSpriteDescriptor(
        primaryUrl: '$_base/other/home/$femalePath$pokemonId.png',
        fallbackUrl: '$_base/$femalePath$pokemonId.png',
      );
    }
    return ShinyHuntSpriteDescriptor(
      primaryUrl: '$_base/$femalePath$pokemonId.png',
      fallbackUrl: '$_base/other/home/$femalePath$pokemonId.png',
    );
  }

  /// Resolves a sprite descriptor for a specific form name.
  static ShinyHuntSpriteDescriptor resolveFormSprite(
    int pokemonId,
    String formName, {
    Pokemon? pokemon,
    bool isShiny = true,
    bool useArtwork = false,
  }) {
    final norm = formName.trim().toLowerCase();
    if (norm == 'male') {
      return resolveMaleSprite(
        pokemonId,
        pokemon: pokemon,
        isShiny: isShiny,
        useArtwork: useArtwork,
      );
    }
    if (norm == 'female') {
      return resolveFemaleSprite(
        pokemonId,
        pokemon: pokemon,
        isShiny: isShiny,
        useArtwork: useArtwork,
      );
    }
    final form = pokemon?.forms
        .where((f) => f.name.trim().toLowerCase() == norm)
        .firstOrNull;
    if (form != null && form.imageId > 0 && form.imageId != pokemonId) {
      return _spriteById(
        form.imageId,
        isShiny: isShiny,
        useArtwork: useArtwork,
      );
    }
    if (norm.isNotEmpty && norm != 'normal') {
      final shinyPath = isShiny ? 'shiny/' : '';
      var formSuffix = '-$norm';
      if (pokemonId == 201 && norm == 'a') {
        formSuffix = '';
      } else if (pokemonId == 774 && norm.contains('meteor')) {
        formSuffix = '-meteor';
      } else if (pokemonId == 718 && norm.contains('10')) {
        formSuffix = '-10';
      } else if (pokemonId == 718 && norm.contains('complete')) {
        formSuffix = '-complete';
      }
      return ShinyHuntSpriteDescriptor(
        primaryUrl: '$_base/other/home/$shinyPath$pokemonId$formSuffix.png',
        fallbackUrl: '$_base/$shinyPath$pokemonId.png',
      );
    }
    return _spriteById(pokemonId, isShiny: isShiny, useArtwork: useArtwork);
  }

  /// Resolves one or more sprites reflecting the selected target gender and/or forms.
  static List<ShinyHuntSpriteDescriptor> resolveSprites({
    required int pokemonId,
    Pokemon? pokemon,
    String? targetGender,
    List<String> targetForms = const [],
    int? pokemonFormId,
    bool isShiny = true,
    bool useArtwork = false,
  }) {
    final cleanedForms = targetForms
        .map((f) => f.trim())
        .where((f) => f.isNotEmpty && f.toLowerCase() != 'any')
        .toList();

    final hasGenderVisuals = (pokemon?.hasGenderDifferences == true) ||
        ShinyTargetOddsHelper.genderCoupledSpeciesIds.contains(pokemonId);

    if (cleanedForms.length > 1) {
      final seen = <String>{};
      final result = <ShinyHuntSpriteDescriptor>[];
      for (final f in cleanedForms) {
        final desc = resolveFormSprite(
          pokemonId,
          f,
          pokemon: pokemon,
          isShiny: isShiny,
          useArtwork: useArtwork,
        );
        if (seen.add(desc.primaryUrl)) {
          result.add(desc);
        }
      }
      return result;
    }

    if (cleanedForms.length == 1) {
      final single = cleanedForms.first.toLowerCase();
      if (single == 'female') {
        return [
          resolveFemaleSprite(
            pokemonId,
            pokemon: pokemon,
            isShiny: isShiny,
            useArtwork: useArtwork,
          ),
        ];
      }
      if (single == 'male') {
        return [
          resolveMaleSprite(
            pokemonId,
            pokemon: pokemon,
            isShiny: isShiny,
            useArtwork: useArtwork,
          ),
        ];
      }
      if (!(single == 'normal' && hasGenderVisuals)) {
        return [
          resolveFormSprite(
            pokemonId,
            cleanedForms.first,
            pokemon: pokemon,
            isShiny: isShiny,
            useArtwork: useArtwork,
          ),
        ];
      }
    }

    if (hasGenderVisuals) {
      final g = targetGender?.trim().toLowerCase();
      if (g == 'male') {
        return [
          resolveMaleSprite(
            pokemonId,
            pokemon: pokemon,
            isShiny: isShiny,
            useArtwork: useArtwork,
          ),
        ];
      }
      if (g == 'female') {
        return [
          resolveFemaleSprite(
            pokemonId,
            pokemon: pokemon,
            isShiny: isShiny,
            useArtwork: useArtwork,
          ),
        ];
      }
      return [
        resolveMaleSprite(
          pokemonId,
          pokemon: pokemon,
          isShiny: isShiny,
          useArtwork: useArtwork,
        ),
        resolveFemaleSprite(
          pokemonId,
          pokemon: pokemon,
          isShiny: isShiny,
          useArtwork: useArtwork,
        ),
      ];
    }

    final effectiveId =
        (pokemonFormId != null && pokemonFormId > 0) ? pokemonFormId : pokemonId;
    return [_spriteById(effectiveId, isShiny: isShiny, useArtwork: useArtwork)];
  }
}
