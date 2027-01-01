import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';

class _MockPathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  final Directory tempDir;
  _MockPathProviderPlatform(this.tempDir);

  @override
  Future<String?> getApplicationDocumentsPath() async => tempDir.path;
}

UserDex _buildDex({
  String id = 'dex-form-test',
  List<String>? caughtIds,
  List<String>? shinyIds,
  List<String>? alphaIds,
  List<CustomBoxState>? customBoxes,
  bool includeGenders = false,
}) {
  return UserDex(
    id: id,
    title: 'Form Independence Test Dex',
    region: 'national_overall',
    includeGenders: includeGenders,
    includeRegional: true,
    includeMega: true,
    includeGMax: true,
    includeOther: true,
    isShinyDex: false,
    caughtIds: caughtIds ?? [],
    shinyIds: shinyIds ?? [],
    alphaIds: alphaIds ?? [],
    customBoxes: customBoxes ?? [],
  );
}

Pokemon _buildDeerling() {
  return Pokemon(
    id: 585,
    nameDe: 'Sesokitz',
    nameEn: 'Deerling',
    hasGenderDifferences: false,
    genderRate: 4,
    captureRate: 190,
    evolutionChainId: 298,
    eggGroups: ['Ground'],
    weight: 19.5,
    speed: 75,
    forms: [
      PokemonForm(
        name: 'spring',
        formType: 'other',
        minGen: 5,
        imageId: 585,
        types: ['Normal', 'Grass'],
        exclusiveRegions: [],
      ),
      PokemonForm(
        name: 'summer',
        formType: 'other',
        minGen: 5,
        imageId: 585,
        types: ['Normal', 'Grass'],
        exclusiveRegions: [],
      ),
      PokemonForm(
        name: 'autumn',
        formType: 'other',
        minGen: 5,
        imageId: 585,
        types: ['Normal', 'Grass'],
        exclusiveRegions: [],
      ),
      PokemonForm(
        name: 'winter',
        formType: 'other',
        minGen: 5,
        imageId: 585,
        types: ['Normal', 'Grass'],
        exclusiveRegions: [],
      ),
    ],
  );
}

