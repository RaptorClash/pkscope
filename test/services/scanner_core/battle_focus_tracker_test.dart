import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/scanner_core/battle_focus_tracker.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';

ScannerEvent _ev(
  int id,
  String name, {
  ScannerEventType type = ScannerEventType.encounter,
  String? formName,
  bool isInactive = false,
  bool isShiny = false,
  bool isAlpha = false,
  int encounterCount = 1,
}) =>
    ScannerEvent(
      type: type,
      pokemonId: id,
      rawText: name,
      matchedName: name,
      formName: formName,
      isInactive: isInactive,
      isShiny: isShiny,
      isAlpha: isAlpha,
      encounterCount: encounterCount,
      timestamp: DateTime(2026),
    );

void main() {
  group('BattleFocusTracker', () {
    test('tracks trainer battle timeout and upgrades active encounters', () {
      final emitted = <List<ScannerEvent>>[];
      final tracker = BattleFocusTracker(
        battleTimeout: const Duration(minutes: 20),
        focusGracePeriod: const Duration(milliseconds: 2500),
        emptyFocusTimeout: const Duration(milliseconds: 7000),
        onEmitFocus: emitted.add,
      );

      tracker.setSingleFocus(0, _ev(25, 'Pikachu'), const Duration(seconds: 1));
      expect(emitted.last.single.type, ScannerEventType.encounter);

      tracker.markTrainerBattleActive(0, const Duration(seconds: 2));
      expect(tracker.isTrainerBattleActive(0, const Duration(minutes: 5)), isTrue);
      tracker.upgradeActiveFocusToTrainerBattle(0);
      expect(emitted.last.single.type, ScannerEventType.trainerBattle);

      expect(
        tracker.isTrainerBattleActive(0, const Duration(minutes: 20, seconds: 2)),
        isFalse,
      );
    });

    test('transitions empty Zone B frames through grace period then clears', () {
      final emitted = <List<ScannerEvent>>[];
      final clearedSlots = <int>[];
      final tracker = BattleFocusTracker(
        battleTimeout: const Duration(minutes: 20),
        focusGracePeriod: const Duration(seconds: 2),
        emptyFocusTimeout: const Duration(seconds: 6),
        onEmitFocus: emitted.add,
      );

      tracker.setSingleFocus(0, _ev(1, 'Bisasam'), Duration.zero);
      expect(emitted, hasLength(1));

      tracker.handleEmptyZoneBFrame(
        0,
        const Duration(seconds: 1),
        onBattleCleared: clearedSlots.add,
      );
      expect(emitted, hasLength(1));

      tracker.handleEmptyZoneBFrame(
        0,
        const Duration(seconds: 3),
        onBattleCleared: clearedSlots.add,
      );
      expect(emitted, hasLength(2));
      expect(emitted.last.single.isInactive, isTrue);

      tracker.handleEmptyZoneBFrame(
        0,
        const Duration(seconds: 6),
        onBattleCleared: clearedSlots.add,
      );
      expect(emitted, hasLength(3));
      expect(emitted.last, isEmpty);
      expect(clearedSlots, [0]);
    });

    test('deduplicates identical focus signatures', () {
      final emitted = <List<ScannerEvent>>[];
      final tracker = BattleFocusTracker(
        battleTimeout: const Duration(minutes: 20),
        focusGracePeriod: const Duration(seconds: 2),
        emptyFocusTimeout: const Duration(seconds: 6),
        onEmitFocus: emitted.add,
      );

      final a = _ev(25, 'Pikachu');
      final b = _ev(25, 'Pikachu');
      tracker.emitFocusIfChanged(0, [a]);
      tracker.emitFocusIfChanged(0, [b]);
      expect(emitted, hasLength(1));

      tracker.emitFocusIfChanged(0, [_ev(25, 'Pikachu', isShiny: true)]);
      expect(emitted, hasLength(2));
    });

    test('reconcileMultiFocus caps at 5 slots and respects explicit faint lock', () {
      final emitted = <List<ScannerEvent>>[];
      final tracker = BattleFocusTracker(
        battleTimeout: const Duration(minutes: 20),
        focusGracePeriod: const Duration(seconds: 3),
        emptyFocusTimeout: const Duration(seconds: 7),
        onEmitFocus: emitted.add,
      );

      // Fresh battle with 6 candidates caps at 5 slots
      final fresh = tracker.reconcileMultiFocus(
        slotKey: 0,
        elapsed: Duration.zero,
        filteredIds: [1, 2, 3, 4, 5, 6],
        slotEventsByPid: {
          for (int i = 1; i <= 6; i++) i: [_ev(i, 'P$i')],
        },
      );
      expect(fresh, hasLength(5));

      // Explicitly inactivate slot 1 (simulating single faint)
      final fainted = tracker.markSingleFaintInactive(
        slotKey: 0,
        faintedPokemonId: 1,
        elapsed: const Duration(milliseconds: 500),
      );
      expect(fainted.matched, isTrue);
      expect(fainted.remainingActive, 4);

      // Re-scanning P1 inside grace period must NOT reactivate or spawn duplicate
      final rescan = tracker.reconcileMultiFocus(
        slotKey: 0,
        elapsed: const Duration(seconds: 1),
        filteredIds: [1, 2, 3, 4, 5],
        slotEventsByPid: {
          for (int i = 1; i <= 5; i++) i: [_ev(i, 'P$i')],
        },
      );
      final p1Entries = rescan.where((e) => e.pokemonId == 1).toList();
      expect(p1Entries, hasLength(1));
      expect(p1Entries.single.isInactive, isTrue);
    });
  });
}
