import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/shiny_lock_service.dart';
import 'package:pkscope/services/sync/google_drive_sync_coordinator.dart';
import 'package:pkscope_core/pkscope_core.dart' show PokemonStatusBatchItem;

class MockDatabaseService extends Mock implements DatabaseService {}

class MockSyncCoordinator extends Mock implements GoogleDriveSyncCoordinator {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(<PokemonStatusBatchItem>[]);
  });

  group('DexProvider.batchUpdatePokemonStatus & Undo', () {
    late DexProvider provider;
    late MockDatabaseService mockDb;
    late MockSyncCoordinator mockSyncCoordinator;
    late List<List<PokemonStatusBatchItem>> batchCalls;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      ShinyLockService.allowOverride = false;
      batchCalls = [];
      mockDb = MockDatabaseService();
      mockSyncCoordinator = MockSyncCoordinator();

      when(() => mockDb.getAllPokemon()).thenAnswer((_) async => []);
      when(() => mockDb.getAllDexOrders()).thenAnswer((_) async => {});
      when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
      when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
      when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => []);
      when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
      when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': []});
      when(() => mockDb.getAllEventInstances()).thenAnswer((_) async => []);
      when(() => mockSyncCoordinator.triggerAutoUpload()).thenReturn(null);
      when(() => mockSyncCoordinator.dispose()).thenReturn(null);
      when(
        () => mockDb.saveMultiplePokemonStatuses(any(), any()),
      ).thenAnswer((inv) async {
        batchCalls.add(
          List<PokemonStatusBatchItem>.from(
            inv.positionalArguments[1] as List<PokemonStatusBatchItem>,
          ),
        );
      });

      provider = DexProvider(
        databaseService: mockDb,
        syncCoordinator: mockSyncCoordinator,
      );
      await provider.initialized;
    });

    tearDown(() {
      ShinyLockService.allowOverride = false;
      provider.dispose();
    });

    test('updates multiple IDs atomically with a single notifyListeners call', () async {
      final dex = UserDex(
        id: 'nat',
        title: 'National',
        region: 'national',
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      provider.addUserDexForTesting(dex);

      int notifyCount = 0;
      provider.addListener(() => notifyCount++);

      final result = await provider.batchUpdatePokemonStatus(
        'nat',
        ['1', '2', '3', '3', '', 'placeholder_0'],
        isCaught: true,
      );

      expect(result.changedCount, 3);
      expect(result.skippedShinyLockedCount, 0);
      expect(dex.caughtIds, containsAll(['1', '2', '3']));
      expect(notifyCount, 1);
      expect(batchCalls, hasLength(1));
      expect(batchCalls.first.map((e) => e.uniqueId), containsAll(['1', '2', '3']));
      verify(() => mockSyncCoordinator.triggerAutoUpload()).called(1);
    });

    test('skips shiny-locked entries in Shiny Dex and when marking shiny', () async {
      final shinyDex = UserDex(
        id: 'shiny',
        title: 'Shiny Dex',
        region: 'national',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: true,
        isShinyDex: true,
      );
      provider.addUserDexForTesting(shinyDex);

      final result = await provider.batchUpdatePokemonStatus(
        'shiny',
        ['4', '658_ash', '670_eternal'],
        isCaught: true,
      );

      expect(result.changedCount, 1);
      expect(result.skippedShinyLockedCount, 2);
      expect(shinyDex.caughtIds, contains('4'));
      expect(shinyDex.shinyIds, contains('4'));
      expect(shinyDex.caughtIds, isNot(contains('658_ash')));
      expect(shinyDex.caughtIds, isNot(contains('670_eternal')));
    });

    test('mirrors base ID when updating custom box instance IDs and supports Undo snapshot', () async {
      final dex = UserDex(
        id: 'custom',
        title: 'Custom',
        region: 'custom',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        customBoxes: [
          CustomBoxState(
            title: 'Box 1',
            pokemonIds: ['25__1', '25__2', '26__1'],
          ),
        ],
        caughtIds: ['26', '26__1'],
      );
      provider.allPokemon.add(
        Pokemon(
          id: 25,
          nameDe: 'Pikachu',
          nameEn: 'Pikachu',
          hasGenderDifferences: false,
          genderRate: 4,
          captureRate: 190,
          evolutionChainId: 10,
          eggGroups: const [],
          weight: 6.0,
          speed: 90,
          forms: const [],
        ),
      );
      provider.addUserDexForTesting(dex);

      final result = await provider.batchUpdatePokemonStatus(
        'custom',
        ['25__1'],
        isCaught: true,
        isAlpha: true,
      );

      expect(dex.caughtIds, containsAll(['25', '25__1', '26', '26__1']));
      expect(dex.alphaIds, containsAll(['25', '25__1']));
      expect(result.changedCount, 1);

      batchCalls.clear();
      await provider.restoreBatchSnapshot('custom', result.snapshot);

      expect(dex.caughtIds.toSet(), {'26', '26__1'});
      expect(dex.alphaIds, isEmpty);
      expect(batchCalls, hasLength(1));
      final restored25 = batchCalls.first.where((i) => i.uniqueId == '25__1').first;
      expect(restored25.isCaught, isFalse);
      expect(restored25.isAlpha, isFalse);
    });

    test('batchApplyPokemonStatuses applies mixed flags in a single transaction and supports Undo', () async {
      final dex = UserDex(
        id: 'mixed',
        title: 'Mixed',
        region: 'national',
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: ['25'],
      );
      provider.addUserDexForTesting(dex);

      int notifyCount = 0;
      provider.addListener(() => notifyCount++);

      final result = await provider.batchApplyPokemonStatuses(
        'mixed',
        const [
          PokemonStatusBatchItem(
            uniqueId: '4',
            isCaught: true,
            isShiny: true,
            isAlpha: true,
          ),
          PokemonStatusBatchItem(
            uniqueId: '25',
            isCaught: false,
          ),
        ],
      );

      expect(result.changedCount, 2);
      expect(result.skippedShinyLockedCount, 0);
      expect(dex.caughtIds.toSet(), {'4'});
      expect(dex.shinyIds.toSet(), {'4'});
      expect(dex.alphaIds.toSet(), {'4'});
      expect(notifyCount, 1);
      expect(batchCalls, hasLength(1));
      verify(() => mockSyncCoordinator.triggerAutoUpload()).called(1);

      batchCalls.clear();
      await provider.restoreBatchSnapshot('mixed', result.snapshot);
      expect(dex.caughtIds.toSet(), {'25'});
      expect(dex.shinyIds, isEmpty);
      expect(dex.alphaIds, isEmpty);
      expect(batchCalls, hasLength(1));
    });
  });
}
