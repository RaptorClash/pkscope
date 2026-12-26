import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/sync/google_drive_sync_coordinator.dart';
import 'package:pkscope_core/pkscope_core.dart'
    show EventInstance, ScannerTemplateDao;
import 'package:shared_preferences/shared_preferences.dart';

class MockDatabaseService extends Mock implements DatabaseService {}

class MockSyncCoordinator extends Mock implements GoogleDriveSyncCoordinator {}

class MockScannerTemplateDao extends Mock implements ScannerTemplateDao {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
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
    registerFallbackValue(DexFolder(id: 'folder_fallback', title: 'Fallback'));
    registerFallbackValue(
      ShinyHunt(
        id: 'hunt_fallback',
        title: 'Fallback Hunt',
        pokemonId: 25,
        pokemonName: 'Pikachu',
        game: 'sv',
        generation: 9,
        method: 'random',
        baseOdds: 4096,
        createdAt: DateTime.fromMillisecondsSinceEpoch(1),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(1),
      ),
    );
    registerFallbackValue(AppLifecycleState.resumed);
    registerFallbackValue(
      const EventInstance(
        id: 'inst_fallback',
        dexId: 'dex_fallback',
        eventId: 'evt_fallback',
        updatedAt: 1,
      ),
    );
  });

  group('DexProvider Issue #107 Tests (TDD)', () {
    late MockDatabaseService mockDb;
    late MockSyncCoordinator mockSyncCoordinator;
    late MockScannerTemplateDao mockScannerTemplateDao;
    late DexProvider provider;

    UserDex makeDex({
      String id = 'dex_1',
      List<String>? caughtIds,
      List<String>? shinyIds,
      List<String>? ignoredIds,
      List<String>? alphaIds,
      Map<String, List<String>>? caughtRibbons,
      Map<String, List<String>>? caughtTeraTypes,
      Map<String, List<String>>? caughtLanguages,
      String viewMode = 'list',
    }) {
      return UserDex(
        id: id,
        title: 'Test Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: caughtIds ?? [],
        shinyIds: shinyIds ?? [],
        ignoredIds: ignoredIds ?? [],
        alphaIds: alphaIds ?? [],
        caughtRibbons: caughtRibbons ?? {},
        caughtTeraTypes: caughtTeraTypes ?? {},
        caughtLanguages: caughtLanguages ?? {},
        viewMode: viewMode,
      );
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      mockDb = MockDatabaseService();
      mockSyncCoordinator = MockSyncCoordinator();
      mockScannerTemplateDao = MockScannerTemplateDao();

      when(() => mockDb.scannerTemplateDao).thenReturn(mockScannerTemplateDao);
      when(() => mockDb.getAllPokemon()).thenAnswer((_) async => []);
      when(() => mockDb.getAllDexOrders()).thenAnswer((_) async => {});
      when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
      when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
      when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => []);
      when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
      when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': []});
      when(() => mockDb.saveUserDex(any())).thenAnswer((_) async {});
      when(() => mockDb.saveFolder(any())).thenAnswer((_) async {});
      when(() => mockDb.saveStructure(any())).thenAnswer((_) async {});
      when(() => mockDb.saveShinyHunt(any())).thenAnswer((_) async {});
      when(() => mockDb.saveEventInstance(any())).thenAnswer((_) async {});
      when(() => mockScannerTemplateDao.mergeImportedTemplates(any()))
          .thenAnswer((_) async => 1);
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
        ),
      ).thenAnswer((_) async {});
      when(() => mockSyncCoordinator.triggerAutoUpload()).thenReturn(null);
      when(() => mockSyncCoordinator.dispose()).thenReturn(null);
      when(() => mockSyncCoordinator.handleAppLifecycleState(any()))
          .thenReturn(null);

      provider = DexProvider(
        databaseService: mockDb,
        syncCoordinator: mockSyncCoordinator,
      );
      await Future.delayed(const Duration(milliseconds: 50));
      clearInteractions(mockDb);
      clearInteractions(mockSyncCoordinator);
    });

    tearDown(() {
      provider.dispose();
    });

    test('toggleRibbon uses injected db and triggers auto-upload', () async {
      final dex = makeDex();
      provider.addUserDexForTesting(dex);

      await provider.toggleRibbon('dex_1', '25', 'ribbon_champion');

      expect(dex.caughtRibbons['25'], equals(['ribbon_champion']));
      verify(
        () => mockDb.savePokemonStatus(
          'dex_1',
          '25',
          ribbons: ['ribbon_champion'],
        ),
      ).called(1);
      verify(() => mockSyncCoordinator.triggerAutoUpload()).called(1);
    });

    test('toggleTeraType uses injected db and triggers auto-upload', () async {
      final dex = makeDex();
      provider.addUserDexForTesting(dex);

      await provider.toggleTeraType('dex_1', '25', 'electric');

      expect(dex.caughtTeraTypes['25'], equals(['electric']));
      verify(
        () => mockDb.savePokemonStatus(
          'dex_1',
          '25',
          teraTypes: ['electric'],
        ),
      ).called(1);
      verify(() => mockSyncCoordinator.triggerAutoUpload()).called(1);
    });

    test('toggleAlpha uses injected db and triggers auto-upload', () async {
      final dex = makeDex();
      provider.addUserDexForTesting(dex);

      await provider.toggleAlpha('dex_1', '25', targetState: true);

      expect(dex.alphaIds, contains('25'));
      verify(
        () => mockDb.savePokemonStatus(
          'dex_1',
          '25',
          isAlpha: true,
        ),
      ).called(greaterThanOrEqualTo(1));
      verify(() => mockSyncCoordinator.triggerAutoUpload()).called(1);
    });

    test('updatePokemonLanguages uses injected db and triggers auto-upload', () async {
      final dex = makeDex();
      provider.addUserDexForTesting(dex);

      await provider.updatePokemonLanguages('dex_1', '25', ['DE', 'EN']);

      expect(dex.caughtLanguages['25'], equals(['DE', 'EN']));
      verify(
        () => mockDb.savePokemonStatus(
          'dex_1',
          '25',
          languages: ['DE', 'EN'],
        ),
      ).called(1);
      verify(() => mockSyncCoordinator.triggerAutoUpload()).called(1);
    });

    test('toggleSpecialDexEntry updates dex caughtIds, persists via injected db, and triggers auto-upload', () async {
      final dex = makeDex(id: 'moves_dex');
      provider.addUserDexForTesting(dex);

      await provider.toggleSpecialDexEntry('moves_dex', 'move_1');
      expect(dex.caughtIds, contains('move_1'));
      verify(
        () => mockDb.savePokemonStatus('moves_dex', 'move_1', isCaught: true),
      ).called(1);
      verify(() => mockSyncCoordinator.triggerAutoUpload()).called(1);

      clearInteractions(mockDb);
      clearInteractions(mockSyncCoordinator);

      await provider.toggleSpecialDexEntry('moves_dex', 'move_1');
      expect(dex.caughtIds, isNot(contains('move_1')));
      verify(
        () => mockDb.savePokemonStatus('moves_dex', 'move_1', isCaught: false),
      ).called(1);
      verify(() => mockSyncCoordinator.triggerAutoUpload()).called(1);
    });

    test('updateDexViewMode persists viewMode via injected db and triggers auto-upload', () async {
      final dex = makeDex(id: 'abilities_dex', viewMode: 'list');
      provider.addUserDexForTesting(dex);

      await provider.updateDexViewMode('abilities_dex', 'grid');

      expect(dex.viewMode, equals('grid'));
      verify(() => mockDb.saveUserDex(dex)).called(1);
      verify(() => mockSyncCoordinator.triggerAutoUpload()).called(1);
    });

    test('_mergeOldFormat preserves alphaIds, caughtRibbons, caughtTeraTypes, caughtLanguages, shiny_hunts, and scanner_templates', () async {
      Future<void> Function(Map<String, dynamic>)? capturedLegacyMerge;
      when(
        () => mockSyncCoordinator.mergeCloudData(
          any(),
          isLocalEmpty: any(named: 'isLocalEmpty'),
          onMergeLegacyFormat: any(named: 'onMergeLegacyFormat'),
        ),
      ).thenAnswer((invocation) async {
        capturedLegacyMerge = invocation.namedArguments[#onMergeLegacyFormat]
            as Future<void> Function(Map<String, dynamic>)?;
        final data =
            invocation.positionalArguments.first as Map<String, dynamic>;
        await capturedLegacyMerge!(data);
      });

      final legacyPayload = <String, dynamic>{
        'dexes': [
          {
            'id': 'legacy_dex_1',
            'title': 'Legacy Kanto',
            'region': 'kanto',
            'includeGenders': false,
            'includeRegional': false,
            'includeMega': false,
            'includeGMax': false,
            'includeOther': false,
            'isShinyDex': false,
            'caughtIds': ['25'],
            'shinyIds': ['25'],
            'ignoredIds': ['10'],
            'alphaIds': ['25'],
            'caughtRibbons': {
              '25': ['champ_ribbon'],
            },
            'caughtTeraTypes': {
              '25': ['electric'],
            },
            'caughtLanguages': {
              '25': ['DE', 'JP'],
            },
          },
        ],
        'folders': [
          {'id': 'folder_legacy', 'title': 'Legacy Folder'},
        ],
        'structure': {
          'root': ['folder_legacy', 'legacy_dex_1'],
        },
        'shiny_hunts': [
          {
            'id': 'hunt_live',
            'title': 'Live Hunt',
            'pokemon_id': 25,
            'pokemon_name': 'Pikachu',
            'game': 'sv',
            'generation': 9.0,
            'method': 'random',
            'base_odds': 4096.0,
            'created_at': 100,
            'updated_at': 200,
            'deleted_at': 0,
          },
          {
            'id': 'hunt_deleted',
            'title': 'Deleted Hunt',
            'pokemon_id': 1,
            'pokemon_name': 'Bulbasaur',
            'game': 'sv',
            'generation': 9.0,
            'method': 'random',
            'base_odds': 4096.0,
            'created_at': 100,
            'updated_at': 200,
            'deleted_at': 999,
          },
        ],
        'scanner_templates': [
          {
            'id': 'tpl_live',
            'name': 'Live Template',
            'deleted_at': 0,
          },
          {
            'id': 'tpl_deleted',
            'name': 'Deleted Template',
            'deleted_at': 555,
          },
        ],
      };

      await provider.mergeCloudData(legacyPayload);

      expect(capturedLegacyMerge, isNotNull);
      expect(provider.userDexes, hasLength(1));
      final mergedDex = provider.userDexes.first;
      expect(mergedDex.alphaIds, contains('25'));
      expect(mergedDex.caughtRibbons['25'], contains('champ_ribbon'));
      expect(mergedDex.caughtTeraTypes['25'], contains('electric'));
      expect(mergedDex.caughtLanguages['25'], containsAll(['DE', 'JP']));

      verify(
        () => mockDb.savePokemonStatus('legacy_dex_1', '25', isAlpha: true),
      ).called(1);
      verify(
        () => mockDb.savePokemonStatus(
          'legacy_dex_1',
          '25',
          ribbons: ['champ_ribbon'],
        ),
      ).called(1);
      verify(
        () => mockDb.savePokemonStatus(
          'legacy_dex_1',
          '25',
          teraTypes: ['electric'],
        ),
      ).called(1);
      verify(
        () => mockDb.savePokemonStatus(
          'legacy_dex_1',
          '25',
          languages: ['DE', 'JP'],
        ),
      ).called(1);

      final capturedHunt = verify(
        () => mockDb.saveShinyHunt(captureAny()),
      ).captured.single as ShinyHunt;
      expect(capturedHunt.id, equals('hunt_live'));

      final capturedTemplates = verify(
        () => mockScannerTemplateDao.mergeImportedTemplates(captureAny()),
      ).captured.single as List<Map<String, dynamic>>;
      expect(capturedTemplates, hasLength(1));
      expect(capturedTemplates.first['id'], equals('tpl_live'));
    });

    test('default syncCoordinator wires isLocalEmptyResolver and legacyFormatMerger for empty local DB', () async {
      final defaultProvider = DexProvider(databaseService: mockDb);
      addTearDown(defaultProvider.dispose);

      // Wait for initialization against empty mockDb
      await defaultProvider.initialized;

      final coordinator = defaultProvider.syncCoordinator;
      expect(coordinator.isLocalEmptyResolver, isNotNull);
      expect(coordinator.legacyFormatMerger, isNotNull);
      expect(coordinator.isLocalEmptyResolver!(), isTrue);

      final legacyPayload = <String, dynamic>{
        'dexes': [
          {
            'id': 'legacy_startup_1',
            'title': 'Startup Legacy Kanto',
            'region': 'kanto',
            'includeGenders': false,
            'includeRegional': false,
            'includeMega': false,
            'includeGMax': false,
            'includeOther': false,
            'isShinyDex': false,
            'caughtIds': ['1'],
          },
        ],
        'folders': [],
        'structure': {'root': ['legacy_startup_1']},
      };

      await coordinator.legacyFormatMerger!(legacyPayload);

      expect(defaultProvider.userDexes, hasLength(1));
      expect(defaultProvider.userDexes.first.id, equals('legacy_startup_1'));
      expect(coordinator.isLocalEmptyResolver!(), isFalse);
      verify(() => mockDb.savePokemonStatus('legacy_startup_1', '1', isCaught: true)).called(1);
    });
  });
}
