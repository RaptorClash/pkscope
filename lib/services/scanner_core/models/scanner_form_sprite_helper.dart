import '../../../models/pokemon.dart';
import '../../../utils/dex_entry_builder.dart';
import '../../../utils/isolate_translator.dart';
import 'scanner_event.dart';

/// Selectable form option presented in focus chips and correction dialogs.
class ScannerFormOption {
  final String? formName;
  final String label;
  final int imageId;
  final String previewImageUrl;
  final bool isGenderVariant;

  const ScannerFormOption({
    required this.formName,
    required this.label,
    required this.imageId,
    required this.previewImageUrl,
    this.isGenderVariant = false,
  });
}

/// Shared sprite URL and localized label resolver for scanner events & UIs.
class ScannerFormSpriteHelper {
  const ScannerFormSpriteHelper._();

  static const String _officialArtworkBase =
      'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork';
  static const String _homeBase =
      'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home';

  /// Resolves the sprite URL for [event], respecting its detected `formName`,
  /// `formImageId`, `isShiny`, and PokeAPI HOME / Official-Artwork rules.
  static String resolveImageUrl(
    ScannerEvent event,
    Pokemon? pokemon, {
    bool forceShiny = false,
  }) {
    final pid = event.pokemonId;
    if (pid == null || pid <= 0) return '';
    return resolveImageUrlForForm(
      pokemonId: pid,
      pokemon: pokemon,
      formName: event.formName,
      formImageId: event.formImageId,
      isShiny: forceShiny || event.isShiny,
    );
  }

  /// Resolves a sprite URL for an arbitrary [pokemonId] and [formName].
  static String resolveImageUrlForForm({
    required int pokemonId,
    Pokemon? pokemon,
    String? formName,
    int? formImageId,
    bool isShiny = false,
  }) {
    final shinyPath = isShiny ? 'shiny/' : '';
    final normalizedForm = formName?.trim();

    if (normalizedForm == 'female') {
      final hasExplicitFemale =
          pokemon?.forms.any((f) => f.name == 'female') ?? false;
      if (!hasExplicitFemale) {
        final homeFemalePath = isShiny ? 'shiny/female' : 'female';
        return '$_homeBase/$homeFemalePath/$pokemonId.png';
      }
    }

    if (normalizedForm != null &&
        normalizedForm.isNotEmpty &&
        normalizedForm != 'normal' &&
        normalizedForm != 'male') {
      if (pokemonId == 172 && normalizedForm == 'spiky-eared') {
        return '$_officialArtworkBase/$shinyPath$pokemonId-$normalizedForm.png';
      }
      if (DexEntryBuilder.useHomeSpritesIds.contains(pokemonId)) {
        final isBaseForm =
            pokemon != null &&
            pokemon.forms.isNotEmpty &&
            pokemon.forms.first.name == normalizedForm;
        String formSuffix = '';
        if (!isBaseForm) {
          formSuffix = '-$normalizedForm';
          if (pokemonId == 774 && normalizedForm.contains('meteor')) {
            formSuffix = '-meteor';
          } else if (pokemonId == 718 && normalizedForm.contains('10')) {
            formSuffix = '-10';
          } else if (pokemonId == 718 && normalizedForm.contains('complete')) {
            formSuffix = '-complete';
          } else if (pokemonId == 201 && normalizedForm == 'a') {
            formSuffix = '';
          }
        }
        return '$_homeBase/$shinyPath$pokemonId$formSuffix.png';
      }
    }

    int targetImageId = formImageId ?? pokemonId;
    if (formImageId == null &&
        normalizedForm != null &&
        normalizedForm.isNotEmpty &&
        pokemon != null) {
      for (final f in pokemon.forms) {
        if (f.name == normalizedForm && f.imageId > 0) {
          targetImageId = f.imageId;
          break;
        }
      }
    }
    if (targetImageId <= 0) targetImageId = pokemonId;
    return '$_officialArtworkBase/$shinyPath$targetImageId.png';
  }