Pokemon _buildRattata() {
  return Pokemon(
    id: 19,
    nameDe: 'Rattfratz',
    nameEn: 'Rattata',
    hasGenderDifferences: true,
    genderRate: 4,
    captureRate: 255,
    evolutionChainId: 7,
    eggGroups: ['Ground'],
    weight: 3.5,
    speed: 72,
    forms: [
      PokemonForm(
        name: 'normal',
        formType: 'normal',
        minGen: 1,
        imageId: 19,
        types: ['Normal'],
        exclusiveRegions: [],
      ),
      PokemonForm(
        name: 'alola',
        formType: 'regional',
        minGen: 7,
        imageId: 10091,
        types: ['Dark', 'Normal'],
        exclusiveRegions: ['alola'],
      ),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = Directory.systemTemp.createTempSync('pokevault_form_indep_tdd_');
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

  group('DexLogicHelper.isSecondaryForm allowlist', () {
    test('returns false ONLY for bare species IDs and canonical base forms', () {
      expect(DexLogicHelper.isSecondaryForm('1'), isFalse);
      expect(DexLogicHelper.isSecondaryForm('585'), isFalse);
      expect(DexLogicHelper.isSecondaryForm('1_normal'), isFalse);
      expect(DexLogicHelper.isSecondaryForm('19_normal'), isFalse);
      expect(DexLogicHelper.isSecondaryForm('176_normal'), isFalse);
      expect(DexLogicHelper.isSecondaryForm('1_normal__inst1'), isFalse);
      expect(DexLogicHelper.isSecondaryForm('487_altered'), isFalse);
      expect(DexLogicHelper.isSecondaryForm('487_altered__slot_gira'), isFalse);
    });

    test('returns true for seasonal, cosmetic, gender, regional, mega, gmax, special, and glitch forms', () {
      const secondaryIds = [
        // Seasonal (Issue #17)
        '585_spring',
        '585_summer',
        '585_autumn',
        '585_winter',
        '586_spring',
        '586_winter',
        // Cosmetic / Other forms
        '201_a',
        '201_b',
        '666_meadow',
        '666_polar',
        '669_red',
        '669_yellow',
        '412_plant',
        '412_sandy',
        '422_west',
        '422_east',
        '479_heat',
        '386_attack',
        '869_vanilla-cream-strawberry-sweet',
        // Explicit gender forms
        '592_male',
        '592_female',
        '876_male',
        '876_female',
        // Implicit gender variants
        '25_m',
        '25_f',
        // Regional / Mega / GMax / Alternate / Special / Glitch
        '19_alola',
        '6_mega-x',
        '6_gmax',
        '487_origin',
        '176_special_75_xd_hoenn_normal',
        '252_vc_glitch',
      ];

      for (final id in secondaryIds) {
        expect(
          DexLogicHelper.isSecondaryForm(id),
          isTrue,
          reason: '$id must be treated as an independent secondary form',
        );
      }
    });
  });

  group('DexLogicHelper form independence (Caught, Shiny, Alpha)', () {
    test('marking 585_spring does NOT mark summer, autumn, or winter (Caught/Shiny/Alpha)', () {
      final dex = _buildDex(
        caughtIds: ['585_spring'],
        shinyIds: ['585_spring'],
        alphaIds: ['585_spring'],
      );

      expect(DexLogicHelper.isPokemonCaught(dex, '585_spring'), isTrue);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_summer'), isFalse);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_autumn'), isFalse);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_winter'), isFalse);

      expect(DexLogicHelper.isPokemonShiny(dex, '585_spring'), isTrue);
      expect(DexLogicHelper.isPokemonShiny(dex, '585_summer'), isFalse);
      expect(DexLogicHelper.isPokemonShiny(dex, '585_autumn'), isFalse);
      expect(DexLogicHelper.isPokemonShiny(dex, '585_winter'), isFalse);

      expect(DexLogicHelper.isPokemonAlpha(dex, '585_spring'), isTrue);
      expect(DexLogicHelper.isPokemonAlpha(dex, '585_summer'), isFalse);
      expect(DexLogicHelper.isPokemonAlpha(dex, '585_autumn'), isFalse);
      expect(DexLogicHelper.isPokemonAlpha(dex, '585_winter'), isFalse);
    });

    test('pre-fix save with [585_spring, 585] only counts 585_spring as caught', () {
      final dex = _buildDex(
        caughtIds: ['585_spring', '585'],
        shinyIds: ['585_spring', '585'],
        alphaIds: ['585_spring', '585'],
      );

      expect(DexLogicHelper.isPokemonCaught(dex, '585_spring'), isTrue);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_summer'), isFalse);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_autumn'), isFalse);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_winter'), isFalse);

      expect(DexLogicHelper.isPokemonShiny(dex, '585_summer'), isFalse);
      expect(DexLogicHelper.isPokemonAlpha(dex, '585_summer'), isFalse);
    });

    test('strict bare legacy ID [585] does NOT mark specific forms, but species check 585 is true', () {
      final dex = _buildDex(caughtIds: ['585']);

      expect(DexLogicHelper.isPokemonCaught(dex, '585_spring'), isFalse);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_summer'), isFalse);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_autumn'), isFalse);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_winter'), isFalse);
      expect(DexLogicHelper.isPokemonCaught(dex, '585'), isTrue);
    });

    test('Issue #135: bare species ID 585 does not false-positive when only secondary form 585_summer is caught', () {
      final dex = _buildDex(caughtIds: ['585_summer']);

      expect(DexLogicHelper.isPokemonCaught(dex, '585'), isFalse);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_summer'), isTrue);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_spring'), isFalse);
    });

    test('custom box composite instances for Deerling forms remain independent', () {
      final dex = _buildDex(
        caughtIds: ['585_spring__inst1'],
        customBoxes: [
          CustomBoxState(
            title: 'Box 1',
            pokemonIds: [
              '585_spring__inst1',
              '585_spring__inst2',
              '585_summer__inst1',
            ],
          ),
        ],
      );

      expect(DexLogicHelper.isPokemonCaught(dex, '585_spring__inst1'), isTrue);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_spring__inst2'), isFalse);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_summer__inst1'), isFalse);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_summer'), isFalse);
    });

    test('explicit male/female forms (e.g. Indeedee 876_male vs 876_female) are independent', () {
      final dex = _buildDex(caughtIds: ['876_male']);

      expect(DexLogicHelper.isPokemonCaught(dex, '876_male'), isTrue);
      expect(DexLogicHelper.isPokemonCaught(dex, '876_female'), isFalse);
    });
  });

  group('DexProvider integration & orphan cleanup (TDD)', () {
    test('togglePokemon, toggleShiny, toggleAlpha on Deerling forms do not couple via raw 585', () async {
      final deerling = _buildDeerling();
      final dex = _buildDex(id: 'dex-deerling-1');
      await DatabaseService.instance.saveUserDex(dex);

      final provider = DexProvider(databaseService: DatabaseService.instance);
      await provider.initialized;
      provider.userDexes = [dex];
      provider.allPokemon = [deerling];

      provider.togglePokemon(dex.id, '585_spring');
      expect(dex.caughtIds, contains('585_spring'));
      expect(dex.caughtIds, isNot(contains('585')));
      expect(DexLogicHelper.isPokemonCaught(dex, '585_spring'), isTrue);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_summer'), isFalse);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_autumn'), isFalse);
      expect(DexLogicHelper.isPokemonCaught(dex, '585_winter'), isFalse);

      provider.toggleShiny(dex.id, '585_autumn');
      expect(dex.shinyIds, contains('585_autumn'));
      expect(dex.shinyIds, isNot(contains('585')));
      expect(DexLogicHelper.isPokemonShiny(dex, '585_autumn'), isTrue);
      expect(DexLogicHelper.isPokemonShiny(dex, '585_spring'), isFalse);
      expect(DexLogicHelper.isPokemonShiny(dex, '585_winter'), isFalse);

      await provider.toggleAlpha(dex.id, '585_winter');
      expect(dex.alphaIds, contains('585_winter'));
      expect(dex.alphaIds, isNot(contains('585')));
      expect(DexLogicHelper.isPokemonAlpha(dex, '585_winter'), isTrue);
      expect(DexLogicHelper.isPokemonAlpha(dex, '585_spring'), isFalse);
      expect(DexLogicHelper.isPokemonAlpha(dex, '585_autumn'), isFalse);

      provider.dispose();
    });

    test('orphan cleanup: unmarking last Deerling form removes pre-fix orphaned raw 585', () async {
      final deerling = _buildDeerling();
      final dex = _buildDex(
        id: 'dex-deerling-orphan',
        caughtIds: ['585_spring', '585'],
        shinyIds: ['585_spring', '585'],
        alphaIds: ['585_spring', '585'],
      );
      await DatabaseService.instance.saveUserDex(dex);
      await DatabaseService.instance.savePokemonStatus(
        dex.id,
        '585_spring',
        isCaught: true,
        isShiny: true,
        isAlpha: true,
      );
      await DatabaseService.instance.savePokemonStatus(
        dex.id,
        '585',
        isCaught: true,
        isShiny: true,
        isAlpha: true,
      );

      final provider = DexProvider(databaseService: DatabaseService.instance);
      await provider.initialized;
      provider.userDexes = [dex];
      provider.allPokemon = [deerling];

      provider.togglePokemon(dex.id, '585_spring', targetState: false);

      expect(dex.caughtIds, isNot(contains('585_spring')));
      expect(dex.caughtIds, isNot(contains('585')));
      expect(dex.shinyIds, isNot(contains('585_spring')));
      expect(dex.shinyIds, isNot(contains('585')));
      expect(dex.alphaIds, isNot(contains('585_spring')));
      expect(dex.alphaIds, isNot(contains('585')));
      expect(DexLogicHelper.isPokemonCaught(dex, '585'), isFalse);

      final loaded = (await DatabaseService.instance.getAllUserDexes())
          .firstWhere((d) => d.id == dex.id);
      expect(loaded.caughtIds, isNot(contains('585')));
      expect(DexLogicHelper.isPokemonCaught(loaded, '585'), isFalse);

      provider.dispose();
    });

    test('orphan cleanup keeps species caught when another Deerling form remains', () async {
      final deerling = _buildDeerling();
      final dex = _buildDex(
        id: 'dex-deerling-partial',
        caughtIds: ['585_spring', '585_summer', '585'],
      );
      await DatabaseService.instance.saveUserDex(dex);

      final provider = DexProvider(databaseService: DatabaseService.instance);
      await provider.initialized;
      provider.userDexes = [dex];
      provider.allPokemon = [deerling];

      provider.togglePokemon(dex.id, '585_spring', targetState: false);

      expect(dex.caughtIds, isNot(contains('585_spring')));
      expect(dex.caughtIds, contains('585_summer'));
      expect(DexLogicHelper.isPokemonCaught(dex, '585_summer'), isTrue);
      expect(DexLogicHelper.isPokemonCaught(dex, '585'), isTrue);

      provider.dispose();
    });

    test('regression guard: unmarking 19_alola MUST NOT remove raw 19 when Rattata has normal form', () async {
      final rattata = _buildRattata();
      final dex = _buildDex(
        id: 'dex-rattata-guard',
        caughtIds: ['19', '19_alola'],
      );
      await DatabaseService.instance.saveUserDex(dex);
      await DatabaseService.instance.savePokemonStatus(dex.id, '19', isCaught: true);
      await DatabaseService.instance.savePokemonStatus(dex.id, '19_alola', isCaught: true);

      final provider = DexProvider(databaseService: DatabaseService.instance);
      await provider.initialized;
      provider.userDexes = [dex];
      provider.allPokemon = [rattata];

      provider.togglePokemon(dex.id, '19_alola', targetState: false);

      expect(dex.caughtIds, isNot(contains('19_alola')));
      expect(
        dex.caughtIds,
        contains('19'),
        reason: 'Raw species ID for Pokemon with a normal form must never be deleted when unmarking a secondary form',
      );
      expect(DexLogicHelper.isPokemonCaught(dex, '19_normal'), isTrue);

      provider.dispose();
    });

    test('adversarial: rapid sequential toggles across all 4 Deerling forms persist cleanly', () async {
      final deerling = _buildDeerling();
      final dex = _buildDex(id: 'dex-deerling-rapid');
      await DatabaseService.instance.saveUserDex(dex);

      final provider = DexProvider(databaseService: DatabaseService.instance);
      await provider.initialized;
      provider.userDexes = [dex];
      provider.allPokemon = [deerling];

      provider.togglePokemon(dex.id, '585_spring');
      provider.togglePokemon(dex.id, '585_summer');
      provider.togglePokemon(dex.id, '585_autumn');
      provider.togglePokemon(dex.id, '585_winter');

      // Allow initial fire-and-forget DB writes to complete before mutating the same rows again
      await Future.delayed(const Duration(milliseconds: 100));

      provider.togglePokemon(dex.id, '585_summer', targetState: false);
      provider.togglePokemon(dex.id, '585_winter', targetState: false);
      provider.toggleShiny(dex.id, '585_autumn');

      // Wait for unawaited db.savePokemonStatus calls to settle
      await Future.delayed(const Duration(milliseconds: 100));

      final loaded = (await DatabaseService.instance.getAllUserDexes())
          .firstWhere((d) => d.id == dex.id);

      expect(DexLogicHelper.isPokemonCaught(loaded, '585_spring'), isTrue);
      expect(DexLogicHelper.isPokemonCaught(loaded, '585_summer'), isFalse);
      expect(DexLogicHelper.isPokemonCaught(loaded, '585_autumn'), isTrue);
      expect(DexLogicHelper.isPokemonCaught(loaded, '585_winter'), isFalse);
      expect(DexLogicHelper.isPokemonShiny(loaded, '585_autumn'), isTrue);
      expect(DexLogicHelper.isPokemonShiny(loaded, '585_spring'), isFalse);

      provider.dispose();
    });
  });
}
