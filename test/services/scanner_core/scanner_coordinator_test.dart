import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/services/scanner_core/engine/form_detection_strategy.dart';
import 'package:pkscope/services/scanner_core/engine/location_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/engine/pokemon_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/feedback/scanner_feedback.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/scanner_coordinator.dart';
import 'package:pkscope/services/scanner_core/source/scanner_source.dart';

class TestFeedback implements ScannerFeedback {
  final List<String> calls = [];

  @override
  Future<void> onCaught(ScannerEvent event) async {
    calls.add('caught:${event.matchedName}');
  }

  @override
  Future<void> onEncounter(ScannerEvent event) async {
    calls.add('encounter:${event.matchedName}');
  }

  @override
  Future<void> onEvolved(ScannerEvent event) async {
    calls.add('evolved:${event.matchedName}');
  }

  @override
  Future<void> onShiny(ScannerEvent event) async {
    calls.add('shiny:${event.matchedName}');
  }
}

void main() {
  group('ScannerCoordinator Tests (TDD)', () {
    late PokemonFuzzyMatcher matcher;
    late OcrDetectionEngine engine;
    late MockScannerSource mockSource;
    late TestFeedback feedback;
    late ScannerCoordinator coordinator;

    setUp(() {
      matcher = PokemonFuzzyMatcher.withEntries([
        const PokemonMatcherEntry(id: 4, name: 'Glumanda', language: 'de'),
        const PokemonMatcherEntry(id: 5, name: 'Glutexo', language: 'de'),
        const PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'de'),
      ]);
      engine = OcrDetectionEngine();
      mockSource = MockScannerSource();
      feedback = TestFeedback();

      coordinator = ScannerCoordinator(
        engine: engine,
        matcher: matcher,
        settings: ScannerSettings.defaults(),
        feedback: feedback,
      );
      coordinator.bindSource(mockSource);
    });

    tearDown(() async {
      await coordinator.dispose();
      await mockSource.dispose();
    });

    test('Processes catch event from stream and triggers feedback', () async {
      final events = <ScannerEvent>[];
      final sub = coordinator.events.listen(events.add);

      mockSource.emitText('Glumanda wurde gefangen!');
      await pumpEventQueue();

      expect(events.length, 1);
      final ev = events.first;
      expect(ev.type, ScannerEventType.caught);
      expect(ev.pokemonId, 4);
      expect(ev.matchedName, 'Glumanda');
      expect(feedback.calls, contains('caught:Glumanda'));

      await sub.cancel();
    });

    test('Debounces rapid duplicate text within cooldown window', () async {
      final events = <ScannerEvent>[];
      final sub = coordinator.events.listen(events.add);

      // Emit exact same catch text 4 times consecutively
      mockSource.emitText('Glumanda wurde gefangen!');
      mockSource.emitText('Glumanda wurde gefangen!');
      mockSource.emitText('Glumanda wurde gefangen!');
      mockSource.emitText('Glumanda wurde gefangen!');
      await pumpEventQueue();

      // Duplicate filter must keep only 1 event
      expect(events.length, 1);

      await sub.cancel();
    });

    test('processRouteTextAsync detects route off-main-thread and emits routeEntered (Issue #143)', () async {
      final locMatcher = LocationFuzzyMatcher.fromLanguageMap({
        'Viridian Forest': {
          'en': 'Viridian Forest',
          'de': 'Vertania-Wald',
        },
        'Route 1': {
          'en': 'Route 1',
          'de': 'Route 1',
        },
      });
      coordinator.setLocationMatcher(locMatcher);
      coordinator.updateSettings(
        coordinator.settings.copyWith(routeTrackerEnabled: true),
      );

      final emitted = <ScannerEvent>[];
      final sub = coordinator.events.listen(emitted.add);

      final match = await coordinator.processRouteTextAsync(
        'Vertania-WaId',
        passiveMode: true,
      );
      await pumpEventQueue();

      expect(match, isNotNull);
      expect(match!.canonicalLocation, equals('Viridian Forest'));
      expect(coordinator.currentRoute?.canonicalLocation, equals('Viridian Forest'));
      expect(emitted.any((e) => e.type == ScannerEventType.routeEntered), isTrue);

      // Duplicate route suppressed
      final duplicate = await coordinator.processRouteTextAsync(
        'Viridian Forest',
        passiveMode: true,
      );
      expect(duplicate, isNull);

      await sub.cancel();
    });

    test('Processes evolution and resolves pre-evolution metadata', () async {
      final events = <ScannerEvent>[];
      final sub = coordinator.events.listen(events.add);

      coordinator.updateSettings(
        coordinator.settings.copyWith(
          livingDexEvolutionAction: LivingDexEvolutionAction.autoRemovePreEvolution,
        ),
      );

      mockSource.emitText('Glumanda hat sich zu Glutexo entwickelt!');
      await pumpEventQueue();

      expect(events.length, 1);
      final ev = events.first;
      expect(ev.type, ScannerEventType.evolved);
      expect(ev.pokemonId, 5);
      expect(ev.matchedName, 'Glutexo');
      expect(ev.preEvolutionId, 4);
      expect(ev.preEvolutionName, 'Glumanda');
      expect(feedback.calls, contains('evolved:Glutexo'));

      await sub.cancel();
    });

    test('Direct text processing via processText API', () async {
      final ev = await coordinator.processText('Pikachu wurde gefangen!');
      expect(ev, isNotNull);
      expect(ev!.type, ScannerEventType.caught);
      expect(ev.pokemonId, 25);
    });

    test('Lifecycle start and stop properly controls scanner source', () async {
      expect(mockSource.isRunning, isFalse);
      await coordinator.start();
      expect(mockSource.isRunning, isTrue);
      await coordinator.stop();
      expect(mockSource.isRunning, isFalse);
    });

    test('Resolves garbled Zurrokex Black log end-to-end via Smart-Search and exposes Top-3 alternatives', () async {
      final smartCoordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 554, name: 'Flampion', language: 'de'),
          PokemonMatcherEntry(id: 559, name: 'Zurrokex', language: 'de'),
          PokemonMatcherEntry(id: 560, name: 'Irokex', language: 'de'),
          PokemonMatcherEntry(id: 570, name: 'Zorua', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(() async => await smartCoordinator.dispose());

      const blackLog = '[110/601 melonDS 1.1\n'
          'File System View Config Help\n'
          'Klasse!\n'
          'Zr-rrokex wrde aefar«t!\n'
          '14 so\n'
          '150/204';

      final ev = await smartCoordinator.processText(blackLog);
      expect(ev, isNotNull);
      expect(ev!.type, ScannerEventType.caught);
      expect(ev.pokemonId, 559);
      expect(ev.matchedName, 'Zurrokex');
      expect(ev.isSmartMatch, isTrue);
      expect(ev.alternatives, isNotEmpty);
      expect(ev.alternatives.first.pokemonId, 559);
      expect(ev.autoAddedCaught, isFalse);

      final updated = ev.copyWith(autoAddedCaught: true);
      expect(updated.autoAddedCaught, isTrue);
    });

    test('ignoredPokemonIds blocks starter/team catches and encounters', () async {
      final guardedCoordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 497, name: 'Serpiroyal', language: 'de'),
          PokemonMatcherEntry(id: 551, name: 'Ganovil', language: 'de'),
        ]),
        settings: ScannerSettings.defaults().copyWith(
          ignoredPokemonIds: const [497],
        ),
      );
      addTearDown(() async => await guardedCoordinator.dispose());

      final blocked = await guardedCoordinator.processText('Serpiroyal wurde gefangen!');
      expect(blocked, isNull);

      final allowed = await guardedCoordinator.processText('Ganovil wurde gefangen!');
      expect(allowed, isNotNull);
      expect(allowed!.pokemonId, 551);
      expect(allowed.type, ScannerEventType.caught);
    });

    test('processFrameText supports encounterOnly and multi-encounter enemies with per-ID cooldown', () async {
      final multiCoordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 551, name: 'Ganovil', language: 'de'),
          PokemonMatcherEntry(id: 554, name: 'Flampion', language: 'de'),
          PokemonMatcherEntry(id: 559, name: 'Zurrokex', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(() async => await multiCoordinator.dispose());

      final focusBatches = <List<ScannerEvent>>[];
      final focusSub = multiCoordinator.activeFocusStream.listen(focusBatches.add);
      addTearDown(() async => await focusSub.cancel());

      final enemies = await multiCoordinator.processFrameText(
        'Zurrokex Lv.16   Flampion Lv.16   Ganovil Lv.17',
        encounterOnly: true,
        allowMultiEncounter: true,
      );

      expect(enemies.map((e) => e.pokemonId).toList(), [559, 554, 551]);
      expect(enemies.every((e) => e.type == ScannerEventType.encounter), isTrue);

      await Future.delayed(Duration.zero);
      expect(focusBatches, isNotEmpty);
      expect(focusBatches.last.map((e) => e.pokemonId).toList(), [559, 554, 551]);
    });

    test('Single-screen battle state machine suppresses repeat encounter spam until battle ends or species changes', () async {
      final battleCoordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 554, name: 'Flampion', language: 'de'),
          PokemonMatcherEntry(id: 551, name: 'Ganovil', language: 'de'),
          PokemonMatcherEntry(id: 497, name: 'Serpiroyal', language: 'de'),
        ]),
        settings: ScannerSettings.defaults().copyWith(
          ignoredPokemonIds: const [497],
        ),
        encounterCooldown: const Duration(milliseconds: 5),
      );
      addTearDown(() async => await battleCoordinator.dispose());

      // Frame 1: Wild encounter starts battle
      final ev1 = await battleCoordinator.processText('Ein wildes Flampion erscheint!');
      expect(ev1, isNotNull);
      expect(ev1!.pokemonId, 554);
      expect(ev1.type, ScannerEventType.encounter);

      // Frame 2: Player action menu in same battle ("Klas soll Serpirogal tl.rt?") -> ignored
      final menu = await battleCoordinator.processText('Klas soll Serpirogal tl.rt?');
      expect(menu, isNull);

      // Wait longer than legacy 5ms cooldown and re-scan enemy HUD / garbled Flampion text
      await Future.delayed(const Duration(milliseconds: 20));
      final duplicateInSameBattle = await battleCoordinator.processText("Fdlanp,io.n");
      expect(duplicateInSameBattle, isNull,
          reason: 'Must not spam duplicate BEGEGNUNG events while the same wild battle is ongoing');

      // Battle ends via Escape ("Erfolgreich geflohen!") -> resets battle state
      await battleCoordinator.processText('Du bist erfolgreich geflohen!');
      await Future.delayed(const Duration(milliseconds: 10));

      // Frame 4: New wild encounter with Flampion AFTER fleeing -> logs cleanly again!
      final evAfterFlee = await battleCoordinator.processText('Ein wildes Flampion erscheint!');
      expect(evAfterFlee, isNotNull);
      expect(evAfterFlee!.pokemonId, 554);
    });

    test('processFrameText attaches multi-instance slot metadata when provided', () async {
      final slotCoordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 554, name: 'Flampion', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
      );
      addTearDown(() async => await slotCoordinator.dispose());

      final events = await slotCoordinator.processFrameText(
        'Flampion Lv.15',
        encounterOnly: true,
        instanceIndex: 2,
        instanceColorHex: 0xFFEC4899,
      );
      expect(events, hasLength(1));
      expect(events.first.instanceIndex, 2);
      expect(events.first.instanceColorHex, 0xFFEC4899);
    });

    test('Coupled Scan #N and Focus #N share battle state per slot while multiple instances isolate cleanly', () async {
      final source = _FakeCoupledMultiSource();
      final coord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 554, name: 'Flampion', language: 'de'),
          PokemonMatcherEntry(id: 559, name: 'Zurrokex', language: 'de'),
          PokemonMatcherEntry(id: 497, name: 'Serpiroyal', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
        encounterCooldown: const Duration(milliseconds: 5),
      );
      addTearDown(() async {
        await coord.dispose();
        await source.dispose();
      });

      final emitted = <ScannerEvent>[];
      coord.events.listen(emitted.add);
      coord.bindSource(source);

      // 1. Focus #2 detects Flampion -> BEGEGNUNG #2
      source.emitMulti(const MultiInstanceTextEmission(
        slotId: 2,
        colorHex: 0xFFA855F7,
        rawText: 'Flampion Lv.15',
        encounterOnly: true,
      ));
      await Future.delayed(const Duration(milliseconds: 10));
      expect(emitted, hasLength(1));
      expect(emitted.last.instanceIndex, 2);
      expect(emitted.last.type, ScannerEventType.encounter);
      expect(emitted.last.pokemonId, 554);

      // 2. Scan #2 sees battle prompt ("Was soll Serpiroyal tun?") -> suppressed
      source.emitMulti(const MultiInstanceTextEmission(
        slotId: 2,
        colorHex: 0xFFA855F7,
        rawText: 'Was soll Serpiroyal tun?',
        encounterOnly: false,
      ));
      await Future.delayed(const Duration(milliseconds: 10));
      expect(emitted, hasLength(1));

      // 3. Focus #3 (independent instance) detects Zurrokex -> BEGEGNUNG #3 cleanly
      source.emitMulti(const MultiInstanceTextEmission(
        slotId: 3,
        colorHex: 0xFFEC4899,
        rawText: 'Zurrokex Lv.16',
        encounterOnly: true,
      ));
      await Future.delayed(const Duration(milliseconds: 10));
      expect(emitted, hasLength(2));
      expect(emitted.last.instanceIndex, 3);
      expect(emitted.last.pokemonId, 559);

      // 4. Focus #2 re-reads Flampion in same battle -> deduplicated by slot #2 active battle
      source.emitMulti(const MultiInstanceTextEmission(
        slotId: 2,
        colorHex: 0xFFA855F7,
        rawText: 'Flampion Lv.15',
        encounterOnly: true,
      ));
      await Future.delayed(const Duration(milliseconds: 10));
      expect(emitted, hasLength(2));

      // 5. Scan #2 catches Flampion -> emits FANG #2 without blocked by encounter cooldown
      source.emitMulti(const MultiInstanceTextEmission(
        slotId: 2,
        colorHex: 0xFFA855F7,
        rawText: 'Flampion wurde gefangen!',
        encounterOnly: false,
      ));
      await Future.delayed(const Duration(milliseconds: 10));
      expect(emitted, hasLength(3));
      expect(emitted.last.instanceIndex, 2);
      expect(emitted.last.type, ScannerEventType.caught);
      expect(emitted.last.pokemonId, 554);
    });

    test('serializes concurrent processFrameText calls to prevent duplicate emissions', () async {
      final slowFeedback = _SlowTestFeedback();
      final concurrentCoord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'en'),
        ]),
        feedback: slowFeedback,
      );
      final emitted = <ScannerEvent>[];
      concurrentCoord.events.listen(emitted.add);

      final f1 = concurrentCoord.processFrameText('Wild Pikachu appeared!');
      final f2 = concurrentCoord.processFrameText('Wild Pikachu appeared!');
      await Future.wait([f1, f2]);
      await Future.delayed(const Duration(milliseconds: 20));

      expect(emitted, hasLength(1));
      await concurrentCoord.dispose();
    });

    test('Smart battle set prevents re-emitting already seen species when one enemy faints or second enemy appears on next frame', () async {
      var fakeElapsed = Duration.zero;
      final battleCoord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 88, name: 'Sleima', language: 'de'),
          PokemonMatcherEntry(id: 41, name: 'Zubat', language: 'de'),
          PokemonMatcherEntry(id: 83, name: 'Porenta', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
        encounterCooldown: const Duration(milliseconds: 5),
        elapsedClock: () => fakeElapsed,
      );
      addTearDown(() async => await battleCoord.dispose());

      final feedEvents = <ScannerEvent>[];
      final focusBatches = <List<ScannerEvent>>[];
      battleCoord.events.listen(feedEvents.add);
      battleCoord.activeFocusStream.listen(focusBatches.add);

      // Frame 1: only Sleima recognized initially -> emits Sleima
      await battleCoord.processFrameText(
        'Sleima ♀ Lv.17',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(feedEvents.map((e) => e.pokemonId).toList(), [88]);
      expect(focusBatches.last.map((e) => e.pokemonId).toList(), [88]);

      // Frame 2 at +400ms: Sleima + Zubat both recognized -> only Zubat added to feed, focus has both
      fakeElapsed += const Duration(milliseconds: 400);
      await battleCoord.processFrameText(
        'Sleima ♀ Lv.17\nZubat ♂ Lv.15',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(feedEvents.map((e) => e.pokemonId).toList(), [88, 41]);
      expect(focusBatches.last.map((e) => e.pokemonId).toList(), [88, 41]);
      expect(focusBatches.last.every((e) => !e.isInactive), isTrue);

      // Frame 3 after grace period (>= 2500ms): Sleima fainted -> stays in focus at index 0 as grayed-out (isInactive: true), ZERO duplicate feed spam!
      fakeElapsed += const Duration(milliseconds: 2600);
      await battleCoord.processFrameText(
        'Zubat ♂ Lv.15',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(feedEvents.map((e) => e.pokemonId).toList(), [88, 41]);
      expect(focusBatches.last.map((e) => e.pokemonId).toList(), [88, 41]);
      expect(focusBatches.last[0].isInactive, isTrue);
      expect(focusBatches.last[1].isInactive, isFalse);

      // Battle ends -> focus clears -> new horde battle aggregates Zubat x3 + Porenta x1 in feed,
      // while Live-Focus expands into 4 separate cards (3x Zubat + 1x Porenta)
      fakeElapsed += const Duration(milliseconds: 500);
      await battleCoord.processFrameText('Du bist erfolgreich geflohen!');
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last, isEmpty);

      fakeElapsed += const Duration(milliseconds: 500);
      await battleCoord.processFrameText(
        'Zubat Lv.7\nZubat Lv.7\nZubat Lv.7\nPorenta Lv.8',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last, hasLength(4));
      expect(focusBatches.last.map((e) => e.pokemonId).toList(), [41, 41, 41, 83]);
      expect(focusBatches.last.every((e) => e.encounterCount == 1), isTrue);
      final hordeFeedZubat = feedEvents.where((e) => e.pokemonId == 41).last;
      final hordeFeedPorenta = feedEvents.where((e) => e.pokemonId == 83).last;
      expect(hordeFeedZubat.encounterCount, 3);
      expect(hordeFeedPorenta.encounterCount, 1);
    });

    test('Issue #62 & #64: Multi-battle stabilization, gray-out, reactivation, in-place swap, Zone-A protection, and battle-end clearing', () async {
      var fakeElapsed = Duration.zero;
      final coord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 88, name: 'Sleima', language: 'de'),
          PokemonMatcherEntry(id: 41, name: 'Zubat', language: 'de'),
          PokemonMatcherEntry(id: 83, name: 'Porenta', language: 'de'),
          PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
        encounterCooldown: Duration.zero,
        elapsedClock: () => fakeElapsed,
      );
      addTearDown(coord.dispose);

      final focusBatches = <List<ScannerEvent>>[];
      coord.activeFocusStream.listen(focusBatches.add);

      // 1) Initial 3-way battle: [Sleima, Zubat, Porenta]
      await coord.processFrameText(
        'Sleima Lv.15\nZubat Lv.15\nPorenta Lv.15',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last.map((e) => e.pokemonId).toList(), [88, 41, 83]);
      expect(focusBatches.last.every((e) => !e.isInactive), isTrue);

      // 2) Short flicker after 400ms: OCR only sees [Sleima] -> must NOT jump to [Sleima]! Keeps all 3 active in original order
      fakeElapsed += const Duration(milliseconds: 400);
      await coord.processFrameText(
        'Sleima Lv.15',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last.map((e) => e.pokemonId).toList(), [88, 41, 83]);
      expect(focusBatches.last.every((e) => !e.isInactive), isTrue);

      // 3) Order flip in OCR: [Porenta, Sleima, Zubat] -> order must stay [Sleima, Zubat, Porenta]
      fakeElapsed += const Duration(milliseconds: 400);
      await coord.processFrameText(
        'Porenta Lv.15\nSleima Lv.15\nZubat Lv.15',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last.map((e) => e.pokemonId).toList(), [88, 41, 83]);

      // 4) Zone A single encounter during active Zone B multi-battle must NOT overwrite multi-focus with [Sleima]
      fakeElapsed += const Duration(milliseconds: 400);
      await coord.processFrameText(
        'Ein wildes Sleima erscheint!',
        encounterOnly: false,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last.map((e) => e.pokemonId).toList(), [88, 41, 83]);

      // 5) Missing >= 2500ms: Zubat missing -> [Sleima (active), Zubat (isInactive: true), Porenta (active)]
      fakeElapsed += const Duration(milliseconds: 2600);
      await coord.processFrameText(
        'Sleima Lv.15\nPorenta Lv.15',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last.map((e) => e.pokemonId).toList(), [88, 41, 83]);
      expect(focusBatches.last[0].isInactive, isFalse);
      expect(focusBatches.last[1].isInactive, isTrue);
      expect(focusBatches.last[2].isInactive, isFalse);

      // 6) Reactivation: Zubat appears again -> immediately active again
      fakeElapsed += const Duration(milliseconds: 400);
      await coord.processFrameText(
        'Sleima Lv.15\nZubat Lv.15\nPorenta Lv.15',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last.map((e) => e.pokemonId).toList(), [88, 41, 83]);
      expect(focusBatches.last.every((e) => !e.isInactive), isTrue);

      // 7) Explicit single faint cue in Zone A during multi-battle -> grays out only Zubat, does NOT end battle
      fakeElapsed += const Duration(milliseconds: 400);
      await coord.processFrameText('Wildes Zubat wurde besiegt!');
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last.map((e) => e.pokemonId).toList(), [88, 41, 83]);
      expect(focusBatches.last[0].isInactive, isFalse);
      expect(focusBatches.last[1].isInactive, isTrue);
      expect(focusBatches.last[2].isInactive, isFalse);

      // 8) Trainer sends out replacement Pokemon (Pikachu) alongside Sleima & Porenta -> replaces Zubat in-place at index 1!
      fakeElapsed += const Duration(milliseconds: 400);
      await coord.processFrameText(
        'Sleima Lv.15\nPikachu Lv.16\nPorenta Lv.15',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last.map((e) => e.pokemonId).toList(), [88, 25, 83]);
      expect(focusBatches.last.every((e) => !e.isInactive), isTrue);

      // 9) Empty Zone B frames for >= 7000ms (back on overworld) -> clears focus
      fakeElapsed += const Duration(milliseconds: 7100);
      await coord.processFrameText('', encounterOnly: true, allowMultiEncounter: true);
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last, isEmpty);
    });

    test('Explicit Zone-A faint cue locks inactive status against lingering Zone-B frames within focusGracePeriod', () async {
      var fakeElapsed = Duration.zero;
      final coord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 88, name: 'Sleima', language: 'de'),
          PokemonMatcherEntry(id: 41, name: 'Zubat', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
        encounterCooldown: Duration.zero,
        elapsedClock: () => fakeElapsed,
      );
      addTearDown(coord.dispose);

      final focusBatches = <List<ScannerEvent>>[];
      coord.activeFocusStream.listen(focusBatches.add);

      await coord.processFrameText(
        'Sleima Lv.15\nZubat Lv.15',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last.every((e) => !e.isInactive), isTrue);

      // Zone A reports Zubat fainted
      fakeElapsed += const Duration(milliseconds: 400);
      await coord.processFrameText('Wildes Zubat wurde besiegt!');
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last[0].isInactive, isFalse);
      expect(focusBatches.last[1].isInactive, isTrue);

      // Lingering Zone B frame still shows Zubat 400ms later -> must stay grayed out!
      fakeElapsed += const Duration(milliseconds: 400);
      await coord.processFrameText(
        'Sleima Lv.15\nZubat Lv.15',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last[0].isInactive, isFalse);
      expect(focusBatches.last[1].isInactive, isTrue);

      // Once >= focusGracePeriod (2500ms) has elapsed, a live Zone B sight reactivates Zubat
      fakeElapsed += const Duration(milliseconds: 2200);
      await coord.processFrameText(
        'Sleima Lv.15\nZubat Lv.15',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last.every((e) => !e.isInactive), isTrue);
    });

    test('Player faint cue when activeCount == 1 in multi-battle does not clear remaining enemy, whereas last enemy faint clears battle', () async {
      var fakeElapsed = Duration.zero;
      final coord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 88, name: 'Sleima', language: 'de'),
          PokemonMatcherEntry(id: 41, name: 'Zubat', language: 'de'),
          PokemonMatcherEntry(id: 6, name: 'Glurak', language: 'de'),
        ]),
        settings: ScannerSettings.defaults(),
        encounterCooldown: Duration.zero,
        elapsedClock: () => fakeElapsed,
      );
      addTearDown(coord.dispose);

      final focusBatches = <List<ScannerEvent>>[];
      coord.activeFocusStream.listen(focusBatches.add);

      await coord.processFrameText(
        'Sleima Lv.15\nZubat Lv.15',
        encounterOnly: true,
        allowMultiEncounter: true,
      );
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last, hasLength(2));

      // First enemy (Sleima) faints -> activeCount becomes 1 (only Zubat active)
      fakeElapsed += const Duration(milliseconds: 400);
      await coord.processFrameText('Wildes Sleima wurde besiegt!');
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last[0].isInactive, isTrue);
      expect(focusBatches.last[1].isInactive, isFalse);

      // Player's own Glurak faints while Zubat is still standing -> must NOT clear battle
      fakeElapsed += const Duration(milliseconds: 400);
      await coord.processFrameText('Glurak wurde besiegt!');
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last, hasLength(2));
      expect(focusBatches.last[1].pokemonId, 41);
      expect(focusBatches.last[1].isInactive, isFalse);

      // Last remaining enemy (Zubat) faints (even with trailing period) -> clears battle
      fakeElapsed += const Duration(milliseconds: 400);
      await coord.processFrameText('Wildes Zubat wurde besiegt.');
      await Future.delayed(const Duration(milliseconds: 10));
      expect(focusBatches.last, isEmpty);
    });

    test('20-minute smart battle-refresh suppresses duplicates across >3 min battles without re-triggering', () async {
      expect(ScannerCoordinator.battleTimeout, const Duration(minutes: 20));

      var fakeElapsed = Duration.zero;
      final timedCoord = ScannerCoordinator(
        engine: engine,
        matcher: matcher,
        settings: ScannerSettings.defaults(),
        feedback: feedback,
        encounterCooldown: Duration.zero,
        elapsedClock: () => fakeElapsed,
      );
      addTearDown(timedCoord.dispose);

      final emitted = <ScannerEvent>[];
      timedCoord.events.listen(emitted.add);

      // t = 0: encounter starts
      await timedCoord.processFrameText('Pikachu Lv.12', encounterOnly: true);
      await Future<void>.delayed(Duration.zero);
      expect(emitted, hasLength(1));

      // t = 2m: opponent still visible -> refreshes lastSeenAt
      fakeElapsed = const Duration(minutes: 2);
      await timedCoord.processFrameText('Pikachu Lv.12', encounterOnly: true);
      await Future<void>.delayed(Duration.zero);
      expect(emitted, hasLength(1));

      // t = 4m (past legacy 3-minute timeout!) -> STILL suppressed because t=2m refreshed lastSeenAt
      fakeElapsed = const Duration(minutes: 4);
      await timedCoord.processFrameText('Pikachu Lv.12', encounterOnly: true);
      await Future<void>.delayed(Duration.zero);
      expect(emitted, hasLength(1));

      // t = 18m (< 20m since t=4m) -> still active battle
      fakeElapsed = const Duration(minutes: 18);
      await timedCoord.processFrameText('Pikachu Lv.12', encounterOnly: true);
      await Future<void>.delayed(Duration.zero);
      expect(emitted, hasLength(1));

      // t = 40m (> 20m since t=18m) -> timeout expired -> fresh encounter emitted
      fakeElapsed = const Duration(minutes: 40);
      await timedCoord.processFrameText('Pikachu Lv.12', encounterOnly: true);
      await Future<void>.delayed(Duration.zero);
      expect(emitted, hasLength(2));
    });

    test('drop-oldest per-slot backpressure drops stale queued bursts while preserving latest frame', () async {
      final slowCoord = ScannerCoordinator(
        engine: engine,
        matcher: matcher,
        settings: ScannerSettings.defaults().copyWith(
          playAudioFeedback: true,
        ),
        feedback: _SlowTestFeedback(),
        encounterCooldown: Duration.zero,
      );
      addTearDown(slowCoord.dispose);

      final emitted = <ScannerEvent>[];
      slowCoord.events.listen(emitted.add);

      // Burst 12 encounter frames into the same slot while the first frame is blocked in slow feedback
      final futures = <Future<List<ScannerEvent>>>[];
      futures.add(slowCoord.processFrameText('Ein wildes Glumanda erscheint!', instanceIndex: 1));
      for (int i = 0; i < 10; i++) {
        futures.add(slowCoord.processFrameText('Ein wildes Glutexo erscheint!', instanceIndex: 1));
      }
      futures.add(slowCoord.processFrameText('Ein wildes Pikachu erscheint!', instanceIndex: 1));

      final results = await Future.wait(futures);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      // First frame and final frame must complete cleanly; excess middle frames were dropped
      expect(results.first.map((e) => e.pokemonId), contains(4));
      expect(emitted.last.pokemonId, 25);
      expect(slowCoord.debugDroppedFramesCount, greaterThan(0));
    });

    test('setEffectiveOcrLanguage and settings.ocrLanguage scope matcher to active game language', () async {
      final langMatcher = PokemonFuzzyMatcher.withEntries(const [
        PokemonMatcherEntry(id: 541, name: 'Folikon', language: 'de'),
        PokemonMatcherEntry(id: 862, name: 'Barrikadax', language: 'de'),
        PokemonMatcherEntry(id: 862, name: 'Ixon', language: 'fr'),
      ]);
      final langCoord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: langMatcher,
        settings: ScannerSettings.defaults(),
        encounterCooldown: Duration.zero,
      );
      addTearDown(langCoord.dispose);

      langCoord.setEffectiveOcrLanguage('de');
      expect(langCoord.effectiveOcrLanguage, 'de');
      expect(langMatcher.activeLanguage, 'de');

      final emitted = <ScannerEvent>[];
      langCoord.events.listen(emitted.add);

      // Frame 1: clean Folikon encounter
      await langCoord.processFrameText('Folikon Lv.22', encounterOnly: true);
      // Frame 2: garbled Zone B text with 'ikon' (would previously false-match FR 'Ixon' at 75%)
      await langCoord.processFrameText(
        'Folik.on\n2-2\nmtmm\nF 011 ikon',
        encounterOnly: true,
      );
      await Future<void>.delayed(Duration.zero);

      expect(emitted, hasLength(1));
      expect(emitted.single.pokemonId, 541);
      expect(emitted.single.matchedName, 'Folikon');

      // Explicit settings override changes matcher language even if effectiveOcrLanguage stays 'de'
      langCoord.updateSettings(langCoord.settings.copyWith(ocrLanguage: 'fr'));
      expect(langMatcher.activeLanguage, 'fr');
    });

    test('Zone B resolves leetspeak split token "F 011 ikon" even without clean name line', () async {
      final hudMatcher = PokemonFuzzyMatcher.withEntries(const [
        PokemonMatcherEntry(id: 541, name: 'Folikon', language: 'de'),
        PokemonMatcherEntry(id: 862, name: 'Barrikadax', language: 'de'),
      ])
        ..setActiveLanguage('de');
      final hudCoord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: hudMatcher,
        settings: ScannerSettings.defaults(),
        encounterCooldown: Duration.zero,
      );
      addTearDown(hudCoord.dispose);

      final emitted = <ScannerEvent>[];
      hudCoord.events.listen(emitted.add);

      await hudCoord.processFrameText(
        '2-2\nmtmm\nF 011 ikon',
        encounterOnly: true,
      );
      await Future<void>.delayed(Duration.zero);

      expect(emitted, hasLength(1));
      expect(emitted.single.pokemonId, 541);
      expect(emitted.single.matchedName, 'Folikon');
    });

    test('bindSource catches processFrameText errors and applies slot customPatternFilter', () async {
      final throwingFeedback = _ThrowingFeedback();
      final source = _FakeCoupledMultiSource();
      final coord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'de'),
        ]),
        settings: const ScannerSettings(
          playAudioFeedback: true,
          customPatterns: [
            CustomOcrPattern(
              id: 'shiny_hunt:h1:trig_0',
              template: 'Custom Phrase {pokemon}',
              eventType: ScannerEventType.encounter,
            ),
            CustomOcrPattern(
              id: 'shiny_hunt:h2:trig_0',
              template: 'Custom Phrase {pokemon}',
              eventType: ScannerEventType.encounter,
            ),
          ],
        ),
        feedback: throwingFeedback,
        encounterCooldown: Duration.zero,
      );
      addTearDown(() async {
        await coord.dispose();
        await source.dispose();
      });

      coord.setSlotCustomPatternFilter(
        (slotId, patternId) =>
            slotId == 2 ? patternId.startsWith('shiny_hunt:h2:') : true,
      );

      final emitted = <ScannerEvent>[];
      coord.events.listen(emitted.add);

      // Slot 2 must match shiny_hunt:h2:trig_0, NOT be shadowed by shiny_hunt:h1:trig_0
      final evs = await coord.processFrameText(
        'Custom Phrase Pikachu',
        instanceIndex: 2,
      );
      expect(evs, hasLength(1));
      expect(evs.single.matchedCustomPatternId, 'shiny_hunt:h2:trig_0');

      // Error inside feedback via bindSource must not throw an unhandled zone error
      throwingFeedback.shouldThrow = true;
      final uncaught = <Object>[];
      await runZonedGuarded(() async {
        coord.bindSource(source);
        source.emitMulti(
          const MultiInstanceTextEmission(
            slotId: 2,
            colorHex: 0xFFA855F7,
            rawText: 'Custom Phrase Pikachu',
            encounterOnly: false,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }, (err, _) {
        uncaught.add(err);
      });
      expect(uncaught, isEmpty);
    });

    test('single-encounter mode suppresses ignoredPokemonIds without falling back to 2nd-best fuzzy match', () async {
      final ignoredCoord = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 4, name: 'Glumanda', language: 'de'),
          PokemonMatcherEntry(id: 5, name: 'Glumando', language: 'de'),
        ]),
        settings: ScannerSettings.defaults().copyWith(
          ignoredPokemonIds: const [4],
        ),
      );
      addTearDown(() async => await ignoredCoord.dispose());

      final events = await ignoredCoord.processFrameText(
        'Ein wildes Glumanda erscheint!',
      );
      expect(events, isEmpty);
    });

    group('dexFilterMode and allowedPokemonIds (Issue #74)', () {
      test('ScannerSettings round-trips dexFilterMode and defaults legacy maps to targetDexOnly', () {
        expect(ScannerSettings.defaults().dexFilterMode, ScannerDexFilterMode.targetDexOnly);

        for (final mode in ScannerDexFilterMode.values) {
          final settings = ScannerSettings.defaults().copyWith(dexFilterMode: mode);
          final restored = ScannerSettings.fromMap(settings.toMap());
          expect(restored.dexFilterMode, mode);
        }

        final legacy = ScannerSettings.fromMap({'autoMarkCaught': true});
        expect(legacy.dexFilterMode, ScannerDexFilterMode.targetDexOnly);
      });

      test('suppresses disallowed single-match events, allows glitches to match pool, preserves resets, and updates at runtime', () async {
        final dexMatcher = PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'de'),
          PokemonMatcherEntry(id: 215, name: 'Sniebel', language: 'de'),
          PokemonMatcherEntry(id: 903, name: 'Snieboss', language: 'de'),
        ]);
        final dexEngine = OcrDetectionEngine();
        final dexCoord = ScannerCoordinator(
          engine: dexEngine,
          matcher: dexMatcher,
          settings: ScannerSettings.defaults().copyWith(
            dexFilterMode: ScannerDexFilterMode.targetDexOnly,
            customPatterns: const [
              CustomOcrPattern(
                id: 'rst_1',
                template: 'Titelbildschirm',
                eventType: ScannerEventType.customReset,
              ),
            ],
          ),
        );
        addTearDown(() async => await dexCoord.dispose());

        final emittedEvents = <ScannerEvent>[];
        final emittedFocus = <List<ScannerEvent>>[];
        final evSub = dexCoord.events.listen(emittedEvents.add);
        final focSub = dexCoord.activeFocusStream.listen(emittedFocus.add);
        addTearDown(() async {
          await evSub.cancel();
          await focSub.cancel();
        });

        dexCoord.setAllowedPokemonIds({25, 215});
        expect(dexCoord.activeAllowedPokemonIds, equals({25, 215}));

        // Disallowed Snieboss must be suppressed completely (no event, no focus)
        final blocked = await dexCoord.processFrameText('Ein wildes Snieboss erscheint!');
        expect(blocked, isEmpty);
        await pumpEventQueue();
        expect(emittedEvents, isEmpty);
        expect(emittedFocus, isEmpty);

        // Allowed Sniebel and OCR glitch 'Sniebl' must resolve to #215
        final allowed = await dexCoord.processFrameText('Ein wildes Sniebel erscheint!');
        expect(allowed, hasLength(1));
        expect(allowed.first.pokemonId, 215);
        expect(allowed.first.matchedName, 'Sniebel');

        dexCoord.clearBattleState();
        final glitch = await dexCoord.processFrameText('Ein wildes Sniebl erscheint!');
        expect(glitch, hasLength(1));
        expect(glitch.first.pokemonId, 215);

        // Reset events remain unaffected even with active Dex filter
        final reset = await dexCoord.processFrameText('Titelbildschirm');
        expect(reset, hasLength(1));
        expect(reset.first.type, ScannerEventType.customReset);

        // Switching dexFilterMode to off immediately unlocks Snieboss at runtime
        dexCoord.updateSettings(
          dexCoord.settings.copyWith(dexFilterMode: ScannerDexFilterMode.off),
        );
        expect(dexCoord.activeAllowedPokemonIds, isNull);
        final unlocked = await dexCoord.processFrameText('Ein wildes Snieboss erscheint!');
        expect(unlocked, hasLength(1));
        expect(unlocked.first.pokemonId, 903);

        // Switching back to targetDexOnly re-applies the stored pool immediately
        dexCoord.clearBattleState();
        dexCoord.updateSettings(
          dexCoord.settings.copyWith(dexFilterMode: ScannerDexFilterMode.targetDexOnly),
        );
        expect(dexCoord.activeAllowedPokemonIds, equals({25, 215}));
        expect(await dexCoord.processFrameText('Ein wildes Snieboss erscheint!'), isEmpty);

        // Runtime pool switch to {903} allows Snieboss and blocks Sniebel
        dexCoord.setAllowedPokemonIds({903});
        expect(dexCoord.activeAllowedPokemonIds, equals({903}));
        final sniebossNow = await dexCoord.processFrameText('Ein wildes Snieboss erscheint!');
        expect(sniebossNow, hasLength(1));
        expect(sniebossNow.first.pokemonId, 903);
        dexCoord.clearBattleState();
        expect(await dexCoord.processFrameText('Ein wildes Sniebel erscheint!'), isEmpty);
      });

      test('resolves preEvolutionId even when pre-evolution is outside allowedPokemonIds (e.g. mega_dex)', () async {
        final evoMatcher = PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 5, name: 'Glutexo', language: 'de'),
          PokemonMatcherEntry(id: 5, name: 'Charmeleon', language: 'en'),
          PokemonMatcherEntry(id: 6, name: 'Glurak', language: 'de'),
          PokemonMatcherEntry(id: 6, name: 'Charizard', language: 'en'),
        ]);
        final evoCoord = ScannerCoordinator(
          engine: OcrDetectionEngine(),
          matcher: evoMatcher,
          settings: ScannerSettings.defaults().copyWith(
            dexFilterMode: ScannerDexFilterMode.targetDexOnly,
          ),
        );
        addTearDown(() async => await evoCoord.dispose());

        // Only Charizard (#6) is in the Mega Dex pool; Charmeleon (#5) is not.
        evoCoord.setAllowedPokemonIds({6});

        final events = await evoCoord.processFrameText(
          'Glutexo hat sich zu Glurak entwickelt!',
        );
        expect(events, hasLength(1));
        expect(events.single.type, ScannerEventType.evolved);
        expect(events.single.pokemonId, 6);
        expect(events.single.preEvolutionId, 5);
        expect(events.single.preEvolutionName, 'Glutexo');

        // Main target filtering remains active for non-mega pre-evolution encounters
        evoCoord.clearBattleState();
        expect(
          await evoCoord.processFrameText('Ein wildes Glutexo erscheint!'),
          isEmpty,
        );
      });
    });

    group('Issue #76: Duplicate Pokemon in Live-Focus', () {
      ScannerCoordinator buildDupCoord(Duration Function() clock) {
        return ScannerCoordinator(
          engine: OcrDetectionEngine(),
          matcher: PokemonFuzzyMatcher.withEntries(const [
            PokemonMatcherEntry(id: 315, name: 'Roselia', language: 'de'),
            PokemonMatcherEntry(id: 41, name: 'Zubat', language: 'de'),
          ]),
          settings: ScannerSettings.defaults(),
          encounterCooldown: Duration.zero,
          elapsedClock: clock,
        );
      }

      test('2x Roselia in Zone B expands to 2 focus cards while feed stays 1 compact event with encounterCount 2', () async {
        var elapsed = Duration.zero;
        final coord = buildDupCoord(() => elapsed);
        addTearDown(coord.dispose);

        final feed = <ScannerEvent>[];
        final focus = <List<ScannerEvent>>[];
        coord.events.listen(feed.add);
        coord.activeFocusStream.listen(focus.add);

        await coord.processFrameText(
          'Roselia Lv. 14\nRoselia Lv. 14',
          encounterOnly: true,
          allowMultiEncounter: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));

        expect(feed, hasLength(1));
        expect(feed.single.pokemonId, 315);
        expect(feed.single.encounterCount, 2);

        expect(focus.last, hasLength(2));
        expect(focus.last.map((e) => e.pokemonId).toList(), [315, 315]);
        expect(focus.last.every((e) => e.encounterCount == 1), isTrue);
        expect(focus.last.every((e) => !e.isInactive), isTrue);
      });

      test('Expands 1x Roselia -> 2x Roselia without spamming feed, then grays out 1 after grace period', () async {
        var elapsed = Duration.zero;
        final coord = buildDupCoord(() => elapsed);
        addTearDown(coord.dispose);

        final feed = <ScannerEvent>[];
        final focus = <List<ScannerEvent>>[];
        coord.events.listen(feed.add);
        coord.activeFocusStream.listen(focus.add);

        // Frame 1: 1x Roselia
        await coord.processFrameText(
          'Roselia Lv. 14',
          encounterOnly: true,
          allowMultiEncounter: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, hasLength(1));
        expect(feed, hasLength(1));

        // Frame 2: 2x Roselia -> expands to 2 focus cards, no duplicate feed event
        elapsed += const Duration(milliseconds: 400);
        await coord.processFrameText(
          'Roselia Lv. 14\nRoselia Lv. 14',
          encounterOnly: true,
          allowMultiEncounter: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, hasLength(2));
        expect(focus.last.every((e) => !e.isInactive), isTrue);
        expect(feed, hasLength(1));

        // Frame 3 after grace period: only 1 Roselia visible -> 1 stays active, 1 grays out
        elapsed += const Duration(milliseconds: 2600);
        await coord.processFrameText(
          'Roselia Lv. 14',
          encounterOnly: true,
          allowMultiEncounter: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, hasLength(2));
        expect(focus.last.where((e) => !e.isInactive), hasLength(1));
        expect(focus.last.where((e) => e.isInactive), hasLength(1));

        // Frame 4: New enemy Zubat replaces the inactive Roselia slot in-place
        elapsed += const Duration(milliseconds: 400);
        await coord.processFrameText(
          'Roselia Lv. 14\nZubat Lv. 12',
          encounterOnly: true,
          allowMultiEncounter: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, hasLength(2));
        expect(focus.last.map((e) => e.pokemonId).toList(), [315, 41]);
        expect(focus.last.every((e) => !e.isInactive), isTrue);
      });

      test('Single faint cue and single catch in 2x Roselia gray out exactly 1 slot and avoid spawning a 3rd slot during lock', () async {
        var elapsed = Duration.zero;
        final coord = buildDupCoord(() => elapsed);
        addTearDown(coord.dispose);

        final focus = <List<ScannerEvent>>[];
        coord.activeFocusStream.listen(focus.add);

        await coord.processFrameText(
          'Roselia Lv. 14\nRoselia Lv. 14',
          encounterOnly: true,
          allowMultiEncounter: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, hasLength(2));

        // First faint -> exactly 1 inactive, 1 active
        elapsed += const Duration(milliseconds: 200);
        await coord.processFrameText('Wildes Roselia wurde besiegt!');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, hasLength(2));
        expect(focus.last.where((e) => e.isInactive), hasLength(1));
        expect(focus.last.where((e) => !e.isInactive), hasLength(1));

        // Transient Zone B frame still showing 2x Roselia within grace lock must NOT spawn a 3rd slot
        elapsed += const Duration(milliseconds: 300);
        await coord.processFrameText(
          'Roselia Lv. 14\nRoselia Lv. 14',
          encounterOnly: true,
          allowMultiEncounter: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, hasLength(2));
        expect(focus.last.where((e) => e.isInactive), hasLength(1));
        expect(focus.last.where((e) => !e.isInactive), hasLength(1));

        // Second faint -> focus clears completely
        elapsed += const Duration(milliseconds: 300);
        await coord.processFrameText('Wildes Roselia wurde besiegt!');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, isEmpty);

        // Repeat with catch
        elapsed += const Duration(milliseconds: 500);
        await coord.processFrameText(
          'Roselia Lv. 14\nRoselia Lv. 14',
          encounterOnly: true,
          allowMultiEncounter: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, hasLength(2));

        elapsed += const Duration(milliseconds: 200);
        await coord.processFrameText('Roselia wurde gefangen!');
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, hasLength(2));
        expect(focus.last.where((e) => e.isInactive), hasLength(1));
        expect(focus.last.where((e) => !e.isInactive), hasLength(1));
      });

      test('Caps expanded focus cards at 5 while preserving full feed encounterCount', () async {
        var elapsed = Duration.zero;
        final coord = buildDupCoord(() => elapsed);
        addTearDown(coord.dispose);

        final feed = <ScannerEvent>[];
        final focus = <List<ScannerEvent>>[];
        coord.events.listen(feed.add);
        coord.activeFocusStream.listen(focus.add);

        await coord.processFrameText(
          'Zubat Lv.7\nZubat Lv.7\nZubat Lv.7\nZubat Lv.7\nZubat Lv.7\nZubat Lv.7',
          encounterOnly: true,
          allowMultiEncounter: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));

        expect(feed, hasLength(1));
        expect(feed.single.pokemonId, 41);
        expect(feed.single.encounterCount, 6);
        expect(focus.last, hasLength(5));
        expect(focus.last.every((e) => e.pokemonId == 41 && e.encounterCount == 1), isTrue);
      });

      test('Allocates distinct ScannerEvent instances for duplicate focus slots', () async {
        var elapsed = Duration.zero;
        final coord = buildDupCoord(() => elapsed);
        addTearDown(coord.dispose);

        final focus = <List<ScannerEvent>>[];
        coord.activeFocusStream.listen(focus.add);

        // 1. Fresh battle with 2x Roselia
        await coord.processFrameText(
          'Roselia Lv. 14\nRoselia Lv. 14',
          encounterOnly: true,
          allowMultiEncounter: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, hasLength(2));
        expect(identical(focus.last[0], focus.last[1]), isFalse);
        expect(focus.last.indexOf(focus.last[1]), 1);

        // 2. Active battle Pass 4 insertion: 2 additional copies added in one frame (Zubat -> 3x Zubat)
        elapsed += const Duration(seconds: 12);
        await coord.processFrameText(
          'Zubat Lv. 10',
          encounterOnly: true,
          allowMultiEncounter: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, hasLength(1));

        elapsed += const Duration(milliseconds: 400);
        await coord.processFrameText(
          'Zubat Lv. 10\nZubat Lv. 10\nZubat Lv. 10',
          encounterOnly: true,
          allowMultiEncounter: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, hasLength(3));
        expect(identical(focus.last[1], focus.last[2]), isFalse);
        expect(focus.last.indexOf(focus.last[1]), 1);
        expect(focus.last.indexOf(focus.last[2]), 2);
      });

      test('preserves per-occurrence forms for duplicate species and prevents slot-order form swapping', () async {
        var elapsed = Duration.zero;
        final vulpixSpecies = Pokemon(
          id: 37,
          nameDe: 'Vulpix',
          nameEn: 'Vulpix',
          hasGenderDifferences: false,
          genderRate: 6,
          captureRate: 190,
          evolutionChainId: 15,
          eggGroups: const ['ground'],
          weight: 9.9,
          speed: 65,
          forms: [
            PokemonForm(
              name: 'normal',
              formType: 'normal',
              minGen: 1,
              imageId: 37,
              types: const ['fire'],
              exclusiveRegions: const [],
            ),
            PokemonForm(
              name: 'alola',
              formType: 'regional',
              minGen: 7,
              imageId: 10103,
              types: const ['ice'],
              exclusiveRegions: const [],
            ),
          ],
        );
        final rotomSpecies = Pokemon(
          id: 479,
          nameDe: 'Rotom',
          nameEn: 'Rotom',
          hasGenderDifferences: false,
          genderRate: -1,
          captureRate: 45,
          evolutionChainId: 243,
          eggGroups: const ['indeterminate'],
          weight: 0.3,
          speed: 91,
          forms: [
            PokemonForm(
              name: 'normal',
              formType: 'normal',
              minGen: 4,
              imageId: 479,
              types: const ['electric', 'ghost'],
              exclusiveRegions: const [],
            ),
            PokemonForm(
              name: 'heat',
              formType: 'other',
              minGen: 4,
              imageId: 10008,
              types: const ['electric', 'fire'],
              exclusiveRegions: const [],
            ),
            PokemonForm(
              name: 'wash',
              formType: 'other',
              minGen: 4,
              imageId: 10009,
              types: const ['electric', 'water'],
              exclusiveRegions: const [],
            ),
          ],
        );

        final coord = ScannerCoordinator(
          engine: OcrDetectionEngine(),
          matcher: PokemonFuzzyMatcher.withEntries(const [
            PokemonMatcherEntry(id: 37, name: 'Vulpix', language: 'de'),
            PokemonMatcherEntry(id: 479, name: 'Rotom', language: 'de'),
          ]),
          settings: ScannerSettings.defaults(),
          encounterCooldown: Duration.zero,
          elapsedClock: () => elapsed,
          formResolver: ScannerFormResolver(),
          pokemonLookup: (id) {
            if (id == 37) return vulpixSpecies;
            if (id == 479) return rotomSpecies;
            return null;
          },
        );
        addTearDown(coord.dispose);

        final focus = <List<ScannerEvent>>[];
        coord.activeFocusStream.listen(focus.add);

        // 1. Zone B: base Vulpix + Alola-Vulpix
        await coord.processFrameText(
          'Vulpix Lv. 14\nAlola-Vulpix Lv. 14',
          encounterOnly: true,
          allowMultiEncounter: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, hasLength(2));
        expect(identical(focus.last[0], focus.last[1]), isFalse);
        expect(focus.last[0].pokemonId, 37);
        expect(focus.last[0].formName, isNull);
        expect(focus.last[1].pokemonId, 37);
        expect(focus.last[1].formName, 'alola');

        // 2. Reversed OCR line order preserves slot forms (no flicker/swap)
        elapsed += const Duration(milliseconds: 400);
        await coord.processFrameText(
          'Alola-Vulpix Lv. 14\nVulpix Lv. 14',
          encounterOnly: true,
          allowMultiEncounter: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, hasLength(2));
        expect(focus.last[0].formName, isNull);
        expect(focus.last[1].formName, 'alola');

        // 3. Multi-trainer dialogue: Hitze-Rotom + Wasch-Rotom
        elapsed += const Duration(seconds: 12);
        await coord.processFrameText(
          'Trainer schickt Hitze-Rotom und Wasch-Rotom in den Kampf!',
          allowMultiEncounter: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(focus.last, hasLength(2));
        expect(identical(focus.last[0], focus.last[1]), isFalse);
        expect(focus.last[0].pokemonId, 479);
        expect(focus.last[0].formName, 'heat');
        expect(focus.last[1].pokemonId, 479);
        expect(focus.last[1].formName, 'wash');
      });
    });
  });
}

