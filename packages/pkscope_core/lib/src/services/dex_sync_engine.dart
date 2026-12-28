import 'dart:collection';

import '../models/pokemon_unique_id.dart';
import '../models/user_dex.dart';
import 'cross_dex_lookup.dart';

/// Resolves which `uniqueId` in [targetDex] corresponds to [sourceUniqueId],
/// or returns `null` if the Pokémon/form is not present in [targetDex].
typedef DexTargetResolver = String? Function(
  UserDex targetDex,
  String sourceUniqueId, {
  required bool matchBaseSpeciesForForms,
});

/// A single computed status update to apply to a linked target Dex.
class DexSyncMutation {
  final String dexId;
  final String targetUniqueId;
  final bool? isCaught;
  final bool? isShiny;
  final bool? isAlpha;

  const DexSyncMutation({
    required this.dexId,
    required this.targetUniqueId,
    this.isCaught,
    this.isShiny,
    this.isAlpha,
  });

  bool get isNoOp => isCaught == null && isShiny == null && isAlpha == null;

  @override
  String toString() =>
      'DexSyncMutation(dex: $dexId, uid: $targetUniqueId, caught: $isCaught, shiny: $isShiny, alpha: $isAlpha)';
}

/// Pure-Dart BFS propagation engine for cross-Dex auto-sync links.
///
/// Guarantees:
/// * Transitive propagation (`A -> B -> C -> ...`) across arbitrary chain depth.
/// * Strict cycle protection via a `visitedDexIds` set (`A <-> B` and loops never spin).
/// * Shiny-Dex safety guard: plain catches from non-Shiny Dexes never mark a Shiny Dex.
/// * Form/gender resolution delegated to [DexTargetResolver].
class DexSyncEngine {
  DexSyncEngine._();

  /// Computes all downstream [DexSyncMutation]s starting from [sourceDexId]
  /// when [sourceUniqueId]'s caught, shiny, and/or alpha states change.
  static List<DexSyncMutation> computePropagation({
    required String sourceDexId,
    required String sourceUniqueId,
    required List<UserDex> allDexes,
    required DexTargetResolver resolver,
    bool? isCaught,
    bool? isShiny,
    bool? isAlpha,
  }) {
    final dexById = <String, UserDex>{for (final d in allDexes) d.id: d};
    final sourceDex = dexById[sourceDexId];
    if (sourceDex == null) return const [];

    bool? effCaught = isCaught;
    bool? effShiny = isShiny;
    final bool? effAlpha = isAlpha;

    // On a Shiny Dex, caught and shiny are coupled.
    if (sourceDex.isShinyDex) {
      if (effCaught == true || effShiny == true) {
        effCaught = true;
        effShiny = true;
      } else if (effCaught == false || effShiny == false) {
        effCaught = false;
        effShiny = false;
      }
    }

    if (effCaught == null && effShiny == null && effAlpha == null) {
      return const [];
    }

    final visited = <String>{sourceDexId};
    final queue = Queue<({
      UserDex dex,
      String uniqueId,
      bool? caught,
      bool? shiny,
      bool? alpha,
    })>();

    queue.add((
      dex: sourceDex,
      uniqueId: sourceUniqueId,
      caught: effCaught,
      shiny: effShiny,
      alpha: effAlpha,
    ));

    final mutations = <DexSyncMutation>[];

    while (queue.isNotEmpty) {
      final current = queue.removeFirst();

      for (final link in current.dex.syncLinks) {
        if (link.targetDexId.isEmpty || visited.contains(link.targetDexId)) {
          continue;
        }
        final targetDex = dexById[link.targetDexId];
        if (targetDex == null) continue;

        final targetUniqueId = resolver(
          targetDex,
          current.uniqueId,
          matchBaseSpeciesForForms: link.matchBaseSpeciesForForms,
        );
        if (targetUniqueId == null || targetUniqueId.isEmpty) {
          continue;
        }

        bool? nextCaught;
        if (current.caught == true && link.syncCaught) {
          nextCaught = true;
        } else if (current.caught == false &&
            link.syncCaught &&
            link.syncUnmark) {
          nextCaught = false;
        }

        bool? nextShiny;
        if (current.shiny == true && link.syncShiny) {
          nextShiny = true;
        } else if (current.shiny == false &&
            link.syncShiny &&
            link.syncUnmark) {
          nextShiny = false;
        }

        bool? nextAlpha;
        if (current.alpha == true && link.syncAlpha) {
          nextAlpha = true;
        } else if (current.alpha == false &&
            link.syncAlpha &&
            link.syncUnmark) {
          nextAlpha = false;
        }

        // Shiny-Dex safety guard: never mark/unmark a Shiny Dex from a plain non-shiny change.
        if (targetDex.isShinyDex) {
          if (nextShiny == true) {
            nextCaught = true;
          } else if (nextShiny == false) {
            nextCaught = false;
            nextAlpha = null;
          } else {
            nextCaught = null;
            nextAlpha = null;
          }
        }

        if (nextCaught == null && nextShiny == null && nextAlpha == null) {
          continue;
        }

        visited.add(targetDex.id);
        mutations.add(
          DexSyncMutation(
            dexId: targetDex.id,
            targetUniqueId: targetUniqueId,
            isCaught: nextCaught,
            isShiny: nextShiny,
            isAlpha: nextAlpha,
          ),
        );

        queue.add((
          dex: targetDex,
          uniqueId: targetUniqueId,
          caught: nextCaught,
          shiny: nextShiny,
          alpha: nextAlpha,
        ));
      }
    }

    return mutations;
  }

