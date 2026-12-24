import 'dart:async';

import 'package:pkscope_core/models.dart' as core;

import '../../../models/pokemon.dart';
import '../../../models/user_dex.dart';
import '../../../providers/dex_provider.dart';
import '../../../services/database_service.dart';
import '../../../services/desktop_tracker/desktop_tracker_service.dart';
import '../../../services/desktop_tracker/evolution_chain_helper.dart';
import '../../../services/scanner_core/engine/form_detection_strategy.dart';
import '../../../services/scanner_core/engine/pokemon_fuzzy_matcher.dart';
import '../../../services/scanner_core/engine/scanner_dex_filter_helper.dart';
import '../../../services/scanner_core/models/scanner_event.dart';
import '../../../services/scanner_core/scanner_coordinator.dart';
import '../../../utils/dex_logic_helper.dart';

/// Progress summary for evaluating whether a scanned Pokémon (or all of its
/// active permanent forms in a target Dex) is caught.
class ScannerCaughtProgress {
  final bool isCaught;
  final int caughtCount;
  final int totalCount;
  final List<String> activeUniqueIds;
  final List<String> missingUniqueIds;

  const ScannerCaughtProgress({
    required this.isCaught,
    required this.caughtCount,
    required this.totalCount,
    required this.activeUniqueIds,
    required this.missingUniqueIds,
  });

  static const ScannerCaughtProgress empty = ScannerCaughtProgress(
    isCaught: false,
    caughtCount: 0,
    totalCount: 0,
    activeUniqueIds: <String>[],
    missingUniqueIds: <String>[],
  );

  bool get isPartiallyCaught => caughtCount > 0 && caughtCount < totalCount;
}

/// Handles target Pokédex resolution, caught/shiny/alpha persistence,
/// event correction/deletion rollbacks, and evolution chain evaluation
/// for [DesktopTrackerScreen].
class DesktopTrackerDexController {
  final Map<int, Map<String, dynamic>?> _evoChainCache = {};
  int? _lastEvoPokemonId;
  String? _lastEvoDexKey;
  EvolutionCheckStatus? activeEvolutionStatus;

  /// Resolves the active [UserDex] by [dexId], falling back to the first dex.
  static UserDex? resolveTargetDex(DexProvider dexProvider, String? dexId) {
    final dexes = dexProvider.userDexes;
    if (dexes.isEmpty) return null;
    return dexes.cast<UserDex?>().firstWhere(
          (d) => d?.id == dexId,
          orElse: () => dexes.first,
        );
  }

  /// Resolves and applies the allowed Pokémon ID whitelist for [selectedDexId]
  /// to [coordinator] based on the active `dexFilterMode`.
  static void syncTargetDexFilter({
    required DexProvider? dexProvider,
    required String? selectedDexId,
    required ScannerCoordinator coordinator,
  }) {
    if (dexProvider == null) return;
    final targetDex = resolveTargetDex(dexProvider, selectedDexId);
    List<Pokemon> allPokemon = const <Pokemon>[];
    try {
      allPokemon = dexProvider.allPokemon;
    } catch (_) {
      allPokemon = const <Pokemon>[];
    }
    final allowedIds = ScannerDexFilterHelper.resolveAllowedPokemonIdsForTarget(
      mode: coordinator.settings.dexFilterMode,
      targetDex: targetDex,
      getPokemonListForDex: dexProvider.getPokemonListForDex,
      allPokemon: allPokemon,
    );
    coordinator.setAllowedPokemonIds(allowedIds);
  }

  /// Resolves a Pokémon's localized display name or `#id` fallback.
  static String resolvePokemonName(
    DexProvider dexProvider,
    int pokemonId, {
    String languageCode = 'de',
  }) {
    for (final p in dexProvider.allPokemon) {
      if (p.id == pokemonId) return p.getName(languageCode);
    }
    return '#$pokemonId';
  }

  /// Resolves the exact `uniqueId` to mark/query in [targetDex] for [pokemonId]
  /// and [formName]. Falls back to base `pokemonId.toString()` when the form
  /// category is disabled in [targetDex] or [formName] is default/null.
  static String resolveTargetUniqueId({
    required UserDex? targetDex,
    required Pokemon? pokemon,
    required int pokemonId,
    String? formName,
  }) {
    final baseFallback = pokemonId.toString();
    final trimmedForm = formName?.trim();
    if (targetDex == null ||
        trimmedForm == null ||
        trimmedForm.isEmpty ||
        trimmedForm == 'normal') {
      return baseFallback;
    }

    if (trimmedForm == 'male' || trimmedForm == 'female') {
      final hasExplicit =
          pokemon?.forms.any((f) => f.name == trimmedForm) ?? false;
      if (hasExplicit) {
        return (targetDex.includeGenders || targetDex.includeOther)
            ? '${pokemonId}_$trimmedForm'
            : baseFallback;
      }
      final hasGenderDiff = pokemon?.hasGenderDifferences ?? false;
      if (targetDex.includeGenders && hasGenderDiff) {
        return trimmedForm == 'male' ? '${pokemonId}_m' : '${pokemonId}_f';
      }
      return baseFallback;
    }

    PokemonForm? matchedForm;
    if (pokemon != null) {
      for (final f in pokemon.forms) {
        if (f.name == trimmedForm) {
          matchedForm = f;
          break;
        }
      }
    }

    final formType = matchedForm?.formType ?? _inferFormType(trimmedForm);
    final isNational = targetDex.region == 'national_overall';
    final isMegaDex = targetDex.region == 'mega_dex';
    final isIcognitoDex = targetDex.region == 'icognito_dex';
    final isGlitchDex = targetDex.region == 'glitch_dex';
    final dexGen = DexLogicHelper.getMaxGenForDex(targetDex.region);

    if (matchedForm != null) {
      final whitelisted = matchedForm.exclusiveRegions.contains(targetDex.region);
      if (matchedForm.exclusiveRegions.isNotEmpty &&
          !isNational &&
          !whitelisted) {
        return baseFallback;
      }
      if (!isNational &&
          !whitelisted &&
          !isMegaDex &&
          !isIcognitoDex &&
          !isGlitchDex &&
          matchedForm.minGen > dexGen) {
        return baseFallback;
      }
    }

    if (trimmedForm == 'vc_glitch' || trimmedForm.contains('glitch')) {
      return (targetDex.includeGlitch || isGlitchDex)
          ? '${pokemonId}_$trimmedForm'
          : baseFallback;
    }

    switch (formType) {
      case 'regional':
        final isNative = matchedForm != null &&
            DexContextFormStrategy.isNativeRegionalForm(
              matchedForm,
              targetDex.region,
            );
        return (targetDex.includeRegional || isNative)
            ? '${pokemonId}_$trimmedForm'
            : baseFallback;
      case 'mega':
        return (targetDex.includeMega || isMegaDex)
            ? '${pokemonId}_$trimmedForm'
            : baseFallback;
      case 'gmax':
        return targetDex.includeGMax
            ? '${pokemonId}_$trimmedForm'
            : baseFallback;
      case 'other':
      default:
        return (targetDex.includeOther || isIcognitoDex)
            ? '${pokemonId}_$trimmedForm'
            : baseFallback;
    }
  }

