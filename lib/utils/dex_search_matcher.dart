import '../i18n/strings.g.dart';
import '../models/dex_view_models.dart';
import '../models/pokemon.dart';
import '../models/user_dex.dart';
import 'dex_logic_helper.dart';
import 'shiny_logic_helper.dart';

/// Pre-parsed and compiled representation of a Dex search query.
///
/// Parses OR (`,`) groups, AND (`&`) terms, ID ranges, exact IDs, status
/// flags, localized regions, `+family` targets, and wildcard `RegExp`s once per
/// query so per-entry filtering in `DexScreen.build()` runs without repeated
/// regex compilation or linear `pokemonList` scans.
class CompiledDexSearchQuery {
  static final RegExp _rangeRegex = RegExp(r'^#?(\d+)\s*-\s*#?(\d+)$');
  static final RegExp _exactIdRegex = RegExp(r'^#?(\d+)$');

  static const List<String> _regionKeys = [
    'kanto',
    'johto',
    'hoenn',
    'sinnoh',
    'unova',
    'kalos',
    'alola',
    'galar',
    'hisui',
    'paldea',
  ];

  final bool isEmpty;
  final bool _needsRegion;
  final String _currentLanguage;
  final String _pokeLang;
  final Map<int, Map<String, dynamic>> _preEvolutions;
  final String? Function(String key) _translate;
  final List<List<_SearchTermMatcher>> _orGroups;

  const CompiledDexSearchQuery._({
    required this.isEmpty,
    required this._needsRegion,
    required this._currentLanguage,
    required this._pokeLang,
    required this._preEvolutions,
    required this._translate,
    required this._orGroups,
  });

  /// Parses [query] once into a reusable [CompiledDexSearchQuery].
  factory CompiledDexSearchQuery.parse({
    required String query,
    required List<Pokemon> pokemonList,
    required String currentLanguage,
    String? effectivePokemonLanguage,
    required Map<int, Map<String, dynamic>> preEvolutions,
    Iterable<int> Function(int targetPokemonId)? resolveFamilyIds,
    String? Function(String key)? translate,
  }) {
    final tr = translate ?? (String key) => t[key]?.toString();
    final pokeLang = (effectivePokemonLanguage != null &&
            effectivePokemonLanguage.isNotEmpty)
        ? effectivePokemonLanguage
        : currentLanguage;

    if (query.trim().isEmpty) {
      return CompiledDexSearchQuery._(
        isEmpty: true,
        needsRegion: false,
        currentLanguage: currentLanguage,
        pokeLang: pokeLang,
        preEvolutions: preEvolutions,
        translate: tr,
        orGroups: const [],
      );
    }

    // Build localized region lookup once per query.
    final regionByToken = <String, String>{};
    for (final r in _regionKeys) {
      regionByToken[r] = r;
      final groupLabel = tr('group_$r');
      if (groupLabel != null && groupLabel.isNotEmpty) {
        regionByToken[groupLabel.toLowerCase()] = r;
      }
      final regionLabel = tr('region_name_$r');
      if (regionLabel != null && regionLabel.isNotEmpty) {
        regionByToken[regionLabel.toLowerCase()] = r;
      }
    }

    bool needsRegion = false;
    final orGroups = <List<_SearchTermMatcher>>[];

    final orTerms = query.toLowerCase().split(',');
    for (final orTerm in orTerms) {
      if (orTerm.trim().isEmpty) continue;

      final andMatchers = <_SearchTermMatcher>[];
      final andTerms = orTerm.split('&');
      for (var term in andTerms) {
        term = term.trim();
        if (term.isEmpty) continue;

        final matcher = _compileTerm(
          term: term,
          pokemonList: pokemonList,
          currentLanguage: currentLanguage,
          pokeLang: pokeLang,
          preEvolutions: preEvolutions,
          regionByToken: regionByToken,
          resolveFamilyIds: resolveFamilyIds,
        );
        if (matcher is _RegionMatcher) {
          needsRegion = true;
        }
        andMatchers.add(matcher);
      }

      orGroups.add(andMatchers);
    }

    return CompiledDexSearchQuery._(
      isEmpty: false,
      needsRegion: needsRegion,
      currentLanguage: currentLanguage,
      pokeLang: pokeLang,
      preEvolutions: preEvolutions,
      translate: tr,
      orGroups: orGroups,
    );
  }

