import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:pokevault/models/dex_import_export_models.dart';
import 'package:pokevault/models/shiny_hunt.dart';
import 'package:pokevault/models/user_dex.dart';
import 'package:pokevault/providers/dex_provider.dart';
import 'package:pokevault/services/database_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MockPathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  final Directory tempDir;
  _MockPathProviderPlatform(this.tempDir);

  @override
  Future<String?> getApplicationDocumentsPath() async => tempDir.path;

  @override
  Future<String?> getDownloadsPath() async => tempDir.path;

  @override
  Future<String?> getTemporaryPath() async => tempDir.path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = Directory.systemTemp.createTempSync('pokevault_selective_import_test_');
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
    await DatabaseService.instance.clearUserData();
  });

  Future<DexProvider> seedExistingWorkspace() async {
    final existingDex = UserDex(
      id: 'existing_dex_1',
      title: 'Kanto Living Dex',
      region: 'kanto',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
      caughtIds: ['1_normal'],
    );
    final existingFolder = DexFolder(id: 'folder_existing', title: 'Eigene Sammlung');

    await DatabaseService.instance.saveFolder(existingFolder);
    await DatabaseService.instance.saveUserDexWithPokemon(existingDex);
    await DatabaseService.instance.saveStructure({
      'root': ['existing_dex_1', 'folder_existing'],
      'folder_existing': [],
    });

    final hunt = ShinyHunt(
      id: 'existing_hunt_1',
      title: 'Existing Hunt',
      pokemonId: 25,
      pokemonName: 'Pikachu',
      game: 'Scarlet',
      generation: 9.0,
      method: 'Mass Outbreak',
      baseOdds: 4096.0,
      currentEncounters: 42,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    await DatabaseService.instance.saveShinyHunt(hunt);

    final provider = DexProvider(databaseService: DatabaseService.instance);
    await provider.initialized;
    addTearDown(provider.dispose);
    await provider.reloadFromDatabase();
    return provider;
  }

  group('DexProvider.importSelectedDexes (Non-Destructive Import)', () {
    test('adds imported Dexes without overwriting existing Dexes, folders, or Shiny Hunts', () async {
      final provider = await seedExistingWorkspace();

      final incomingSameIdAndTitle = UserDex(
        id: 'existing_dex_1', // Exact same ID as local Dex!
        title: 'Kanto Living Dex', // Exact same title as local Dex!
        region: 'kanto',
        includeGenders: true,
        includeRegional: false,
        includeMega: true,
        includeGMax: false,
        includeOther: false,
        isShinyDex: true,
        caughtIds: ['25_normal', '150_normal'],
        shinyIds: ['25_normal'],
        ignoredIds: ['151_normal'],
        alphaIds: ['25_normal'],
        megaSort: 'grouped',
        gmaxSort: 'end',
        regionalSort: 'dex',
        caughtRibbons: {
          '25_normal': ['champion'],
        },
        caughtTeraTypes: {
          '25_normal': ['electric'],
        },
        caughtLanguages: {
          '25_normal': ['jpn', 'de'],
        },
        customBoxes: [
          CustomBoxState(title: 'Imported Box', pokemonIds: ['25_normal']),
        ],
      );

      final bundle = ParsedDexImportBundle(
        dexes: [incomingSameIdAndTitle],
        folders: const [],
        structure: const {'root': ['existing_dex_1']},
        exportType: 'dex_bundle',
        hasShinyHunts: false,
      );

      final result = await provider.importSelectedDexes(
        bundle: bundle,
        selectedSourceDexIds: {'existing_dex_1'},
        targetFolderId: 'root',
        collisionSuffix: '(Importiert)',
      );

      expect(result.importedDexCount, equals(1));
      expect(provider.userDexes.length, equals(2));

      // Original Dex is completely untouched
      final original = provider.userDexes.firstWhere((d) => d.id == 'existing_dex_1');
      expect(original.title, equals('Kanto Living Dex'));
      expect(original.caughtIds, equals(['1_normal']));
      expect(original.isShinyDex, isFalse);

      // Imported Dex received a fresh UUID and deduplicated title
      final imported = provider.userDexes.firstWhere((d) => d.id != 'existing_dex_1');
      expect(imported.title, equals('Kanto Living Dex (Importiert)'));
      expect(imported.megaSort, equals('grouped'));
      expect(imported.gmaxSort, equals('end'));
      expect(imported.regionalSort, equals('dex'));
      expect(imported.alphaIds, equals(['25_normal']));
      expect(imported.caughtRibbons['25_normal'], equals(['champion']));
      expect(imported.caughtTeraTypes['25_normal'], equals(['electric']));
      expect(imported.caughtLanguages['25_normal'], equals(['jpn', 'de']));
      expect(imported.customBoxes.length, equals(1));

      // Existing Shiny Hunt still intact
      final hunts = await DatabaseService.instance.getAllShinyHunts();
      expect(hunts.length, equals(1));
      expect(hunts.first.id, equals('existing_hunt_1'));

      // Full SQLite roundtrip check
      await provider.reloadFromDatabase();
      expect(provider.userDexes.length, equals(2));
      final reloadedImported = provider.userDexes.firstWhere((d) => d.id == imported.id);
      expect(reloadedImported.caughtIds, containsAll(['25_normal', '150_normal']));
      expect(reloadedImported.shinyIds, equals(['25_normal']));
      expect(reloadedImported.ignoredIds, equals(['151_normal']));
      expect(reloadedImported.alphaIds, equals(['25_normal']));
      expect(reloadedImported.caughtRibbons['25_normal'], equals(['champion']));
      expect(reloadedImported.caughtTeraTypes['25_normal'], equals(['electric']));
      expect(reloadedImported.caughtLanguages['25_normal'], equals(['jpn', 'de']));
      expect(reloadedImported.megaSort, equals('grouped'));
    });

    test('preserves exported folder hierarchy for selected Dexes and prunes empty folders', () async {
      final provider = await seedExistingWorkspace();

      final d1 = UserDex(
        id: 'src_d1',
        title: 'Selected Johto',
        region: 'johto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      final d2 = UserDex(
        id: 'src_d2',
        title: 'Unselected Hoenn',
        region: 'hoenn',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );

      final fKeep = DexFolder(id: 'folder_keep', title: 'Keep Folder');
      final fPrune = DexFolder(id: 'folder_prune', title: 'Prune Folder');

      final bundle = ParsedDexImportBundle(
        dexes: [d1, d2],
        folders: [fKeep, fPrune],
        structure: {
          'root': ['folder_keep', 'folder_prune'],
          'folder_keep': ['src_d1'],
          'folder_prune': ['src_d2'],
        },
        exportType: 'dex_bundle',
        hasShinyHunts: false,
      );

      final result = await provider.importSelectedDexes(
        bundle: bundle,
        selectedSourceDexIds: {'src_d1'},
        targetFolderId: 'folder_existing',
      );

      expect(result.importedDexCount, equals(1));
      expect(result.importedFolderCount, equals(1));
      expect(provider.folders.any((f) => f.title == 'Keep Folder'), isTrue);
      expect(provider.folders.any((f) => f.title == 'Prune Folder'), isFalse);

      final keptFolder = provider.folders.firstWhere((f) => f.title == 'Keep Folder');
      expect(provider.structure['folder_existing'], contains(keptFolder.id));
      expect(provider.structure[keptFolder.id]?.length, equals(1));
    });

    test('wrapInNewFolder bundles all imported items inside a new wrapper folder', () async {
      final provider = await seedExistingWorkspace();

      final d1 = UserDex(
        id: 'src_a',
        title: 'Friend Dex A',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      final bundle = ParsedDexImportBundle(
        dexes: [d1],
        folders: const [],
        structure: const {'root': ['src_a']},
        exportType: 'dex_bundle',
        hasShinyHunts: false,
      );

      final result = await provider.importSelectedDexes(
        bundle: bundle,
        selectedSourceDexIds: {'src_a'},
        targetFolderId: 'root',
        wrapInNewFolder: true,
        wrapperFolderTitle: 'Freundes-Check',
      );

      expect(result.bundleFolderId, isNotNull);
      final bundleFolder = provider.folders.firstWhere((f) => f.id == result.bundleFolderId);
      expect(bundleFolder.title, equals('Freundes-Check'));
      expect(provider.structure['root'], contains(bundleFolder.id));
      expect(provider.structure[bundleFolder.id], equals(result.importedDexIds));
    });

    test('handles repeated title collisions with incremental suffixes', () async {
      final provider = await seedExistingWorkspace();

      final incoming = UserDex(
        id: 'src_dup',
        title: 'Kanto Living Dex',
        region: 'kanto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      final bundle = ParsedDexImportBundle(
        dexes: [incoming],
        folders: const [],
        structure: const {'root': ['src_dup']},
        exportType: 'dex_bundle',
        hasShinyHunts: false,
      );

      await provider.importSelectedDexes(
        bundle: bundle,
        selectedSourceDexIds: {'src_dup'},
        targetFolderId: 'root',
        collisionSuffix: '(Importiert)',
      );
      await provider.importSelectedDexes(
        bundle: bundle,
        selectedSourceDexIds: {'src_dup'},
        targetFolderId: 'root',
        collisionSuffix: '(Importiert)',
      );

      final titles = provider.userDexes.map((d) => d.title).toSet();
      expect(titles, containsAll([
        'Kanto Living Dex',
        'Kanto Living Dex (Importiert)',
        'Kanto Living Dex (Importiert) (2)',
      ]));
    });

    test('Adversarial: empty selection is a safe no-op and 500+ pokemon Dex imports atomically', () async {
      final provider = await seedExistingWorkspace();

      final emptyResult = await provider.importSelectedDexes(
        bundle: const ParsedDexImportBundle(
          dexes: [],
          folders: [],
          structure: {'root': []},
          exportType: 'dex_bundle',
          hasShinyHunts: false,
        ),
        selectedSourceDexIds: const {},
      );
      expect(emptyResult.importedDexCount, equals(0));
      expect(provider.userDexes.length, equals(1));

      final bigCaught = List<String>.generate(550, (i) => '${i + 1}_normal');
      final bigDex = UserDex(
        id: 'big_src',
        title: 'Huge National Dex',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: bigCaught,
        alphaIds: ['1_normal', '550_normal'],
      );
      final bigBundle = ParsedDexImportBundle(
        dexes: [bigDex],
        folders: const [],
        // Intentionally orphaned folder reference to test resilience
        structure: const {
          'root': ['missing_folder_id'],
        },
        exportType: 'dex_bundle',
        hasShinyHunts: false,
      );

      final bigResult = await provider.importSelectedDexes(
        bundle: bigBundle,
        selectedSourceDexIds: {'big_src'},
        targetFolderId: 'root',
      );
      expect(bigResult.importedDexCount, equals(1));

      await provider.reloadFromDatabase();
      final loadedBig = provider.userDexes.firstWhere((d) => d.title == 'Huge National Dex');
      expect(loadedBig.caughtIds.length, equals(550));
      expect(loadedBig.alphaIds, containsAll(['1_normal', '550_normal']));
    });

    test('wrapInNewFolder derives localized fallback folder name from collisionSuffix when title is blank', () async {
      final provider = await seedExistingWorkspace();

      final incoming = UserDex(
        id: 'src_en',
        title: 'Johto Dex',
        region: 'johto',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      final bundle = ParsedDexImportBundle(
        dexes: [incoming],
        folders: const [],
        structure: const {'root': ['src_en']},
        exportType: 'dex_bundle',
        hasShinyHunts: false,
      );

      final result = await provider.importSelectedDexes(
        bundle: bundle,
        selectedSourceDexIds: {'src_en'},
        targetFolderId: 'root',
        wrapInNewFolder: true,
        wrapperFolderTitle: '   ',
        collisionSuffix: '(Imported)',
      );

      expect(result.bundleFolderId, isNotNull);
      final bundleFolder = provider.folders.firstWhere((f) => f.id == result.bundleFolderId);
      expect(bundleFolder.title, startsWith('Imported ('));
    });

    test('restoreFromJsonData leaves local data untouched when payload is invalid or empty', () async {
      final provider = await seedExistingWorkspace();

      expect(await provider.restoreFromJsonData({}), isFalse);
      expect(await provider.restoreFromJsonData({'dexes': []}), isFalse);

      expect(provider.userDexes.map((d) => d.id), equals(['existing_dex_1']));
      expect(provider.folders.map((f) => f.id), equals(['folder_existing']));
      final hunts = await DatabaseService.instance.getAllShinyHunts();
      expect(hunts.map((h) => h.id), equals(['existing_hunt_1']));
    });

    test('restoreFromJsonData restores Cloud Sync v2 payload and skips soft-deleted shiny hunts', () async {
      final provider = await seedExistingWorkspace();

      final cloudPayload = {
        'format_version': 2,
        'folders': [
          {'id': 'folder_cloud_1', 'title': 'Cloud Ordner', 'deleted_at': 0},
        ],
        'user_dexes': [
          {
            'id': 'dex_cloud_1',
            'title': 'Sinnoh Cloud Dex',
            'region': 'sinnoh',
            'include_genders': 0,
            'include_regional': 0,
            'include_mega': 0,
            'include_gmax': 0,
            'include_other': 0,
            'is_shiny_dex': 1,
            'deleted_at': 0,
          },
        ],
        'folder_structure': [
          {'parent_id': 'root', 'child_id': 'folder_cloud_1', 'order_index': 0, 'deleted_at': 0},
          {'parent_id': 'folder_cloud_1', 'child_id': 'dex_cloud_1', 'order_index': 0, 'deleted_at': 0},
        ],
        'user_pokemon': [
          {
            'dex_id': 'dex_cloud_1',
            'unique_id': '393_normal',
            'is_caught': 1,
            'is_shiny': 1,
            'is_ignored': 0,
            'is_alpha': 1,
            'caught_ribbons': 'champion',
            'caught_tera_types': 'water',
            'caught_languages': 'de',
          },
        ],
        'shiny_hunts': [
          {
            'id': 'hunt_active',
            'title': 'Piplup Hunt',
            'pokemon_id': 393,
            'pokemon_name': 'Piplup',
            'game': 'Platinum',
            'generation': 4.0,
            'method': 'Soft Reset',
            'base_odds': 8192.0,
            'current_encounters': 123,
            'created_at': 1700000000000,
            'updated_at': 1700000000000,
            'deleted_at': 0,
          },
          {
            'id': 'hunt_deleted',
            'title': 'Deleted Hunt',
            'pokemon_id': 1,
            'pokemon_name': 'Bulbasaur',
            'game': 'Red',
            'generation': 1.0,
            'method': 'Random Encounter',
            'base_odds': 8192.0,
            'current_encounters': 5,
            'created_at': 1700000000000,
            'updated_at': 1700000000000,
            'deleted_at': 1700000001000,
          },
        ],
      };

      final restored = await provider.restoreFromJsonData(cloudPayload);
      expect(restored, isTrue);

      await provider.reloadFromDatabase();
      expect(provider.userDexes.map((d) => d.id), equals(['dex_cloud_1']));
      expect(provider.folders.map((f) => f.id), equals(['folder_cloud_1']));
      expect(provider.structure['folder_cloud_1'], equals(['dex_cloud_1']));

      final dex = provider.userDexes.first;
      expect(dex.caughtIds, equals(['393_normal']));
      expect(dex.shinyIds, equals(['393_normal']));
      expect(dex.alphaIds, equals(['393_normal']));
      expect(dex.caughtRibbons['393_normal'], equals(['champion']));
      expect(dex.caughtTeraTypes['393_normal'], equals(['water']));
      expect(dex.caughtLanguages['393_normal'], equals(['de']));

      final hunts = await DatabaseService.instance.getAllShinyHunts();
      expect(hunts.map((h) => h.id), equals(['hunt_active']));
    });
  });
}