  static String _inferFormType(String formName) {
    final lower = formName.toLowerCase();
    if (lower.startsWith('alola') ||
        lower.startsWith('galar') ||
        lower.startsWith('hisui') ||
        lower.startsWith('paldea')) {
      return 'regional';
    }
    if (lower.startsWith('mega') || lower == 'primal') return 'mega';
    if (lower.contains('gmax')) return 'gmax';
    return 'other';
  }

  static bool _matchesTargetId(String storedId, String targetId) {
    final cleanTarget =
        targetId.startsWith('shiny:') ? targetId.substring(6) : targetId;
    final cleanStored =
        storedId.startsWith('shiny:') ? storedId.substring(6) : storedId;
    if (cleanTarget.isEmpty || cleanStored.isEmpty) return false;
    if (cleanStored == cleanTarget ||
        cleanStored.startsWith('${cleanTarget}__')) {
      return true;
    }
    final isSecondary = DexLogicHelper.isSecondaryForm(cleanTarget);
    final isGenderVariant =
        cleanTarget.endsWith('_m') || cleanTarget.endsWith('_f');
    if (!isSecondary && !isGenderVariant) {
      final rawNumber = cleanTarget.split('_').first;
      if (cleanStored == rawNumber ||
          cleanStored == '${rawNumber}_normal' ||
          cleanStored.startsWith('${rawNumber}__') ||
          cleanStored.startsWith('${rawNumber}_normal__')) {
        return true;
      }
      final storedBase = DexLogicHelper.getBaseId(cleanStored);
      final underscoreIdx = storedBase.indexOf('_');
      if (underscoreIdx != -1) {
        final storedRaw = storedBase.substring(0, underscoreIdx);
        final storedForm =
            storedBase.substring(underscoreIdx + 1).toLowerCase();
        if (storedRaw == rawNumber &&
            core.canonicalBaseFormNames.contains(storedForm)) {
          return true;
        }
      }
    }
    return false;
  }

  static bool _tracksSeparateForms(UserDex dex) =>
      dex.includeRegional ||
      dex.includeMega ||
      dex.includeGMax ||
      dex.includeOther ||
      dex.includeGenders ||
      dex.includeGlitch ||
      dex.region == 'mega_dex' ||
      dex.region == 'icognito_dex' ||
      dex.region == 'glitch_dex';

  static bool _isUniqueIdCaughtForEvent(
    UserDex dex,
    String targetId, {
    required bool requireShiny,
    required bool requireAlpha,
  }) {
    final hasExplicitSuffix = DexLogicHelper.isSecondaryForm(targetId) ||
        targetId.endsWith('_m') ||
        targetId.endsWith('_f');
    final isCaught = (_tracksSeparateForms(dex) || hasExplicitSuffix)
        ? dex.caughtIds.any((id) => _matchesTargetId(id, targetId))
        : DexLogicHelper.isPokemonCaught(dex, targetId);
    if (!isCaught) return false;
    if (requireShiny && !dex.shinyIds.any((id) => _matchesTargetId(id, targetId))) {
      return false;
    }
    if (requireAlpha && !dex.alphaIds.any((id) => _matchesTargetId(id, targetId))) {
      return false;
    }
    return true;
  }

