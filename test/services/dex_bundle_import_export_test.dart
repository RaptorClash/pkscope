import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/services/dex_storage_service.dart';

class _MockPathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  final Directory tempDir;
  _MockPathProviderPlatform(this.tempDir);

  @override
  Future<String?> getDownloadsPath() async => tempDir.path;

  @override
  Future<String?> getApplicationDocumentsPath() async => tempDir.path;

  @override
  Future<String?> getTemporaryPath() async => tempDir.path;
}

class _MockDexProvider extends Mock implements DexProvider {}

UserDex _makeDex(
  String id,
  String title, {
  String region = 'kanto',
  bool isShinyDex = false,
  List<String> caughtIds = const [],
  List<String> shinyIds = const [],
  List<String> alphaIds = const [],
}) {
  return UserDex(
    id: id,
    title: title,
    region: region,
    includeGenders: false,
    includeRegional: false,
    includeMega: false,
    includeGMax: false,
    includeOther: false,
    isShinyDex: isShinyDex,
    caughtIds: caughtIds,
    shinyIds: shinyIds,
    alphaIds: alphaIds,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late _MockDexProvider mockDexProvider;

  final dexRoot = _makeDex('dex_root', 'Kanto Living Dex', caughtIds: ['1', '4']);
  final dexInFolder = _makeDex('dex_in_f1', 'Johto Dex', region: 'johto', caughtIds: ['152']);
  final dexInSubFolder = _makeDex('dex_in_sub', 'Hoenn Shiny', region: 'hoenn', isShinyDex: true, caughtIds: ['252'], shinyIds: ['252']);
  final dexUnrelated = _makeDex('dex_other', 'Sinnoh Dex', region: 'sinnoh');

  final folder1 = DexFolder(id: 'folder_1', title: 'Gen 2-3');
  final subFolder = DexFolder(id: 'folder_sub', title: 'Shiny Projects');
  final unrelatedFolder = DexFolder(id: 'folder_unrelated', title: 'Unrelated Folder');

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('pokevault_bundle_test_');
    PathProviderPlatform.instance = _MockPathProviderPlatform(tempDir);

    mockDexProvider = _MockDexProvider();
    when(() => mockDexProvider.userDexes).thenReturn(
      UnmodifiableListView([dexRoot, dexInFolder, dexInSubFolder, dexUnrelated]),
    );
    when(() => mockDexProvider.folders).thenReturn(
      UnmodifiableListView([folder1, subFolder, unrelatedFolder]),
    );
    when(() => mockDexProvider.structure).thenReturn({
      'root': ['dex_root', 'folder_1', 'folder_unrelated'],
      'folder_1': ['dex_in_f1', 'folder_sub'],
      'folder_sub': ['dex_in_sub'],
      'folder_unrelated': ['dex_other'],
    });
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('DexStorageService Selective Bundle Export', () {
    test('buildDexBundleFromSelection for a single Dex exports ONLY that Dex and no folders', () {
      final bundle = DexStorageService.buildDexBundleFromSelection(
        mockDexProvider,
        {'dex_root'},
      );

      expect(bundle.dexes.map((d) => d.id), equals(['dex_root']));
      expect(bundle.folders, isEmpty);
      expect(bundle.structure, equals({'root': ['dex_root']}));
    });

    test('buildDexBundleFromSelection for a folder exports nested subfolders and dexes without unrelated items', () {
      final bundle = DexStorageService.buildDexBundleFromSelection(
        mockDexProvider,
        {'folder_1'},
      );

      expect(bundle.dexes.map((d) => d.id).toSet(), equals({'dex_in_f1', 'dex_in_sub'}));
      expect(bundle.folders.map((f) => f.id).toSet(), equals({'folder_1', 'folder_sub'}));
      expect(bundle.structure['root'], equals(['folder_1']));
      expect(bundle.structure['folder_1'], equals(['dex_in_f1', 'folder_sub']));
      expect(bundle.structure['folder_sub'], equals(['dex_in_sub']));
      expect(bundle.structure.containsKey('folder_unrelated'), isFalse);
    });

    test('buildDexBundleFromSelection avoids duplicate dexes when both folder and child dex are selected', () {
      final bundle = DexStorageService.buildDexBundleFromSelection(
        mockDexProvider,
        {'folder_1', 'dex_in_f1', 'dex_root'},
      );

      expect(bundle.dexes.length, equals(3));
      expect(bundle.structure['root'], equals(['folder_1', 'dex_root']));
    });

    test('buildDexBundleFromSelection handles empty folder and unknown IDs gracefully', () {
      when(() => mockDexProvider.structure).thenReturn({
        'root': ['folder_1'],
        'folder_1': [],
      });

      final emptyBundle = DexStorageService.buildDexBundleFromSelection(
        mockDexProvider,
        {'folder_1'},
      );
      expect(emptyBundle.dexes, isEmpty);
      expect(emptyBundle.folders.map((f) => f.id), equals(['folder_1']));

      final missingBundle = DexStorageService.buildDexBundleFromSelection(
        mockDexProvider,
        {'does_not_exist'},
      );
      expect(missingBundle.dexes, isEmpty);
      expect(missingBundle.folders, isEmpty);
    });

    test('buildDexBundlePayload sets export_type dex_bundle and omits shiny_hunts', () {
      final bundle = DexStorageService.buildDexBundleFromSelection(
        mockDexProvider,
        {'dex_root'},
      );
      final payload = DexStorageService.buildDexBundlePayload(bundle);

      expect(payload['export_type'], equals('dex_bundle'));
      expect(payload['format_version'], equals(2));
      expect(payload.containsKey('shiny_hunts'), isFalse);
      expect((payload['dexes'] as List).length, equals(1));
    });

    test('exportDexBundle writes clean filename without shiny_hunts', () async {
      final bundle = DexStorageService.buildDexBundleFromSelection(
        mockDexProvider,
        {'dex_root'},
      );

      final ok = await DexStorageService.exportDexBundle(
        bundle,
        fileNamePrefix: 'pkscope_dex_kanto_living_dex',
      );

      expect(ok, isTrue);
      final files = tempDir.listSync().whereType<File>().toList();
      expect(files.length, equals(1));
      expect(files.first.path, contains('pkscope_dex_kanto_living_dex_'));
      expect(files.first.path, isNot(contains('pkscope_backup_')));

      final parsed = jsonDecode(files.first.readAsStringSync()) as Map<String, dynamic>;
      expect(parsed['export_type'], equals('dex_bundle'));
      expect(parsed.containsKey('shiny_hunts'), isFalse);
    });
  });

  group('DexStorageService Import Payload Parser', () {
    test('parseImportPayload parses dex_bundle JSON', () {
      final bundle = DexStorageService.buildDexBundleFromSelection(
        mockDexProvider,
        {'folder_1'},
      );
      final payload = DexStorageService.buildDexBundlePayload(bundle);

      final parsed = DexStorageService.parseImportPayload(payload, fileName: 'bundle.json');
      expect(parsed, isNotNull);
      expect(parsed!.dexes.length, equals(2));
      expect(parsed.folders.length, equals(2));
      expect(parsed.exportType, equals('dex_bundle'));
      expect(parsed.hasShinyHunts, isFalse);
      expect(parsed.folderTitleForDex('dex_in_sub'), equals('Shiny Projects'));
    });

    test('parseImportPayload parses legacy full backup JSON and marks hasShinyHunts', () {
      final legacy = {
        'dexes': [dexRoot.toJson()],
        'folders': [folder1.toJson()],
        'structure': {'root': ['dex_root']},
        'shiny_hunts': [
          {'id': 'h1', 'title': 'Mewtwo'}
        ],
      };

      final parsed = DexStorageService.parseImportPayload(legacy, fileName: 'backup.json');
      expect(parsed, isNotNull);
      expect(parsed!.dexes.length, equals(1));
      expect(parsed.dexes.first.id, equals('dex_root'));
      expect(parsed.hasShinyHunts, isTrue);
    });

    test('parseImportPayload parses single raw UserDex JSON object', () {
      final rawDex = dexRoot.toJson();

      final parsed = DexStorageService.parseImportPayload(rawDex, fileName: 'single.json');
      expect(parsed, isNotNull);
      expect(parsed!.dexes.length, equals(1));
      expect(parsed.dexes.first.title, equals('Kanto Living Dex'));
      expect(parsed.structure['root'], equals(['dex_root']));
    });

    test('parseImportPayload parses Cloud-Sync v2 JSON and skips deleted rows', () {
      final cloudV2 = {
        'format_version': 2,
        'folders': [
          {'id': 'folder_c1', 'title': 'Cloud Folder', 'deleted_at': 0},
          {'id': 'folder_del', 'title': 'Deleted Folder', 'deleted_at': 12345},
        ],
        'user_dexes': [
          {
            'id': 'dex_c1',
            'title': 'Cloud Kanto',
            'region': 'kanto',
            'include_genders': 1,
            'include_regional': 0,
            'include_mega': 0,
            'include_gmax': 0,
            'include_other': 0,
            'is_shiny_dex': 1,
            'mega_sort': 'grouped',
            'deleted_at': 0,
          },
          {
            'id': 'dex_deleted',
            'title': 'Deleted Dex',
            'region': 'johto',
            'deleted_at': 99999,
          },
        ],
        'folder_structure': [
          {'parent_id': 'root', 'child_id': 'folder_c1', 'order_index': 0, 'deleted_at': 0},
          {'parent_id': 'folder_c1', 'child_id': 'dex_c1', 'order_index': 0, 'deleted_at': 0},
        ],
        'user_pokemon': [
          {
            'dex_id': 'dex_c1',
            'unique_id': '25_normal',
            'is_caught': 1,
            'is_shiny': 1,
            'is_ignored': 0,
            'is_alpha': 1,
            'caught_ribbons': 'champion,effort',
            'caught_tera_types': 'electric',
            'caught_languages': 'de,en',
          },
        ],
      };

      final parsed = DexStorageService.parseImportPayload(cloudV2, fileName: 'cloud.json');
      expect(parsed, isNotNull);
      expect(parsed!.dexes.length, equals(1));
      expect(parsed.folders.length, equals(1));
      final dex = parsed.dexes.first;
      expect(dex.title, equals('Cloud Kanto'));
      expect(dex.isShinyDex, isTrue);
      expect(dex.megaSort, equals('grouped'));
      expect(dex.caughtIds, equals(['25_normal']));
      expect(dex.shinyIds, equals(['25_normal']));
      expect(dex.alphaIds, equals(['25_normal']));
      expect(dex.caughtRibbons['25_normal'], equals(['champion', 'effort']));
      expect(dex.caughtTeraTypes['25_normal'], equals(['electric']));
      expect(dex.caughtLanguages['25_normal'], equals(['de', 'en']));
      expect(parsed.structure['folder_c1'], equals(['dex_c1']));
    });

    test('parseImportPayload returns null on invalid or empty payloads', () {
      expect(DexStorageService.parseImportPayload({}), isNull);
      expect(DexStorageService.parseImportPayload({'dexes': []}), isNull);
      expect(DexStorageService.parseImportPayload({'dexes': 'not-a-list'}), isNull);
      expect(DexStorageService.parseImportPayload({'user_dexes': []}), isNull);
    });

    test('parseImportPayload handles malformed field types without throwing', () {
      expect(
        DexStorageService.parseImportPayload({
          'dexes': [
            {'id': 'bad', 'title': 'Broken', 'region': 'kanto', 'caughtIds': 123},
          ],
        }),
        isNull,
      );

      final partial = DexStorageService.parseImportPayload({
        'dexes': [
          {'id': 'bad', 'title': 'Broken', 'region': 'kanto', 'caughtIds': 123},
          dexRoot.toJson(),
        ],
      });
      expect(partial, isNotNull);
      expect(partial!.dexes.map((d) => d.id), equals(['dex_root']));

      final recoveredV2 = DexStorageService.parseImportPayload({
        'user_dexes': [
          {
            'id': 'bad_v2',
            'title': 'Recovered',
            'region': 'kanto',
            'custom_boxes': '{invalid-json',
            'deleted_at': 0,
          },
        ],
      });
      expect(recoveredV2, isNotNull);
      expect(recoveredV2!.dexes.single.id, equals('bad_v2'));
      expect(recoveredV2.dexes.single.customBoxes, isEmpty);

      expect(
        DexStorageService.parseImportPayload({
          'title': 'Broken',
          'region': 'kanto',
          'caughtIds': 123,
        }),
        isNull,
      );
    });
  });
}
