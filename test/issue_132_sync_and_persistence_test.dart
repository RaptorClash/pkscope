import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/google_drive_sync_service.dart';
import 'package:pkscope/services/secure_secret_store.dart';
import 'package:pkscope/services/sync/google_drive_sync_coordinator.dart';
import 'package:pkscope_core/pkscope_core.dart'
    show
        CloudSyncDao,
        DatabaseMigrator,
        EventInstance,
        PokemonStatusBatchItem,
        ShinyHuntDao,
        UserDexDao;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MockDatabaseService extends Mock implements DatabaseService {}

class _MockGoogleDriveSyncService extends Mock
    implements GoogleDriveSyncService {}

class _MockSyncCoordinator extends Mock implements GoogleDriveSyncCoordinator {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(<PokemonStatusBatchItem>[]);
    registerFallbackValue(<DexFolder>[]);
    registerFallbackValue(<UserDex>[]);
    registerFallbackValue(<String, List<String>>{});
    registerFallbackValue(<ShinyHunt>[]);
    registerFallbackValue(<Map<String, dynamic>>[]);
    registerFallbackValue(<EventInstance>[]);
    registerFallbackValue(
      ShinyHunt(
        id: 'hunt_fallback',
        title: 'Fallback',
        pokemonId: 25,
        pokemonName: 'Pikachu',
        game: 'sv',
        generation: 9,
        method: 'outbreak',
        baseOdds: 4096,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
    );
    registerFallbackValue(
      UserDex(
        id: 'fallback',
        title: 'Fallback',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ),
    );
  });

  group('Issue #132 — ShinyHuntProvider.loadHunts soft-delete awareness', () {
    late _MockDatabaseService mockDb;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      mockDb = _MockDatabaseService();
      when(() => mockDb.saveShinyHunt(any())).thenAnswer((_) async {});
    });

    ShinyHunt makeHunt(String id, {int deletedAt = 0}) => ShinyHunt(
          id: id,
          title: 'Hunt $id',
          pokemonId: 25,
          pokemonName: 'Pikachu',
          game: 'sv',
          generation: 9,
          method: 'outbreak',
          baseOdds: 4096,
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
          deletedAt: deletedAt,
        );

    test(
      'drops soft-deleted DB hunts instead of resurrecting them and preserves unsaved in-memory hunts',
      () async {
        var callCount = 0;
        when(
          () => mockDb.getAllShinyHunts(
            includeDeleted: any(named: 'includeDeleted'),
          ),
        ).thenAnswer((_) async {
          callCount++;
          if (callCount == 1) {
            return [makeHunt('hunt_remote_deleted'), makeHunt('hunt_active')];
          }
          // After cloud merge, hunt_remote_deleted is tombstoned in SQLite.
          return [
            makeHunt('hunt_remote_deleted', deletedAt: 1700000000000),
            makeHunt('hunt_active'),
          ];
        });

        final provider = ShinyHuntProvider(
          databaseService: mockDb,
          enableTimer: false,
        );
        addTearDown(provider.dispose);
        await provider.initialized;

        expect(
          provider.hunts.map((h) => h.id),
          containsAll(['hunt_remote_deleted', 'hunt_active']),
        );

        provider.setActiveCounterHunt('hunt_remote_deleted');
        // Add a genuinely unsaved in-memory hunt that is NOT in SQLite yet.
        provider.hunts.add(makeHunt('hunt_unsaved_local'));

        await provider.loadHunts();

        final ids = provider.hunts.map((h) => h.id).toList();
        expect(ids, isNot(contains('hunt_remote_deleted')));
        expect(ids, contains('hunt_active'));
        expect(ids, contains('hunt_unsaved_local'));
        expect(provider.activeCounterHuntId, isNull);
      },
    );
  });

  group('Issue #132 — DexProvider atomic Shiny-Dex toggles & auto-sync', () {
    late _MockDatabaseService mockDb;
    late _MockSyncCoordinator mockSync;
    late DexProvider provider;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      mockDb = _MockDatabaseService();
      mockSync = _MockSyncCoordinator();

      when(() => mockDb.getAllPokemon()).thenAnswer((_) async => []);
      when(() => mockDb.getAllDexOrders()).thenAnswer((_) async => {});
      when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
      when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
      when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => []);
      when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
      when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': []});
      when(() => mockDb.getAllEventInstances()).thenAnswer((_) async => []);
      when(() => mockDb.saveUserDex(any())).thenAnswer((_) async {});
      when(() => mockDb.saveStructure(any())).thenAnswer((_) async {});
      when(
        () => mockDb.savePokemonStatus(
          any(),
          any(),
          isCaught: any(named: 'isCaught'),
          isShiny: any(named: 'isShiny'),
          isIgnored: any(named: 'isIgnored'),
          isAlpha: any(named: 'isAlpha'),
          ribbons: any(named: 'ribbons'),
          teraTypes: any(named: 'teraTypes'),
          languages: any(named: 'languages'),
          metadata: any(named: 'metadata'),
        ),
      ).thenAnswer((_) async {});
      when(() => mockDb.saveMultiplePokemonStatuses(any(), any()))
          .thenAnswer((_) async {});
      when(() => mockSync.triggerAutoUpload(delay: any(named: 'delay')))
          .thenReturn(null);
      when(() => mockSync.dispose()).thenReturn(null);

      provider = DexProvider(
        databaseService: mockDb,
        syncCoordinator: mockSync,
      );
      addTearDown(provider.dispose);
      await provider.initialized;
    });

    test(
      'togglePokemon on Shiny Dex persists isCaught & isShiny in one atomic batch with single upload trigger',
      () {
        final dex = UserDex(
          id: 'shiny_dex_1',
          title: 'Shiny Kanto',
          region: 'kanto',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: true,
        );
        provider.userDexes = [dex];

        provider.togglePokemon('shiny_dex_1', '25');

        final captured = verify(
          () => mockDb.saveMultiplePokemonStatuses('shiny_dex_1', captureAny()),
        ).captured;
        expect(captured, hasLength(1));
        final items = captured.single as List<PokemonStatusBatchItem>;
        final pika = items.singleWhere((i) => i.uniqueId == '25');
        expect(pika.isCaught, isTrue);
        expect(pika.isShiny, isTrue);

        verifyNever(
          () => mockDb.savePokemonStatus(
            any(),
            any(),
            isCaught: any(named: 'isCaught'),
            isShiny: any(named: 'isShiny'),
          ),
        );
        verify(() => mockSync.triggerAutoUpload(delay: any(named: 'delay')))
            .called(1);
      },
    );

    test(
      'toggleShiny on Shiny Dex persists isShiny & isCaught in one atomic batch with single upload trigger',
      () {
        final dex = UserDex(
          id: 'shiny_dex_2',
          title: 'Shiny Kanto',
          region: 'kanto',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: true,
        );
        provider.userDexes = [dex];

        provider.toggleShiny('shiny_dex_2', '4');

        final captured = verify(
          () => mockDb.saveMultiplePokemonStatuses('shiny_dex_2', captureAny()),
        ).captured;
        expect(captured, hasLength(1));
        final items = captured.single as List<PokemonStatusBatchItem>;
        final charmander = items.singleWhere((i) => i.uniqueId == '4');
        expect(charmander.isCaught, isTrue);
        expect(charmander.isShiny, isTrue);

        verify(() => mockSync.triggerAutoUpload(delay: any(named: 'delay')))
            .called(1);
      },
    );

    test(
      'toggleRibbon, toggleTeraType, toggleAlpha, and updatePokemonLanguages use injected db and triggerAutoUpload',
      () async {
        final dex = UserDex(
          id: 'dex_meta',
          title: 'Meta',
          region: 'kanto',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        );
        provider.userDexes = [dex];

        await provider.toggleRibbon('dex_meta', '25', 'champ');
        await provider.toggleTeraType('dex_meta', '25', 'electric');
        await provider.toggleAlpha('dex_meta', '25');
        await provider.updatePokemonLanguages('dex_meta', '25', ['de', 'en']);

        verify(() => mockDb.savePokemonStatus('dex_meta', '25', ribbons: ['champ']))
            .called(1);
        verify(() => mockDb.savePokemonStatus('dex_meta', '25', teraTypes: ['electric']))
            .called(1);
        verify(() => mockDb.savePokemonStatus('dex_meta', '25', isAlpha: true))
            .called(greaterThanOrEqualTo(1));
        verify(() => mockDb.savePokemonStatus('dex_meta', '25', languages: ['de', 'en']))
            .called(1);
        verify(() => mockSync.triggerAutoUpload(delay: any(named: 'delay')))
            .called(4);
      },
    );

    test(
      'restoreFromJsonData uses transactional restore and preserves memory state on failure',
      () async {
        final existingDex = UserDex(
          id: 'old_dex',
          title: 'Old',
          region: 'kanto',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        );
        provider.userDexes = [existingDex];
        provider.structure = {
          'root': ['old_dex'],
        };

        when(
          () => mockDb.restoreFullBackupTransactionally(
            folders: any(named: 'folders'),
            dexes: any(named: 'dexes'),
            structure: any(named: 'structure'),
            shinyHunts: any(named: 'shinyHunts'),
            scannerTemplates: any(named: 'scannerTemplates'),
            eventInstances: any(named: 'eventInstances'),
          ),
        ).thenThrow(StateError('disk full'));

        final payload = {
          'folders': <Map<String, dynamic>>[],
          'dexes': [
            {
              'id': 'new_dex',
              'title': 'New',
              'region': 'johto',
              'includeGenders': false,
              'includeRegional': false,
              'includeMega': false,
              'includeGMax': false,
              'includeOther': false,
              'isShinyDex': false,
            },
          ],
          'structure': {
            'root': ['new_dex'],
          },
        };

        final hookEvents = <String>[];
        provider.registerBeforeFullRestoreHook(() async {
          hookEvents.add('before');
        });
        provider.registerAfterFullRestoreHook(() async {
          hookEvents.add('after');
        });

        await expectLater(
          provider.restoreFromJsonData(payload),
          throwsStateError,
        );

        expect(hookEvents, ['before', 'after']);
        verifyNever(() => mockDb.clearUserData());
        expect(provider.userDexes.map((d) => d.id), ['old_dex']);
        expect(provider.structure['root'], ['old_dex']);
      },
    );
  });

  group('Issue #132 — SettingsProvider Web OAuth restore without clientSecret', () {
    test('restores sign-in on web when clientId is set and clientSecret is empty', () async {
      SharedPreferences.setMockInitialValues({
        'googleClientId': 'web-client-id.apps.googleusercontent.com',
      });
      final secretStore = InMemorySecureSecretStore();
      SecretStorage.setInstanceForTesting(secretStore);
      addTearDown(SecretStorage.resetForTesting);

      String? capturedId;
      String? capturedSecret;
      final provider = SettingsProvider(
        secretStore: secretStore,
        isWebOverride: true,
        restoreSignInOverride: (id, secret) async {
          capturedId = id;
          capturedSecret = secret;
          return true;
        },
      );
      await provider.initialized;

      expect(capturedId, 'web-client-id.apps.googleusercontent.com');
      expect(capturedSecret, '');
    });

    test('does not restore sign-in on desktop when clientSecret is empty', () async {
      SharedPreferences.setMockInitialValues({
        'googleClientId': 'desktop-client-id.apps.googleusercontent.com',
      });
      final secretStore = InMemorySecureSecretStore();
      SecretStorage.setInstanceForTesting(secretStore);
      addTearDown(SecretStorage.resetForTesting);

      var called = false;
      final provider = SettingsProvider(
        secretStore: secretStore,
        isWebOverride: false,
        restoreSignInOverride: (id, secret) async {
          called = true;
          return true;
        },
      );
      await provider.initialized;

      expect(called, isFalse);
    });
  });

  group('Issue #132 — GoogleDriveSyncCoordinator server modifiedTime (clock skew)', () {
    late _MockDatabaseService mockDb;
    late _MockGoogleDriveSyncService mockSyncService;
    late GoogleDriveSyncCoordinator coordinator;

    setUp(() {
      mockDb = _MockDatabaseService();
      mockSyncService = _MockGoogleDriveSyncService();
      when(() => mockSyncService.isSignedIn).thenReturn(true);
      when(() => mockSyncService.uploadBackup(any())).thenAnswer((_) async => true);
      when(() => mockSyncService.downloadBackup())
          .thenAnswer((_) async => {'format_version': 2});
      when(() => mockDb.exportCloudSyncData())
          .thenAnswer((_) async => {'format_version': 2});
      when(() => mockDb.mergeCloudSyncData(any())).thenAnswer((_) async {});
    });

    tearDown(() {
      coordinator.dispose();
    });

    test('uses server modifiedTime on download and upload even when local clock is ahead', () async {
      final serverT1 = DateTime.utc(2025, 1, 1, 12, 0, 0);
      final serverT2 = DateTime.utc(2025, 1, 1, 12, 0, 5);
      final serverT3 = DateTime.utc(2025, 1, 1, 12, 0, 10);

      var currentRemote = serverT1;
      when(() => mockSyncService.getRemoteModifiedTime())
          .thenAnswer((_) async => currentRemote);
      when(() => mockSyncService.lastUploadedModifiedTime)
          .thenReturn(serverT2);

      coordinator = GoogleDriveSyncCoordinator(
        db: mockDb,
        syncService: mockSyncService,
        onReloadRequired: () async {},
        startDownloadTimer: false,
      );

      // 1) Initial download sets _lastSyncTime to serverT1 (NOT local DateTime.now()).
      await coordinator.checkForRemoteUpdates();
      expect(coordinator.lastSyncTime, serverT1);

      // 2) Subsequent remote update at serverT2 (still in the past vs local clock) is NOT skipped.
      currentRemote = serverT2;
      await coordinator.checkForRemoteUpdates();
      verify(() => mockSyncService.downloadBackup()).called(2);
      expect(coordinator.lastSyncTime, serverT2);

      // 3) Upload captures serverT2 from lastUploadedModifiedTime.
      await coordinator.executeSilentUpload();
      expect(coordinator.lastSyncTime, serverT2);

      // 4) Remote update at serverT3 (still in the past vs local clock) is NOT skipped.
      currentRemote = serverT3;
      await coordinator.checkForRemoteUpdates();
      verify(() => mockSyncService.downloadBackup()).called(1);
      expect(coordinator.lastSyncTime, serverT3);
    });
  });

  group('Issue #132 — End-to-end restore tombstones vs mergeForUpload', () {
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    test(
      'soft-reset restore tombstones prevent mergeForUpload from resurrecting removed dexes, hunts, and pokemon',
      () async {
        final db = await openDatabase(
          inMemoryDatabasePath,
          version: 21,
          singleInstance: false,
          onCreate: DatabaseMigrator.createUserDataTables,
          onUpgrade: DatabaseMigrator.upgradeUserDataTables,
        );
        addTearDown(db.close);

        final userDexDao = UserDexDao(() async => db);
        final huntDao = ShinyHuntDao(() async => db);
        final cloudDao = CloudSyncDao(() async => db);

        // Seed initial state matching an older cloud backup.
        await userDexDao.saveUserDexWithPokemon(
          UserDex(
            id: 'dex_old',
            title: 'Old Dex',
            region: 'kanto',
            includeGenders: false,
            includeRegional: false,
            includeMega: false,
            includeGMax: false,
            includeOther: false,
            isShinyDex: false,
            caughtIds: ['25'],
          ),
        );
        await huntDao.saveShinyHunt(
          ShinyHunt(
            id: 'hunt_old',
            title: 'Old Hunt',
            pokemonId: 151,
            pokemonName: 'Mew',
            game: 'emerald',
            generation: 3,
            method: 'soft_reset',
            baseOdds: 8192,
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
        );
        final remoteCloudBackup = await cloudDao.exportCloudSyncData();

        // Perform tombstone-safe transactional restore of a smaller backup.
        final now = DateTime.now().toUtc().millisecondsSinceEpoch;
        final tombstoneTs = now + 1000;
        final restoreTs = tombstoneTs + 1;
        await db.transaction((txn) async {
          await userDexDao.softResetUserDataForRestore(
            executor: txn,
            tombstoneTimestampMs: tombstoneTs,
          );
          await userDexDao.saveUserDexWithPokemon(
            UserDex(
              id: 'dex_restored',
              title: 'Restored Dex',
              region: 'johto',
              includeGenders: false,
              includeRegional: false,
              includeMega: false,
              includeGMax: false,
              includeOther: false,
              isShinyDex: false,
              caughtIds: ['152'],
            ),
            executor: txn,
            updatedAtOverride: restoreTs,
          );
        });

        final localAfterRestore = await cloudDao.exportCloudSyncData();
        final merged = GoogleDriveSyncService.mergeForUpload(
          localAfterRestore,
          remoteCloudBackup,
        );

        final dexes = (merged['user_dexes'] as List)
            .cast<Map<String, dynamic>>();
        final oldDex = dexes.singleWhere((d) => d['id'] == 'dex_old');
        final restoredDex = dexes.singleWhere((d) => d['id'] == 'dex_restored');
        expect((oldDex['deleted_at'] as num).toInt(), tombstoneTs);
        expect((restoredDex['deleted_at'] as num).toInt(), 0);

        final hunts = (merged['shiny_hunts'] as List)
            .cast<Map<String, dynamic>>();
        final oldHunt = hunts.singleWhere((h) => h['id'] == 'hunt_old');
        expect((oldHunt['deleted_at'] as num).toInt(), tombstoneTs);

        final pokemon = (merged['user_pokemon'] as List)
            .cast<Map<String, dynamic>>();
        final oldPika = pokemon.singleWhere(
          (p) => p['dex_id'] == 'dex_old' && p['unique_id'] == '25',
        );
        expect(oldPika['is_caught'], 0);
        expect((oldPika['updated_at'] as num).toInt(), tombstoneTs);

        final restoredChikorita = pokemon.singleWhere(
          (p) => p['dex_id'] == 'dex_restored' && p['unique_id'] == '152',
        );
        expect(restoredChikorita['is_caught'], 1);
      },
    );
  });
}