  /// Resolves all active permanently catchable Dex entry IDs for [pokemonId]
  /// in [dex], mirroring `DexEntryBuilder` eligibility rules while excluding
  /// temporary battle forms (`mega`, `gmax`) unless [dex] is `mega_dex`.
  static List<String> resolvePermanentEntryIdsForSpecies(
    UserDex dex,
    Pokemon? pokemon,
    int pokemonId,
  ) {
    if (pokemon == null) return <String>[pokemonId.toString()];

    final isNationalDex = dex.region == 'national_overall';
    final isMegaDex = dex.region == 'mega_dex';
    final isIcognitoDex = dex.region == 'icognito_dex';
    final isGlitchDex = dex.region == 'glitch_dex';
    final dexGen = DexLogicHelper.getMaxGenForDex(dex.region);

    final candidateIds = <String>[];

    void addUnique(String id) {
      if (!candidateIds.contains(id)) {
        candidateIds.add(id);
      }
    }

    if (pokemon.forms.isNotEmpty) {
      final sortedForms = List<PokemonForm>.of(pokemon.forms);
      sortedForms.sort((a, b) {
        if (pokemon.id == 718) {
          int wA = a.name.contains('10')
              ? 0
              : (a.name.contains('50') || a.name == 'normal' ? 1 : 2);
          int wB = b.name.contains('10')
              ? 0
              : (b.name.contains('50') || b.name == 'normal' ? 1 : 2);
          if (wA != wB) return wA.compareTo(wB);
        }
        int getWeight(PokemonForm form) {
          if (DexContextFormStrategy.isNativeRegionalForm(form, dex.region)) {
            return -1;
          }
          if (form.formType == 'normal') return 0;
          if (form.formType == 'regional') return 1;
          if (form.formType == 'other') return 2;
          if (form.formType == 'mega') return 3;
          if (form.formType == 'gmax') return 4;
          return 5;
        }

        return getWeight(a).compareTo(getWeight(b));
      });

      final hasExplicitGenderForms = pokemon.forms.any(
        (f) => f.name == 'male' || f.name == 'female',
      );

      for (final form in sortedForms) {
        final isGlitchForm =
            form.name == 'vc_glitch' || form.name.contains('glitch');
        if (isGlitchDex) {
          if (pokemon.id == 151 && form.name != 'normal') continue;
          if (pokemon.id >= 252 &&
              pokemon.id <= 257 &&
              form.name != 'vc_glitch') {
            continue;
          }
        } else if (isGlitchForm && !dex.includeGlitch) {
          continue;
        }

        final isBaseForm =
            form.name == 'normal' || pokemon.forms.first.name == form.name;
        if ((pokemon.id == 1007 ||
                pokemon.id == 1008 ||
                pokemon.id == 664 ||
                pokemon.id == 665) &&
            !isBaseForm) {
          continue;
        }

        // Exclude temporary battle forms unless we are explicitly in mega_dex.
        if (isMegaDex) {
          if (form.formType != 'mega') continue;
        } else {
          if (form.formType == 'mega' || form.formType == 'gmax') continue;
        }

        final isNativeRegional =
            DexContextFormStrategy.isNativeRegionalForm(form, dex.region);
        if (form.formType == 'normal' && !dex.includeRegional && !isMegaDex) {
          final hasNativeRegional = pokemon.forms.any(
            (f) => DexContextFormStrategy.isNativeRegionalForm(f, dex.region),
          );
          if (hasNativeRegional) continue;
        }

        if (form.formType == 'regional' &&
            !dex.includeRegional &&
            !isNativeRegional) {
          continue;
        }
        if (form.formType == 'other' &&
            !dex.includeOther &&
            !isIcognitoDex &&
            !isGlitchDex &&
            !(dex.includeGlitch && isGlitchForm)) {
          if (!isBaseForm) continue;
        }

        final isWhitelistedForDex = form.exclusiveRegions.contains(dex.region);
        if (form.exclusiveRegions.isNotEmpty &&
            !isNationalDex &&
            !isWhitelistedForDex) {
          continue;
        }

        if (!isNationalDex &&
            !isWhitelistedForDex &&
            form.minGen > dexGen &&
            !isMegaDex &&
            !isIcognitoDex &&
            !isGlitchDex &&
            !(dex.includeGlitch && isGlitchForm)) {
          continue;
        }

        if (form.formType == 'normal' &&
            dex.includeGenders &&
            pokemon.hasGenderDifferences &&
            !hasExplicitGenderForms) {
          addUnique('${pokemon.id}_m');
          addUnique('${pokemon.id}_f');
        } else {
          addUnique('${pokemon.id}_${form.name}');
        }
      }
    } else if (!isMegaDex) {
      if (dex.includeGenders && pokemon.hasGenderDifferences) {
        addUnique('${pokemon.id}_m');
        addUnique('${pokemon.id}_f');
      } else {
        addUnique('${pokemon.id}_normal');
      }
    }

    if (candidateIds.isEmpty) {
      return <String>[pokemonId.toString()];
    }

    final nonIgnored = candidateIds
        .where((id) => !core.isCanonicalEntryIgnored(dex, id))
        .toList(growable: false);
    if (nonIgnored.isNotEmpty) {
      return nonIgnored;
    }
    return candidateIds;
  }

  /// Evaluates caught progress for [event] against [dex].
  ///
  /// When [event.formName] is explicitly set (and not `'normal'`), only that
  /// exact form entry is evaluated. Otherwise all active permanent catchable
  /// forms of the species in [dex] must be caught (excluding temporary Mega/GMax
  /// battle forms unless [dex] is `mega_dex`).
  static ScannerCaughtProgress evaluateEventCaughtProgress(
    UserDex? dex,
    Pokemon? pokemon,
    ScannerEvent event,
  ) {
    final pid = event.pokemonId;
    if (dex == null || pid == null) return ScannerCaughtProgress.empty;

    final trimmedForm = event.formName?.trim();
    if (trimmedForm != null &&
        trimmedForm.isNotEmpty &&
        trimmedForm != 'normal') {
      final targetId = resolveTargetUniqueId(
        targetDex: dex,
        pokemon: pokemon,
        pokemonId: pid,
        formName: trimmedForm,
      );
      final caught = _isUniqueIdCaughtForEvent(
        dex,
        targetId,
        requireShiny: event.isShiny,
        requireAlpha: event.isAlpha,
      );
      return ScannerCaughtProgress(
        isCaught: caught,
        caughtCount: caught ? 1 : 0,
        totalCount: 1,
        activeUniqueIds: <String>[targetId],
        missingUniqueIds: caught ? const <String>[] : <String>[targetId],
      );
    }

    final activeIds = resolvePermanentEntryIdsForSpecies(dex, pokemon, pid);
    final missingIds = <String>[];
    var caughtCount = 0;
    for (final id in activeIds) {
      if (_isUniqueIdCaughtForEvent(
        dex,
        id,
        requireShiny: event.isShiny,
        requireAlpha: event.isAlpha,
      )) {
        caughtCount++;
      } else {
        missingIds.add(id);
      }
    }

    return ScannerCaughtProgress(
      isCaught: activeIds.isNotEmpty && missingIds.isEmpty,
      caughtCount: caughtCount,
      totalCount: activeIds.length,
      activeUniqueIds: activeIds,
      missingUniqueIds: missingIds,
    );
  }

  /// Checks whether [event] (including its specific form if set, or all active
  /// permanent catchable forms when OCR omits the form, plus required shiny/alpha
  /// upgrade flags) is currently marked as caught in [dex].
  static bool isEventCaughtInDex(
    UserDex? dex,
    Pokemon? pokemon,
    ScannerEvent event,
  ) =>
      evaluateEventCaughtProgress(dex, pokemon, event).isCaught;

