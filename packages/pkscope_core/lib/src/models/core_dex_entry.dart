import 'event_distribution.dart';
import 'pokemon.dart';
import 'special_game_helper.dart';
import 'user_dex.dart';

/// Represents a single renderable Pokédex slot/row across CLI & TUI, supporting base
/// species as well as gender, regional, Mega, Gigantamax, and other forms.
class CoreDexEntry {
  final Pokemon pokemon;
  final String uniqueId;
  final String displaySuffix;
  final int spriteId;
  final List<String> types;
  final bool isBaseNormal;

  const CoreDexEntry({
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

/// Expands a [UserDex] and its base Pokémon list into [CoreDexEntry] items
/// honoring `includeGenders`, `includeRegional`, `includeMega`, `includeGMax`, `includeOther`, and `includeGlitch`.
class CoreDexEntryBuilder {
  CoreDexEntryBuilder._();

  static List<CoreDexEntry> buildEntries(
    UserDex dex,
    List<Pokemon> baseList, {
    List<EventDistribution> eventDistributions = const [],
    List<Map<String, dynamic>> specialObtainables = const [],
    String language = 'en',
  }) {
    final entries = <CoreDexEntry>[];
    final dexGen = getMaxGenForDex(dex.region);
    final isMegaDex = dex.region == 'mega_dex';
    final isNational = dex.region == 'national_overall';
    final isGlitchDex = dex.region == 'glitch_dex';
    final isEventDex = dex.region == 'event_dex';
    final isTradesDex = dex.region == 'trades_dex';
    final isGiftsDex = dex.region == 'gifts_dex';
    final isUnderleveledDex = dex.region == 'underleveled_dex';

    CoreDexEntry? toEventEntry(EventDistribution ev) {
      final p = baseList.where((poke) => poke.id == ev.pokemonId).firstOrNull;
      final fallback = p ??
          Pokemon(
            id: ev.pokemonId,
            nameDe: ev.titleDe.isNotEmpty ? ev.titleDe : '#${ev.pokemonId}',
            nameEn: ev.titleEn.isNotEmpty ? ev.titleEn : '#${ev.pokemonId}',
            hasGenderDifferences: false,
            genderRate: -1,
            captureRate: 3,
            evolutionChainId: -1,
            eggGroups: const [],
            weight: 0,
            speed: 0,
            forms: const [],
          );
      return CoreDexEntry(
        pokemon: fallback,
        uniqueId: ev.dexUniqueId,
        displaySuffix: ' [${ev.regionCode}/${ev.effectiveLifecycleStatus()}] ${ev.localizedTitle(language)}',
        spriteId: fallback.id,
        types: fallback.forms.isNotEmpty ? fallback.forms.first.types : const [],
      );
    }

    if (isEventDex) {
      final filtered = eventDistributions.where(
        (ev) => ev.matchesFilters(
          regions: dex.eventRegions,
          categories: dex.eventCategories,
          types: dex.eventTypes,
        ),
      );
      final ordered = dex.eventViewMode == 'by_pokemon'
          ? (filtered.toList()
            ..sort((a, b) {
              final c = a.pokemonId.compareTo(b.pokemonId);
              return c != 0 ? c : a.generation.compareTo(b.generation);
            }))
          : filtered.toList();
      for (final ev in ordered) {
        final item = toEventEntry(ev);
        if (item != null) entries.add(item);
      }
      return entries;
    }

    void appendSpecialObtainables({
      required String? forcedObtainType,
      required bool applyGameFilter,
      required bool applyDexRegionFilter,
    }) {
      if (specialObtainables.isEmpty) return;
      final pokemonById = {for (final p in baseList) p.id: p};
      final seenSpecial = <String>{};
      final tradesLabel = SpecialGameHelper.tradeLabel(language);
      final giftsLabel = SpecialGameHelper.giftLabel(language);

      for (final spec in specialObtainables) {
        final obtainType = spec['obtain_type']?.toString() ?? '';
        if (forcedObtainType != null) {
          if (obtainType != forcedObtainType) continue;
        } else {
          if (obtainType == 'trade' && !dex.includeTrades) continue;
          if (obtainType == 'gift' && !dex.includeGifts) continue;
          if (obtainType == 'underleveled' && !dex.includeUnderleveled) {
            continue;
          }
          if (obtainType != 'trade' &&
              obtainType != 'gift' &&
              obtainType != 'underleveled') {
            continue;
          }
        }

        final gameVer = spec['game_version']?.toString() ?? '';
        if (applyGameFilter &&
            !SpecialGameHelper.doesSpecialObtainableMatchGameFilter(
              gameVer,
              dex.specialGames,
            )) {
          continue;
        }
        if (applyDexRegionFilter &&
            !SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
              gameVer,
              dex.region,
            )) {
          continue;
        }

        final pId = (spec['pokemon_id'] as num?)?.toInt() ?? -1;
        final p = pokemonById[pId];
        if (p == null) continue;

        final sId = (spec['id'] as num?)?.toInt() ?? -1;
        final isN = (spec['is_n_pokemon'] as num?)?.toInt() ?? 0;
        var specType = obtainType;
        var specForm = spec['form']?.toString() ?? 'normal';
        final method = spec['method']?.toString().trim().toLowerCase() ?? '';
        final isUnderleveled = obtainType == 'underleveled';

        if (!isUnderleveled) {
          if (isN == 1) specType = 'n';
          final gvLower = gameVer.toLowerCase().replaceAll('’', "'");
          if (gvLower.contains("let's go") && obtainType == 'trade') {
            specForm = 'alola';
          }
          if (gvLower.contains('colosseum')) {
            specType = 'colosseum';
          }
          if (gvLower.contains('xd') || gvLower.contains('gale of darkness')) {
            specType = 'xd';
          }
        }

        final specGameKey = SpecialGameHelper.normalizeGameKey(gameVer);
        final specRegion = SpecialGameHelper.getRegionForGameKey(specGameKey);
        final dedupKey = SpecialGameHelper.buildDedupKey(
          pokemonId: pId,
          obtainType: obtainType,
          form: specForm,
          specType: specType,
          gameKey: specGameKey,
          method: isUnderleveled ? method : '',
        );
        if (!seenSpecial.add(dedupKey)) continue;

        final matchedForm = p.forms
                .where((f) => f.name.toLowerCase() == specForm.toLowerCase())
                .firstOrNull ??
            (p.forms.isNotEmpty ? p.forms.first : null);
        final formPrefix = (matchedForm != null &&
                matchedForm.name.toLowerCase() != 'normal')
            ? ' (${_formatFormLabel(matchedForm.name)})'
            : '';
        String suffix;
        if (isUnderleveled) {
          final lvl = (spec['level'] as num?)?.toInt() ?? 0;
          final lvlMax = (spec['level_max'] as num?)?.toInt() ?? 0;
          final lvlStr = SpecialGameHelper.formatLevelRange(lvl, lvlMax);
          final methodPart = (method.isNotEmpty && method != 'wild')
              ? ', ${SpecialGameHelper.underleveledMethodLabel(method, language)}'
              : '';
          suffix = lvlStr.isNotEmpty
              ? '$formPrefix ($lvlStr – $gameVer$methodPart)'
              : '$formPrefix ($gameVer$methodPart)';
        } else {
          suffix = isN == 1
              ? "$formPrefix (N's Pokémon)"
              : (obtainType == 'trade'
                  ? '$formPrefix ($tradesLabel - $gameVer)'
                  : '$formPrefix ($giftsLabel - $gameVer)');
        }
        final spriteId =
            (matchedForm != null && matchedForm.imageId > 0)
                ? matchedForm.imageId
                : p.id;
        final types = matchedForm != null
            ? getTypesForDex(matchedForm, dex.region)
            : const <String>[];

        entries.add(
          CoreDexEntry(
            pokemon: p,
            uniqueId:
                '${p.id}_special_${sId}_${specType}_${specRegion}_$specForm',
            displaySuffix: suffix,
            spriteId: spriteId,
            types: types,
          ),
        );
      }
    }

    if (isTradesDex || isGiftsDex || isUnderleveledDex) {
      appendSpecialObtainables(
        forcedObtainType: isUnderleveledDex
            ? 'underleveled'
            : (isTradesDex ? 'trade' : 'gift'),
        applyGameFilter: true,
        applyDexRegionFilter: false,
      );
      return entries;
    }

    for (final p in baseList) {
      if (isGlitchDex && p.id != 151 && (p.id < 252 || p.id > 257)) {
        continue;
      }
      if (p.forms.isEmpty) {
        if (isMegaDex) continue;
        if (dex.includeGenders && p.hasGenderDifferences) {
          entries.add(
            CoreDexEntry(
              pokemon: p,
              uniqueId: '${p.id}_m',
              displaySuffix: ' ♂',
              spriteId: p.id,
              types: const [],
            ),
          );
          entries.add(
            CoreDexEntry(
              pokemon: p,
              uniqueId: '${p.id}_f',
              displaySuffix: ' ♀',
              spriteId: p.id,
              types: const [],
            ),
          );
        } else {
          entries.add(
            CoreDexEntry(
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
        if (isGlitchDex) {
          if (p.id == 151 && form.name != 'normal') continue;
          if (p.id >= 252 && p.id <= 257 && form.name != 'vc_glitch') continue;
        } else {
          if (form.name == 'vc_glitch' && !dex.includeGlitch) continue;
        }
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
        if (form.formType == 'other' &&
            !dex.includeOther &&
            !isGlitchDex &&
            !(dex.includeGlitch &&
                (form.name == 'vc_glitch' || form.name.contains('glitch')))) {
          final isBase = form.name == 'normal' || sortedForms.first.name == form.name;
          if (!isBase) continue;
        }
        final isWhitelistedForThisDex = form.exclusiveRegions.contains(dex.region);
        if (form.exclusiveRegions.isNotEmpty &&
            !isNational &&
            !isWhitelistedForThisDex) {
          continue;
        }
        if (!isNational &&
            !isWhitelistedForThisDex &&
            form.minGen > dexGen &&
            !isMegaDex &&
            !isGlitchDex &&
            !(dex.includeGlitch &&
                (form.name == 'vc_glitch' || form.name.contains('glitch')))) {
          continue;
        }

        if ((form.formType == 'normal' || form.name == 'vc_glitch') &&
            dex.includeGenders &&
            p.hasGenderDifferences &&
            !hasExplicitGender) {
          final isGlitchForm = form.name == 'vc_glitch';
          final idPrefix = isGlitchForm ? '${p.id}_vc_glitch' : '${p.id}';
          final labelPrefix =
              isGlitchForm ? ' (${_formatFormLabel(form.name)})' : '';
          entries.add(
            CoreDexEntry(
              pokemon: p,
              uniqueId: '${idPrefix}_m',
              displaySuffix: '$labelPrefix ♂',
              spriteId: form.imageId > 0 ? form.imageId : p.id,
              types: getTypesForDex(form, dex.region),
            ),
          );
          entries.add(
            CoreDexEntry(
              pokemon: p,
              uniqueId: '${idPrefix}_f',
              displaySuffix: '$labelPrefix ♀',
              spriteId: form.imageId > 0 ? form.imageId : p.id,
              types: getTypesForDex(form, dex.region),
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
          CoreDexEntry(
            pokemon: p,
            uniqueId: isNormal ? '${p.id}' : '${p.id}_${form.name}',
            displaySuffix: suffix,
            spriteId: form.imageId > 0 ? form.imageId : p.id,
            types: getTypesForDex(form, dex.region),
            isBaseNormal: isNormal,
          ),
        );
      }
    }

    if (!isGlitchDex &&
        !isMegaDex &&
        (dex.includeTrades || dex.includeGifts || dex.includeUnderleveled)) {
      appendSpecialObtainables(
        forcedObtainType: null,
        applyGameFilter: false,
        applyDexRegionFilter: true,
      );
    }

    return entries;
  }

  /// Returns true when [region] represents a cross-generation Pokédex without a fixed game generation.
  static bool isCrossGenDex(String region) {
    return region.isEmpty ||
        region == 'national_overall' ||
        region == 'custom_empty' ||
        region == 'mega_dex' ||
        region == 'icognito_dex' ||
        region == 'moves_dex' ||
        region == 'abilities_dex' ||
        region == 'glitch_dex' ||
        region == 'trades_dex' ||
        region == 'gifts_dex' ||
        region == 'underleveled_dex';
  }

  /// Resolves the active types for [form] in [region], returning current types for cross-gen dexes
  /// and generation-appropriate historical types for older regional dexes.
  static List<String> getTypesForDex(PokemonForm? form, String region) {
    if (form == null) return const [];
    if (isCrossGenDex(region)) return form.types;
    return form.getTypesForGeneration(getMaxGenForDex(region));
  }

  /// Returns the highest Pokémon generation number associated with a Pokédex region.
  static int getMaxGenForDex(String region) {
    if (region.contains('national_overall')) return 99;
    if (region == 'letsgo_kanto_regional') return 7;
    if (region.contains('kanto')) return 1;
    if (region == 'updated_johto_regional') return 4;
    if (region.contains('johto')) return 2;
    if (region == 'updated_hoenn_regional') return 6;
    if (region.contains('hoenn')) return 3;
    if (region.contains('sinnoh')) return 4;
    if (region.contains('unova')) return 5;
    if (region.contains('lumiose')) return 9;
    if (region.contains('kalos')) return 6;
    if (region.contains('alola') ||
        region.contains('melemele') ||
        region.contains('akala') ||
        region.contains('ulaula') ||
        region.contains('poni')) {
      return 7;
    }
    if (region.contains('galar') ||
        region.contains('isle_of_armor') ||
        region.contains('crown_tundra') ||
        region.contains('hisui')) {
      return 8;
    }
    return 9;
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
    if ((region.contains('alola') ||
            region.contains('melemele') ||
            region.contains('akala') ||
            region.contains('ulaula') ||
            region.contains('poni')) &&
        form.name.contains('alola')) {
      return true;
    }
    if ((region.contains('galar') ||
            region.contains('isle_of_armor') ||
            region.contains('crown_tundra')) &&
        form.name.contains('galar')) {
      return true;
    }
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