  static _SearchTermMatcher _compileTerm({
    required String term,
    required List<Pokemon> pokemonList,
    required String currentLanguage,
    required String pokeLang,
    required Map<int, Map<String, dynamic>> preEvolutions,
    required Map<String, String> regionByToken,
    required Iterable<int> Function(int targetPokemonId)? resolveFamilyIds,
  }) {
    final rangeMatch = _rangeRegex.firstMatch(term);
    if (rangeMatch != null) {
      return _RangeMatcher(
        int.parse(rangeMatch.group(1)!),
        int.parse(rangeMatch.group(2)!),
      );
    }

    final exactMatch = _exactIdRegex.firstMatch(term);
    if (exactMatch != null) {
      return _ExactIdMatcher(int.parse(exactMatch.group(1)!));
    }

    if (term == 'shiny') return const _StatusMatcher(_StatusKind.shiny);
    if (term == 'caught') return const _StatusMatcher(_StatusKind.caught);
    if (term == 'uncaught' || term == 'missing') {
      return const _StatusMatcher(_StatusKind.uncaught);
    }
    if (term == 'mega' || term == 'gmax') {
      return _UniqueIdSubstringMatcher(term);
    }

    final matchedRegion = regionByToken[term];
    if (matchedRegion != null) {
      return _RegionMatcher(matchedRegion);
    }

    if (term.startsWith('+')) {
      final familyTarget = term.substring(1).trim();
      if (familyTarget.isEmpty) return const _AlwaysFalseMatcher();

      final targetPoke = pokemonList
          .where(
            (p) =>
                p.getName(pokeLang).toLowerCase() == familyTarget ||
                p.getName(currentLanguage).toLowerCase() == familyTarget,
          )
          .firstOrNull;
      if (targetPoke == null) return const _AlwaysFalseMatcher();

      final familyIds = <int>{};
      if (resolveFamilyIds != null) {
        familyIds.addAll(resolveFamilyIds(targetPoke.id));
      } else {
        final baseId = ShinyLogicHelper.getBaseForm(targetPoke.id, preEvolutions);
        familyIds.add(baseId);
        final stage1 = preEvolutions.entries
            .where((e) => e.value['pre'] == baseId)
            .map((e) => e.key)
            .toList();
        familyIds.addAll(stage1);
        for (final s1 in stage1) {
          familyIds.addAll(
            preEvolutions.entries
                .where((e) => e.value['pre'] == s1)
                .map((e) => e.key),
          );
        }
      }
      return _FamilyMatcher(
        targetPokemonId: targetPoke.id,
        familyBaseIds: familyIds,
      );
    }

    RegExp? wildcardRegex;
    if (term.contains('*')) {
      try {
        final rStr =
            '^${term.split('*').map((s) => RegExp.escape(s)).join('.*')}\$';
        wildcardRegex = RegExp(rStr);
      } catch (_) {
        wildcardRegex = null;
      }
    }

    return _TypeOrTextMatcher(term: term, wildcardRegex: wildcardRegex);
  }