  /// Resolves the next `uniqueId` to mark when the user triggers catch on a
  /// species/event: uses exact form matching when [formName] is explicit, and
  /// otherwise Smart-Fills the first uncaught permanent entry in [targetDex].
  static String resolveNextCatchTargetUniqueId({
    required UserDex? targetDex,
    required Pokemon? pokemon,
    required int pokemonId,
    String? formName,
    bool isShiny = false,
    bool isAlpha = false,
  }) {
    if (targetDex == null) return pokemonId.toString();
    final trimmedForm = formName?.trim();
    if (trimmedForm != null &&
        trimmedForm.isNotEmpty &&
        trimmedForm != 'normal') {
      return resolveTargetUniqueId(
        targetDex: targetDex,
        pokemon: pokemon,
        pokemonId: pokemonId,
        formName: trimmedForm,
      );
    }
    final progress = evaluateEventCaughtProgress(
      targetDex,
      pokemon,
      ScannerEvent(
        type: ScannerEventType.encounter,
        rawText: '',
        matchedName: '',
        pokemonId: pokemonId,
        isShiny: isShiny,
        isAlpha: isAlpha,
        timestamp: DateTime.fromMillisecondsSinceEpoch(0),
      ),
    );
    if (progress.missingUniqueIds.isNotEmpty) {
      return progress.missingUniqueIds.first;
    }
    if (progress.activeUniqueIds.isNotEmpty) {
      return progress.activeUniqueIds.first;
    }
    return pokemonId.toString();
  }

  static String _effectiveEventTargetId(
    ScannerEvent event, {
    required UserDex? targetDex,
    Pokemon? pokemon,
  }) {
    if (event.autoAddedTargetId != null && event.autoAddedTargetId!.isNotEmpty) {
      return event.autoAddedTargetId!;
    }
    final pid = event.pokemonId;
    if (pid == null) return '';
    return resolveTargetUniqueId(
      targetDex: targetDex,
      pokemon: pokemon,
      pokemonId: pid,
      formName: event.formName,
    );
  }

  /// Resolves the target ID or list of permanent form IDs to unmark for a
  /// species/form combination.
  static ({String? targetUniqueId, List<String>? targetUniqueIds})
      resolveUncaughtTargets({
    required UserDex targetDex,
    required Pokemon? pokemon,
    required int pokemonId,
    String? formName,
  }) {
    final trimmedForm = formName?.trim();
    final hasExplicitForm = trimmedForm != null &&
        trimmedForm.isNotEmpty &&
        trimmedForm != 'normal';
    if (hasExplicitForm) {
      return (
        targetUniqueId: resolveTargetUniqueId(
          targetDex: targetDex,
          pokemon: pokemon,
          pokemonId: pokemonId,
          formName: trimmedForm,
        ),
        targetUniqueIds: null,
      );
    }
    return (
      targetUniqueId: null,
      targetUniqueIds: resolvePermanentEntryIdsForSpecies(
        targetDex,
        pokemon,
        pokemonId,
      ),
    );
  }

  /// Annotates an incoming acquisition [event] (`caught`, `gift`, `trade`) with
  /// `autoAddedCaught`, `autoAddedShiny`, `autoAddedAlpha`, and `autoAddedTargetId`
  /// relative to [targetDex] when [autoMarkCaught] is enabled.
  static ScannerEvent prepareIncomingEvent(
    ScannerEvent event, {
    required UserDex? targetDex,
    required bool autoMarkCaught,
    Pokemon? pokemon,
  }) {
    if (!autoMarkCaught ||
        !event.type.isAcquisitionEvent ||
        event.pokemonId == null ||
        targetDex == null) {
      return event;
    }
    final targetId = resolveNextCatchTargetUniqueId(
      targetDex: targetDex,
      pokemon: pokemon,
      pokemonId: event.pokemonId!,
      formName: event.formName,
      isShiny: event.isShiny,
      isAlpha: event.isAlpha,
    );
    final alreadyCaught =
        targetDex.caughtIds.any((id) => _matchesTargetId(id, targetId));
    final alreadyShiny =
        targetDex.shinyIds.any((id) => _matchesTargetId(id, targetId));
    final alreadyAlpha =
        targetDex.alphaIds.any((id) => _matchesTargetId(id, targetId));
    return event.copyWith(
      autoAddedCaught: !alreadyCaught,
      autoAddedShiny: event.isShiny && !alreadyShiny,
      autoAddedAlpha: event.isAlpha && !alreadyAlpha,
      autoAddedTargetId: targetId,
    );
  }

  /// Inserts [incoming] at the head of [events], or upgrades a matching recent
  /// wild [ScannerEventType.encounter] entry in-place when a delayed Zone A
  /// [ScannerEventType.trainerBattle] frame arrives for the same species/slot.
  /// Returns `true` when an existing entry was upgraded in-place.
  static bool insertOrUpgradeFeedEvent(
    List<ScannerEvent> events,
    ScannerEvent incoming, {
    int maxEntries = 50,
    Duration upgradeWindow = const Duration(seconds: 10),
  }) {
    if (incoming.type == ScannerEventType.trainerBattle &&
        incoming.pokemonId != null) {
      for (int i = 0; i < events.length; i++) {
        final existing = events[i];
        if (existing.type == ScannerEventType.encounter &&
            existing.pokemonId == incoming.pokemonId &&
            existing.instanceIndex == incoming.instanceIndex &&
            incoming.timestamp.difference(existing.timestamp).abs() <=
                upgradeWindow) {
          events[i] = incoming.copyWith(
            isShiny: existing.isShiny || incoming.isShiny,
            isAlpha: existing.isAlpha || incoming.isAlpha,
          );
          return true;
        }
      }
    }
    events.insert(0, incoming);
    if (events.length > maxEntries) {
      events.removeLast();
    }
    return false;
  }