  /// Computes additive one-time backfill mutations from [sourceDexId] to its
  /// linked targets (or strictly [onlyTargetDexId] if specified).
  ///
  /// Only emits mutations for flags not already set in the target Dex, so the
  /// returned count accurately reflects newly synchronized entries.
  static List<DexSyncMutation> computeBackfill({
    required String sourceDexId,
    required List<UserDex> allDexes,
    required DexTargetResolver resolver,
    String? onlyTargetDexId,
  }) {
    final dexById = <String, UserDex>{for (final d in allDexes) d.id: d};
    final sourceDex = dexById[sourceDexId];
    if (sourceDex == null || sourceDex.syncLinks.isEmpty) return const [];

    final effectiveSource = onlyTargetDexId == null
        ? sourceDex
        : sourceDex.copyWith(
            syncLinks: sourceDex.syncLinks
                .where((l) => l.targetDexId == onlyTargetDexId)
                .toList(),
          );
    if (effectiveSource.syncLinks.isEmpty) return const [];

    final workingDexes = allDexes
        .map((d) => d.id == sourceDexId ? effectiveSource : d)
        .toList();

    final allSourceIds = <String>{
      ...sourceDex.caughtIds,
      ...sourceDex.shinyIds,
      ...sourceDex.alphaIds,
    }..removeWhere((id) => id.isEmpty || isPlaceholderUniqueId(id));

    if (allSourceIds.isEmpty) return const [];

    // Deduplicate merged mutations per (dexId, targetUniqueId)
    final merged = <String, DexSyncMutation>{};

    for (final uid in allSourceIds) {
      final hasCaught = sourceDex.caughtIds.contains(uid);
      final hasShiny = sourceDex.shinyIds.contains(uid);
      final hasAlpha = sourceDex.alphaIds.contains(uid);

      final props = computePropagation(
        sourceDexId: sourceDexId,
        sourceUniqueId: uid,
        allDexes: workingDexes,
        resolver: resolver,
        isCaught: hasCaught ? true : null,
        isShiny: hasShiny ? true : null,
        isAlpha: hasAlpha ? true : null,
      );

      for (final m in props) {
        final targetDex = dexById[m.dexId];
        if (targetDex == null) continue;

        final addCaught = m.isCaught == true &&
                !CrossDexLookup.isStatusSet(targetDex.caughtIds, m.targetUniqueId)
            ? true
            : null;
        final addShiny = m.isShiny == true &&
                !CrossDexLookup.isStatusSet(targetDex.shinyIds, m.targetUniqueId)
            ? true
            : null;
        final addAlpha = m.isAlpha == true &&
                !CrossDexLookup.isStatusSet(targetDex.alphaIds, m.targetUniqueId)
            ? true
            : null;

        if (addCaught == null && addShiny == null && addAlpha == null) continue;

        final key = '${m.dexId}::${m.targetUniqueId}';
        final prev = merged[key];
        merged[key] = DexSyncMutation(
          dexId: m.dexId,
          targetUniqueId: m.targetUniqueId,
          isCaught: prev?.isCaught ?? addCaught,
          isShiny: prev?.isShiny ?? addShiny,
          isAlpha: prev?.isAlpha ?? addAlpha,
        );
      }
    }

    return merged.values.toList();
  }
}
