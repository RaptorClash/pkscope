import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/import/catch_list_import_service.dart';
import 'package:pkscope/services/import/catch_list_models.dart';
import 'package:pkscope/services/shiny_lock_service.dart';
import 'package:pkscope/services/sync/google_drive_sync_coordinator.dart';
import 'package:pkscope_core/pkscope_core.dart' show PokemonStatusBatchItem;

class MockDatabaseService extends Mock implements DatabaseService {}

class MockSyncCoordinator extends Mock implements GoogleDriveSyncCoordinator {}

DexDisplayEntry _makeEntry({
  required int id,
  required String nameDe,
  required String nameEn,
  String? nameFr,
  String uniqueId = '',
  String formName = 'normal',
  String formType = 'normal',
}) {
  final form = PokemonForm(
    name: formName,
    formType: formType,
    minGen: 1,
    imageId: id,
    types: const ['normal'],
    exclusiveRegions: const [],
  );
  return DexDisplayEntry(
    pokemon: Pokemon(
      id: id,
      nameDe: nameDe,
      nameEn: nameEn,
      names: {
        'de': nameDe,
        'en': nameEn,
        'fr': ?nameFr,
      },
      hasGenderDifferences: false,
      genderRate: 4,
      captureRate: 45,
      evolutionChainId: 1,
      eggGroups: const [],
      weight: 10.0,
      speed: 50,
      forms: [form],
    ),
    uniqueId: uniqueId.isEmpty ? '$id' : uniqueId,
    displaySuffix: formName == 'normal' ? '' : formName,
    imageUrl: '',
    form: form,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(<PokemonStatusBatchItem>[]);
  });

  group('CatchListImportService', () {
    late List<DexDisplayEntry> dexEntries;
    late MockDatabaseService mockDb;
    late MockSyncCoordinator mockSync;
    late DexProvider provider;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      ShinyLockService.allowOverride = false;
      dexEntries = [
        _makeEntry(id: 4, nameDe: 'Glumanda', nameEn: 'Charmander', nameFr: 'Salamèche'),
        _makeEntry(id: 25, nameDe: 'Pikachu', nameEn: 'Pikachu'),
        _makeEntry(id: 37, nameDe: 'Vulpix', nameEn: 'Vulpix'),
        _makeEntry(
          id: 37,
          nameDe: 'Vulpix',
          nameEn: 'Vulpix',
          uniqueId: '37_alola',
          formName: 'alola',
          formType: 'regional',
        ),
        _makeEntry(
          id: 658,
          nameDe: 'Quajutsu',
          nameEn: 'Greninja',
          uniqueId: '658_ash',
          formName: 'ash',
          formType: 'other',
        ),
      ];

      mockDb = MockDatabaseService();
      mockSync = MockSyncCoordinator();
      when(() => mockDb.getAllPokemon()).thenAnswer((_) async => []);
      when(() => mockDb.getAllDexOrders()).thenAnswer((_) async => {});
      when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
      when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
      when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => []);
      when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
      when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': []});
      when(() => mockDb.getAllEventInstances()).thenAnswer((_) async => []);
      when(() => mockSync.triggerAutoUpload()).thenReturn(null);
      when(() => mockSync.dispose()).thenReturn(null);
      when(() => mockDb.saveMultiplePokemonStatuses(any(), any())).thenAnswer((_) async {});

      provider = DexProvider(databaseService: mockDb, syncCoordinator: mockSync);
      await provider.initialized;
    });

    tearDown(() {
      ShinyLockService.allowOverride = false;
      provider.dispose();
    });

    test('matches multilingual names, forms, reports shiny-locked and unmatched lines', () {
      final shinyDex = UserDex(
        id: 'd1',
        title: 'Shiny',
        region: 'national',
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: true,
        isShinyDex: true,
        caughtIds: ['25'],
        shinyIds: ['25'],
      );

      const input = '''
Salamèche
Pikachu
Vulpix-Alola
658_ash
MissingNo
''';
      final preview = CatchListImportService.buildPreview(
        input,
        shinyDex,
        dexEntries,
        CatchListImportMode.merge,
      );

      expect(preview.newlyMatched.map((e) => e.uniqueId), containsAll(['4', '37_alola']));
      expect(preview.alreadyCaught.map((e) => e.uniqueId), ['25']);
      expect(preview.skippedShinyLocked.map((e) => e.uniqueId), ['658_ash']);
      expect(preview.unmatchedLines, contains('MissingNo'));
      expect(preview.toUncheckInOverwrite, isEmpty);
    });

    test('overwrite mode identifies existing entries to uncheck and applyImport supports undo', () async {
      final dex = UserDex(
        id: 'd2',
        title: 'Living',
        region: 'national',
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: ['25', '37'],
      );
      provider.addUserDexForTesting(dex);

      final preview = CatchListImportService.buildPreview(
        '4\n25',
        dex,
        dexEntries,
        CatchListImportMode.overwrite,
      );

      expect(preview.newlyMatched.map((e) => e.uniqueId), ['4']);
      expect(preview.alreadyCaught.map((e) => e.uniqueId), ['25']);
      expect(preview.toUncheckInOverwrite.map((e) => e.uniqueId), ['37']);

      final result = await CatchListImportService.applyImport(
        provider,
        dex,
        preview,
        CatchListImportMode.overwrite,
      );

      expect(dex.caughtIds.toSet(), {'4', '25'});
      expect(result.changedCount, greaterThanOrEqualTo(2));

      await provider.restoreBatchSnapshot('d2', result.snapshot);
      expect(dex.caughtIds.toSet(), {'25', '37'});
    });

    test('applyImport writes CSV shiny+alpha + overwrite uncheck in one transaction without double-counting', () async {
      final dex = UserDex(
        id: 'd3',
        title: 'Living',
        region: 'national',
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: true,
        isShinyDex: false,
        caughtIds: ['25'],
      );
      provider.addUserDexForTesting(dex);

      int notifyCount = 0;
      provider.addListener(() => notifyCount++);

      const csv = '''
id,name,caught,shiny,alpha
4,Charmander,true,true,true
''';
      final preview = CatchListImportService.buildPreview(
        csv,
        dex,
        dexEntries,
        CatchListImportMode.overwrite,
      );

      final result = await CatchListImportService.applyImport(
        provider,
        dex,
        preview,
        CatchListImportMode.overwrite,
      );

      verify(() => mockDb.saveMultiplePokemonStatuses(any(), any())).called(1);
      expect(notifyCount, 1);
      expect(result.changedCount, 2);
      expect(dex.caughtIds.toSet(), {'4'});
      expect(dex.shinyIds.toSet(), {'4'});
      expect(dex.alphaIds.toSet(), {'4'});
    });

    test('does not mark shiny-locked entry as caught or alpha in non-shiny Dex', () async {
      final dex = UserDex(
        id: 'd4',
        title: 'Living',
        region: 'national',
        includeGenders: false,
        includeRegional: true,
        includeMega: false,
        includeGMax: false,
        includeOther: true,
        isShinyDex: false,
      );
      provider.addUserDexForTesting(dex);

      const csv = '''
id,caught,shiny,alpha
658_ash,true,true,true
''';
      final preview = CatchListImportService.buildPreview(
        csv,
        dex,
        dexEntries,
        CatchListImportMode.merge,
      );

      expect(preview.skippedShinyLocked.map((e) => e.uniqueId), ['658_ash']);
      expect(preview.newlyMatched, isEmpty);

      final result = await CatchListImportService.applyImport(
        provider,
        dex,
        preview,
        CatchListImportMode.merge,
      );

      expect(dex.caughtIds, isEmpty);
      expect(dex.shinyIds, isEmpty);
      expect(dex.alphaIds, isEmpty);
      expect(result.changedCount, 0);
      expect(result.skippedShinyLockedCount, 1);
    });
  });
}