  /// Persists caught/shiny/alpha flags for [targetUniqueId] (or [pokemonId]) in [targetDex],
  /// mirroring `DexProvider.togglePokemon` parity for Custom-Box instance IDs and Shiny Dexes.
  /// Returns `true` if [targetDex] was mutated.
  static Future<bool> persistCaughtStatus(
    DexProvider dexProvider,
    UserDex targetDex,
    int pokemonId, {
    String? targetUniqueId,
    bool isShiny = false,
    bool isAlpha = false,
    bool skipSaveIfUnchanged = false,
    void Function()? onLocalStateUpdated,
  }) async {
    final idStr = (targetUniqueId != null && targetUniqueId.isNotEmpty)
        ? targetUniqueId
        : pokemonId.toString();
    final effectiveShiny = isShiny || targetDex.isShinyDex;
    final baseId = DexLogicHelper.getBaseId(idStr);
    final rawNumber = baseId.split('_').first;
    final isSecondary = DexLogicHelper.isSecondaryForm(baseId);
    final isGenderVariant = baseId.endsWith('_m') || baseId.endsWith('_f');

    final idsToMark = <String>{idStr};
    if (!isSecondary && !isGenderVariant && rawNumber.isNotEmpty) {
      idsToMark.add(rawNumber);
    }
    for (final box in targetDex.customBoxes) {
      for (final boxId in box.pokemonIds) {
        if (boxId.contains('__') && _matchesTargetId(boxId, idStr)) {
          idsToMark.add(boxId);
        }
      }
    }

    var mutated = false;
    final mutatedIds = <String>{};
    for (final id in idsToMark) {
      var idMutated = false;
      if (!targetDex.caughtIds.contains(id)) {
        targetDex.caughtIds.add(id);
        idMutated = true;
      }
      if (effectiveShiny && !targetDex.shinyIds.contains(id)) {
        targetDex.shinyIds.add(id);
        idMutated = true;
      }
      if (isAlpha && !targetDex.alphaIds.contains(id)) {
        targetDex.alphaIds.add(id);
        idMutated = true;
      }
      if (idMutated) {
        mutated = true;
        mutatedIds.add(id);
      }
    }
    if (skipSaveIfUnchanged && !mutated) return false;
    if (mutated) {
      onLocalStateUpdated?.call();
    }

    final saveTargets = mutatedIds.isNotEmpty ? mutatedIds : <String>{idStr};
    for (final id in saveTargets) {
      try {
        await DatabaseService.instance.savePokemonStatus(
          targetDex.id,
          id,
          isCaught: true,
          isShiny: effectiveShiny ? true : null,
          isAlpha: isAlpha ? true : null,
        );
      } catch (_) {
        // DatabaseService might be mocked or in memory in tests.
      }
    }
    await dexProvider.saveUserDexAndSync(targetDex);
    return mutated;
  }

  /// Removes caught, shiny, and alpha flags for [targetUniqueId] (or all IDs in
  /// [targetUniqueIds], falling back to [pokemonId]) from [targetDex], including
  /// matching `_normal` (for base IDs) and custom-box instances (`<idStr>__*`).
  /// Returns `true` if [targetDex] was mutated.
  static Future<bool> persistUncaughtStatus(
    DexProvider dexProvider,
    UserDex targetDex,
    int pokemonId, {
    String? targetUniqueId,
    List<String>? targetUniqueIds,
    bool skipSaveIfUnchanged = false,
    void Function()? onLocalStateUpdated,
  }) async {
    final idStr = (targetUniqueId != null && targetUniqueId.isNotEmpty)
        ? targetUniqueId
        : pokemonId.toString();
    final effectiveTargets =
        (targetUniqueIds != null && targetUniqueIds.isNotEmpty)
            ? targetUniqueIds
            : <String>[idStr];

    bool matches(String id) =>
        effectiveTargets.any((target) => _matchesTargetId(id, target));

    final matchedIds = <String>{
      ...targetDex.caughtIds.where(matches),
      ...targetDex.shinyIds.where(matches),
      ...targetDex.alphaIds.where(matches),
    };

    if (matchedIds.isEmpty &&
        effectiveTargets.length == 1 &&
        !_tracksSeparateForms(targetDex)) {
      final cleanTarget =
          idStr.startsWith('shiny:') ? idStr.substring(6) : idStr;
      if (!cleanTarget.contains('_') &&
          DexLogicHelper.isPokemonCaught(targetDex, cleanTarget)) {
        final prefix = '${cleanTarget}_';
        bool matchesFallback(String id) {
          final clean = id.startsWith('shiny:') ? id.substring(6) : id;
          return clean.startsWith(prefix);
        }

        matchedIds.addAll(targetDex.caughtIds.where(matchesFallback));
        matchedIds.addAll(targetDex.shinyIds.where(matchesFallback));
        matchedIds.addAll(targetDex.alphaIds.where(matchesFallback));
      }
    }

    var mutated = false;
    final removedFlags = <String, ({bool hadShiny, bool hadAlpha})>{};
    for (final id in matchedIds) {
      final hadShiny = targetDex.shinyIds.contains(id);
      final hadAlpha = targetDex.alphaIds.contains(id);
      final removedCaught = targetDex.caughtIds.remove(id);
      final removedShiny = targetDex.shinyIds.remove(id);
      final removedAlpha = targetDex.alphaIds.remove(id);
      if (removedCaught || removedShiny || removedAlpha) {
        mutated = true;
      }
      removedFlags[id] = (hadShiny: hadShiny, hadAlpha: hadAlpha);
    }

    // Clean up orphaned bare raw species ID when removing multiple permanent forms
    // leaves no remaining base entry for the species.
    if (effectiveTargets.length > 1) {
      final rawSpecies = pokemonId.toString();
      final hasRemainingEntry = targetDex.caughtIds.any((id) {
        final clean = id.startsWith('shiny:') ? id.substring(6) : id;
        if (clean == rawSpecies) return false;
        final base = DexLogicHelper.getBaseId(clean);
        return base == rawSpecies || base.startsWith('${rawSpecies}_');
      });
      if (!hasRemainingEntry) {
        final orphanIds = <String>{
          ...targetDex.caughtIds.where((id) {
            final clean = id.startsWith('shiny:') ? id.substring(6) : id;
            return clean == rawSpecies;
          }),
          ...targetDex.shinyIds.where((id) {
            final clean = id.startsWith('shiny:') ? id.substring(6) : id;
            return clean == rawSpecies;
          }),
          ...targetDex.alphaIds.where((id) {
            final clean = id.startsWith('shiny:') ? id.substring(6) : id;
            return clean == rawSpecies;
          }),
        };
        for (final orphanId in orphanIds) {
          final hadShiny = targetDex.shinyIds.contains(orphanId);
          final hadAlpha = targetDex.alphaIds.contains(orphanId);
          final removedCaught = targetDex.caughtIds.remove(orphanId);
          final removedShiny = targetDex.shinyIds.remove(orphanId);
          final removedAlpha = targetDex.alphaIds.remove(orphanId);
          if (removedCaught || removedShiny || removedAlpha) {
            mutated = true;
            removedFlags[orphanId] = (hadShiny: hadShiny, hadAlpha: hadAlpha);
          }
        }
      }
    }

    if (skipSaveIfUnchanged && !mutated) return false;
    if (mutated) {
      onLocalStateUpdated?.call();
    }

    if (removedFlags.isEmpty) {
      for (final target in effectiveTargets) {
        try {
          await DatabaseService.instance.savePokemonStatus(
            targetDex.id,
            target,
            isCaught: false,
          );
        } catch (_) {
          // DatabaseService might be mocked or in memory in tests.
        }
      }
    } else {
      for (final entry in removedFlags.entries) {
        try {
          await DatabaseService.instance.savePokemonStatus(
            targetDex.id,
            entry.key,
            isCaught: false,
            isShiny: entry.value.hadShiny ? false : null,
            isAlpha: entry.value.hadAlpha ? false : null,
          );
        } catch (_) {
          // DatabaseService might be mocked or in memory in tests.
        }
      }
    }
    await dexProvider.saveUserDexAndSync(targetDex);
    return mutated;
  }

