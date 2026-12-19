import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/engine/pokemon_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/feedback/scanner_feedback.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/scanner_coordinator.dart';
import 'package:pkscope/services/shiny_auto_counter/shiny_auto_counter_config.dart';
import 'package:pkscope/services/shiny_auto_counter/shiny_slot_state_machine.dart';

class _RecordingFeedback implements ScannerFeedback {
  final List<String> calls = [];

  @override
  Future<void> onCaught(ScannerEvent event) async =>
      calls.add('caught:${event.type.name}:${event.matchedName}');

  @override
  Future<void> onEncounter(ScannerEvent event) async =>
      calls.add('encounter:${event.type.name}:${event.matchedName}');

  @override
  Future<void> onEvolved(ScannerEvent event) async =>
      calls.add('evolved:${event.type.name}:${event.matchedName}');

  @override
  Future<void> onShiny(ScannerEvent event) async =>
      calls.add('shiny:${event.type.name}:${event.matchedName}');
}

void main() {
  group('ScannerCoordinator Dual-Zone Origin & Semantics (TDD)', () {
    late PokemonFuzzyMatcher matcher;
    late OcrDetectionEngine engine;
    late _RecordingFeedback feedback;
    late Duration fakeClock;
    late ScannerCoordinator coordinator;

    setUp(() {
      matcher = PokemonFuzzyMatcher.withEntries([
        const PokemonMatcherEntry(id: 4, name: 'Glumanda', language: 'de'),
        const PokemonMatcherEntry(id: 10, name: 'Raupy', language: 'de'),
        const PokemonMatcherEntry(id: 16, name: 'Taubsi', language: 'de'),
        const PokemonMatcherEntry(id: 19, name: 'Rattfratz', language: 'de'),
        const PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'de'),
        const PokemonMatcherEntry(id: 93, name: 'Alpollo', language: 'de'),
        const PokemonMatcherEntry(id: 133, name: 'Evoli', language: 'de'),
      ]);
      engine = OcrDetectionEngine();
      feedback = _RecordingFeedback();
      fakeClock = Duration.zero;

      coordinator = ScannerCoordinator(
        engine: engine,
        matcher: matcher,
        settings: ScannerSettings.defaults(),
        feedback: feedback,
        encounterCooldown: const Duration(milliseconds: 500),
        elapsedClock: () => fakeClock,
      );
    });

    tearDown(() async {
      await coordinator.dispose();
    });

    test('Zone A trainer challenge sets context so Zone B enemy HUD inherits trainerBattle', () async {
      final challengeEvents = await coordinator.processFrameText(
        'Teenager Joey möchte kämpfen!',
      );
      expect(challengeEvents, isEmpty);

      fakeClock += const Duration(milliseconds: 200);
      final hudEvents = await coordinator.processFrameText(
        'Rattfratz Lv. 5',
        encounterOnly: true,
      );
      expect(hudEvents, hasLength(1));
      expect(hudEvents.first.type, ScannerEventType.trainerBattle);
      expect(hudEvents.first.pokemonId, 19);
      expect(hudEvents.first.matchedName, 'Rattfratz');
    });

    test('Single-faint cue preserves trainer context for 2nd trainer Pokémon; full battle end clears it', () async {
      await coordinator.processFrameText('Teenager Joey möchte kämpfen!');

      fakeClock += const Duration(milliseconds: 100);
      final firstPokemon = await coordinator.processFrameText(
        'Rattfratz Lv. 5',
        encounterOnly: true,
      );
      expect(firstPokemon.single.type, ScannerEventType.trainerBattle);

      // Single faint cue in Zone A -> trainer context MUST stay active
      fakeClock += const Duration(seconds: 2);
      await coordinator.processFrameText('Gegnerisches Rattfratz wurde besiegt!');

      fakeClock += const Duration(seconds: 1);
      final secondPokemon = await coordinator.processFrameText(
        'Taubsi Lv. 6',
        encounterOnly: true,
      );
      expect(secondPokemon, hasLength(1));
      expect(secondPokemon.single.type, ScannerEventType.trainerBattle);
      expect(secondPokemon.single.pokemonId, 16);

      // Full battle end -> clears trainer context
      fakeClock += const Duration(seconds: 2);
      await coordinator.processFrameText('Du hast Teenager Joey besiegt!');

      fakeClock += const Duration(seconds: 1);
      final nextWild = await coordinator.processFrameText(
        'Raupy Lv. 4',
        encounterOnly: true,
      );
      expect(nextWild, hasLength(1));
      expect(nextWild.single.type, ScannerEventType.encounter);
      expect(nextWild.single.pokemonId, 10);
    });

    test('Race condition: Zone B arrives 1 frame before Zone A trainer send-out -> upgrades active focus in-place', () async {
      final focusSnapshots = <List<ScannerEvent>>[];
      final sub = coordinator.activeFocusStream.listen(focusSnapshots.add);

      // Frame 1: Zone B sees opponent HUD first -> initially encounter
      final hudFirst = await coordinator.processFrameText(
        'Rattfratz Lv. 5',
        encounterOnly: true,
      );
      expect(hudFirst.single.type, ScannerEventType.encounter);

      // Frame 2: Zone A parses trainer send-out 50ms later
      fakeClock += const Duration(milliseconds: 50);
      final zoneASendOut = await coordinator.processFrameText(
        'Teenager Joey schickt Rattfratz in den Kampf!',
      );
      await pumpEventQueue();

      expect(zoneASendOut, hasLength(1));
      expect(zoneASendOut.single.type, ScannerEventType.trainerBattle);
      expect(focusSnapshots, isNotEmpty);
      expect(focusSnapshots.last.single.type, ScannerEventType.trainerBattle);
      expect(focusSnapshots.last.single.pokemonId, 19);

      await sub.cancel();
    });

    test('Explicit wild encounter in Zone A clears stale trainer context', () async {
      await coordinator.processFrameText('Teenager Joey möchte kämpfen!');
      fakeClock += const Duration(milliseconds: 100);

      final wild = await coordinator.processFrameText('Ein wildes Taubsi erscheint!');
      expect(wild, hasLength(1));
      expect(wild.single.type, ScannerEventType.encounter);

      fakeClock += const Duration(seconds: 2);
      final nextHud = await coordinator.processFrameText(
        'Raupy Lv. 4',
        encounterOnly: true,
      );
      expect(nextHud, hasLength(1));
      expect(nextHud.single.type, ScannerEventType.encounter);
    });

    test('Reset cue and clearBattleState clear trainer context', () async {
      await coordinator.processFrameText('Teenager Joey möchte kämpfen!');
      fakeClock += const Duration(milliseconds: 100);
      await coordinator.processFrameText('Weiter');
      fakeClock += const Duration(milliseconds: 100);

      final afterReset = await coordinator.processFrameText(
        'Taubsi Lv. 3',
        encounterOnly: true,
      );
      expect(afterReset.single.type, ScannerEventType.encounter);

      await coordinator.processFrameText('Teenager Joey möchte kämpfen!');
      coordinator.clearBattleState();
      fakeClock += const Duration(seconds: 1);
      final afterClear = await coordinator.processFrameText(
        'Raupy Lv. 3',
        encounterOnly: true,
      );
      expect(afterClear.single.type, ScannerEventType.encounter);
    });

    test('Item and currency texts matching gift pattern are dropped when no Pokémon matches', () async {
      final itemEvents = await coordinator.processFrameText('Du hast Trank erhalten!');
      expect(itemEvents, isEmpty);

      final moneyEvents = await coordinator.processFrameText('Marvin erhält 500 Pokédollar!');
      expect(moneyEvents, isEmpty);

      final enItem = await coordinator.processFrameText('You received Potion!');
      expect(enItem, isEmpty);
    });

    test('Valid gift and trade dialogues emit gift and trade events with resolved Pokémon IDs', () async {
      final giftEvents = await coordinator.processFrameText('Du hast Evoli erhalten!');
      expect(giftEvents, hasLength(1));
      expect(giftEvents.single.type, ScannerEventType.gift);
      expect(giftEvents.single.pokemonId, 133);
      expect(giftEvents.single.matchedName, 'Evoli');

      fakeClock += const Duration(seconds: 1);
      final tradeEvents = await coordinator.processFrameText(
        'Kümmere dich gut um Alpollo!',
      );
      expect(tradeEvents, hasLength(1));
      expect(tradeEvents.single.type, ScannerEventType.trade);
      expect(tradeEvents.single.pokemonId, 93);
      expect(tradeEvents.single.matchedName, 'Alpollo');
    });

    test('ShinySlotStateMachine ignores trainerBattle events and never increments counter', () {
      var clock = Duration.zero;
      final machine = ShinySlotStateMachine(
        slotId: 1,
        colorHex: 0xFFFF5722,
        targetPokemonId: null,
        targetPokemonName: null,
        settings: const ShinyAutoCounterSettings(
          detectionMode: ShinyHuntDetectionMode.wildEncounter,
          matchFilter: ShinyMatchFilter.allPokemon,
        ),
        elapsedClock: () => clock,
      );

      final trainerDecision = machine.onScannerEvent(
        ScannerEvent(
          type: ScannerEventType.trainerBattle,
          pokemonId: 19,
          rawText: 'Teenager Joey schickt Rattfratz in den Kampf!',
          matchedName: 'Rattfratz',
          timestamp: DateTime(2026, 12, 19),
        ),
      );
      expect(trainerDecision.shouldIncrement, isFalse);
      expect(machine.phase, ShinySlotPhase.armed);
    });
  });
}
