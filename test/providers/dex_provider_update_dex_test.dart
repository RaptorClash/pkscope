import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/services/dao/database_migrator.dart';
import 'package:pkscope/services/dao/user_dex_dao.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/sync/google_drive_sync_coordinator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockDatabaseService extends Mock implements DatabaseService {}

class MockSyncCoordinator extends Mock implements GoogleDriveSyncCoordinator {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    registerFallbackValue(
      UserDex(
        id: 'fallback',
        title: 'fallback',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ),
    );
    registerFallbackValue(DexFolder(id: 'fallback', title: 'fallback'));
    registerFallbackValue(<String, List<String>>{});
    registerFallbackValue(AppLifecycleState.resumed);
  });

  group('DexProvider.updateDex regression tests (Issue #105)', () {
    late MockDatabaseService mockDb;
    late MockSyncCoordinator mockSyncCoordinator;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      mockDb = MockDatabaseService();
      mockSyncCoordinator = MockSyncCoordinator();

      when(() => mockDb.getAllPokemon()).thenAnswer((_) async => []);
      when(() => mockDb.getAllDexOrders()).thenAnswer((_) async => {});
      when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
      when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
      when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
      when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': ['dex-105']});
      when(() => mockDb.saveStructure(any())).thenAnswer((_) async {});
      when(() => mockDb.getSpecialObtainables()).thenAnswer((_) async => []);
      when(() => mockDb.getAllEventDistributions()).thenAnswer((_) async => []);
      when(() => mockDb.getAllEventInstances()).thenAnswer((_) async => []);
      when(() => mockDb.getMovesCount()).thenAnswer((_) async => 0);
      when(() => mockDb.getAbilitiesCount()).thenAnswer((_) async => 0);
      when(() => mockDb.saveUserDex(any())).thenAnswer((_) async {});
      when(() => mockSyncCoordinator.triggerAutoUpload()).thenReturn(null);
      when(() => mockSyncCoordinator.dispose()).thenReturn(null);
      when(() => mockSyncCoordinator.handleAppLifecycleState(any())).thenReturn(null);
    });

    UserDex buildPopulatedDex({String id = 'dex-105'}) {
      return UserDex(
        id: id,
        title: 'Original Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        includeTrades: true,
        includeGifts: true,
        includeGlitch: true,
        includeEvents: true,
        eventRegions: ['europe'],
        eventCategories: ['wifi'],
        eventTypes: ['pokemon'],
        eventViewMode: 'by_pokemon',
        specialGames: ['scarlet'],
        isShinyDex: false,
        caughtIds: ['25', '150'],
        shinyIds: ['25'],
        ignoredIds: ['10'],
        alphaIds: ['150'],
        viewMode: 'box',
        sortMode: 'name',
        megaSort: 'custom_mega',
        gmaxSort: 'custom_gmax',
        regionalSort: 'custom_reg',
        caughtRibbons: {
          '25': ['champion_kalos'],
        },
        caughtTeraTypes: {
          '25': ['electric'],
        },
        caughtLanguages: {
          '25': ['de', 'en'],
        },
        customBoxes: [
          CustomBoxState(
            title: 'Favorites',
            pokemonIds: ['25', '150'],
            regionKey: 'kanto',
            columns: 6,
            rows: 5,
          ),
        ],
      );
    }

    Future<DexProvider> createInitializedProvider({
      List<UserDex> initialDexes = const [],
    }) async {
      when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => initialDexes);
      final provider = DexProvider(
        databaseService: mockDb,
        syncCoordinator: mockSyncCoordinator,
      );
      await provider.initialized;
      return provider;
    }

    test('updates UI optimistically and waits for saveUserDex before triggerAutoUpload', () async {
      final dex = buildPopulatedDex();
      final provider = await createInitializedProvider(initialDexes: [dex]);
      final saveCompleter = Completer<void>();
      when(() => mockDb.saveUserDex(any())).thenAnswer((_) => saveCompleter.future);

      var notified = false;
      provider.addListener(() {
        notified = true;
      });

      final updateFuture = provider.updateDex(
        dex.id,
        'Updated Title',
        true,
        false,
        true,
        false,
        false,
        true,
      );

      // Optimistic in-memory update happens immediately.
      expect(provider.userDexes.single.title, equals('Updated Title'));
      expect(notified, isTrue);

      // Auto-upload must NOT run before SQLite save completes.
      verifyNever(() => mockSyncCoordinator.triggerAutoUpload());

      saveCompleter.complete();
      await updateFuture;

      verify(() => mockSyncCoordinator.triggerAutoUpload()).called(1);
      verify(() => mockDb.saveUserDex(any())).called(1);
    });

    test('preserves includeTrades, includeGifts, includeGlitch, and includeEvents when omitted', () async {
      final dex = buildPopulatedDex();
      final provider = await createInitializedProvider(initialDexes: [dex]);

      await provider.updateDex(
        dex.id,
        'Renamed Dex',
        true,
        true,
        false,
        false,
        false,
        false,
      );

      final updated = provider.userDexes.single;
      expect(updated.title, equals('Renamed Dex'));
      expect(updated.includeTrades, isTrue);
      expect(updated.includeGifts, isTrue);
      expect(updated.includeGlitch, isTrue);
      expect(updated.includeEvents, isTrue);
    });

    test('preserves all metadata, boxes, tracking lists, and sort/view modes in memory and SQLite roundtrip', () async {
      final sqliteDb = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 16,
          onCreate: DatabaseMigrator.createUserDataTables,
        ),
      );
      addTearDown(sqliteDb.close);

      final userDexDao = UserDexDao(() async => sqliteDb);
      final seeded = buildPopulatedDex();
      await userDexDao.saveUserDexWithPokemon(seeded);

      when(() => mockDb.getAllUserDexes()).thenAnswer((_) => userDexDao.getAllUserDexes());
      when(() => mockDb.saveUserDex(any())).thenAnswer(
        (invocation) => userDexDao.saveUserDex(
          invocation.positionalArguments.first as UserDex,
        ),
      );

      final provider = DexProvider(
        databaseService: mockDb,
        syncCoordinator: mockSyncCoordinator,
      );
      await provider.initialized;

      await provider.updateDex(
        seeded.id,
        'Edited Living Dex',
        true,
        true,
        true,
        false,
        true,
        true,
        includeTrades: true,
        includeGifts: true,
        includeGlitch: true,
        includeEvents: true,
      );

      void expectPreserved(UserDex actual) {
        expect(actual.id, equals(seeded.id));
        expect(actual.title, equals('Edited Living Dex'));
        expect(actual.region, equals('kanto'));
        expect(actual.includeGenders, isTrue);
        expect(actual.includeRegional, isTrue);
        expect(actual.includeMega, isTrue);
        expect(actual.includeGMax, isFalse);
        expect(actual.includeOther, isTrue);
        expect(actual.isShinyDex, isTrue);
        expect(actual.includeTrades, isTrue);
        expect(actual.includeGifts, isTrue);
        expect(actual.includeGlitch, isTrue);
        expect(actual.includeEvents, isTrue);
        expect(actual.eventRegions, equals(['europe']));
        expect(actual.eventCategories, equals(['wifi']));
        expect(actual.eventTypes, equals(['pokemon']));
        expect(actual.eventViewMode, equals('by_pokemon'));
        expect(actual.specialGames, equals(['scarlet']));
        expect(actual.viewMode, equals('box'));
        expect(actual.sortMode, equals('name'));
        expect(actual.megaSort, equals('custom_mega'));
        expect(actual.gmaxSort, equals('custom_gmax'));
        expect(actual.regionalSort, equals('custom_reg'));
        expect(actual.caughtIds, unorderedEquals(['25', '150']));
        expect(actual.shinyIds, unorderedEquals(['25']));
        expect(actual.ignoredIds, unorderedEquals(['10']));
        expect(actual.alphaIds, unorderedEquals(['150']));
        expect(actual.caughtRibbons, equals({'25': ['champion_kalos']}));
        expect(actual.caughtTeraTypes, equals({'25': ['electric']}));
        expect(actual.caughtLanguages, equals({'25': ['de', 'en']}));
        expect(actual.customBoxes.length, equals(1));
        expect(actual.customBoxes.first.title, equals('Favorites'));
        expect(actual.customBoxes.first.pokemonIds, equals(['25', '150']));
        expect(actual.customBoxes.first.regionKey, equals('kanto'));
        expect(actual.customBoxes.first.columns, equals(6));
        expect(actual.customBoxes.first.rows, equals(5));
      }

      // In-memory state
      expectPreserved(provider.userDexes.single);

      // Fresh SQLite reload
      final reloaded = await userDexDao.getAllUserDexes();
      expect(reloaded.length, equals(1));
      expectPreserved(reloaded.single);
    });

    test('unknown dexId is a no-op with no DB save and no auto-upload', () async {
      final dex = buildPopulatedDex();
      final provider = await createInitializedProvider(initialDexes: [dex]);

      await provider.updateDex(
        'non-existent-id',
        'Ghost Title',
        true,
        true,
        true,
        true,
        true,
        true,
      );

      expect(provider.userDexes.single.title, equals('Original Dex'));
      verifyNever(() => mockDb.saveUserDex(any()));
      verifyNever(() => mockSyncCoordinator.triggerAutoUpload());
    });

    test('mutating caller-supplied lists after updateDex does not mutate stored dex', () async {
      final dex = buildPopulatedDex();
      final provider = await createInitializedProvider(initialDexes: [dex]);
      final regions = <String>['japan'];
      final games = <String>['violet'];

      await provider.updateDex(
        dex.id,
        'Copied Lists Dex',
        false,
        false,
        false,
        false,
        false,
        false,
        eventRegions: regions,
        specialGames: games,
      );

      regions.add('north_america');
      games.add('sword');

      final updated = provider.userDexes.single;
      expect(updated.eventRegions, equals(['japan']));
      expect(updated.specialGames, equals(['violet']));
    });

    test('does not trigger auto-upload when saveUserDex throws', () async {
      final dex = buildPopulatedDex();
      final provider = await createInitializedProvider(initialDexes: [dex]);
      when(() => mockDb.saveUserDex(any())).thenThrow(Exception('db write failed'));

      await expectLater(
        () => provider.updateDex(
          dex.id,
          'Failed Update',
          false,
          false,
          false,
          false,
          false,
          false,
        ),
        throwsA(isA<Exception>()),
      );

      verifyNever(() => mockSyncCoordinator.triggerAutoUpload());
    });
  });
}
