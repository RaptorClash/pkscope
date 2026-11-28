import 'package:pokevault_core/pokevault_core.dart';

/// Represents a single renderable Pokédex slot/row in the TUI, supporting base
/// species as well as gender, regional, Mega, Gigantamax, and other forms.
class TuiDexEntry {
  final Pokemon pokemon;
  final String uniqueId;
  final String displaySuffix;
  final int spriteId;
  final List<String> types;
  final bool isBaseNormal;

  const TuiDexEntry({
    required this.pokemon,
    required this.uniqueId,
    this.displaySuffix = '',
    required this.spriteId,
    required this.types,
    this.isBaseNormal = false,
  });

  String displayName(String pokeLang) => '${pokemon.getName(pokeLang)}$displaySuffix';

  bool isCaughtIn(UserDex dex) =>
      dex.caughtIds.contains(uniqueId) ||
      (isBaseNormal && dex.caughtIds.contains('${pokemon.id}_normal'));

  bool isShinyIn(UserDex dex) =>
      dex.shinyIds.contains(uniqueId) ||
      (isBaseNormal && dex.shinyIds.contains('${pokemon.id}_normal'));

  bool isAlphaIn(UserDex dex) =>
      dex.alphaIds.contains(uniqueId) ||
      (isBaseNormal && dex.alphaIds.contains('${pokemon.id}_normal'));
}

/// Expands a [UserDex] and its base Pokémon list into [TuiDexEntry] items
/// honoring `includeGenders`, `includeRegional`, `includeMega`, `includeGMax`, and `includeOther`.
class TuiDexEntryBuilder {
  TuiDexEntryBuilder._();

  static List<TuiDexEntry> buildEntries(UserDex dex, List<Pokemon> baseList) {
    final entries = <TuiDexEntry>[];
    final isMegaDex = dex.region == 'mega_dex';
    final isNational = dex.region == 'national_overall';

    for (final p in baseList) {
      if (p.forms.isEmpty) {
        if (isMegaDex) continue;
        if (dex.includeGenders && p.hasGenderDifferences) {
          entries.add(
            TuiDexEntry(
              pokemon: p,
              uniqueId: '${p.id}_m',
              displaySuffix: ' ♂',
              spriteId: p.id,
              types: const [],
            ),
          );
          entries.add(
            TuiDexEntry(
              pokemon: p,
              uniqueId: '${p.id}_f',
              displaySuffix: ' ♀',
              spriteId: p.id,
              types: const [],
            ),
          );
        } else {
          entries.add(
            TuiDexEntry(
              pokemon: p,
              uniqueId: '${p.id}',
              spriteId: p.id,
              types: const [],
              isBaseNormal: true,
            ),
          );
        }
        continue;
      }

      final sortedForms = List<PokemonForm>.from(p.forms)
        ..sort((a, b) => _formWeight(a.formType).compareTo(_formWeight(b.formType)));
      final hasExplicitGender = sortedForms.any(
        (f) => f.name == 'male' || f.name == 'female',
      );

      for (final form in sortedForms) {
        if (form.name == 'vc_glitch' && !dex.includeGlitch) continue;
        if (isMegaDex && form.formType != 'mega') continue;

        final isNativeRegional = _isNativeRegionalForm(form, dex.region);
        if (form.formType == 'normal' && !dex.includeRegional && !isMegaDex) {
          if (sortedForms.any((f) => _isNativeRegionalForm(f, dex.region))) {
            continue;
          }
        }
        if (form.formType == 'regional' && !dex.includeRegional && !isNativeRegional) {
          continue;
        }
        if (form.formType == 'mega' && !dex.includeMega && !isMegaDex) {
          continue;
        }
        if (form.formType == 'gmax' && !dex.includeGMax) continue;
        if (form.formType == 'other' && !dex.includeOther) {
          final isBase = form.name == 'normal' || sortedForms.first.name == form.name;
          if (!isBase) continue;
        }
        if (form.exclusiveRegions.isNotEmpty &&
            !isNational &&
            !form.exclusiveRegions.contains(dex.region)) {
          continue;
        }

        if (form.formType == 'normal' &&
            dex.includeGenders &&
            p.hasGenderDifferences &&
            !hasExplicitGender) {
          entries.add(
            TuiDexEntry(
              pokemon: p,
              uniqueId: '${p.id}_m',
              displaySuffix: ' ♂',
              spriteId: form.imageId > 0 ? form.imageId : p.id,
              types: form.types,
            ),
          );
          entries.add(
            TuiDexEntry(
              pokemon: p,
              uniqueId: '${p.id}_f',
              displaySuffix: ' ♀',
              spriteId: form.imageId > 0 ? form.imageId : p.id,
              types: form.types,
            ),
          );
          continue;
        }

        final isNormal = form.name == 'normal';
        final suffix = isNormal
            ? ''
            : (form.name == 'male'
                  ? ' ♂'
                  : (form.name == 'female'
                        ? ' ♀'
                        : ' (${_formatFormLabel(form.name)})'));
        entries.add(
          TuiDexEntry(
            pokemon: p,
            uniqueId: isNormal ? '${p.id}' : '${p.id}_${form.name}',
            displaySuffix: suffix,
            spriteId: form.imageId > 0 ? form.imageId : p.id,
            types: form.types,
            isBaseNormal: isNormal,
          ),
        );
      }
    }

    return entries;
  }

  static int _formWeight(String formType) => switch (formType) {
    'normal' => 0,
    'regional' => 1,
    'other' => 2,
    'mega' => 3,
    'gmax' => 4,
    _ => 5,
  };

  static bool _isNativeRegionalForm(PokemonForm form, String region) {
    if (form.formType != 'regional') return false;
    if (region.contains('alola') && form.name.contains('alola')) return true;
    if (region.contains('galar') && form.name.contains('galar')) return true;
    if (region.contains('hisui') && form.name.contains('hisui')) return true;
    if (region.contains('paldea') && form.name.contains('paldea')) return true;
    return false;
  }

  static String _formatFormLabel(String raw) {
    return raw
        .split('_')
        .where((s) => s.isNotEmpty)
        .map((s) => '${s[0].toUpperCase()}${s.substring(1)}')
        .join(' ');
  }
}