  /// Checks whether [events] has another caught entry for [targetId] (or [pokemonId])
  /// outside [excludeIndex] (optionally requiring shiny/alpha).
  static bool hasOtherCaughtEvent(
    List<ScannerEvent> events,
    int excludeIndex,
    int pokemonId, {
    String? targetId,
    UserDex? targetDex,
    List<Pokemon> allPokemon = const [],
    bool requireShiny = false,
    bool requireAlpha = false,
  }) {
    final desiredTargetId = targetId ?? pokemonId.toString();
    final pokeMap = allPokemon.isEmpty
        ? const <int, Pokemon>{}
        : {for (final p in allPokemon) p.id: p};
    for (int i = 0; i < events.length; i++) {
      if (i == excludeIndex) continue;
      final ev = events[i];
      if (!ev.type.isAcquisitionEvent || ev.pokemonId != pokemonId) {
        continue;
      }
      if (targetId != null) {
        final evTargetId = _effectiveEventTargetId(
          ev,
          targetDex: targetDex,
          pokemon: pokeMap[pokemonId],
        );
        if (evTargetId != desiredTargetId &&
            !_matchesTargetId(evTargetId, desiredTargetId)) {
          continue;
        }
      }
      if (requireShiny && !ev.isShiny) continue;
      if (requireAlpha && !ev.isAlpha) continue;
      return true;
    }
    return false;
  }

  static Set<String> _rollbackMatchingIds(
    UserDex targetDex,
    String oldTargetId, {
    required bool removeCaught,
    required bool removeShiny,
    required bool removeAlpha,
  }) {
    final affectedIds = <String>{};
    if (removeCaught) {
      final toRemove = targetDex.caughtIds
          .where((id) => _matchesTargetId(id, oldTargetId))
          .toList(growable: false);
      for (final id in toRemove) {
        if (targetDex.caughtIds.remove(id)) affectedIds.add(id);
      }
    }
    if (removeShiny) {
      final toRemove = targetDex.shinyIds
          .where((id) => _matchesTargetId(id, oldTargetId))
          .toList(growable: false);
      for (final id in toRemove) {
        if (targetDex.shinyIds.remove(id)) affectedIds.add(id);
      }
    }
    if (removeAlpha) {
      final toRemove = targetDex.alphaIds
          .where((id) => _matchesTargetId(id, oldTargetId))
          .toList(growable: false);
      for (final id in toRemove) {
        if (targetDex.alphaIds.remove(id)) affectedIds.add(id);
      }
    }
    return affectedIds;
  }

