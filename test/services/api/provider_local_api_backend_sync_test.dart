import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/services/api/provider_local_api_backend.dart';
import 'package:pkscope/services/desktop_tracker/desktop_tracker_service.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/sync/google_drive_sync_coordinator.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';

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
}
