import 'models/scanner_event.dart';

/// Tracks one active or temporarily inactive enemy slot in a battle focus group.
class TrackedFocusEntry {
  ScannerEvent event;
  Duration lastSeenAt;
  bool isInactive;
  Duration? explicitlyInactivatedAt;

  TrackedFocusEntry({
    required this.event,
    required this.lastSeenAt,
    this.isInactive = false,
  });
}

/// Per-slot focus group state holding up to 5 concurrent battle opponents.
class ActiveFocusState {
  final List<TrackedFocusEntry> entries = [];
  Duration lastAnyEnemySeenAt;

  ActiveFocusState({required this.lastAnyEnemySeenAt});
}

/// Encapsulates single-screen Live-Fokus grouping, grace-period aging, trainer
/// battle timeouts, explicit faint/catch locks, and signature deduplication.
class BattleFocusTracker {
  final Duration battleTimeout;
  final Duration focusGracePeriod;
  final Duration emptyFocusTimeout;
  final void Function(List<ScannerEvent> focusEvents) onEmitFocus;

  final Map<int, ActiveFocusState> _activeFocusBySlot = {};
  final Map<int, Duration> _activeTrainerBattleBySlot = {};
  int? _lastEmittedFocusSlot;
  List<ScannerEvent> _lastEmittedFocusEvents = const [];

  BattleFocusTracker({
    required this.battleTimeout,
    required this.focusGracePeriod,
    required this.emptyFocusTimeout,
    required this.onEmitFocus,
  });

  /// Returns the current [ActiveFocusState] for [slotKey], if any.
  ActiveFocusState? stateForSlot(int slotKey) => _activeFocusBySlot[slotKey];

  /// Clears all slots (when [slotId] is `null`) or a single slot's focus and
  /// trainer-battle state.
  void clearSlot([int? slotId, bool emitFocusClear = false]) {
    if (slotId == null) {
      _activeFocusBySlot.clear();
      _activeTrainerBattleBySlot.clear();
      if (emitFocusClear && _lastEmittedFocusEvents.isNotEmpty) {
        emitFocusCleared();
      }
      return;
    }
    _activeTrainerBattleBySlot.remove(slotId);
    final removedFocus = _activeFocusBySlot.remove(slotId);
    if (emitFocusClear &&
        removedFocus != null &&
        (_lastEmittedFocusSlot == null || _lastEmittedFocusSlot == slotId) &&
        _lastEmittedFocusEvents.isNotEmpty) {
      emitFocusCleared(slotId: slotId);
    }
  }

  /// Removes only the focus group for [slotKey] without touching trainer state.
  void removeFocus(int slotKey) {
    _activeFocusBySlot.remove(slotKey);
  }

  /// Marks [slotKey] as currently inside a trainer battle at [elapsed].
  void markTrainerBattleActive(int slotKey, Duration elapsed) {
    _activeTrainerBattleBySlot[slotKey] = elapsed;
  }

  /// Clears any active trainer-battle context for [slotKey].
  void clearTrainerBattle(int slotKey) {
    _activeTrainerBattleBySlot.remove(slotKey);
  }

  /// Returns `true` when [slotKey] has an unexpired trainer-battle context.
  bool isTrainerBattleActive(int slotKey, Duration elapsed) {
    final startedAt = _activeTrainerBattleBySlot[slotKey];
    if (startedAt == null) return false;
    if (elapsed - startedAt >= battleTimeout) {
      _activeTrainerBattleBySlot.remove(slotKey);
      return false;
    }
    return true;
  }

  /// Promotes any currently active `encounter` entries for [slotKey] to
  /// `trainerBattle` and emits if changed.
  void upgradeActiveFocusToTrainerBattle(int slotKey) {
    final focusState = _activeFocusBySlot[slotKey];
    if (focusState == null || focusState.entries.isEmpty) return;
    bool changed = false;
    for (final entry in focusState.entries) {
      if (entry.event.type == ScannerEventType.encounter) {
        entry.event = entry.event.copyWith(type: ScannerEventType.trainerBattle);
        changed = true;
      }
    }
    if (changed) {
      emitFocusIfChanged(
        slotKey,
        focusState.entries.map((e) => e.event).toList(growable: false),
      );
    }
  }