  /// Corrects event at [index] in [events], rolling back auto-added dex flags
  /// when appropriate (including form changes) and persisting the corrected entry.
  static Future<ScannerEvent> correctEventAt({
    required List<ScannerEvent> events,
    required int index,
    required int newPokemonId,
    required String newPokemonName,
    required DexProvider dexProvider,
    required UserDex? targetDex,
    required bool autoMarkCaught,
    ScannerEventType? newType,
    bool? isShiny,
    bool? isAlpha,
    String? newFormName,
    int? newFormImageId,
    bool clearForm = false,
    Pokemon? newPokemon,
  }) async {
    final oldEvent = events[index];
    final oldId = oldEvent.pokemonId;
    final sameSpecies = oldId == newPokemonId;
    final nextType = newType ?? oldEvent.type;
    final nextShiny = isShiny ?? oldEvent.isShiny;
    final nextAlpha = isAlpha ?? oldEvent.isAlpha;
    final effectiveClearForm = clearForm || (newFormName == null && !sameSpecies);
    final nextFormName = effectiveClearForm
        ? null
        : (newFormName ?? oldEvent.formName);
    final nextFormImageId = effectiveClearForm
        ? null
        : (newFormImageId ?? oldEvent.formImageId);
    final nextFormSource = (effectiveClearForm || newFormName != null)
        ? FormDetectionSource.manual
        : oldEvent.formDetectionSource;

    final wasAcquisition = oldEvent.type.isAcquisitionEvent;
    final isNowAcquisition = nextType.isAcquisitionEvent;

    bool addedCaught = false;
    bool addedShiny = false;
    bool addedAlpha = false;
    String? addedTargetId;
    bool removeCaught = false;
    bool removeShiny = false;
    bool removeAlpha = false;
    bool dexMutated = false;

    final resolvedNewPokemon = newPokemon ??
        dexProvider.allPokemon.where((p) => p.id == newPokemonId).firstOrNull;
    final resolvedOldPokemon = oldId == null
        ? null
        : (oldId == newPokemonId
              ? resolvedNewPokemon
              : dexProvider.allPokemon.where((p) => p.id == oldId).firstOrNull);

    final oldTargetId = oldId == null
        ? null
        : _effectiveEventTargetId(
            oldEvent,
            targetDex: targetDex,
            pokemon: resolvedOldPokemon,
          );
    final newTargetId = targetDex != null
        ? resolveTargetUniqueId(
            targetDex: targetDex,
            pokemon: resolvedNewPokemon,
            pokemonId: newPokemonId,
            formName: nextFormName,
          )
        : newPokemonId.toString();

    final rolledBackIds = <String>{};

    if (targetDex != null) {
      if (wasAcquisition && oldId != null && oldTargetId != null) {
        final leavingTarget = !isNowAcquisition ||
            (oldTargetId != newTargetId &&
                !_matchesTargetId(oldTargetId, newTargetId));
        removeCaught = oldEvent.autoAddedCaught &&
            leavingTarget &&
            !hasOtherCaughtEvent(
              events,
              index,
              oldId,
              targetId: oldTargetId,
              targetDex: targetDex,
              allPokemon: dexProvider.allPokemon,
            );
        removeShiny = oldEvent.autoAddedShiny &&
            (leavingTarget || !nextShiny) &&
            !hasOtherCaughtEvent(
              events,
              index,
              oldId,
              targetId: oldTargetId,
              targetDex: targetDex,
              allPokemon: dexProvider.allPokemon,
              requireShiny: true,
            );
        removeAlpha = oldEvent.autoAddedAlpha &&
            (leavingTarget || !nextAlpha) &&
            !hasOtherCaughtEvent(
              events,
              index,
              oldId,
              targetId: oldTargetId,
              targetDex: targetDex,
              allPokemon: dexProvider.allPokemon,
              requireAlpha: true,
            );

        rolledBackIds.addAll(
          _rollbackMatchingIds(
            targetDex,
            oldTargetId,
            removeCaught: removeCaught,
            removeShiny: removeShiny,
            removeAlpha: removeAlpha,
          ),
        );
        if (rolledBackIds.isNotEmpty) {
          dexMutated = true;
        }
      }

      if (autoMarkCaught && isNowAcquisition) {
        final sameTargetAndWasAcq = wasAcquisition &&
            oldTargetId != null &&
            (oldTargetId == newTargetId ||
                _matchesTargetId(oldTargetId, newTargetId));
        addedTargetId = newTargetId;
        addedCaught = (sameTargetAndWasAcq && oldEvent.autoAddedCaught) ||
            !targetDex.caughtIds.contains(newTargetId);
        addedShiny = nextShiny &&
            ((sameTargetAndWasAcq && oldEvent.autoAddedShiny) ||
                !targetDex.shinyIds.contains(newTargetId));
        addedAlpha = nextAlpha &&
            ((sameTargetAndWasAcq && oldEvent.autoAddedAlpha) ||
                !targetDex.alphaIds.contains(newTargetId));

        if (!targetDex.caughtIds.contains(newTargetId)) {
          targetDex.caughtIds.add(newTargetId);
          dexMutated = true;
        }
        if (nextShiny && !targetDex.shinyIds.contains(newTargetId)) {
          targetDex.shinyIds.add(newTargetId);
          dexMutated = true;
        }
        if (nextAlpha && !targetDex.alphaIds.contains(newTargetId)) {
          targetDex.alphaIds.add(newTargetId);
          dexMutated = true;
        }
      }
    }

    final updated = oldEvent.copyWith(
      type: nextType,
      pokemonId: newPokemonId,
      matchedName: newPokemonName,
      isShiny: nextShiny,
      isAlpha: nextAlpha,
      autoAddedCaught: addedCaught,
      autoAddedShiny: addedShiny,
      autoAddedAlpha: addedAlpha,
      autoAddedTargetId: addedTargetId,
      clearAutoAddedTargetId: addedTargetId == null,
      formName: nextFormName,
      formImageId: nextFormImageId,
      formDetectionSource: nextFormSource,
      clearForm: effectiveClearForm,
    );
    events[index] = updated;

    if (targetDex != null && dexMutated) {
      if (oldTargetId != null && (removeCaught || removeShiny || removeAlpha)) {
        final dbTargets =
            rolledBackIds.isNotEmpty ? rolledBackIds : <String>{oldTargetId};
        for (final id in dbTargets) {
          try {
            await DatabaseService.instance.savePokemonStatus(
              targetDex.id,
              id,
              isCaught: removeCaught ? false : null,
              isShiny: removeShiny ? false : null,
              isAlpha: removeAlpha ? false : null,
            );
          } catch (_) {}
        }
      }
      if (autoMarkCaught && isNowAcquisition) {
        try {
          await DatabaseService.instance.savePokemonStatus(
            targetDex.id,
            newTargetId,
            isCaught: true,
            isShiny: nextShiny ? true : null,
            isAlpha: nextAlpha ? true : null,
          );
        } catch (_) {}
      }
      await dexProvider.saveUserDexAndSync(targetDex);
    }

    return updated;
  }

