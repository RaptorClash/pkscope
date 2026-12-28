import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

ShinyHunt _makeHunt({
  String id = 'h1',
  int pokemonId = 255,
  String pokemonName = 'Torchic',
  double baseOdds = 8192.0,
  double generation = 3.0,
  String? huntingType = 'wild',
  String? targetGender,
  bool useCuteCharm = false,
  List<String> targetForms = const [],
  double? customFormProbability,
}) {
  final now = DateTime.utc(2026, 12, 28, 12, 0);
  return ShinyHunt(
    id: id,
    title: 'Test Hunt',
    pokemonId: pokemonId,
    pokemonName: pokemonName,
    game: 'Ruby / Sapphire',
    generation: generation,
    method: 'Wild',
    baseOdds: baseOdds,
    huntingType: huntingType,
    targetGender: targetGender,
    useCuteCharm: useCuteCharm,
    targetForms: targetForms,
    customFormProbability: customFormProbability,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('ShinyTargetOddsHelper - genderProbability', () {
    test('returns 1.0 when targetGender is null or empty or any', () {
      expect(ShinyTargetOddsHelper.genderProbability(1, null), 1.0);
      expect(ShinyTargetOddsHelper.genderProbability(1, ''), 1.0);
      expect(ShinyTargetOddsHelper.genderProbability(1, 'any'), 1.0);
      expect(ShinyTargetOddsHelper.genderProbability(4, null), 1.0);
    });

    test('returns 1.0 for genderless (-1), 100% male (0), and 100% female (8)', () {
      expect(ShinyTargetOddsHelper.genderProbability(-1, 'female'), 1.0);
      expect(ShinyTargetOddsHelper.genderProbability(-1, 'male'), 1.0);
      expect(ShinyTargetOddsHelper.genderProbability(0, 'male'), 1.0);
      expect(ShinyTargetOddsHelper.genderProbability(0, 'female'), 1.0);
      expect(ShinyTargetOddsHelper.genderProbability(8, 'female'), 1.0);
      expect(ShinyTargetOddsHelper.genderProbability(8, 'male'), 1.0);
    });

    test('computes exact ratios for genderRate 1..7', () {
      // Torchic (genderRate = 1): 87.5% male, 12.5% female
      expect(ShinyTargetOddsHelper.genderProbability(1, 'male'), closeTo(0.875, 1e-9));
      expect(ShinyTargetOddsHelper.genderProbability(1, 'female'), closeTo(0.125, 1e-9));
      // 50/50 (genderRate = 4)
      expect(ShinyTargetOddsHelper.genderProbability(4, 'male'), closeTo(0.5, 1e-9));
      expect(ShinyTargetOddsHelper.genderProbability(4, 'female'), closeTo(0.5, 1e-9));
      // 25% male / 75% female (genderRate = 6)
      expect(ShinyTargetOddsHelper.genderProbability(6, 'male'), closeTo(0.25, 1e-9));
      expect(ShinyTargetOddsHelper.genderProbability(6, 'female'), closeTo(0.75, 1e-9));
      // 12.5% male / 87.5% female (genderRate = 7)
      expect(ShinyTargetOddsHelper.genderProbability(7, 'male'), closeTo(0.125, 1e-9));
      expect(ShinyTargetOddsHelper.genderProbability(7, 'female'), closeTo(0.875, 1e-9));
    });

    test('Torchic female at 1/8192 gives exact combined odds 1/65536', () {
      final hunt = _makeHunt(pokemonId: 255, baseOdds: 8192.0, targetGender: 'female');
      expect(ShinyTargetOddsHelper.effectiveTargetOdds(hunt, genderRate: 1), closeTo(65536.0, 1e-6));
      expect(ShinyTargetOddsHelper.hasActiveTargetModifier(hunt, genderRate: 1), isTrue);

      final unmodified = _makeHunt(pokemonId: 255, baseOdds: 8192.0);
      expect(ShinyTargetOddsHelper.effectiveTargetOdds(unmodified, genderRate: 1), closeTo(8192.0, 1e-6));
      expect(ShinyTargetOddsHelper.hasActiveTargetModifier(unmodified, genderRate: 1), isFalse);
    });

    test('Cute Charm yields 2/3 only for Wild Gen 4-8 with genderRate 1..7 and targetGender set', () {
      expect(
        ShinyTargetOddsHelper.isCuteCharmApplicable(
          genderRate: 1,
          targetGender: 'female',
          generation: 4.0,
          huntingType: 'wild',
        ),
        isTrue,
      );
      expect(
        ShinyTargetOddsHelper.isCuteCharmApplicable(
          genderRate: 1,
          targetGender: 'female',
          generation: 8.0,
          huntingType: null,
        ),
        isTrue,
      );
      expect(
        ShinyTargetOddsHelper.genderProbability(
          1,
          'female',
          useCuteCharm: true,
          generation: 4.0,
          huntingType: 'wild',
        ),
        closeTo(2.0 / 3.0, 1e-9),
      );

      // Invalid contexts -> ignored
      for (final gen in [3.0, 8.5, 9.0, 9.5]) {
        expect(
          ShinyTargetOddsHelper.isCuteCharmApplicable(
            genderRate: 1,
            targetGender: 'female',
            generation: gen,
            huntingType: 'wild',
          ),
          isFalse,
          reason: 'gen $gen should not allow Cute Charm',
        );
        expect(
          ShinyTargetOddsHelper.genderProbability(
            1,
            'female',
            useCuteCharm: true,
            generation: gen,
            huntingType: 'wild',
          ),
          closeTo(0.125, 1e-9),
        );
      }

      for (final type in ['breeding', 'soft_reset', 'gift', 'fossil', 'raid']) {
        expect(
          ShinyTargetOddsHelper.isCuteCharmApplicable(
            genderRate: 1,
            targetGender: 'female',
            generation: 7.0,
            huntingType: type,
          ),
          isFalse,
          reason: 'huntingType $type should not allow Cute Charm',
        );
      }

      expect(
        ShinyTargetOddsHelper.isCuteCharmApplicable(
          genderRate: -1,
          targetGender: 'female',
          generation: 4.0,
          huntingType: 'wild',
        ),
        isFalse,
      );
      expect(
        ShinyTargetOddsHelper.isCuteCharmApplicable(
          genderRate: 1,
          targetGender: null,
          generation: 4.0,
          huntingType: 'wild',
        ),
        isFalse,
      );
    });
  });

  group('ShinyTargetOddsHelper - formProbability & catalog', () {
    test('Unown single, subset collection, and full 28 collection', () {
      expect(ShinyTargetOddsHelper.supportsCollectionHunt(201), isTrue);
      expect(ShinyTargetOddsHelper.formProbability(201, []), 1.0);
      expect(ShinyTargetOddsHelper.formProbability(201, ['a']), closeTo(1.0 / 28.0, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(201, ['a', 'b', 'c', 'd', 'e']), closeTo(5.0 / 28.0, 1e-9));
      final all28 = [
        ...'abcdefghijklmnopqrstuvwxyz'.split(''),
        'exclamation',
        'question',
      ];
      expect(ShinyTargetOddsHelper.formProbability(201, all28), closeTo(1.0, 1e-9));
      // Duplicates in targetForms must not double-count
      expect(ShinyTargetOddsHelper.formProbability(201, ['a', 'a', 'b']), closeTo(2.0 / 28.0, 1e-9));
    });

    test('Sinistea, Polteageist, Poltchageist, Sinistcha, Maushold, Dudunsparce rare forms', () {
      expect(ShinyTargetOddsHelper.formProbability(854, ['antique']), closeTo(0.01, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(854, ['phony']), closeTo(0.99, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(855, ['antique']), closeTo(0.01, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(855, ['phony']), closeTo(0.99, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(1012, ['artisan']), closeTo(0.01, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(1012, ['counterfeit']), closeTo(0.99, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(1013, ['masterpiece']), closeTo(0.01, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(1013, ['unremarkable']), closeTo(0.99, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(925, ['family-of-three']), closeTo(0.01, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(925, ['family-of-four']), closeTo(0.99, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(982, ['three-segment']), closeTo(0.01, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(982, ['two-segment']), closeTo(0.99, 1e-9));
    });

    test('Pumpkaboo/Gourgeist sizes sum correctly', () {
      expect(ShinyTargetOddsHelper.supportsCollectionHunt(710), isTrue);
      expect(ShinyTargetOddsHelper.supportsCollectionHunt(711), isTrue);
      expect(ShinyTargetOddsHelper.formProbability(710, ['average']), closeTo(0.50, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(710, ['small']), closeTo(0.30, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(710, ['large']), closeTo(0.15, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(710, ['super']), closeTo(0.05, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(710, ['large', 'super']), closeTo(0.20, 1e-9));
    });

    test('Minior handles meteor and core pairs without double counting (1/7 per color)', () {
      expect(ShinyTargetOddsHelper.supportsCollectionHunt(774), isTrue);
      expect(ShinyTargetOddsHelper.formProbability(774, ['red-meteor']), closeTo(1.0 / 7.0, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(774, ['red']), closeTo(1.0 / 7.0, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(774, ['red-meteor', 'red']), closeTo(1.0 / 7.0, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(774, ['red-meteor', 'blue']), closeTo(2.0 / 7.0, 1e-9));
    });

    test('Toxtricity, Flabebe line, Squawkabilly, Tatsugiri', () {
      expect(ShinyTargetOddsHelper.formProbability(849, ['amped']), closeTo(13.0 / 25.0, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(849, ['low-key']), closeTo(12.0 / 25.0, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(669, ['white']), closeTo(0.2, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(670, ['eternal']), 1.0);
      expect(ShinyTargetOddsHelper.formProbability(671, ['red', 'blue']), closeTo(0.4, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(931, ['white-plumage']), closeTo(0.25, 1e-9));
      expect(ShinyTargetOddsHelper.formProbability(978, ['stretchy']), closeTo(1.0 / 3.0, 1e-9));
    });

    test('switchable, seasonal, regional, mega, and gmax forms return 1.0', () {
      for (final id in [479, 585, 586, 351, 386, 493, 676, 741, 875, 964]) {
        expect(
          ShinyTargetOddsHelper.formCategory(id, formName: 'alt'),
          FormOddsCategory.switchableOrTemporary,
          reason: 'id $id should be switchableOrTemporary',
        );
        expect(ShinyTargetOddsHelper.formProbability(id, ['alt']), 1.0);
      }
      expect(
        ShinyTargetOddsHelper.formCategory(422, formName: 'west'),
        FormOddsCategory.regionalOrControlled,
      );
      expect(ShinyTargetOddsHelper.formProbability(422, ['west']), 1.0);
      expect(
        ShinyTargetOddsHelper.formCategory(550, formName: 'red-striped'),
        FormOddsCategory.regionalOrControlled,
      );
      expect(
        ShinyTargetOddsHelper.formCategory(
          6,
          form: PokemonForm(
            name: 'mega-x',
            formType: 'mega',
            minGen: 6,
            imageId: 10034,
            types: const ['fire', 'dragon'],
            exclusiveRegions: const [],
          ),
        ),
        FormOddsCategory.switchableOrTemporary,
      );
    });

    test('gender-coupled forms are never double-counted with gender', () {
      for (final id in [592, 593, 668, 678, 876, 902, 916]) {
        expect(
          ShinyTargetOddsHelper.formCategory(id, formName: 'female'),
          FormOddsCategory.genderCoupled,
        );
        expect(ShinyTargetOddsHelper.formProbability(id, ['female']), 1.0);
      }
      final pyroarHunt = _makeHunt(
        pokemonId: 668,
        baseOdds: 4096.0,
        targetGender: 'male',
        targetForms: const ['male'],
      );
      // Pyroar genderRate=7 -> 12.5% male; must NOT multiply twice
      expect(ShinyTargetOddsHelper.effectiveTargetOdds(pyroarHunt, genderRate: 7), closeTo(32768.0, 1e-6));
    });

    test('customFormProbability overrides default and guards invalid inputs', () {
      expect(
        ShinyTargetOddsHelper.formProbability(201, ['a'], customFormProbability: 0.25),
        closeTo(0.25, 1e-9),
      );
      expect(
        ShinyTargetOddsHelper.formProbability(585, ['autumn'], customFormProbability: 0.25),
        closeTo(0.25, 1e-9),
      );
      // Invalid overrides fall back to catalog default
      expect(
        ShinyTargetOddsHelper.formProbability(201, ['a'], customFormProbability: 0.0),
        closeTo(1.0 / 28.0, 1e-9),
      );
      expect(
        ShinyTargetOddsHelper.formProbability(201, ['a'], customFormProbability: -0.5),
        closeTo(1.0 / 28.0, 1e-9),
      );
      expect(
        ShinyTargetOddsHelper.formProbability(201, ['a'], customFormProbability: 1.5),
        closeTo(1.0 / 28.0, 1e-9),
      );
      expect(
        ShinyTargetOddsHelper.formProbability(201, ['a'], customFormProbability: double.nan),
        closeTo(1.0 / 28.0, 1e-9),
      );
      expect(
        ShinyTargetOddsHelper.formProbability(201, ['a'], customFormProbability: double.infinity),
        closeTo(1.0 / 28.0, 1e-9),
      );
    });
  });

  group('ShinyHunt & ShinyPhaseEntry serialization', () {
    test('round-trips new target fields and phase form/gender', () {
      final now = DateTime.utc(2026, 12, 28, 12, 0);
      final hunt = _makeHunt(
        pokemonId: 201,
        targetGender: 'female',
        useCuteCharm: true,
        targetForms: ['a', 'b', 'exclamation'],
        customFormProbability: 0.25,
      )..phaseHistory = [
          ShinyPhaseEntry(
            phaseNumber: 1,
            encounters: 400,
            caughtPokemonId: 201,
            caughtPokemonName: 'Unown',
            caughtFormName: 'a',
            caughtGender: 'female',
            completedAt: now,
          ),
        ];

      final map = hunt.toMap();
      expect(map['target_gender'], 'female');
      expect(map['use_cute_charm'], 1);
      expect(map['custom_form_probability'], 0.25);

      final restored = ShinyHunt.fromMap(map);
      expect(restored.targetGender, 'female');
      expect(restored.useCuteCharm, isTrue);
      expect(restored.targetForms, ['a', 'b', 'exclamation']);
      expect(restored.customFormProbability, 0.25);
      expect(restored.phaseHistory.first.caughtFormName, 'a');
      expect(restored.phaseHistory.first.caughtGender, 'female');
    });

    test('legacy maps without new columns deserialize safely', () {
      final legacy = {
        'id': 'legacy-1',
        'title': 'Legacy Hunt',
        'pokemon_id': 25,
        'pokemon_name': 'Pikachu',
        'game': 'X / Y',
        'generation': 6.0,
        'method': 'Wild',
        'base_odds': 4096.0,
        'created_at': 1000,
        'updated_at': 2000,
      };
      final restored = ShinyHunt.fromMap(legacy);
      expect(restored.targetGender, isNull);
      expect(restored.useCuteCharm, isFalse);
      expect(restored.targetForms, isEmpty);
      expect(restored.customFormProbability, isNull);
    });

    test('copyWith can clear nullable target fields', () {
      final hunt = _makeHunt(
        targetGender: 'female',
        customFormProbability: 0.25,
      );
      final cleared = hunt.copyWith(
        clearTargetGender: true,
        clearCustomFormProbability: true,
      );
      expect(cleared.targetGender, isNull);
      expect(cleared.customFormProbability, isNull);
    });
  });

  group('DatabaseMigrator V17 -> V18', () {
    test('upgrades idempotently, preserves existing rows, and survives Up->Down->Up', () async {
      final db = await openDatabase(
        inMemoryDatabasePath,
        version: 17,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE shiny_hunts (
              id TEXT PRIMARY KEY,
              title TEXT,
              pokemon_id INTEGER,
              pokemon_name TEXT,
              pokemon_form_id INTEGER,
              target_dex_id TEXT,
              target_unique_id TEXT,
              game TEXT,
              generation REAL,
              method TEXT,
              has_shiny_charm INTEGER DEFAULT 0,
              base_odds REAL,
              spawns_per_encounter INTEGER DEFAULT 1,
              current_encounters INTEGER DEFAULT 0,
              prior_phase_encounters INTEGER DEFAULT 0,
              increment_step INTEGER DEFAULT 1,
              status TEXT DEFAULT 'active',
              phase INTEGER DEFAULT 1,
              phase_history TEXT DEFAULT '[]',
              pause_history TEXT DEFAULT '[]',
              total_time_seconds INTEGER DEFAULT 0,
              ball_used TEXT,
              notes TEXT,
              hunting_type TEXT,
              created_at INTEGER,
              updated_at INTEGER,
              completed_at INTEGER,
              timer_started_at INTEGER,
              last_interaction_at INTEGER,
              deleted_at INTEGER DEFAULT 0
            )
          ''');
        },
      );

      await db.insert('shiny_hunts', {
        'id': 'pre-v18',
        'title': 'Existing Hunt',
        'pokemon_id': 255,
        'pokemon_name': 'Torchic',
        'game': 'Ruby / Sapphire',
        'generation': 3.0,
        'method': 'Wild',
        'base_odds': 8192.0,
        'current_encounters': 123,
        'created_at': 1000,
        'updated_at': 1000,
        'deleted_at': 0,
      });

      // Up
      await DatabaseMigrator.upgradeUserDataTables(db, 17, 18);
      // Down
      await DatabaseMigrator.downgradeUserDataTables(db, 18, 17);
      // Up again (idempotent)
      await DatabaseMigrator.upgradeUserDataTables(db, 17, 18);

      final cols = (await db.rawQuery('PRAGMA table_info(shiny_hunts)'))
          .map((r) => r['name']?.toString())
          .toSet();
      expect(cols, containsAll([
        'target_gender',
        'use_cute_charm',
        'target_forms',
        'custom_form_probability',
      ]));

      final dao = ShinyHuntDao(() async => db);
      final existing = await dao.getShinyHunt('pre-v18');
      expect(existing, isNotNull);
      expect(existing!.currentEncounters, 123);
      expect(existing.targetGender, isNull);
      expect(existing.useCuteCharm, isFalse);
      expect(existing.targetForms, isEmpty);
      expect(existing.customFormProbability, isNull);

      final updated = existing.copyWith(
        targetGender: 'female',
        useCuteCharm: true,
        targetForms: ['a', 'b'],
        customFormProbability: 0.5,
      );
      await dao.saveShinyHunt(updated);
      final reloaded = await dao.getShinyHunt('pre-v18');
      expect(reloaded!.targetGender, 'female');
      expect(reloaded.useCuteCharm, isTrue);
      expect(reloaded.targetForms, ['a', 'b']);
      expect(reloaded.customFormProbability, 0.5);

      await db.close();
    });
  });
}
