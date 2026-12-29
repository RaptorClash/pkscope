import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/dex_storage_service.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockDatabaseService extends Mock implements DatabaseService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    registerFallbackValue(UserDex.fallback('dummy'));
    registerFallbackValue(<String, List<String>>{});
    registerFallbackValue(DexFolder(id: 'dummy', title: 'dummy'));
    registerFallbackValue(const PokemonEntryMetadata.empty());
  });

  group('Collector metadata import, merge & pruning', () {
    test('legacy mergeCloudData persists entryMetadata for new and existing dexes', () async {
      SharedPreferences.setMockInitialValues({});
      final mockDb = MockDatabaseService();

      when(() => mockDb.getAllPokemon()).thenAnswer((_) async => []);
      when(() => mockDb.getAllDexOrders()).thenAnswer((_) async => {});
      when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
      when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
      when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
      when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': []});
      final savedDexes = <UserDex>[];
      when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => List.from(savedDexes));
      when(() => mockDb.saveUserDex(any())).thenAnswer((invocation) async {
        final dex = invocation.positionalArguments[0] as UserDex;
        savedDexes.removeWhere((d) => d.id == dex.id);
        savedDexes.add(dex.copyWith());
      });
      when(() => mockDb.saveFolder(any())).thenAnswer((_) async {});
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

      final provider = DexProvider(databaseService: mockDb);
      await Future.delayed(const Duration(milliseconds: 100));
      expect(provider.userDexes, isEmpty);

      final persistedMeta = <String, List<PokemonEntryMetadata>>{};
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
      ).thenAnswer((invocation) async {
        final dexId = invocation.positionalArguments[0] as String;
        final uid = invocation.positionalArguments[1] as String;
        final meta = invocation.namedArguments[#metadata] as PokemonEntryMetadata?;
        if (meta != null) {
          final key = '$dexId:$uid';
          persistedMeta.putIfAbsent(key, () => []).add(meta);
          final idx = savedDexes.indexWhere((d) => d.id == dexId);
          if (idx != -1) {
            savedDexes[idx].entryMetadata[uid] = meta;
          }
        }
      });

      final legacyPayload = <String, dynamic>{
        'dexes': [
          {
            'id': 'dex_legacy',
            'title': 'Legacy Dex',
            'region': 'kanto',
            'includeGenders': false,
            'includeRegional': false,
            'includeMega': false,
            'includeGMax': false,
            'includeOther': false,
            'isShinyDex': false,
            'caughtIds': ['25'],
            'entryMetadata': {
              '25': {
                'ball': 'moon_ball',
                'originGame': 'emerald',
              },
            },
          },
          {
            'id': 'dex_legacy',
            'title': 'Legacy Dex',
            'region': 'kanto',
            'includeGenders': false,
            'includeRegional': false,
            'includeMega': false,
            'includeGMax': false,
            'includeOther': false,
            'isShinyDex': false,
            'caughtIds': ['25'],
            'entryMetadata': {
              '25': {
                'caughtDate': '2026-08-14',
                'notes': 'Merged note',
              },
            },
          },
        ],
        'folders': [],
        'structure': {'root': ['dex_legacy']},
      };

      await provider.mergeCloudData(legacyPayload);

      final calls = persistedMeta['dex_legacy:25'];
      expect(calls, isNotNull);
      expect(calls!.length, equals(2));
      expect(calls.first.ball, equals('moon_ball'));
      expect(calls.first.originGame, equals('emerald'));
      expect(calls.last.ball, equals('moon_ball'));
      expect(calls.last.originGame, equals('emerald'));
      expect(calls.last.caughtDate, equals('2026-08-14'));
      expect(calls.last.notes, equals('Merged note'));

      final mergedDex = provider.userDexes.firstWhere((d) => d.id == 'dex_legacy');
      expect(mergedDex.entryMetadata['25']?.ball, equals('moon_ball'));
      expect(mergedDex.entryMetadata['25']?.originGame, equals('emerald'));
      expect(mergedDex.entryMetadata['25']?.caughtDate, equals('2026-08-14'));
      expect(mergedDex.entryMetadata['25']?.notes, equals('Merged note'));
    });

    test('DexStorageService.parseImportPayload loads collector metadata from Cloud Sync v2 JSON', () {
      final raw = <String, dynamic>{
        'format_version': 2,
        'user_dexes': [
          {
            'id': 'dex_v2',
            'title': 'V2 Dex',
            'region': 'national',
            'deleted_at': 0,
          },
        ],
        'user_pokemon': [
          {
            'dex_id': 'dex_v2',
            'unique_id': '25',
            'is_caught': 1,
            'caught_ball': 'luxury_ball',
            'caught_date': '2026-08-14',
            'origin_game': 'pokemon_home',
            'notes': '6IV Ribbon Master',
            'deleted_at': 0,
          },
          {
            'dex_id': 'dex_v2',
            'unique_id': '1',
            'is_caught': 1,
            'caught_ball': '',
            'caught_date': '   ',
            'origin_game': '',
            'notes': '',
            'deleted_at': 0,
          },
        ],
        'folders': [],
        'folder_structure': [],
      };

      final bundle = DexStorageService.parseImportPayload(raw);
      expect(bundle, isNotNull);
      final dex = bundle!.dexes.single;
      expect(dex.entryMetadata['25']?.ball, equals('luxury_ball'));
      expect(dex.entryMetadata['25']?.caughtDate, equals('2026-08-14'));
      expect(dex.entryMetadata['25']?.originGame, equals('pokemon_home'));
      expect(dex.entryMetadata['25']?.notes, equals('6IV Ribbon Master'));
      expect(dex.entryMetadata.containsKey('1'), isFalse);
    });

    test('DexLogicHelper.pruneOrphanedInstances removes orphaned instance metadata', () {
      final dex = UserDex.fallback('dex_prune');
      dex.entryMetadata['25'] = PokemonEntryMetadata(ball: 'poke_ball');
      dex.entryMetadata['25__1'] = PokemonEntryMetadata(ball: 'moon_ball');
      dex.entryMetadata['25__2'] = PokemonEntryMetadata(ball: 'luxury_ball');

      DexLogicHelper.pruneOrphanedInstances(dex, {'25', '25__1'});

      expect(dex.entryMetadata.containsKey('25'), isTrue);
      expect(dex.entryMetadata.containsKey('25__1'), isTrue);
      expect(dex.entryMetadata.containsKey('25__2'), isFalse);
    });
  });
}
