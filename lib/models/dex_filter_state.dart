import 'package:flutter/foundation.dart';
import '../services/shiny_lock_service.dart';
import '../utils/dex_logic_helper.dart';
import 'dex_view_models.dart';
import 'user_dex.dart';

/// Filter mode for caught/missing Dex status.
enum DexCaughtFilter { all, caught, missing }

/// Form categories exposed by the visual Forms filter chip.
enum DexFormFilterCategory {
  regional,
  mega,
  gmax,
  gender,
  alternate,
  special,
}

/// 3-state filter for shiny-locked vs. huntable entries.
enum DexShinyLockFilter { all, lockedOnly, unlockedOnly }

/// Immutable structured filter state used by `DexFilterBar` and `DexScreen`.
///
/// Kept separate from the raw search query string so visual filter chips and
/// power-user search syntax compose cleanly via logical AND.
@immutable
class DexFilterState {
  static const DexFilterState empty = DexFilterState();

  /// Canonical English type keys in standard order.
  static const List<String> allPokemonTypes = [
    'normal',
    'fire',
    'water',
    'electric',
    'grass',
    'ice',
    'fighting',
    'poison',
    'ground',
    'flying',
    'psychic',
    'bug',
    'rock',
    'ghost',
    'dragon',
    'dark',
    'steel',
    'fairy',
  ];

  /// Supported Pokémon generations.
  static const List<int> allGenerations = [1, 2, 3, 4, 5, 6, 7, 8, 9];

  final DexCaughtFilter caughtFilter;
  final bool shinyOnly;
  final Set<String> types;
  final Set<int> generations;
  final Set<DexFormFilterCategory> formCategories;
  final DexShinyLockFilter shinyLockFilter;

  const DexFilterState({
    this.caughtFilter = DexCaughtFilter.all,
    this.shinyOnly = false,
    this.types = const {},
    this.generations = const {},
    this.formCategories = const {},
    this.shinyLockFilter = DexShinyLockFilter.all,
  });

  /// Counts the number of active filter dimensions (for mobile `Filter (N)` badge).
  int get activeFilterCount {
    int count = 0;
    if (caughtFilter != DexCaughtFilter.all) count++;
    if (shinyOnly) count++;
    if (types.isNotEmpty) count++;
    if (generations.isNotEmpty) count++;
    if (formCategories.isNotEmpty) count++;
    if (shinyLockFilter != DexShinyLockFilter.all) count++;
    return count;
  }

  bool get hasActiveFilters => activeFilterCount > 0;

  DexFilterState copyWith({
    DexCaughtFilter? caughtFilter,
    bool? shinyOnly,
    Set<String>? types,
    Set<int>? generations,
    Set<DexFormFilterCategory>? formCategories,
    DexShinyLockFilter? shinyLockFilter,
  }) {
    return DexFilterState(
      caughtFilter: caughtFilter ?? this.caughtFilter,
      shinyOnly: shinyOnly ?? this.shinyOnly,
      types: types ?? this.types,
      generations: generations ?? this.generations,
      formCategories: formCategories ?? this.formCategories,
      shinyLockFilter: shinyLockFilter ?? this.shinyLockFilter,
    );
  }

  /// Resolves the generation number (1..9) for [entry] inside [liveDex].
  static int generationForEntry(DexDisplayEntry entry, UserDex liveDex) {
    final region = DexLogicHelper.getPokemonRegionId(
      entry.pokemon,
      entry.resolvedForm,
      liveDex,
    );
    return switch (region) {
      'kanto' => 1,
      'johto' => 2,
      'hoenn' => 3,
      'sinnoh' => 4,
      'unova' => 5,
      'kalos' => 6,
      'alola' || 'unknown' => 7,
      'galar' || 'hisui' => 8,
      'paldea' => 9,
      _ => 1,
    };
  }

