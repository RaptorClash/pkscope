import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';
import 'package:pkscope_core/pkscope_core.dart' show PokemonStatusBatchItem;
import 'package:shared_preferences/shared_preferences.dart';

class MockDatabaseService extends Mock implements DatabaseService {}

Pokemon makePoke(int id, String nameDe, String nameEn, {bool hasGenderDiff = false}) {
  return Pokemon(
    id: id,
    nameDe: nameDe,
    nameEn: nameEn,
    names: {'de': nameDe, 'en': nameEn},
    hasGenderDifferences: hasGenderDiff,
    genderRate: hasGenderDiff ? 4 : -1,
    captureRate: 45,
    evolutionChainId: id,
    eggGroups: const ['field'],
    weight: 60,
    speed: 90,
    forms: [
      PokemonForm(
        name: 'normal',
        formType: 'normal',
        minGen: 1,
        imageId: id,
        types: const ['normal'],
        exclusiveRegions: const [],
      ),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(
      UserDex(
        id: 'dummy',
        title: 'dummy',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      ),
    );
    registerFallbackValue(<String, List<String>>{});
  });

  group('DexProvider cross-dex search & auto-sync', () {
    late MockDatabaseService mockDb;
    late DexProvider provider;

    final pikachu = makePoke(25, 'Pikachu', 'Pikachu', hasGenderDiff: true);
    final treecko = makePoke(252, 'Geckarbor', 'Treecko');
    final bulbasaur = makePoke(1, 'Bisasam', 'Bulbasaur');

    setUpAll(() {
      registerFallbackValue(<PokemonStatusBatchItem>[]);
    });

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      mockDb = MockDatabaseService();
      when(() => mockDb.getAllPokemon()).thenAnswer((_) async => [bulbasaur, pikachu, treecko]);
      when(() => mockDb.getAllDexOrders()).thenAnswer((_) async => {
            'national_overall': [1, 25, 252],
            'hoenn': [25, 252],
            'kanto': [1, 25],
          });
      when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
      when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);
      when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => []);
      when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
      when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': []});
      when(() => mockDb.saveUserDex(any())).thenAnswer((_) async {});
      when(() => mockDb.saveStructure(any())).thenAnswer((_) async {});
      when(() => mockDb.saveMultiplePokemonStatuses(any(), any()))
          .thenAnswer((_) async {});
      when(
        () => mockDb.savePokemonStatus(
          any(),
          any(),
          isCaught: any(named: 'isCaught'),
          isShiny: any(named: 'isShiny'),
          isIgnored: any(named: 'isIgnored'),
          isAlpha: any(named: 'isAlpha'),
        ),
      ).thenAnswer((_) async {});

      provider = DexProvider(databaseService: mockDb);
      await provider.initialized;
    });

    tearDown(() => provider.dispose());

    test('togglePokemon propagates transitively across linked dexes without loops', () {
      provider.userDexes = [
        UserDex(
          id: 'hoenn',
          title: 'Hoenn',
          region: 'hoenn',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          syncLinks: const [DexSyncLink(targetDexId: 'nat')],
        ),
        UserDex(
          id: 'nat',
          title: 'National',
          region: 'national_overall',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          syncLinks: const [
            DexSyncLink(targetDexId: 'hoenn'), // bidirectional back-edge
            DexSyncLink(targetDexId: 'kanto'),
          ],
        ),
        UserDex(
          id: 'kanto',
          title: 'Kanto',
          region: 'kanto',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        ),
      ];

      provider.togglePokemon('hoenn', '25_normal', targetState: true);

      final nat = provider.userDexes.firstWhere((d) => d.id == 'nat');
      final kanto = provider.userDexes.firstWhere((d) => d.id == 'kanto');
      expect(DexLogicHelper.isPokemonCaught(nat, '25_normal'), isTrue);
      expect(DexLogicHelper.isPokemonCaught(kanto, '25_normal'), isTrue);
      expect(provider.lastSyncedDexIds, containsAll(['nat', 'kanto']));

      // Unmarking propagates too
      provider.togglePokemon('hoenn', '25_normal', targetState: false);
      expect(DexLogicHelper.isPokemonCaught(nat, '25_normal'), isFalse);
      expect(DexLogicHelper.isPokemonCaught(kanto, '25_normal'), isFalse);
    });

    test('propagateSync: false prevents cross-dex propagation', () {
      provider.userDexes = [
        UserDex(
          id: 'hoenn',
          title: 'Hoenn',
          region: 'hoenn',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          syncLinks: const [DexSyncLink(targetDexId: 'nat')],
        ),
        UserDex(
          id: 'nat',
          title: 'National',
          region: 'national_overall',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        ),
      ];

      provider.togglePokemon('hoenn', '25_normal', targetState: true, propagateSync: false);
      final nat = provider.userDexes.firstWhere((d) => d.id == 'nat');
      expect(DexLogicHelper.isPokemonCaught(nat, '25_normal'), isFalse);
      expect(provider.lastSyncedDexIds, isEmpty);
    });

    test('Shiny-Dex safety: normal catch does not mark linked Shiny-Dex, shiny catch does', () {
      provider.userDexes = [
        UserDex(
          id: 'hoenn',
          title: 'Hoenn',
          region: 'hoenn',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          syncLinks: const [DexSyncLink(targetDexId: 'shiny')],
        ),
        UserDex(
          id: 'shiny',
          title: 'Shiny Nat',
          region: 'national_overall',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: true,
        ),
      ];

      provider.togglePokemon('hoenn', '25_normal', targetState: true);
      final shinyDex = provider.userDexes.firstWhere((d) => d.id == 'shiny');
      expect(DexLogicHelper.isPokemonCaught(shinyDex, '25_normal'), isFalse);
      expect(DexLogicHelper.isPokemonShiny(shinyDex, '25_normal'), isFalse);

      provider.toggleShiny('hoenn', '25_normal', targetState: true);
      expect(DexLogicHelper.isPokemonCaught(shinyDex, '25_normal'), isTrue);
      expect(DexLogicHelper.isPokemonShiny(shinyDex, '25_normal'), isTrue);
    });

    test('toggleAlpha and markPokemonCaughtAndShiny propagate to linked dexes', () async {
      provider.userDexes = [
        UserDex(
          id: 'hoenn',
          title: 'Hoenn',
          region: 'hoenn',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          syncLinks: const [DexSyncLink(targetDexId: 'nat')],
        ),
        UserDex(
          id: 'nat',
          title: 'National',
          region: 'national_overall',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        ),
      ];

      await provider.toggleAlpha('hoenn', '25_normal', targetState: true);
      final nat = provider.userDexes.firstWhere((d) => d.id == 'nat');
      expect(DexLogicHelper.isPokemonAlpha(nat, '25_normal'), isTrue);

      await provider.markPokemonCaughtAndShiny('hoenn', '252_normal');
      expect(DexLogicHelper.isPokemonCaught(nat, '252_normal'), isTrue);
      expect(DexLogicHelper.isPokemonShiny(nat, '252_normal'), isTrue);
    });

    test('updateDexSyncLinks mirrors and removes bidirectional links', () async {
      provider.userDexes = [
        UserDex(
          id: 'hoenn',
          title: 'Hoenn',
          region: 'hoenn',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        ),
        UserDex(
          id: 'nat',
          title: 'National',
          region: 'national_overall',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        ),
      ];

      await provider.updateDexSyncLinks(
        'hoenn',
        const [DexSyncLink(targetDexId: 'nat')],
        bidirectionalTargetIds: const {'nat'},
      );
      expect(provider.userDexes.firstWhere((d) => d.id == 'hoenn').syncLinks.any((l) => l.targetDexId == 'nat'), isTrue);
      expect(provider.userDexes.firstWhere((d) => d.id == 'nat').syncLinks.any((l) => l.targetDexId == 'hoenn'), isTrue);

      // Switch to one-way removes mirrored back-link
      await provider.updateDexSyncLinks(
        'hoenn',
        const [DexSyncLink(targetDexId: 'nat')],
        bidirectionalTargetIds: const {},
      );
      expect(provider.userDexes.firstWhere((d) => d.id == 'hoenn').syncLinks.any((l) => l.targetDexId == 'nat'), isTrue);
      expect(provider.userDexes.firstWhere((d) => d.id == 'nat').syncLinks.any((l) => l.targetDexId == 'hoenn'), isFalse);
    });

    test('backfillSyncLinks transfers existing catches and returns synced count', () async {
      provider.userDexes = [
        UserDex(
          id: 'hoenn',
          title: 'Hoenn',
          region: 'hoenn',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          caughtIds: ['25_normal', '252_normal'],
          shinyIds: ['252_normal'],
          syncLinks: const [DexSyncLink(targetDexId: 'nat')],
        ),
        UserDex(
          id: 'nat',
          title: 'National',
          region: 'national_overall',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        ),
      ];

      final count = await provider.backfillSyncLinks('hoenn');
      expect(count, 2);
      final nat = provider.userDexes.firstWhere((d) => d.id == 'nat');
      expect(DexLogicHelper.isPokemonCaught(nat, '25_normal'), isTrue);
      expect(DexLogicHelper.isPokemonCaught(nat, '252_normal'), isTrue);
      expect(DexLogicHelper.isPokemonShiny(nat, '252_normal'), isTrue);
    });

    test('searchPokemonAcrossDexes handles empty, numeric, DE/EN names, 0 dexes, and limit', () {
      expect(provider.searchPokemonAcrossDexes('pikachu'), isEmpty); // 0 dexes

      provider.userDexes = [
        UserDex(
          id: 'hoenn',
          title: 'Hoenn',
          region: 'hoenn',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          caughtIds: ['25_normal'],
        ),
        UserDex(
          id: 'kanto',
          title: 'Kanto',
          region: 'kanto',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        ),
      ];

      expect(provider.searchPokemonAcrossDexes('   '), isEmpty);

      final byId = provider.searchPokemonAcrossDexes('#25');
      expect(byId.length, 1);
      expect(byId.first.pokemon.id, 25);
      expect(byId.first.memberships.length, 2);
      expect(byId.first.memberships.firstWhere((m) => m.dex.id == 'hoenn').isCaught, isTrue);

      final byDe = provider.searchPokemonAcrossDexes('Geckarbor');
      expect(byDe.length, 1);
      expect(byDe.first.pokemon.id, 252);
      expect(byDe.first.memberships.map((m) => m.dex.id).toList(), ['hoenn']);

      final byEn = provider.searchPokemonAcrossDexes('Treecko');
      expect(byEn.length, 1);
      expect(byEn.first.pokemon.id, 252);

      final limited = provider.searchPokemonAcrossDexes('a', limit: 1);
      expect(limited.length, 1);
    });

    test('deleteDex prunes dangling in-memory syncLinks and updateDex keeps them removed', () async {
      when(() => mockDb.deleteUserDex(any())).thenAnswer((_) async {});

      provider.userDexes = [
        UserDex(
          id: 'hoenn',
          title: 'Hoenn',
          region: 'hoenn',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          syncLinks: const [
            DexSyncLink(targetDexId: 'kanto'),
            DexSyncLink(targetDexId: 'nat'),
          ],
        ),
        UserDex(
          id: 'kanto',
          title: 'Kanto',
          region: 'kanto',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
          syncLinks: const [
            DexSyncLink(targetDexId: 'hoenn'),
          ],
        ),
        UserDex(
          id: 'nat',
          title: 'National',
          region: 'national_overall',
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        ),
      ];

      await provider.deleteDex('kanto');

      final hoennAfterDelete = provider.userDexes.firstWhere((d) => d.id == 'hoenn');
      expect(
        hoennAfterDelete.syncLinks.map((l) => l.targetDexId).toList(),
        ['nat'],
      );

      await provider.updateDex(
        'hoenn',
        'Hoenn Renamed',
        false,
        false,
        false,
        false,
        false,
        false,
      );

      final hoennAfterUpdate = provider.userDexes.firstWhere((d) => d.id == 'hoenn');
      expect(
        hoennAfterUpdate.syncLinks.map((l) => l.targetDexId).toList(),
        ['nat'],
      );
      final savedDexes = verify(() => mockDb.saveUserDex(captureAny()))
          .captured
          .cast<UserDex>();
      expect(savedDexes, isNotEmpty);
      expect(
        savedDexes.last.syncLinks.map((l) => l.targetDexId).toList(),
        ['nat'],
      );
    });
  });
}
