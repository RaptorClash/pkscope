import 'dart:async';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _GatedDatabaseService extends Fake implements DatabaseService {
  Completer<void>? loadGate;
  List<ShinyHunt> rows = [];
  final Map<String, ShinyHunt> saved = {};

  @override
  Future<List<ShinyHunt>> getAllShinyHunts({bool includeDeleted = false}) async {
    if (loadGate != null) {
      await loadGate!.future;
    }
    return rows
        .map((h) => ShinyHunt.fromMap(h.toMap()))
        .where((h) => includeDeleted || h.deletedAt == 0)
        .toList();
  }

  @override
  Future<void> saveShinyHunt(ShinyHunt hunt) async {
    saved[hunt.id] = ShinyHunt.fromMap(hunt.toMap());
  }
}

class _MockPathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  final Directory tempDir;
  _MockPathProviderPlatform(this.tempDir);

  @override
  Future<String?> getApplicationDocumentsPath() async => tempDir.path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = Directory.systemTemp.createTempSync('pkscope_persistent_timer_');
    PathProviderPlatform.instance = _MockPathProviderPlatform(tempDir);
  });

  tearDownAll(() {
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseService.instance.clearUserData();
  });

  group('TDD: Persistent Shiny Hunt Timer in ShinyHuntProvider', () {
    test('Timer continues across inactive/paused/hidden lifecycle states and app restart', () async {
      var now = DateTime.utc(2026, 12, 27, 12, 0, 0);
      final provider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
        nowProvider: () => now,
      );
      await provider.initialized;

      await provider.createHunt(ShinyHunt(
        id: 'hunt-persist-1',
        title: 'Mewtwo SR',
        pokemonId: 150,
        pokemonName: 'Mewtwo',
        game: 'FireRed',
        generation: 3.0,
        method: 'Soft Reset',
        baseOdds: 8192.0,
        createdAt: now,
        updatedAt: now,
      ));

      // Background / unfocused on Windows & Android does not stop the timer
      provider.didChangeAppLifecycleState(AppLifecycleState.inactive);
      provider.didChangeAppLifecycleState(AppLifecycleState.paused);
      provider.didChangeAppLifecycleState(AppLifecycleState.hidden);

      now = now.add(const Duration(minutes: 15));
      expect(
        provider.getHuntById('hunt-persist-1')!.effectiveTotalTimeSeconds(now: now),
        900,
      );

      // Simulate app closed for 2 hours
      await provider.flushPendingWrites();
      provider.dispose();

      now = now.add(const Duration(hours: 2));
      final reopened = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
        nowProvider: () => now,
      );
      await reopened.initialized;

      final restored = reopened.getHuntById('hunt-persist-1')!;
      expect(restored.isActive, isTrue);
      expect(restored.effectiveTotalTimeSeconds(now: now), 8100); // 15m + 2h

      // AFK auto-pause is OFF by default so even +5h keeps running
      now = now.add(const Duration(hours: 5));
      expect(reopened.afkAutoPauseEnabled, isFalse);
      reopened.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(restored.isActive, isTrue);
      expect(restored.effectiveTotalTimeSeconds(now: now), 8100 + 18000);

      reopened.dispose();
    });

    test('Multiple active hunts advance independently; pausing one freezes only that hunt', () async {
      var now = DateTime.utc(2026, 12, 27, 12, 0, 0);
      final provider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
        nowProvider: () => now,
      );
      await provider.initialized;

      await provider.createHunt(ShinyHunt(
        id: 'hunt-a',
        title: 'Hunt A',
        pokemonId: 1,
        pokemonName: 'Bulbasaur',
        game: 'FireRed',
        generation: 3.0,
        method: 'Soft Reset',
        baseOdds: 8192.0,
        createdAt: now,
        updatedAt: now,
      ));
      await provider.createHunt(ShinyHunt(
        id: 'hunt-b',
        title: 'Hunt B',
        pokemonId: 4,
        pokemonName: 'Charmander',
        game: 'LeafGreen',
        generation: 3.0,
        method: 'Soft Reset',
        baseOdds: 8192.0,
        createdAt: now,
        updatedAt: now,
      ));

      now = now.add(const Duration(minutes: 5));
      await provider.pauseHunt('hunt-a');

      now = now.add(const Duration(minutes: 10));
      expect(provider.getHuntById('hunt-a')!.effectiveTotalTimeSeconds(now: now), 300);
      expect(provider.getHuntById('hunt-b')!.effectiveTotalTimeSeconds(now: now), 900);

      provider.dispose();
    });

    test('Legacy active hunt without timerStartedAt keeps totalTimeSeconds and anchors to now', () async {
      final legacyCreated = DateTime.utc(2026, 1, 1, 0, 0, 0);
      await DatabaseService.instance.saveShinyHunt(ShinyHunt(
        id: 'legacy-active',
        title: 'Old Hunt',
        pokemonId: 25,
        pokemonName: 'Pikachu',
        game: 'Emerald',
        generation: 3.0,
        method: 'Wild',
        baseOdds: 8192.0,
        status: 'active',
        totalTimeSeconds: 1234,
        createdAt: legacyCreated,
        updatedAt: legacyCreated,
        timerStartedAt: null,
        lastInteractionAt: null,
      ));

      var now = DateTime.utc(2026, 12, 27, 15, 0, 0);
      final provider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
        nowProvider: () => now,
      );
      await provider.initialized;

      final loaded = provider.getHuntById('legacy-active')!;
      expect(loaded.totalTimeSeconds, 1234);
      expect(loaded.effectiveTotalTimeSeconds(now: now), 1234);
      expect(loaded.timerStartedAt, now);

      now = now.add(const Duration(seconds: 30));
      expect(loaded.effectiveTotalTimeSeconds(now: now), 1264);

      provider.dispose();
    });

    test('Optional AFK auto-pause pauses retroactively at deadline and resumes on increment', () async {
      var now = DateTime.utc(2026, 12, 27, 12, 0, 0);
      final provider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
        nowProvider: () => now,
      );
      await provider.initialized;

      await provider.createHunt(ShinyHunt(
        id: 'hunt-afk',
        title: 'AFK Test',
        pokemonId: 133,
        pokemonName: 'Eevee',
        game: 'Scarlet',
        generation: 9.0,
        method: 'Wild',
        baseOdds: 4096.0,
        createdAt: now,
        updatedAt: now,
      ));

      await provider.setAfkAutoPause(enabled: true, minutes: 10);
      expect(provider.afkAutoPauseEnabled, isTrue);
      expect(provider.afkAutoPauseMinutes, 10);

      // Simulate app closed for 25 minutes -> retroactive auto-pause at +10m
      await provider.flushPendingWrites();
      provider.dispose();

      final anchor = now;
      now = now.add(const Duration(minutes: 25));
      final reopened = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
        nowProvider: () => now,
      );
      await reopened.initialized;

      final hunt = reopened.getHuntById('hunt-afk')!;
      expect(hunt.isPaused, isTrue);
      expect(hunt.totalTimeSeconds, 600);
      expect(hunt.pauseHistory, hasLength(1));
      expect(
        hunt.pauseHistory.last.pausedAt.millisecondsSinceEpoch,
        anchor.add(const Duration(minutes: 10)).millisecondsSinceEpoch,
      );

      // Next increment resumes hunt from current time
      reopened.increment('hunt-afk');
      expect(hunt.isActive, isTrue);
      expect(hunt.pauseHistory.last.resumedAt, now);
      expect(hunt.timerStartedAt, now);

      now = now.add(const Duration(seconds: 45));
      expect(hunt.effectiveTotalTimeSeconds(now: now), 645);

      reopened.dispose();
    });

    test('recordPhaseShiny uses nowProvider and refreshes lastInteractionAt to prevent premature AFK pause', () async {
      var now = DateTime.utc(2026, 12, 27, 14, 0, 0);
      final provider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
        nowProvider: () => now,
      );
      await provider.initialized;

      await provider.createHunt(ShinyHunt(
        id: 'hunt-phase-afk',
        title: 'Phase AFK Test',
        pokemonId: 25,
        pokemonName: 'Pikachu',
        game: 'Scarlet',
        generation: 9.0,
        method: 'Wild',
        baseOdds: 4096.0,
        currentEncounters: 42,
        createdAt: now,
        updatedAt: now,
      ));
      await provider.setAfkAutoPause(enabled: true, minutes: 10);

      // Simulate 9 minutes elapsed before recording a phase shiny
      now = now.add(const Duration(minutes: 9));
      await provider.recordPhaseShiny(
        'hunt-phase-afk',
        caughtPokemonId: 19,
        caughtPokemonName: 'Rattata',
      );

      final hunt = provider.getHuntById('hunt-phase-afk')!;
      expect(hunt.updatedAt, now);
      expect(hunt.lastInteractionAt, now);
      expect(hunt.timerStartedAt, isNotNull);
      expect(hunt.phaseHistory.last.completedAt, now);

      // 2 minutes later (11m since start, only 2m since phase) -> must NOT auto-pause
      now = now.add(const Duration(minutes: 2));
      expect(
        hunt.applyAfkAutoPauseIfExceeded(timeout: const Duration(minutes: 10), now: now),
        isFalse,
      );
      expect(hunt.isActive, isTrue);

      provider.dispose();
    });

    test('AFK auto-pause skips only active auto-counter hunts and anchors lastInteractionAt on stop', () async {
      var now = DateTime.utc(2026, 12, 27, 16, 0, 0);
      final provider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
        nowProvider: () => now,
      );
      await provider.initialized;

      await provider.createHunt(ShinyHunt(
        id: 'hunt-auto-protected',
        title: 'Auto Hunt',
        pokemonId: 150,
        pokemonName: 'Mewtwo',
        game: 'Shield',
        generation: 8.0,
        method: 'Dynamax Adventure',
        baseOdds: 100.0,
        createdAt: now,
        updatedAt: now,
      ));
      await provider.createHunt(ShinyHunt(
        id: 'hunt-manual-idle',
        title: 'Manual Hunt',
        pokemonId: 25,
        pokemonName: 'Pikachu',
        game: 'Scarlet',
        generation: 9.0,
        method: 'Wild',
        baseOdds: 4096.0,
        createdAt: now,
        updatedAt: now,
      ));

      await provider.setAfkAutoPause(enabled: true, minutes: 3);
      provider.setAutoCounterActiveHunts(
        {'hunt-auto-protected'},
        isRunningAndUnpaused: true,
      );

      // Advance past AFK timeout and trigger resumed check (calls _checkAfkAutoPause)
      now = now.add(const Duration(minutes: 10));
      provider.didChangeAppLifecycleState(AppLifecycleState.resumed);

      final autoHunt = provider.getHuntById('hunt-auto-protected')!;
      final manualHunt = provider.getHuntById('hunt-manual-idle')!;
      expect(autoHunt.isActive, isTrue);
      expect(autoHunt.lastInteractionAt, now);
      expect(manualHunt.isPaused, isTrue);

      // Stopping auto-counter anchors lastInteractionAt to `now`
      now = now.add(const Duration(minutes: 5));
      provider.setAutoCounterActiveHunts(
        const {},
        isRunningAndUnpaused: false,
      );
      expect(autoHunt.lastInteractionAt, now);

      // Next check 1 minute later must NOT immediately pause autoHunt
      now = now.add(const Duration(minutes: 1));
      provider.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(autoHunt.isActive, isTrue);

      // After another 3 minutes without interaction -> NOW it auto-pauses
      now = now.add(const Duration(minutes: 3));
      provider.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(autoHunt.isPaused, isTrue);

      provider.dispose();
    });

    test('setManualCount during loadHunts survives reload and composes with subsequent increment', () async {
      final now = DateTime.utc(2026, 12, 27, 17, 0, 0);
      final gatedDb = _GatedDatabaseService();
      gatedDb.rows = [
        ShinyHunt(
          id: 'hunt-load-race',
          title: 'Race Hunt',
          pokemonId: 133,
          pokemonName: 'Eevee',
          game: 'Scarlet',
          generation: 9.0,
          method: 'Wild',
          baseOdds: 4096.0,
          currentEncounters: 100,
          incrementStep: 2,
          createdAt: now,
          updatedAt: now,
        ),
      ];

      final provider = ShinyHuntProvider(
        databaseService: gatedDb,
        enableTimer: false,
        nowProvider: () => now,
      );
      await provider.initialized;
      expect(provider.getHuntById('hunt-load-race')!.currentEncounters, 100);

      // Trigger a slow reload while user sets manual count and increments
      final gate = Completer<void>();
      gatedDb.loadGate = gate;
      final loadFuture = provider.loadHunts();
      await Future<void>.delayed(Duration.zero);
      expect(provider.isLoading, isTrue);

      // Earlier increment before manual override should be superseded by manual override
      provider.increment('hunt-load-race');
      provider.setManualCount('hunt-load-race', 500);
      provider.increment('hunt-load-race');

      gate.complete();
      await loadFuture;

      expect(provider.getHuntById('hunt-load-race')!.currentEncounters, 502);
      expect(gatedDb.saved['hunt-load-race']?.currentEncounters, 502);

      provider.dispose();
    });

    test('clearActiveCounterHunt only clears matching huntId', () async {
      final provider = ShinyHuntProvider(
        databaseService: DatabaseService.instance,
        enableTimer: false,
      );
      await provider.initialized;

      provider.setActiveCounterHunt('hunt-b');
      provider.clearActiveCounterHunt('hunt-a');
      expect(provider.activeCounterHuntId, 'hunt-b');

      provider.clearActiveCounterHunt('hunt-b');
      expect(provider.activeCounterHuntId, isNull);

      provider.dispose();
    });
  });
}