  /// Classifies [entry] into a [DexFormFilterCategory], or `null` for plain base forms.
  static DexFormFilterCategory? formCategoryForEntry(
    DexDisplayEntry entry,
    String dexRegion,
  ) {
    final categoryId = DexLogicHelper.getEntryCategoryId(entry, dexRegion);
    switch (categoryId) {
      case 'events':
      case 'special':
      case 'trades':
      case 'gifts':
      case 'n_pokemon':
      case 'orre':
        return DexFormFilterCategory.special;
    }

    // Unown (#201) letter forms are always alternate forms, never gender variants.
    if (entry.pokemon.id == 201) return DexFormFilterCategory.alternate;

    // Check explicit formType so mega/gmax/regional entries are always
    // classified accurately even when listed as the species' primary/only form.
    final formType = entry.resolvedForm?.formType;
    if (formType == 'mega') return DexFormFilterCategory.mega;
    if (formType == 'gmax') return DexFormFilterCategory.gmax;
    if (formType == 'regional') return DexFormFilterCategory.regional;

    switch (categoryId) {
      case 'regional':
        return DexFormFilterCategory.regional;
      case 'mega':
        return DexFormFilterCategory.mega;
      case 'gmax':
        return DexFormFilterCategory.gmax;
      case 'females':
        return DexFormFilterCategory.gender;
      case 'alternate':
      case 'cap':
      case 'unown':
      case 'arceus':
      case 'vivillon':
      case 'furfrou':
      case 'silvally':
      case 'alcremie':
        return DexFormFilterCategory.alternate;
    }

    // Handle explicit gender variants that may map to 'base' (e.g. male suffix '_m').
    // Unown (#201) letter forms (e.g. '201_f', '201_m') are NOT gender differences.
    if (entry.pokemon.id != 201) {
      final baseId = DexLogicHelper.getBaseId(entry.uniqueId).toLowerCase();
      if (baseId.endsWith('_m') ||
          baseId.endsWith('_f') ||
          baseId.endsWith('_male') ||
          baseId.endsWith('_female')) {
        return DexFormFilterCategory.gender;
      }
    }

    return null;
  }

  /// Returns `true` when [entry] satisfies every active filter dimension.
  bool matches(
    DexDisplayEntry entry,
    UserDex liveDex,
    DexStatusIndex statusIndex,
  ) {
    if (caughtFilter != DexCaughtFilter.all) {
      final isCaught = DexLogicHelper.isPokemonCaught(
        liveDex,
        entry.uniqueId,
        statusIndex: statusIndex,
      );
      if (caughtFilter == DexCaughtFilter.caught && !isCaught) return false;
      if (caughtFilter == DexCaughtFilter.missing && isCaught) return false;
    }

    if (shinyOnly) {
      final isShiny = DexLogicHelper.isPokemonShiny(
        liveDex,
        entry.uniqueId,
        statusIndex: statusIndex,
      );
      if (!isShiny) return false;
    }

    if (types.isNotEmpty) {
      final entryTypes = DexLogicHelper.getTypesForDex(
        entry.resolvedForm,
        liveDex.region,
      );
      final normalized = types.map((e) => e.toLowerCase()).toSet();
      final matchesAnyType = entryTypes.any(
        (typeStr) => normalized.contains(typeStr.toLowerCase()),
      );
      if (!matchesAnyType) return false;
    }

    if (generations.isNotEmpty) {
      final gen = generationForEntry(entry, liveDex);
      if (!generations.contains(gen)) return false;
    }

    if (formCategories.isNotEmpty) {
      final category = formCategoryForEntry(entry, liveDex.region);
      if (category == null || !formCategories.contains(category)) return false;
    }

    if (shinyLockFilter != DexShinyLockFilter.all) {
      final isLocked = ShinyLockService.isShinyLocked(
        entry,
        dexRegion: liveDex.region,
      );
      if (shinyLockFilter == DexShinyLockFilter.lockedOnly && !isLocked) {
        return false;
      }
      if (shinyLockFilter == DexShinyLockFilter.unlockedOnly && isLocked) {
        return false;
      }
    }

    return true;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DexFilterState &&
        other.caughtFilter == caughtFilter &&
        other.shinyOnly == shinyOnly &&
        setEquals(other.types, types) &&
        setEquals(other.generations, generations) &&
        setEquals(other.formCategories, formCategories) &&
        other.shinyLockFilter == shinyLockFilter;
  }

  @override
  int get hashCode => Object.hash(
        caughtFilter,
        shinyOnly,
        Object.hashAllUnordered(types),
        Object.hashAllUnordered(generations),
        Object.hashAllUnordered(formCategories),
        shinyLockFilter,
      );
}