class _ThrowingFeedback implements ScannerFeedback {
  bool shouldThrow = false;
  @override
  Future<void> onCaught(ScannerEvent event) async {}
  @override
  Future<void> onEncounter(ScannerEvent event) async {
    if (shouldThrow) throw StateError('audio boom');
  }
  @override
  Future<void> onEvolved(ScannerEvent event) async {}
  @override
  Future<void> onShiny(ScannerEvent event) async {}
}

class _SlowTestFeedback implements ScannerFeedback {
  @override
  Future<void> onCaught(ScannerEvent event) async =>
      Future.delayed(const Duration(milliseconds: 25));

  @override
  Future<void> onEncounter(ScannerEvent event) async =>
      Future.delayed(const Duration(milliseconds: 25));

  @override
  Future<void> onEvolved(ScannerEvent event) async {}

  @override
  Future<void> onShiny(ScannerEvent event) async {}
}

class _FakeCoupledMultiSource implements MultiInstanceScannerSource {
  final _textCtrl = StreamController<String>.broadcast();
  final _multiCtrl = StreamController<MultiInstanceTextEmission>.broadcast();

  void emitMulti(MultiInstanceTextEmission emission) => _multiCtrl.add(emission);

  @override
  Stream<String> get textStream => _textCtrl.stream;

  @override
  Stream<MultiInstanceTextEmission> get multiInstanceTextStream => _multiCtrl.stream;

  @override
  bool get isRunning => true;

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    await _textCtrl.close();
    await _multiCtrl.close();
  }
}
