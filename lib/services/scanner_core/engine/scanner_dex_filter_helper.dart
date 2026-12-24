import '../../../models/pokemon.dart';
import '../../../models/user_dex.dart';
import '../../../utils/dex_logic_helper.dart';
import '../models/scanner_settings.dart';

/// Resolves the allowed Pokémon ID whitelist for the OCR scanner based on
/// the active [ScannerDexFilterMode] and target [UserDex].
class ScannerDexFilterHelper {
  const ScannerDexFilterHelper._();

  /// Maximum National Pokédex ID introduced in each mainline generation.
  static const Map<int, int> maxPokemonIdByGeneration = {
    1: 151,
    2: 251,
    3: 386,
    4: 493,
    5: 649,
    6: 721,
    7: 809,
    8: 905,
    9: 1025,
  };

  static const Set<String> _unfilteredRegions = {
    'national_overall',
    'moves_dex',
    'abilities_dex',
  };

  static const Set<int> _glitchDexIds = {151, 252, 253, 254, 255, 256, 257};
  static const Set<int> _icognitoDexIds = {201};

  /// Safely resolves the Dex's Pokémon list via [getPokemonListForDex] and
  /// delegates to [resolveAllowedPokemonIds].
  static Set<int>? resolveAllowedPokemonIdsForTarget({
    required ScannerDexFilterMode mode,
    required UserDex? targetDex,
    required List<Pokemon> Function(UserDex dex) getPokemonListForDex,
    required List<Pokemon> allPokemon,
  }) {
    if (mode == ScannerDexFilterMode.off || targetDex == null) {
      return null;
    }

    List<Pokemon> dexPokemonList = const <Pokemon>[];
    try {
      dexPokemonList = getPokemonListForDex(targetDex);
    } catch (_) {
      dexPokemonList = const <Pokemon>[];
    }

    return resolveAllowedPokemonIds(
      mode: mode,
      targetDex: targetDex,
      dexPokemonList: dexPokemonList,
      allPokemon: allPokemon,
    );
  }

  /// Computes the allowed Pokémon species IDs for OCR matching.
  ///
  /// Returns `null` when no restriction should be applied (e.g. filter mode is
  /// [ScannerDexFilterMode.off], no target Dex is selected, a National/Moves/Abilities
  /// Dex is active, or a fallback condition applies).
  static Set<int>? resolveAllowedPokemonIds({
    required ScannerDexFilterMode mode,
    required UserDex? targetDex,
    required List<Pokemon> dexPokemonList,
    required List<Pokemon> allPokemon,
  }) {
    if (mode == ScannerDexFilterMode.off || targetDex == null) {
      return null;
    }

    final region = targetDex.region;
    if (_unfilteredRegions.contains(region)) {
      return null;
    }

    switch (mode) {
      case ScannerDexFilterMode.off:
        return null;
      case ScannerDexFilterMode.targetDexOnly:
        return _resolveTargetDexOnly(
          targetDex: targetDex,
          dexPokemonList: dexPokemonList,
          allPokemon: allPokemon,
        );
      case ScannerDexFilterMode.upToTargetGeneration:
        return _resolveUpToTargetGeneration(
          region: region,
          allPokemon: allPokemon,
        );
    }
  }

  static Set<int>? _resolveTargetDexOnly({
    required UserDex targetDex,
    required List<Pokemon> dexPokemonList,
    required List<Pokemon> allPokemon,
  }) {
    final region = targetDex.region;
    if (region == 'custom_empty') {
      final ids = <int>{};
      for (final box in targetDex.customBoxes) {
        for (final raw in box.pokemonIds) {
          if (raw.isEmpty || DexLogicHelper.isPlaceholder(raw)) continue;
          final baseToken = DexLogicHelper.getBaseId(raw).split('_').first;
          final parsed = int.tryParse(baseToken);
          if (parsed != null && parsed > 0) {
            ids.add(parsed);
          }
        }
      }
      return ids.isEmpty ? null : ids;
    }

    if (region == 'glitch_dex') {
      return _glitchDexIds;
    }
    if (region == 'icognito_dex') {
      return _icognitoDexIds;
    }
    if (region == 'mega_dex') {
      final source = allPokemon.isNotEmpty ? allPokemon : dexPokemonList;
      final ids = <int>{
        for (final p in source)
          if (p.id > 0 && p.forms.any((f) => f.formType == 'mega')) p.id,
      };
      return ids.isEmpty ? null : ids;
    }

    final ids = <int>{
      for (final p in dexPokemonList)
        if (p.id > 0) p.id,
    };
    return ids.isEmpty ? null : ids;
  }

  static Set<int>? _resolveUpToTargetGeneration({
    required String region,
    required List<Pokemon> allPokemon,
  }) {
    if (region == 'custom_empty' || DexLogicHelper.isCrossGenDex(region)) {
      return null;
    }

    final maxGen = DexLogicHelper.getMaxGenForDex(region);
    final maxId = maxPokemonIdByGeneration[maxGen];
    if (maxId == null) {
      return null;
    }

    if (allPokemon.isNotEmpty) {
      final ids = <int>{
        for (final p in allPokemon)
          if (p.id > 0 && p.id <= maxId) p.id,
      };
      return ids.isEmpty ? null : ids;
    }

    return <int>{for (int i = 1; i <= maxId; i++) i};
  }
}
