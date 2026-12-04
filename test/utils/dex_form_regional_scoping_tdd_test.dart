import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:pokevault/models/pokemon.dart';
import 'package:pokevault/models/user_dex.dart';
import 'package:pokevault/utils/dex_logic_helper.dart';

void main() {
  Pokemon buildPichu() {
    return Pokemon(
      id: 172,
      nameDe: 'Pichu',
      nameEn: 'Pichu',
      hasGenderDifferences: false,
      genderRate: 4,
      captureRate: 190,
      evolutionChainId: 10,
      eggGroups: const ['no-eggs'],
      weight: 2.0,
      speed: 60,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 2,
          imageId: 172,
          types: const ['electric'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'spiky-eared',
          formType: 'other',
          minGen: 4,
          imageId: 172,
          types: const ['electric'],
          exclusiveRegions: const ['updated_johto_regional'],
        ),
      ],
    );
  }

  Pokemon buildPikachu() {
    return Pokemon(
      id: 25,
      nameDe: 'Pikachu',
      nameEn: 'Pikachu',
      hasGenderDifferences: true,
      genderRate: 4,
      captureRate: 190,
      evolutionChainId: 10,
      eggGroups: const ['field', 'fairy'],
      weight: 6.0,
      speed: 90,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 25,
          types: const ['electric'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'cosplay',
          formType: 'other',
          minGen: 6,
          imageId: 10085,
          types: const ['electric'],
          exclusiveRegions: const ['updated_hoenn_regional'],
        ),
        PokemonForm(
          name: 'rock-star',
          formType: 'other',
          minGen: 6,
          imageId: 10080,
          types: const ['electric'],
          exclusiveRegions: const ['updated_hoenn_regional'],
        ),
        PokemonForm(
          name: 'belle',
          formType: 'other',
          minGen: 6,
          imageId: 10081,
          types: const ['electric'],
          exclusiveRegions: const ['updated_hoenn_regional'],
        ),
        PokemonForm(
          name: 'pop-star',
          formType: 'other',
          minGen: 6,
          imageId: 10082,
          types: const ['electric'],
          exclusiveRegions: const ['updated_hoenn_regional'],
        ),
        PokemonForm(
          name: 'phd',
          formType: 'other',
          minGen: 6,
          imageId: 10083,
          types: const ['electric'],
          exclusiveRegions: const ['updated_hoenn_regional'],
        ),
        PokemonForm(
          name: 'libre',
          formType: 'other',
          minGen: 6,
          imageId: 10084,
          types: const ['electric'],
          exclusiveRegions: const ['updated_hoenn_regional'],
        ),
        PokemonForm(
          name: 'original-cap',
          formType: 'other',
          minGen: 7,
          imageId: 10094,
          types: const ['electric'],
          exclusiveRegions: const [
            'alola_regional',
            'melemele_regional',
            'akala_regional',
            'ulaula_regional',
            'poni_regional',
            'updated_alola_regional',
            'updated_melemele_regional',
            'updated_akala_regional',
            'updated_ulaula_regional',
            'updated_poni_regional',
            'alola_national',
            'galar_regional',
            'isle_of_armor_regional',
            'crown_tundra_regional',
            'galar_national',
            'paldea_regional',
            'kitakami_regional',
            'blueberry_regional',
            'paldea_national',
          ],
        ),
        PokemonForm(
          name: 'alola-cap',
          formType: 'other',
          minGen: 7,
          imageId: 10099,
          types: const ['electric'],
          exclusiveRegions: const [
            'alola_regional',
            'melemele_regional',
            'akala_regional',
            'ulaula_regional',
            'poni_regional',
            'updated_alola_regional',
            'updated_melemele_regional',
            'updated_akala_regional',
            'updated_ulaula_regional',
            'updated_poni_regional',
            'alola_national',
            'galar_regional',
            'isle_of_armor_regional',
            'crown_tundra_regional',
            'galar_national',
            'paldea_regional',
            'kitakami_regional',
            'blueberry_regional',
            'paldea_national',
          ],
        ),
        PokemonForm(
          name: 'world-cap',
          formType: 'other',
          minGen: 8,
          imageId: 10160,
          types: const ['electric'],
          exclusiveRegions: const [
            'galar_regional',
            'isle_of_armor_regional',
            'crown_tundra_regional',
            'galar_national',
            'paldea_regional',
            'kitakami_regional',
            'blueberry_regional',
            'paldea_national',
          ],
        ),
        PokemonForm(
          name: 'starter',
          formType: 'other',
          minGen: 7,
          imageId: 10158,
          types: const ['electric'],
          exclusiveRegions: const ['letsgo_kanto_regional'],
        ),
      ],
    );
  }

  Pokemon buildEevee() {
    return Pokemon(
      id: 133,
      nameDe: 'Evoli',
      nameEn: 'Eevee',
      hasGenderDifferences: true,
      genderRate: 1,
      captureRate: 45,
      evolutionChainId: 67,
      eggGroups: const ['field'],
      weight: 6.5,
      speed: 55,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 133,
          types: const ['normal'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'starter',
          formType: 'other',
          minGen: 7,
          imageId: 10159,
          types: const ['normal'],
          exclusiveRegions: const ['letsgo_kanto_regional'],
        ),
      ],
    );
  }

  Pokemon buildFloette() {
    return Pokemon(
      id: 670,
      nameDe: 'Floette',
      nameEn: 'Floette',
      hasGenderDifferences: false,
      genderRate: 8,
      captureRate: 120,
      evolutionChainId: 344,
      eggGroups: const ['fairy'],
      weight: 0.9,
      speed: 52,
      forms: [
        PokemonForm(
          name: 'red',
          formType: 'other',
          minGen: 6,
          imageId: 670,
          types: const ['fairy'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'eternal',
          formType: 'other',
          minGen: 6,
          imageId: 10061,
          types: const ['fairy'],
          exclusiveRegions: const [
            'kalos_central_regional',
            'kalos_coastal_regional',
            'kalos_mountain_regional',
            'lumiose_regional',
            'lumiose_dimensions_regional',
          ],
        ),
      ],
    );
  }

  Pokemon buildUrsaluna() {
    return Pokemon(
      id: 901,
      nameDe: 'Ursaluna',
      nameEn: 'Ursaluna',
      hasGenderDifferences: false,
      genderRate: 4,
      captureRate: 20,
      evolutionChainId: 109,
      eggGroups: const ['field'],
      weight: 290.0,
      speed: 50,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 8,
          imageId: 901,
          types: const ['ground', 'normal'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'bloodmoon',
          formType: 'other',
          minGen: 9,
          imageId: 10272,
          types: const ['ground', 'normal'],
          exclusiveRegions: const ['kitakami_regional', 'paldea_regional'],
        ),
      ],
    );
  }

  Pokemon buildRaticate() {
    return Pokemon(
      id: 20,
      nameDe: 'Rattikarl',
      nameEn: 'Raticate',
      hasGenderDifferences: true,
      genderRate: 4,
      captureRate: 127,
      evolutionChainId: 7,
      eggGroups: const ['field'],
      weight: 18.5,
      speed: 97,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 20,
          types: const ['normal'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'alola',
          formType: 'regional',
          minGen: 7,
          imageId: 10092,
          types: const ['dark', 'normal'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'totem-alola',
          formType: 'other',
          minGen: 7,
          imageId: 10093,
          types: const ['dark', 'normal'],
          exclusiveRegions: const [
            'alola_regional',
            'melemele_regional',
            'akala_regional',
            'ulaula_regional',
            'poni_regional',
            'updated_alola_regional',
            'updated_melemele_regional',
            'updated_akala_regional',
            'updated_ulaula_regional',
            'updated_poni_regional',
          ],
        ),
      ],
    );
  }

  UserDex buildDex({
    required String region,
    bool includeOther = true,
    bool includeRegional = false,
    bool isShinyDex = false,
  }) {
    return UserDex(
      id: 'dex_$region',
      title: 'Test $region',
      region: region,
      includeGenders: false,
      includeRegional: includeRegional,
      includeMega: false,
      includeGMax: false,
      includeOther: includeOther,
      isShinyDex: isShinyDex,
    );
  }

  group('DexLogicHelper.getMaxGenForDex Regional & Remake Mapping (TDD)', () {
    test('returns accurate generation numbers for all regions, remakes, and DLCs', () {
      expect(DexLogicHelper.getMaxGenForDex('national_overall'), equals(99));
      expect(DexLogicHelper.getMaxGenForDex('kanto_regional'), equals(1));
      expect(DexLogicHelper.getMaxGenForDex('letsgo_kanto_regional'), equals(7));
      expect(DexLogicHelper.getMaxGenForDex('johto_regional'), equals(2));
      expect(DexLogicHelper.getMaxGenForDex('updated_johto_regional'), equals(4));
      expect(DexLogicHelper.getMaxGenForDex('hoenn_regional'), equals(3));
      expect(DexLogicHelper.getMaxGenForDex('updated_hoenn_regional'), equals(6));
      expect(DexLogicHelper.getMaxGenForDex('sinnoh_regional'), equals(4));
      expect(DexLogicHelper.getMaxGenForDex('extended_sinnoh_regional'), equals(4));
      expect(DexLogicHelper.getMaxGenForDex('unova_regional'), equals(5));
      expect(DexLogicHelper.getMaxGenForDex('updated_unova_regional'), equals(5));
      expect(DexLogicHelper.getMaxGenForDex('kalos_central_regional'), equals(6));
      expect(DexLogicHelper.getMaxGenForDex('kalos_coastal_regional'), equals(6));
      expect(DexLogicHelper.getMaxGenForDex('kalos_mountain_regional'), equals(6));
      expect(DexLogicHelper.getMaxGenForDex('lumiose_regional'), equals(9));
      expect(DexLogicHelper.getMaxGenForDex('lumiose_dimensions_regional'), equals(9));
      expect(DexLogicHelper.getMaxGenForDex('alola_regional'), equals(7));
      expect(DexLogicHelper.getMaxGenForDex('melemele_regional'), equals(7));
      expect(DexLogicHelper.getMaxGenForDex('akala_regional'), equals(7));
      expect(DexLogicHelper.getMaxGenForDex('ulaula_regional'), equals(7));
      expect(DexLogicHelper.getMaxGenForDex('poni_regional'), equals(7));
      expect(DexLogicHelper.getMaxGenForDex('updated_alola_regional'), equals(7));
      expect(DexLogicHelper.getMaxGenForDex('updated_melemele_regional'), equals(7));
      expect(DexLogicHelper.getMaxGenForDex('updated_akala_regional'), equals(7));
      expect(DexLogicHelper.getMaxGenForDex('updated_ulaula_regional'), equals(7));
      expect(DexLogicHelper.getMaxGenForDex('updated_poni_regional'), equals(7));
      expect(DexLogicHelper.getMaxGenForDex('galar_regional'), equals(8));
      expect(DexLogicHelper.getMaxGenForDex('isle_of_armor_regional'), equals(8));
      expect(DexLogicHelper.getMaxGenForDex('crown_tundra_regional'), equals(8));
      expect(DexLogicHelper.getMaxGenForDex('hisui_regional'), equals(8));
      expect(DexLogicHelper.getMaxGenForDex('paldea_regional'), equals(9));
      expect(DexLogicHelper.getMaxGenForDex('kitakami_regional'), equals(9));
      expect(DexLogicHelper.getMaxGenForDex('blueberry_regional'), equals(9));
    });
  });

  group('Issue #25 & Strict Regional Form Scoping (TDD)', () {
    late List<Pokemon> allSamplePokemon;

    setUp(() {
      allSamplePokemon = [
        buildPichu(),
        buildPikachu(),
        buildEevee(),
        buildFloette(),
        buildUrsaluna(),
        buildRaticate(),
      ];
    });

    test('HGSS Dex (updated_johto_regional) with includeOther includes 172_spiky-eared with dedicated artwork URL', () {
      final hgssDex = buildDex(region: 'updated_johto_regional', includeOther: true);
      final entries = DexEntryBuilder.buildDisplayEntries(
        hgssDex,
        [buildPichu(), buildPikachu(), buildRaticate()],
        const [],
        language: 'de',
      );

      final uids = entries.map((e) => e.uniqueId).toList();
      expect(uids, contains('172_normal'));
      expect(uids, contains('172_spiky-eared'));

      final spiky = entries.firstWhere((e) => e.uniqueId == '172_spiky-eared');
      expect(spiky.displaySuffix, contains('Strubbelohr'));
      expect(
        spiky.imageUrl,
        equals(
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/172-spiky-eared.png',
        ),
      );

      // Must NOT leak ORAS Cosplay, Let's Go Starter, Gen 7/8 Cap, or Alola Totem forms into HGSS
      expect(uids, isNot(contains('25_cosplay')));
      expect(uids, isNot(contains('25_rock-star')));
      expect(uids, isNot(contains('25_belle')));
      expect(uids, isNot(contains('25_pop-star')));
      expect(uids, isNot(contains('25_phd')));
      expect(uids, isNot(contains('25_libre')));
      expect(uids, isNot(contains('25_starter')));
      expect(uids, isNot(contains('25_original-cap')));
      expect(uids, isNot(contains('25_alola-cap')));
      expect(uids, isNot(contains('25_world-cap')));
      expect(uids, isNot(contains('20_totem-alola')));
    });

    test('HGSS Shiny Dex uses shiny spiky-eared artwork URL', () {
      final hgssShiny = buildDex(
        region: 'updated_johto_regional',
        includeOther: true,
        isShinyDex: true,
      );
      final entries = DexEntryBuilder.buildDisplayEntries(
        hgssShiny,
        [buildPichu()],
        const [],
        language: 'en',
      );
      final spiky = entries.firstWhere((e) => e.uniqueId == '172_spiky-eared');
      expect(
        spiky.imageUrl,
        equals(
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/shiny/172-spiky-eared.png',
        ),
      );
    });

    test('HGSS Dex with includeOther=false excludes 172_spiky-eared', () {
      final hgssBase = buildDex(region: 'updated_johto_regional', includeOther: false);
      final entries = DexEntryBuilder.buildDisplayEntries(
        hgssBase,
        [buildPichu()],
        const [],
        language: 'de',
      );
      expect(entries.map((e) => e.uniqueId), equals(['172_normal']));
    });

    test('Original Johto (johto_regional) excludes 172_spiky-eared even with includeOther=true', () {
      final johtoDex = buildDex(region: 'johto_regional', includeOther: true);
      final entries = DexEntryBuilder.buildDisplayEntries(
        johtoDex,
        [buildPichu()],
        const [],
        language: 'de',
      );
      expect(entries.map((e) => e.uniqueId), isNot(contains('172_spiky-eared')));
    });

    test('ORAS (updated_hoenn_regional) includes all 6 Cosplay Pikachus and excludes Spiky-eared/Starter/Cap', () {
      final orasDex = buildDex(region: 'updated_hoenn_regional', includeOther: true);
      final entries = DexEntryBuilder.buildDisplayEntries(
        orasDex,
        [buildPichu(), buildPikachu()],
        const [],
        language: 'en',
      );
      final uids = entries.map((e) => e.uniqueId).toList();
      expect(
        uids,
        containsAll([
          '25_cosplay',
          '25_rock-star',
          '25_belle',
          '25_pop-star',
          '25_phd',
          '25_libre',
        ]),
      );
      expect(uids, isNot(contains('172_spiky-eared')));
      expect(uids, isNot(contains('25_starter')));
      expect(uids, isNot(contains('25_original-cap')));
    });

    test('Lets Go Kanto includes 25_starter & 133_starter, while Original Kanto excludes them', () {
      final letsGoDex = buildDex(region: 'letsgo_kanto_regional', includeOther: true);
      final letsGoUids = DexEntryBuilder.buildDisplayEntries(
        letsGoDex,
        [buildPikachu(), buildEevee()],
        const [],
      ).map((e) => e.uniqueId).toList();
      expect(letsGoUids, containsAll(['25_starter', '133_starter']));
      expect(letsGoUids, isNot(contains('25_cosplay')));

      final kantoDex = buildDex(region: 'kanto_regional', includeOther: true);
      final kantoUids = DexEntryBuilder.buildDisplayEntries(
        kantoDex,
        [buildPikachu(), buildEevee()],
        const [],
      ).map((e) => e.uniqueId).toList();
      expect(kantoUids, isNot(contains('25_starter')));
      expect(kantoUids, isNot(contains('133_starter')));
    });

    test('Alola island dex includes totem-alola, while Hisui/Paldea exclude it and Bloodmoon is scoped to Kitakami/Paldea', () {
      final alolaDex = buildDex(region: 'melemele_regional', includeOther: true);
      final alolaUids = DexEntryBuilder.buildDisplayEntries(
        alolaDex,
        [buildRaticate()],
        const [],
      ).map((e) => e.uniqueId).toList();
      expect(alolaUids, contains('20_totem-alola'));

      final hisuiDex = buildDex(region: 'hisui_regional', includeOther: true);
      final hisuiUids = DexEntryBuilder.buildDisplayEntries(
        hisuiDex,
        [buildUrsaluna(), buildRaticate()],
        const [],
      ).map((e) => e.uniqueId).toList();
      expect(hisuiUids, isNot(contains('901_bloodmoon')));
      expect(hisuiUids, isNot(contains('20_totem-alola')));

      final kitakamiDex = buildDex(region: 'kitakami_regional', includeOther: true);
      final kitakamiUids = DexEntryBuilder.buildDisplayEntries(
        kitakamiDex,
        [buildUrsaluna()],
        const [],
      ).map((e) => e.uniqueId).toList();
      expect(kitakamiUids, contains('901_bloodmoon'));
    });

    test('National Dex includes all special forms (Spiky-eared, Cosplay, Starter, Eternal, Totem, Bloodmoon, Caps)', () {
      final natDex = buildDex(
        region: 'national_overall',
        includeOther: true,
        includeRegional: true,
      );
      final natUids = DexEntryBuilder.buildDisplayEntries(
        natDex,
        allSamplePokemon,
        const [],
      ).map((e) => e.uniqueId).toList();

      expect(
        natUids,
        containsAll([
          '172_spiky-eared',
          '25_cosplay',
          '25_rock-star',
          '25_belle',
          '25_pop-star',
          '25_phd',
          '25_libre',
          '25_starter',
          '133_starter',
          '670_eternal',
          '901_bloodmoon',
          '20_totem-alola',
          '25_original-cap',
          '25_world-cap',
        ]),
      );
    });

    test('Cap Pikachus are excluded from Lets Go, Hisui & Lumiose, Gen-7 caps included in Alola, and all caps in Galar/Paldea', () {
      final pikachu = buildPikachu();
      for (final reg in ['letsgo_kanto_regional', 'hisui_regional', 'lumiose_regional']) {
        final uids = DexEntryBuilder.buildDisplayEntries(
          buildDex(region: reg, includeOther: true),
          [pikachu],
          const [],
        ).map((e) => e.uniqueId).toList();
        expect(uids, isNot(contains('25_original-cap')), reason: '$reg must exclude original-cap');
        expect(uids, isNot(contains('25_alola-cap')), reason: '$reg must exclude alola-cap');
        expect(uids, isNot(contains('25_world-cap')), reason: '$reg must exclude world-cap');
      }

      for (final reg in ['alola_regional', 'updated_alola_regional']) {
        final uids = DexEntryBuilder.buildDisplayEntries(
          buildDex(region: reg, includeOther: true),
          [pikachu],
          const [],
        ).map((e) => e.uniqueId).toList();
        expect(uids, containsAll(['25_original-cap', '25_alola-cap']), reason: '$reg must include Gen 7 caps');
        expect(uids, isNot(contains('25_world-cap')), reason: '$reg must exclude Gen 8 world-cap');
      }

      for (final reg in ['galar_regional', 'paldea_regional']) {
        final uids = DexEntryBuilder.buildDisplayEntries(
          buildDex(region: reg, includeOther: true),
          [pikachu],
          const [],
        ).map((e) => e.uniqueId).toList();
        expect(uids, containsAll(['25_original-cap', '25_alola-cap', '25_world-cap']));
      }
    });

    test('Sub-region dexes (Melemele, Isle of Armor, Crown Tundra) resolve native regional forms even when includeRegional=false', () {
      final raticate = buildRaticate();
      final meowthGalar = Pokemon(
        id: 52,
        nameDe: 'Mauzi',
        nameEn: 'Meowth',
        hasGenderDifferences: false,
        genderRate: 4,
        captureRate: 255,
        evolutionChainId: 22,
        eggGroups: const ['field'],
        weight: 4.2,
        speed: 90,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 1,
            imageId: 52,
            types: const ['normal'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'galar',
            formType: 'regional',
            minGen: 8,
            imageId: 10161,
            types: const ['steel'],
            exclusiveRegions: const [],
          ),
        ],
      );

      final melemeleUids = DexEntryBuilder.buildDisplayEntries(
        buildDex(region: 'melemele_regional', includeRegional: false, includeOther: false),
        [raticate],
        const [],
      ).map((e) => e.uniqueId).toList();
      expect(melemeleUids, equals(['20_alola']));

      for (final galarSub in ['isle_of_armor_regional', 'crown_tundra_regional']) {
        final uids = DexEntryBuilder.buildDisplayEntries(
          buildDex(region: galarSub, includeRegional: false, includeOther: false),
          [meowthGalar],
          const [],
        ).map((e) => e.uniqueId).toList();
        expect(uids, equals(['52_galar']), reason: '$galarSub must pick native Galarian form');
      }
    });

    test('assets/db/pokedex.sqlite has exclusive_regions populated for Cap Pikachus excluding Lets Go/Hisui/Lumiose', () async {
      sqfliteFfiInit();
      final dbPath = File('assets/db/pokedex.sqlite').absolute.path;
      final db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(readOnly: true),
      );
      try {
        final rows = await db.query(
          'forms',
          columns: ['name', 'form_type', 'min_gen', 'exclusive_regions'],
          where: 'pokemon_id = 25 AND name LIKE ?',
          whereArgs: ['%-cap'],
        );
        expect(rows.length, equals(8));
        for (final row in rows) {
          final name = row['name'] as String;
          final excl = (row['exclusive_regions'] as String?) ?? '';
          expect(excl, isNotEmpty, reason: '25_$name must have exclusive_regions');
          expect(excl, isNot(contains('letsgo_kanto_regional')));
          expect(excl, isNot(contains('hisui_regional')));
          expect(excl, isNot(contains('lumiose_regional')));
          expect(excl, contains('galar_regional'));
          expect(excl, contains('paldea_regional'));
          if (name == 'world-cap') {
            expect(excl, isNot(contains('alola_regional')));
          } else {
            expect(excl, contains('alola_regional'));
          }
        }
      } finally {
        await db.close();
      }
    });
  });
}