  /// Deletes event at [index] in [events] and rolls back any dex flags that
  /// were automatically added solely by that event.
  static Future<void> deleteEventAt({
    required List<ScannerEvent> events,
    required int index,
    required DexProvider dexProvider,
    required UserDex? targetDex,
  }) async {
    if (index < 0 || index >= events.length) return;
    final oldEvent = events[index];

    if (targetDex != null &&
        oldEvent.type.isAcquisitionEvent &&
        oldEvent.pokemonId != null) {
      final oldId = oldEvent.pokemonId!;
      final oldPoke = dexProvider.allPokemon.where((p) => p.id == oldId).firstOrNull;
      final oldTargetId = _effectiveEventTargetId(
        oldEvent,
        targetDex: targetDex,
        pokemon: oldPoke,
      );
      final removeCaught = oldEvent.autoAddedCaught &&
          !hasOtherCaughtEvent(
            events,
            index,
            oldId,
            targetId: oldTargetId,
            targetDex: targetDex,
            allPokemon: dexProvider.allPokemon,
          );
      final removeShiny = oldEvent.autoAddedShiny &&
          !hasOtherCaughtEvent(
            events,
            index,
            oldId,
            targetId: oldTargetId,
            targetDex: targetDex,
            allPokemon: dexProvider.allPokemon,
            requireShiny: true,
          );
      final removeAlpha = oldEvent.autoAddedAlpha &&
          !hasOtherCaughtEvent(
            events,
            index,
            oldId,
            targetId: oldTargetId,
            targetDex: targetDex,
            allPokemon: dexProvider.allPokemon,
            requireAlpha: true,
          );

      final rolledBackIds = _rollbackMatchingIds(
        targetDex,
        oldTargetId,
        removeCaught: removeCaught,
        removeShiny: removeShiny,
        removeAlpha: removeAlpha,
      );
      final dexMutated = rolledBackIds.isNotEmpty;

      events.removeAt(index);

      if (dexMutated) {
        for (final id in rolledBackIds) {
          try {
            await DatabaseService.instance.savePokemonStatus(
              targetDex.id,
              id,
              isCaught: removeCaught ? false : null,
              isShiny: removeShiny ? false : null,
              isAlpha: removeAlpha ? false : null,
            );
          } catch (_) {}
        }
        try {
          await dexProvider.saveUserDexAndSync(targetDex);
        } catch (_) {}
      }
      return;
    }

    events.removeAt(index);
  }

  /// Builds ranked top-10 candidate matches for event correction.
  static List<({int id, String name, double confidence})> buildCorrectionTop10({
    required ScannerEvent event,
    required PokemonFuzzyMatcher matcher,
    required Map<int, Pokemon> pokemonMap,
    String languageCode = 'de',
  }) {
    final rawRankedMap = <int, double>{};
    for (final alt in event.alternatives) {
      final prev = rawRankedMap[alt.pokemonId] ?? 0.0;
      if (alt.confidence > prev) rawRankedMap[alt.pokemonId] = alt.confidence;
    }
    for (final fuzzy in matcher.matchTopK(
      event.rawText,
      limit: 10,
      threshold: 0.20,
    )) {
      final prev = rawRankedMap[fuzzy.pokemonId] ?? 0.0;
      if (fuzzy.confidence > prev) {
        rawRankedMap[fuzzy.pokemonId] = fuzzy.confidence;
      }
    }
    if (event.pokemonId != null && !rawRankedMap.containsKey(event.pokemonId)) {
      rawRankedMap[event.pokemonId!] = event.confidence;
    }

    String resolveName(int id, [String? fallback]) =>
        pokemonMap[id]?.getName(languageCode) ?? fallback ?? '#$id';

    final list = rawRankedMap.entries
        .map(
          (e) => (
            id: e.key,
            name: resolveName(
              e.key,
              e.key == event.pokemonId ? event.matchedName : null,
            ),
            confidence: e.value,
          ),
        )
        .toList()
      ..sort((a, b) {
        final cmp = b.confidence.compareTo(a.confidence);
        return cmp != 0 ? cmp : a.id.compareTo(b.id);
      });
    return list.take(10).toList(growable: false);
  }

  /// Refreshes cached evolution chain status for [event] against [activeDex]
  /// and notifies [onStatusChanged] when updated.
  void refreshEvolutionStatusFor({
    required ScannerEvent? event,
    required UserDex? activeDex,
    required DexProvider dexProvider,
    required String languageCode,
    required bool Function() isMounted,
    required void Function(EvolutionCheckStatus? status) onStatusChanged,
    void Function(EvolutionCheckStatus? status)? onSyncServiceStatus,
  }) {
    final syncService = onSyncServiceStatus ??
        DesktopTrackerService.instance.updateEvolutionStatus;
    final pid = event?.pokemonId;
    if (pid == null || pid <= 0 || activeDex == null) {
      if (activeEvolutionStatus != null) {
        activeEvolutionStatus = null;
        onStatusChanged(null);
      }
      syncService(null);
      return;
    }

    final dexSig =
        '${activeDex.id}:${activeDex.caughtIds.length}:${activeDex.shinyIds.length}';
    if (_lastEvoPokemonId == pid &&
        _lastEvoDexKey == dexSig &&
        activeEvolutionStatus != null) {
      return;
    }
    _lastEvoPokemonId = pid;
    _lastEvoDexKey = dexSig;

    final byId = <int, Pokemon>{
      for (final p in dexProvider.allPokemon) p.id: p,
    };
    final target = byId[pid];
    if (target == null || target.evolutionChainId == -1) {
      activeEvolutionStatus = null;
      onStatusChanged(null);
      syncService(null);
      return;
    }

    final chainId = target.evolutionChainId;
    if (_evoChainCache.containsKey(chainId)) {
      final status = EvolutionChainHelper.evaluate(
        pokemonId: pid,
        chainData: _evoChainCache[chainId],
        activeDex: activeDex,
        pokemonById: byId,
        languageCode: languageCode,
      );
      activeEvolutionStatus = status;
      if (isMounted()) onStatusChanged(status);
      syncService(status);
      return;
    }

    unawaited(() async {
      try {
        final chain = await DatabaseService.instance.getEvolutionChain(chainId);
        _evoChainCache[chainId] = chain;
        if (!isMounted()) return;
        final status = EvolutionChainHelper.evaluate(
          pokemonId: pid,
          chainData: chain,
          activeDex: activeDex,
          pokemonById: byId,
          languageCode: languageCode,
        );
        activeEvolutionStatus = status;
        onStatusChanged(status);
        syncService(status);
      } catch (_) {
        // Ignore in isolated widget tests without sqlite
      }
    }());
  }
}