  /// Emits an empty focus list and resets last-emitted signature state.
  void emitFocusCleared({int? slotId}) {
    _lastEmittedFocusSlot = slotId;
    _lastEmittedFocusEvents = const [];
    onEmitFocus(const []);
  }

  /// Returns `true` when two focus snapshots share the same visual signature.
  bool sameFocusSignature(List<ScannerEvent> a, List<ScannerEvent> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      final x = a[i];
      final y = b[i];
      if (x.pokemonId != y.pokemonId ||
          x.matchedName != y.matchedName ||
          x.formName != y.formName ||
          x.isInactive != y.isInactive ||
          x.isShiny != y.isShiny ||
          x.isAlpha != y.isAlpha ||
          x.encounterCount != y.encounterCount ||
          x.type != y.type) {
        return false;
      }
    }
    return true;
  }

  /// Emits [next] via [onEmitFocus] only if the slot or focus signature changed.
  void emitFocusIfChanged(int slotKey, List<ScannerEvent> next) {
    final frozen = List<ScannerEvent>.unmodifiable(next);
    if (_lastEmittedFocusSlot == slotKey &&
        sameFocusSignature(_lastEmittedFocusEvents, frozen)) {
      return;
    }
    _lastEmittedFocusSlot = slotKey;
    _lastEmittedFocusEvents = frozen;
    onEmitFocus(frozen);
  }

  /// Replaces [slotKey]'s focus group with a single active [event] and emits.
  void setSingleFocus(int slotKey, ScannerEvent event, Duration elapsed) {
    final singleState = ActiveFocusState(lastAnyEnemySeenAt: elapsed)
      ..entries.add(TrackedFocusEntry(event: event, lastSeenAt: elapsed));
    _activeFocusBySlot[slotKey] = singleState;
    emitFocusIfChanged(slotKey, [event]);
  }

  /// Marks the first active entry matching [faintedPokemonId] as explicitly
  /// inactive (locked for [focusGracePeriod]) and returns match info.
  ({bool matched, int remainingActive}) markSingleFaintInactive({
    required int slotKey,
    required int? faintedPokemonId,
    required Duration elapsed,
  }) {
    final focusState = _activeFocusBySlot[slotKey];
    if (focusState == null) {
      return (matched: false, remainingActive: 0);
    }
    bool matchedEntry = false;
    if (faintedPokemonId != null) {
      for (final entry in focusState.entries) {
        if (entry.event.pokemonId == faintedPokemonId && !entry.isInactive) {
          entry.isInactive = true;
          entry.explicitlyInactivatedAt = elapsed;
          entry.event = entry.event.copyWith(isInactive: true);
          matchedEntry = true;
          break;
        }
      }
    }
    final remainingActive =
        focusState.entries.where((e) => !e.isInactive).length;
    return (matched: matchedEntry, remainingActive: remainingActive);
  }

  /// Handles an empty Zone B frame by aging active entries past
  /// [focusGracePeriod] and clearing the slot past [emptyFocusTimeout].
  void handleEmptyZoneBFrame(
    int slotKey,
    Duration elapsed, {
    required void Function(int slotKey) onBattleCleared,
  }) {
    final focusState = _activeFocusBySlot[slotKey];
    if (focusState == null || focusState.entries.isEmpty) return;

    if (elapsed - focusState.lastAnyEnemySeenAt >= emptyFocusTimeout) {
      onBattleCleared(slotKey);
      _activeFocusBySlot.remove(slotKey);
      if ((_lastEmittedFocusSlot == null || _lastEmittedFocusSlot == slotKey) &&
          _lastEmittedFocusEvents.isNotEmpty) {
        emitFocusCleared(slotId: slotKey);
      }
      return;
    }

    bool anyChanged = false;
    for (final entry in focusState.entries) {
      if (!entry.isInactive && elapsed - entry.lastSeenAt >= focusGracePeriod) {
        entry.isInactive = true;
        entry.event = entry.event.copyWith(isInactive: true);
        anyChanged = true;
      }
    }
    if (anyChanged) {
      emitFocusIfChanged(
        slotKey,
        focusState.entries.map((e) => e.event).toList(growable: false),
      );
    }
  }

  /// Reconciles newly scanned multi-encounter candidates against the existing
  /// battle focus state for [slotKey] using a 4-pass order-preserving algorithm
  /// capped at 5 slots.
  List<ScannerEvent> reconcileMultiFocus({
    required int slotKey,
    required Duration elapsed,
    required List<int> filteredIds,
    required Map<int, List<ScannerEvent>> slotEventsByPid,
  }) {
    final filteredIdSet = filteredIds.toSet();
    final existingFocus = _activeFocusBySlot[slotKey];
    final existingIds = existingFocus?.entries
            .map((e) => e.event.pokemonId)
            .whereType<int>()
            .toSet() ??
        const <int>{};
    final focusSharesSpecies = existingFocus != null &&
        existingIds.intersection(filteredIdSet).isNotEmpty &&
        elapsed - existingFocus.lastAnyEnemySeenAt < battleTimeout;

    if (!focusSharesSpecies) {
      final freshState = ActiveFocusState(lastAnyEnemySeenAt: elapsed);
      for (final pid in filteredIds) {
        for (final slotEvent in slotEventsByPid[pid]!) {
          if (freshState.entries.length >= 5) break;
          freshState.entries.add(
            TrackedFocusEntry(
              event: slotEvent,
              lastSeenAt: elapsed,
            ),
          );
        }
      }
      _activeFocusBySlot[slotKey] = freshState;
      return freshState.entries.map((e) => e.event).toList(growable: false);
    }

    existingFocus.lastAnyEnemySeenAt = elapsed;
    final remainingEventsByPid = <int, List<ScannerEvent>>{
      for (final pid in filteredIds)
        pid: List<ScannerEvent>.from(slotEventsByPid[pid]!),
    };
    final matchedIndices = <int>{};

    ScannerEvent? takeExactForm(int pid, String? formName) {
      final list = remainingEventsByPid[pid];
      if (list == null || list.isEmpty) return null;
      final idx = list.indexWhere((e) => e.formName == formName);
      if (idx < 0) return null;
      return list.removeAt(idx);
    }

    ScannerEvent? takeFirst(int pid) {
      final list = remainingEventsByPid[pid];
      if (list == null || list.isEmpty) return null;
      return list.removeAt(0);
    }

    // Pass 1a: Refresh active entries matching exact (pid, formName) first
    // to preserve slot order and avoid form-swapping flicker on OCR reorder.
    for (int i = 0; i < existingFocus.entries.length; i++) {
      final entry = existingFocus.entries[i];
      final pid = entry.event.pokemonId;
      if (!entry.isInactive && pid != null) {
        final nextEv = takeExactForm(pid, entry.event.formName);
        if (nextEv != null) {
          entry.event = nextEv.copyWith(encounterCount: 1, isInactive: false);
          entry.lastSeenAt = elapsed;
          entry.isInactive = false;
          entry.explicitlyInactivatedAt = null;
          matchedIndices.add(i);
        }
      }
    }

    // Pass 1b: Refresh remaining unmatched active entries for same species
    for (int i = 0; i < existingFocus.entries.length; i++) {
      if (matchedIndices.contains(i)) continue;
      final entry = existingFocus.entries[i];
      final pid = entry.event.pokemonId;
      if (!entry.isInactive && pid != null) {
        final nextEv = takeFirst(pid);
        if (nextEv != null) {
          entry.event = nextEv.copyWith(encounterCount: 1, isInactive: false);
          entry.lastSeenAt = elapsed;
          entry.isInactive = false;
          entry.explicitlyInactivatedAt = null;
          matchedIndices.add(i);
        }
      }
    }

    // Pass 2: Reactivate eligible (non-locked) inactive entries for same species
    for (int i = 0; i < existingFocus.entries.length; i++) {
      if (matchedIndices.contains(i)) continue;
      final entry = existingFocus.entries[i];
      final pid = entry.event.pokemonId;
      if (entry.isInactive && pid != null) {
        final lockedInactive = entry.explicitlyInactivatedAt != null &&
            elapsed - entry.explicitlyInactivatedAt! < focusGracePeriod;
        if (!lockedInactive) {
          final nextEv =
              takeExactForm(pid, entry.event.formName) ?? takeFirst(pid);
          if (nextEv != null) {
            entry.event = nextEv.copyWith(encounterCount: 1, isInactive: false);
            entry.lastSeenAt = elapsed;
            entry.isInactive = false;
            entry.explicitlyInactivatedAt = null;
            matchedIndices.add(i);
          }
        }
      }
    }

    // Pass 3: Age out unmatched active entries past grace period
    for (int i = 0; i < existingFocus.entries.length; i++) {
      if (matchedIndices.contains(i)) continue;
      final entry = existingFocus.entries[i];
      if (!entry.isInactive && elapsed - entry.lastSeenAt >= focusGracePeriod) {
        entry.isInactive = true;
        entry.event = entry.event.copyWith(isInactive: true);
      }
    }

    // Pass 4: Insert newly appearing or additional occurrences (max 5 slots)
    for (final pid in filteredIds) {
      final remainingEvents = remainingEventsByPid[pid];
      if (remainingEvents == null || remainingEvents.isEmpty) continue;

      // Do not spawn extra duplicate slots while a fainted/caught copy
      // of the same species is still within its explicit inactive lock.
      final lockedSamePid = existingFocus.entries
          .where(
            (e) =>
                e.event.pokemonId == pid &&
                e.isInactive &&
                e.explicitlyInactivatedAt != null &&
                elapsed - e.explicitlyInactivatedAt! < focusGracePeriod,
          )
          .length;
      if (lockedSamePid > 0) {
        final skip = lockedSamePid < remainingEvents.length
            ? lockedSamePid
            : remainingEvents.length;
        remainingEvents.removeRange(0, skip);
        if (remainingEvents.isEmpty) continue;
      }

      for (final rawSlotEvent in remainingEvents) {
        final slotEvent = rawSlotEvent.copyWith(
          encounterCount: 1,
          isInactive: false,
        );
        int inactiveIdx = existingFocus.entries.indexWhere(
          (e) =>
              e.isInactive &&
              e.event.pokemonId != pid &&
              (e.explicitlyInactivatedAt == null ||
                  elapsed - e.explicitlyInactivatedAt! >= focusGracePeriod),
        );
        if (inactiveIdx < 0) {
          inactiveIdx = existingFocus.entries.indexWhere(
            (e) => e.isInactive && e.event.pokemonId != pid,
          );
        }
        if (inactiveIdx < 0) {
          inactiveIdx = existingFocus.entries.indexWhere(
            (e) =>
                e.isInactive &&
                (e.explicitlyInactivatedAt == null ||
                    elapsed - e.explicitlyInactivatedAt! >= focusGracePeriod),
          );
        }
        if (inactiveIdx >= 0) {
          existingFocus.entries[inactiveIdx] = TrackedFocusEntry(
            event: slotEvent,
            lastSeenAt: elapsed,
            isInactive: false,
          );
        } else if (existingFocus.entries.length < 5) {
          existingFocus.entries.add(
            TrackedFocusEntry(
              event: slotEvent,
              lastSeenAt: elapsed,
              isInactive: false,
            ),
          );
        }
      }
    }
    return existingFocus.entries.map((e) => e.event).toList(growable: false);
  }
}