  /// Evaluates whether [entry] matches this compiled search query.
  bool matches(
    DexDisplayEntry entry,
    UserDex liveDex,
    DexStatusIndex statusIndex,
  ) {
    if (isEmpty) return true;
    if (_orGroups.isEmpty) return false;

    final form = entry.resolvedForm;
    final regionId = _needsRegion
        ? DexLogicHelper.getPokemonRegionId(entry.pokemon, form, liveDex)
        : null;

    String? cachedSearchableText;
    String getSearchableText() {
      if (cachedSearchableText != null) return cachedSearchableText!;
      final baseName = entry.pokemon.getName(_pokeLang).toLowerCase();
      final altName = entry.pokemon.getName(_currentLanguage).toLowerCase();
      final buffer = StringBuffer('$baseName $altName');
      if (form != null) {
        final formLower = form.name.toLowerCase();
        final localizedForm =
            (_translate('form_name_${form.name}') ?? form.name).toLowerCase();
        buffer
          ..write(' ')
          ..write(formLower)
          ..write(' ')
          ..write(localizedForm);
      }
      if (entry.uniqueId.contains('_trade_')) {
        buffer.write(' trade tausche tausch');
      }
      if (entry.uniqueId.contains('_gift_')) {
        buffer.write(' gift geschenk');
      }
      if (entry.uniqueId.contains('_n_')) {
        buffer.write(" n's pokemon n");
      }
      cachedSearchableText = buffer.toString();
      return cachedSearchableText!;
    }

    for (final andMatchers in _orGroups) {
      bool allAndsMatch = true;
      for (final matcher in andMatchers) {
        final ok = switch (matcher) {
          _RangeMatcher(:final min, :final max) =>
            entry.pokemon.id >= min && entry.pokemon.id <= max,
          _ExactIdMatcher(:final id) => entry.pokemon.id == id,
          _StatusMatcher(:final kind) => switch (kind) {
              _StatusKind.shiny => DexLogicHelper.isPokemonShiny(
                  liveDex,
                  entry.uniqueId,
                  statusIndex: statusIndex,
                ),
              _StatusKind.caught => DexLogicHelper.isPokemonCaught(
                  liveDex,
                  entry.uniqueId,
                  statusIndex: statusIndex,
                ),
              _StatusKind.uncaught => !DexLogicHelper.isPokemonCaught(
                  liveDex,
                  entry.uniqueId,
                  statusIndex: statusIndex,
                ),
            },
          _UniqueIdSubstringMatcher(:final substring) =>
            entry.uniqueId.contains(substring),
          _RegionMatcher(:final region) => regionId == region,
          _FamilyMatcher(:final targetPokemonId, :final familyBaseIds) =>
            entry.pokemon.id == targetPokemonId ||
                familyBaseIds.contains(
                  ShinyLogicHelper.getBaseForm(
                    entry.pokemon.id,
                    _preEvolutions,
                  ),
                ),
          _AlwaysFalseMatcher() => false,
          _TypeOrTextMatcher(:final term, :final wildcardRegex) =>
            _matchesTypeOrText(
              term: term,
              wildcardRegex: wildcardRegex,
              entry: entry,
              form: form,
              liveDex: liveDex,
              getSearchableText: getSearchableText,
            ),
        };
        if (!ok) {
          allAndsMatch = false;
          break;
        }
      }
      if (allAndsMatch) return true;
    }

    return false;
  }

  bool _matchesTypeOrText({
    required String term,
    required RegExp? wildcardRegex,
    required DexDisplayEntry entry,
    required PokemonForm? form,
    required UserDex liveDex,
    required String Function() getSearchableText,
  }) {
    final types = DexLogicHelper.getTypesForDex(form, liveDex.region);
    final typeMatch = types.any(
      (typeStr) =>
          typeStr.toLowerCase() == term ||
          (_translate('type_$typeStr') ?? typeStr).toLowerCase() == term,
    );
    if (typeMatch) return true;

    final searchableText = getSearchableText();
    if (wildcardRegex != null) {
      return wildcardRegex.hasMatch(searchableText);
    }
    return searchableText.contains(term) || entry.pokemon.id.toString() == term;
  }
}

sealed class _SearchTermMatcher {
  const _SearchTermMatcher();
}

final class _RangeMatcher extends _SearchTermMatcher {
  final int min;
  final int max;
  const _RangeMatcher(this.min, this.max);
}

final class _ExactIdMatcher extends _SearchTermMatcher {
  final int id;
  const _ExactIdMatcher(this.id);
}

enum _StatusKind { shiny, caught, uncaught }

final class _StatusMatcher extends _SearchTermMatcher {
  final _StatusKind kind;
  const _StatusMatcher(this.kind);
}

final class _UniqueIdSubstringMatcher extends _SearchTermMatcher {
  final String substring;
  const _UniqueIdSubstringMatcher(this.substring);
}

final class _RegionMatcher extends _SearchTermMatcher {
  final String region;
  const _RegionMatcher(this.region);
}

final class _FamilyMatcher extends _SearchTermMatcher {
  final int targetPokemonId;
  final Set<int> familyBaseIds;
  const _FamilyMatcher({
    required this.targetPokemonId,
    required this.familyBaseIds,
  });
}

final class _AlwaysFalseMatcher extends _SearchTermMatcher {
  const _AlwaysFalseMatcher();
}

final class _TypeOrTextMatcher extends _SearchTermMatcher {
  final String term;
  final RegExp? wildcardRegex;
  const _TypeOrTextMatcher({
    required this.term,
    required this.wildcardRegex,
  });
}
