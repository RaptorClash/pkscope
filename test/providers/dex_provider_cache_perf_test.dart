import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/services/database_service.dart';

class _MockDatabaseService extends Mock implements DatabaseService {}

Pokemon _buildPokemon(int id, String name) => Pokemon(
      id: id,
      nameDe: name,
      nameEn: name,
      hasGenderDifferences: false,
      genderRate: -1,
      captureRate: 45,
      evolutionChainId: -1,
      eggGroups: const [],
      weight: 6.0,
      speed: 90,
      forms: const [],
    );

UserDex _buildDex(String id, String title) => UserDex(
      id: id,
      title: title,
      region: 'kanto',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(_buildDex('dummy', 'dummy'));
    registerFallbackValue(<String, List<String>>{});
  });

  group('DexProvider Cache Invalidation & COUNT(*) (Issue #143)', () {
    late _MockDatabaseService mockDb;
    late DexProvider provider;
    late UserDex dexA;
    late UserDex dexB;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      mockDb = _MockDatabaseService();
      dexA = _buildDex('dex-a', 'Dex A');
      dexB = _buildDex('dex-b', 'Dex B');

      when(() => mockDb.getAllPokemon()).thenAnswer(
        (_) async => [_buildPokemon(1, 'Bulbasaur'), _buildPokemon(25, 'Pikachu')],
      );
      when(() => mockDb.getAllDexOrders()).thenAnswer(
        (_) async => {'kanto': [1, 25], 'national_overall': [1, 25]},
      );
      when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
      when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
      when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => [dexA, dexB]);
      when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
      when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': ['dex-a', 'dex-b']});
      when(() => mockDb.getSpecialObtainables()).thenAnswer((_) async => []);
      when(() => mockDb.getAllEventDistributions()).thenAnswer((_) async => []);
      when(() => mockDb.getAllEventInstances()).thenAnswer((_) async => []);
      when(() => mockDb.getMovesCount()).thenAnswer((_) async => 919);
      when(() => mockDb.getAbilitiesCount()).thenAnswer((_) async => 307);
      when(() => mockDb.savePokemonStatus(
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
          )).thenAnswer((_) async {});
      when(() => mockDb.saveMultiplePokemonStatuses(any(), any()))
          .thenAnswer((_) async {});

      provider = DexProvider(databaseService: mockDb);
      await provider.initialized;
    });

    tearDown(() {
      provider.dispose();
    });

    test('_init and reloadFromDatabase use getMovesCount and getAbilitiesCount instead of loading full tables', () async {
      expect(provider.totalMovesCount, equals(919));
      expect(provider.totalAbilitiesCount, equals(307));
      verify(() => mockDb.getMovesCount()).called(1);
      verify(() => mockDb.getAbilitiesCount()).called(1);
      verifyNever(() => mockDb.getAllMoves());
      verifyNever(() => mockDb.getAllAbilities());

      await provider.reloadFromDatabase();
      verify(() => mockDb.getMovesCount()).called(1);
      verify(() => mockDb.getAbilitiesCount()).called(1);
      verifyNever(() => mockDb.getAllMoves());
      verifyNever(() => mockDb.getAllAbilities());
    });

    test('toggling Dex A invalidates only Dex A caches and preserves Dex B & pokemonByIdCache', () {
      // Warm caches for both dexes and pokemon map
      final progressABefore = provider.getDexProgress(dexA);
      final progressBBefore = provider.getDexProgress(dexB);
      final indexABefore = provider.getStatusIndex(dexA);
      final indexBBefore = provider.getStatusIndex(dexB);
      final mapBefore = provider.pokemonByIdCacheForTesting;
      expect(mapBefore, isNotNull);

      provider.togglePokemon('dex-a', '25_normal', propagateSync: false);

      final progressAAfter = provider.getDexProgress(dexA);
      final progressBAfter = provider.getDexProgress(dexB);
      final indexAAfter = provider.getStatusIndex(dexA);
      final indexBAfter = provider.getStatusIndex(dexB);

      // Dex A must be invalidated and updated
      expect(identical(progressABefore, progressAAfter), isFalse);
      expect(identical(indexABefore, indexAAfter), isFalse);
      expect(progressAAfter.caughtCount, equals(1));

      // Untouched Dex B and static pokemonByIdCache must stay intact
      expect(identical(progressBBefore, progressBAfter), isTrue);
      expect(identical(indexBBefore, indexBAfter), isTrue);
      expect(identical(mapBefore, provider.pokemonByIdCacheForTesting), isTrue);
    });

    test('direct notifyListeners clears dex progress/status caches but keeps pokemonByIdCache', () {
      provider.getPokemonListForDex(dexA);
      final mapBefore = provider.pokemonByIdCacheForTesting;
      final indexABefore = provider.getStatusIndex(dexA);
      final indexBBefore = provider.getStatusIndex(dexB);

      provider.notifyListeners();

      expect(identical(indexABefore, provider.getStatusIndex(dexA)), isFalse);
      expect(identical(indexBBefore, provider.getStatusIndex(dexB)), isFalse);
      expect(identical(mapBefore, provider.pokemonByIdCacheForTesting), isTrue);
    });

    test('assigning allPokemon invalidates pokemonByIdCache immediately', () {
      provider.getPokemonListForDex(dexA);
      expect(provider.pokemonByIdCacheForTesting, isNotNull);

      provider.allPokemon = [
        _buildPokemon(1, 'Bulbasaur'),
        _buildPokemon(4, 'Charmander'),
      ];

      expect(provider.pokemonByIdCacheForTesting, isNull);
    });
  });
}
