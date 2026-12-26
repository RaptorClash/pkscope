import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/services/api/provider_local_api_backend.dart';
import 'package:pkscope/services/sync/google_drive_sync_coordinator.dart';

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
}