  /// Localized short display label for [event]'s active form (or empty string if default/none).
  static String resolveFormDisplayLabel(
    ScannerEvent event, {
    String languageCode = 'de',
  }) {
    final form = event.formName;
    if (form == null || form.isEmpty) return '';
    return resolveFormNameLabel(form, languageCode: languageCode);
  }

  /// Localized display label for a canonical [formName].
  static String resolveFormNameLabel(
    String formName, {
    String languageCode = 'de',
  }) {
    final lower = formName.toLowerCase();
    final isDe = languageCode.toLowerCase().startsWith('de');
    if (lower == 'male') {
      return isDe ? '♂ Männlich' : '♂ Male';
    }
    if (lower == 'female') {
      return isDe ? '♀ Weiblich' : '♀ Female';
    }
    if (lower == 'normal') {
      return isDe ? 'Normal' : 'Normal';
    }
    return IsolateTranslator(isDe ? 'de' : 'en').getFormDisplayName(formName);
  }

  /// Returns selectable form options for [pokemon], or an empty list if [pokemon]
  /// has only a single form and no visual gender differences.
  static List<ScannerFormOption> availableFormsFor(
    Pokemon? pokemon, {
    String languageCode = 'de',
    bool isShiny = false,
  }) {
    if (pokemon == null) return const [];
    final nonGlitchForms = pokemon.forms
        .where((f) => !f.name.contains('glitch'))
        .toList(growable: false);
    final hasExplicitGenderForms = nonGlitchForms.any(
      (f) => f.name == 'male' || f.name == 'female',
    );
    final hasSyntheticGender =
        pokemon.hasGenderDifferences && !hasExplicitGenderForms;

    if (nonGlitchForms.length <= 1 && !hasSyntheticGender) {
      return const [];
    }

    final options = <ScannerFormOption>[];
    final seenNames = <String>{};

    if (nonGlitchForms.isEmpty && hasSyntheticGender) {
      for (final g in const ['male', 'female']) {
        seenNames.add(g);
        options.add(
          ScannerFormOption(
            formName: g,
            label: resolveFormNameLabel(g, languageCode: languageCode),
            imageId: pokemon.id,
            previewImageUrl: resolveImageUrlForForm(
              pokemonId: pokemon.id,
              pokemon: pokemon,
              formName: g,
              formImageId: pokemon.id,
              isShiny: isShiny,
            ),
            isGenderVariant: true,
          ),
        );
      }
      return List.unmodifiable(options);
    }

    for (final form in nonGlitchForms) {
      if (form.formType == 'normal' && hasSyntheticGender) {
        for (final g in const ['male', 'female']) {
          if (seenNames.add(g)) {
            options.add(
              ScannerFormOption(
                formName: g,
                label: resolveFormNameLabel(g, languageCode: languageCode),
                imageId: pokemon.id,
                previewImageUrl: resolveImageUrlForForm(
                  pokemonId: pokemon.id,
                  pokemon: pokemon,
                  formName: g,
                  formImageId: pokemon.id,
                  isShiny: isShiny,
                ),
                isGenderVariant: true,
              ),
            );
          }
        }
        continue;
      }

      if (seenNames.add(form.name)) {
        options.add(
          ScannerFormOption(
            formName: form.name,
            label: resolveFormNameLabel(form.name, languageCode: languageCode),
            imageId: form.imageId > 0 ? form.imageId : pokemon.id,
            previewImageUrl: resolveImageUrlForForm(
              pokemonId: pokemon.id,
              pokemon: pokemon,
              formName: form.name,
              formImageId: form.imageId > 0 ? form.imageId : pokemon.id,
              isShiny: isShiny,
            ),
          ),
        );
      }
    }

    return options.length <= 1 ? const [] : List.unmodifiable(options);
  }
}
