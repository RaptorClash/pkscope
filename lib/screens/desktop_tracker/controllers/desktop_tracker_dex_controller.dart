import 'dart:async';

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

  /// Checks whether [event] (including its specific form if enabled in [dex],
  /// and required shiny/alpha upgrade flags) is currently marked as caught in [dex].
  static bool isEventCaughtInDex(
    UserDex? dex,
    Pokemon? pokemon,
    ScannerEvent event,
  ) {
    if (dex == null || event.pokemonId == null) return false;
    final targetId = resolveTargetUniqueId(
      targetDex: dex,
      pokemon: pokemon,
      pokemonId: event.pokemonId!,
      formName: event.formName,
    );
    final isCaught = _tracksSeparateForms(dex)
        ? dex.caughtIds.any((id) => _matchesTargetId(id, targetId))
        : DexLogicHelper.isPokemonCaught(dex, targetId);
    if (!isCaught) return false;
    if (event.isShiny && !dex.shinyIds.any((id) => _matchesTargetId(id, targetId))) {
      return false;
    }
    if (event.isAlpha && !dex.alphaIds.any((id) => _matchesTargetId(id, targetId))) {
      return false;
    }
    return true;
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
    final targetId = resolveTargetUniqueId(
      targetDex: targetDex,
      pokemon: pokemon,
      pokemonId: event.pokemonId!,
      formName: event.formName,
    );
    return event.copyWith(
      autoAddedCaught: !targetDex.caughtIds.contains(targetId),
      autoAddedShiny: event.isShiny && !targetDex.shinyIds.contains(targetId),
      autoAddedAlpha: event.isAlpha && !targetDex.alphaIds.contains(targetId),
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

  /// Persists caught/shiny/alpha flags for [targetUniqueId] (or [pokemonId]) in [targetDex].
  /// Returns `true` if [targetDex] was mutated.
  static Future<bool> persistCaughtStatus(
    DexProvider dexProvider,
    UserDex targetDex,
    int pokemonId, {
    String? targetUniqueId,
    bool isShiny = false,
    bool isAlpha = false,
    bool skipSaveIfUnchanged = false,
  }) async {
    final idStr = (targetUniqueId != null && targetUniqueId.isNotEmpty)
        ? targetUniqueId
        : pokemonId.toString();
    var mutated = false;
    if (!targetDex.caughtIds.contains(idStr)) {
      targetDex.caughtIds.add(idStr);
      mutated = true;
    }
    if (isShiny && !targetDex.shinyIds.contains(idStr)) {
      targetDex.shinyIds.add(idStr);
      mutated = true;
    }
    if (isAlpha && !targetDex.alphaIds.contains(idStr)) {
      targetDex.alphaIds.add(idStr);
      mutated = true;
    }
    if (skipSaveIfUnchanged && !mutated) return false;

    try {
      await DatabaseService.instance.savePokemonStatus(
        targetDex.id,
        idStr,
        isCaught: true,
        isShiny: isShiny ? true : null,
        isAlpha: isAlpha ? true : null,
      );
    } catch (_) {
      // DatabaseService might be mocked or in memory in tests.
    }
    await dexProvider.saveUserDexAndSync(targetDex);
    return mutated;
  }

  /// Removes caught, shiny, and alpha flags for [targetUniqueId] (or [pokemonId])
  /// from [targetDex], including matching `_normal` (for base IDs) and custom-box
  /// instances (`<idStr>__*`). Returns `true` if [targetDex] was mutated.
  static Future<bool> persistUncaughtStatus(
    DexProvider dexProvider,
    UserDex targetDex,
    int pokemonId, {
    String? targetUniqueId,
    bool skipSaveIfUnchanged = false,
    void Function()? onLocalStateUpdated,
  }) async {
    final idStr = (targetUniqueId != null && targetUniqueId.isNotEmpty)
        ? targetUniqueId
        : pokemonId.toString();

    bool matches(String id) => _matchesTargetId(id, idStr);

    final matchedIds = <String>{
      ...targetDex.caughtIds.where(matches),
      ...targetDex.shinyIds.where(matches),
      ...targetDex.alphaIds.where(matches),
    };

    final cleanTarget =
        idStr.startsWith('shiny:') ? idStr.substring(6) : idStr;
    if (matchedIds.isEmpty &&
        !cleanTarget.contains('_') &&
        !_tracksSeparateForms(targetDex) &&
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

    if (skipSaveIfUnchanged && !mutated) return false;
    if (mutated) {
      onLocalStateUpdated?.call();
    }

    if (matchedIds.isEmpty) {
      try {
        await DatabaseService.instance.savePokemonStatus(
          targetDex.id,
          idStr,
          isCaught: false,
        );
      } catch (_) {
        // DatabaseService might be mocked or in memory in tests.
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
        if (evTargetId != desiredTargetId) continue;
      }
      if (requireShiny && !ev.isShiny) continue;
      if (requireAlpha && !ev.isAlpha) continue;
      return true;
    }
    return false;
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

    if (targetDex != null) {
      if (wasAcquisition && oldId != null && oldTargetId != null) {
        final leavingTarget = !isNowAcquisition || oldTargetId != newTargetId;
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

        if (removeCaught && targetDex.caughtIds.remove(oldTargetId)) {
          dexMutated = true;
        }
        if (removeShiny && targetDex.shinyIds.remove(oldTargetId)) {
          dexMutated = true;
        }
        if (removeAlpha && targetDex.alphaIds.remove(oldTargetId)) {
          dexMutated = true;
        }
      }

      if (autoMarkCaught && isNowAcquisition) {
        final sameTargetAndWasAcq = wasAcquisition && oldTargetId == newTargetId;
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
        try {
          await DatabaseService.instance.savePokemonStatus(
            targetDex.id,
            oldTargetId,
            isCaught: removeCaught ? false : null,
            isShiny: removeShiny ? false : null,
            isAlpha: removeAlpha ? false : null,
          );
        } catch (_) {}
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

      bool dexMutated = false;
      if (removeCaught && targetDex.caughtIds.remove(oldTargetId)) {
        dexMutated = true;
      }
      if (removeShiny && targetDex.shinyIds.remove(oldTargetId)) {
        dexMutated = true;
      }
      if (removeAlpha && targetDex.alphaIds.remove(oldTargetId)) {
        dexMutated = true;
      }

      events.removeAt(index);

      if (dexMutated) {
        try {
          await DatabaseService.instance.savePokemonStatus(
            targetDex.id,
            oldTargetId,
            isCaught: removeCaught ? false : null,
            isShiny: removeShiny ? false : null,
            isAlpha: removeAlpha ? false : null,
          );
        } catch (_) {}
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
