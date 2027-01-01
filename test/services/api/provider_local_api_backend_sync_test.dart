import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/services/api/local_api_server.dart';
import 'package:pkscope/services/api/provider_local_api_backend.dart';
import 'package:pkscope/services/desktop_tracker/desktop_tracker_service.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/sync/google_drive_sync_coordinator.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';
import 'package:pkscope_core/pkscope_core.dart';

class _MockDexProvider extends Mock implements DexProvider {}

class _MockShinyHuntProvider extends Mock implements ShinyHuntProvider {}

class _MockSettingsProvider extends Mock implements SettingsProvider {}

class _MockSyncCoordinator extends Mock implements GoogleDriveSyncCoordinator {}

void main() {
  late _MockDexProvider dexProvider;
  late _MockShinyHuntProvider shinyHuntProvider;
  late _MockSettingsProvider settingsProvider;
  late _MockSyncCoordinator syncCoordinator;
  late ProviderLocalApiBackend backend;

  setUp(() {
    dexProvider = _MockDexProvider();
    shinyHuntProvider = _MockShinyHuntProvider();
    settingsProvider = _MockSettingsProvider();
    syncCoordinator = _MockSyncCoordinator();

    when(() => dexProvider.syncCoordinator).thenReturn(syncCoordinator);
    when(() => settingsProvider.autoSyncEnabled).thenReturn(false);
    when(
      () => syncCoordinator.executeSilentUpload(
        bypassAutoSyncGate: any(named: 'bypassAutoSyncGate'),
      ),
    ).thenAnswer((_) async {});

    backend = ProviderLocalApiBackend(
      dexProvider: dexProvider,
      shinyHuntProvider: shinyHuntProvider,
      settingsProvider: settingsProvider,
    );
  });

  tearDown(() {
    backend.dispose();
  });

  test('triggerSync bypasses autoSyncEnabled gate for manual API/CLI sync', () async {
    final result = await backend.triggerSync();

    expect(result, equals({'synced': true}));
    verify(
      () => syncCoordinator.executeSilentUpload(bypassAutoSyncGate: true),
    ).called(1);
    verifyNever(
      () => syncCoordinator.executeSilentUpload(bypassAutoSyncGate: false),
    );
  });

  test('deleteDex awaits dexProvider.deleteDex before returning', () async {
    final completer = Completer<void>();
    final dex = UserDex(
      id: 'dex_1',
      title: 'Kanto',
      region: 'kanto',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
    );
    when(() => dexProvider.initialized).thenAnswer((_) async {});
    when(() => dexProvider.userDexes).thenReturn([dex]);
    when(() => dexProvider.deleteDex('dex_1')).thenAnswer((_) => completer.future);

    var completed = false;
    final future = backend.deleteDex('dex_1').then((value) {
      completed = true;
      return value;
    });

    await Future<void>.delayed(Duration.zero);
    expect(completed, isFalse);

    completer.complete();
    expect(await future, isTrue);
    expect(completed, isTrue);
    verify(() => dexProvider.deleteDex('dex_1')).called(1);
  });

  test('listDexes enriches each dex with progress totalCount, caughtCount, shinyCount, alphaCount', () async {
    final dex = UserDex(
      id: 'dex_living',
      title: 'Living Dex',
      region: 'national_overall',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: ['1', '2', '3'],
      shinyIds: ['1'],
      alphaIds: ['2'],
    );
    when(() => dexProvider.initialized).thenAnswer((_) async {});
    when(() => dexProvider.userDexes).thenReturn([dex]);
    when(() => dexProvider.getDexProgress(dex)).thenReturn(
      const TrackerDexProgress(
        totalCount: 1025,
        caughtCount: 3,
        percent: 0.29,
      ),
    );

    final dexes = await backend.listDexes();
    expect(dexes, hasLength(1));
    expect(dexes.first['totalCount'], 1025);
    expect(dexes.first['caughtCount'], 3);
    expect(dexes.first['shinyCount'], 1);
    expect(dexes.first['alphaCount'], 1);
  });

  test('getTrackerStatus exposes active focusEnemies from DesktopTrackerService', () async {
    DesktopTrackerService.instance.applyExternalFocus(
      events: [
        ScannerEvent(
          type: ScannerEventType.encounter,
          pokemonId: 25,
          matchedName: 'Pikachu',
          rawText: 'lua_tracker:single',
          isShiny: true,
          isInactive: false,
          confidence: 1.0,
          timestamp: DateTime.now(),
          languageCode: 'en',
        ),
      ],
    );
    addTearDown(() => DesktopTrackerService.instance.applyExternalFocus(events: const []));

    final status = await backend.getTrackerStatus();
    final focus = status['focusEnemies'] as List<dynamic>;
    expect(focus, hasLength(1));
    final first = focus.first as Map<String, dynamic>;
    expect(first['pokemonId'], 25);
    expect(first['pokemonName'], 'Pikachu');
    expect(first['shiny'], isTrue);
    expect(first['inactive'], isFalse);
  });

  test('getTrackerStatus enriches OCR focus enemies with types, weaknesses, captureRate, and isCaught', () async {
    final dex = UserDex(
      id: 'dex_1',
      title: 'Kanto',
      region: 'kanto',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: ['25'],
    );
    when(() => dexProvider.userDexes).thenReturn([dex]);
    when(() => dexProvider.allPokemon).thenReturn([
      Pokemon(
        id: 25,
        nameDe: 'Pikachu',
        nameEn: 'Pikachu',
        names: const {'de': 'Pikachu', 'en': 'Pikachu'},
        hasGenderDifferences: true,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 10,
        eggGroups: const ['field'],
        weight: 6.0,
        speed: 90,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 1,
            imageId: 25,
            types: const ['electric'],
            exclusiveRegions: const [],
          ),
        ],
      ),
    ]);
    DesktopTrackerService.instance.applyExternalFocus(
      events: [
        ScannerEvent(
          type: ScannerEventType.encounter,
          pokemonId: 25,
          matchedName: 'Pikachu',
          rawText: 'ocr_scan',
          isShiny: false,
          isInactive: false,
          confidence: 0.99,
          timestamp: DateTime.now(),
          languageCode: 'en',
        ),
      ],
    );
    addTearDown(() => DesktopTrackerService.instance.applyExternalFocus(events: const []));

    final status = await backend.getTrackerStatus();
    final first = (status['focusEnemies'] as List).first as Map<String, dynamic>;
    expect(first['types'], equals(['electric']));
    expect(first['captureRate'], 190);
    expect(first['isCaught'], isTrue);
    final weaknesses = first['weaknesses'] as Map<String, dynamic>;
    expect((weaknesses['2x'] as List), contains('ground'));
  });

  test('OCR activeFocusEventsNotifier changes broadcast ApiEventType.trackerEvent over WebSocket', () async {
    final tempDir = await Directory.systemTemp.createTemp('pkscope_ocr_ws_');
    final server = LocalApiServer(
      backend: backend,
      databaseDirectory: tempDir.path,
      port: 0,
      enableLuaSpool: false,
    );
    backend.attachServer(server);
    await server.start();
    final ws = await WebSocket.connect(
      'ws://127.0.0.1:${server.port}/overlay/ws?token=${server.overlayToken}',
    );
    final events = <ApiEvent>[];
    final sub = ws.listen((raw) => events.add(ApiEvent.fromJsonString(raw.toString())));
    try {
      final connDeadline = DateTime.now().add(const Duration(seconds: 3));
      while (server.connectedOverlayClientCount < 1 && DateTime.now().isBefore(connDeadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      DesktopTrackerService.instance.applyExternalFocus(
        events: [
          ScannerEvent(
            type: ScannerEventType.encounter,
            pokemonId: 4,
            matchedName: 'Charmander',
            rawText: 'ocr_scan',
            isShiny: false,
            isInactive: false,
            confidence: 0.95,
            timestamp: DateTime.now(),
            languageCode: 'en',
          ),
        ],
      );
      final evtDeadline = DateTime.now().add(const Duration(seconds: 3));
      while (!events.any((e) => e.type == ApiEventType.trackerEvent) &&
          DateTime.now().isBefore(evtDeadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }
      expect(events.any((e) => e.type == ApiEventType.trackerEvent), isTrue);
    } finally {
      DesktopTrackerService.instance.applyExternalFocus(events: const []);
      await sub.cancel();
      await ws.close();
      await server.stop();
      if (tempDir.existsSync()) await tempDir.delete(recursive: true);
    }
  });

  test('createDex forwards event filters/trades/gifts/glitch/folderId and rejects unknown folderId with 400', () async {
    final folder = DexFolder(id: 'f_special', title: 'Special');
    final createdDex = UserDex(
      id: 'dex_new',
      title: 'Event Dex',
      region: 'event_dex',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      includeTrades: true,
      includeGifts: true,
      includeGlitch: true,
      includeEvents: true,
      eventRegions: const ['EU'],
      eventCategories: const ['MAIN_GEN9'],
      eventTypes: const ['WIFI'],
      isShinyDex: false,
    );

    when(() => dexProvider.initialized).thenAnswer((_) async {});
    when(() => dexProvider.folders).thenReturn([folder]);
    when(
      () => dexProvider.createDex(
        any(),
        any(),
        any(),
        any(),
        any(),
        any(),
        any(),
        any(),
        any(),
        includeTrades: any(named: 'includeTrades'),
        includeGifts: any(named: 'includeGifts'),
        includeGlitch: any(named: 'includeGlitch'),
        includeUnderleveled: any(named: 'includeUnderleveled'),
        includeEvents: any(named: 'includeEvents'),
        eventRegions: any(named: 'eventRegions'),
        eventCategories: any(named: 'eventCategories'),
        eventTypes: any(named: 'eventTypes'),
        specialGames: any(named: 'specialGames'),
      ),
    ).thenReturn(createdDex);

    final result = await backend.createDex({
      'title': 'Event Dex',
      'region': 'event_dex',
      'folderId': 'f_special',
      'includeTrades': true,
      'includeGifts': true,
      'includeGlitch': true,
      'includeEvents': true,
      'eventRegions': ['EU'],
      'eventCategories': ['MAIN_GEN9'],
      'eventTypes': ['WIFI'],
    });
    expect(result['id'], 'dex_new');

    verify(
      () => dexProvider.createDex(
        'Event Dex',
        'event_dex',
        false,
        false,
        false,
        false,
        false,
        false,
        'f_special',
        includeTrades: true,
        includeGifts: true,
        includeGlitch: true,
        includeEvents: true,
        eventRegions: const ['EU'],
        eventCategories: const ['MAIN_GEN9'],
        eventTypes: const ['WIFI'],
        specialGames: const [],
      ),
    ).called(1);

    await expectLater(
      () => backend.createDex({
        'title': 'Bad Dex',
        'region': 'kanto_regional',
        'folderId': 'unknown_folder',
      }),
      throwsA(isA<ApiHttpException>().having((e) => e.statusCode, 'statusCode', 400)),
    );
  });
}
