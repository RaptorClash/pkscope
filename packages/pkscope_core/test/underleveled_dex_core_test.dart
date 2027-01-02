import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfi;

  group('UserDex.includeUnderleveled', () {
    test('defaults to false and round-trips via toMap/fromMap/toJson/fromJson/copyWith', () {
      final base = UserDex.fallback('dex-1');
      expect(base.includeUnderleveled, isFalse);

      final enabled = base.copyWith(includeUnderleveled: true, region: 'underleveled_dex');
      expect(enabled.includeUnderleveled, isTrue);

      final map = enabled.toMap();
      expect(map['include_underleveled'], 1);
      expect(UserDex.fromMap(map).includeUnderleveled, isTrue);

      final disabledMap = base.toMap();
      expect(disabledMap['include_underleveled'], 0);
      expect(UserDex.fromMap(disabledMap).includeUnderleveled, isFalse);

      final json = enabled.toJson();
      expect(json['includeUnderleveled'], isTrue);
      expect(UserDex.fromJson(json).includeUnderleveled, isTrue);
      expect(UserDex.fromJson({'id': 'legacy', 'title': 'Old', 'region': 'kanto'}).includeUnderleveled, isFalse);
    });
  });

  group('DatabaseMigrator V21 -> V22 (include_underleveled)', () {
    test('adds include_underleveled via ALTER TABLE on legacy V21 schema and survives Up -> Down -> Up', () async {
      final mem = await factory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(version: 21, singleInstance: false),
      );
      await mem.execute('''
        CREATE TABLE user_dexes (
          id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          region TEXT NOT NULL,
          include_genders INTEGER DEFAULT 0,
          include_regional INTEGER DEFAULT 0,
          include_mega INTEGER DEFAULT 0,
          include_gmax INTEGER DEFAULT 0,
          include_other INTEGER DEFAULT 0,
          include_trades INTEGER DEFAULT 0,
          include_gifts INTEGER DEFAULT 0,
          include_glitch INTEGER DEFAULT 0,
          include_events INTEGER DEFAULT 0,
          is_shiny_dex INTEGER DEFAULT 0
        )
      ''');
      await mem.insert('user_dexes', {
        'id': 'legacy-v21',
        'title': 'Legacy Kanto',
        'region': 'kanto_regional',
      });

      final colsBefore = await mem.rawQuery("PRAGMA table_info('user_dexes')");
      expect(colsBefore.any((c) => c['name'] == 'include_underleveled'), isFalse);

      await DatabaseMigrator.upgradeUserDataTables(mem, 21, 22);
      await DatabaseMigrator.upgradeUserDataTables(mem, 21, 22); // idempotent repeat

      final legacyRow = (await mem.query('user_dexes', where: 'id = ?', whereArgs: ['legacy-v21'])).single;
      expect(legacyRow['include_underleveled'], 0);

      await DatabaseMigrator.downgradeUserDataTables(mem, 22, 21);
      await DatabaseMigrator.upgradeUserDataTables(mem, 21, 22);

      final colsAfter = await mem.rawQuery("PRAGMA table_info('user_dexes')");
      final col = colsAfter.firstWhere((c) => c['name'] == 'include_underleveled');
      expect(col['dflt_value']?.toString(), '0');

      await mem.insert('user_dexes', {
        'id': 'd1',
        'title': 'Underleveled',
        'region': 'underleveled_dex',
        'include_underleveled': 1,
      });
      final rows = await mem.query('user_dexes', where: 'id = ?', whereArgs: ['d1']);
      expect(rows.single['include_underleveled'], 1);
      await mem.close();
    });
  });

  group('SpecialGameHelper underleveled & transferable spin-offs', () {
    test('normalizes transferable spin-offs and PokéWiki abbreviations', () {
      expect(SpecialGameHelper.normalizeGameKey('Pokémon Box'), 'pokemon_box');
      expect(SpecialGameHelper.normalizeGameKey('My Pokémon Ranch'), 'my_pokemon_ranch');
      expect(SpecialGameHelper.normalizeGameKey('Pokéwalker'), 'pokewalker');
      expect(SpecialGameHelper.normalizeGameKey('Pokémon Dream World'), 'dream_world');
      expect(SpecialGameHelper.normalizeGameKey('Traumwelt'), 'dream_world');
      expect(SpecialGameHelper.normalizeGameKey('RBG'), 'rby');
      expect(SpecialGameHelper.normalizeGameKey('FRBG'), 'frlg');
      expect(SpecialGameHelper.normalizeGameKey('GSK'), 'gsc');
      expect(SpecialGameHelper.normalizeGameKey('RSS'), 'rse');
      expect(SpecialGameHelper.normalizeGameKey('DPPt'), 'dppt');
      expect(SpecialGameHelper.normalizeGameKey('HGSS'), 'hgss');
      expect(SpecialGameHelper.normalizeGameKey('SDLP'), 'bdsp');
      expect(SpecialGameHelper.normalizeGameKey('S2W2'), 'b2w2');
      expect(SpecialGameHelper.normalizeGameKey('SoMo'), 'sm');
      expect(SpecialGameHelper.normalizeGameKey('LGPE'), 'lgpe');
      expect(SpecialGameHelper.normalizeGameKey('SWSH'), 'swsh');
      expect(SpecialGameHelper.normalizeGameKey('PLA'), 'la');
      expect(SpecialGameHelper.normalizeGameKey('KaPu'), 'sv');
      expect(SpecialGameHelper.normalizeGameKey('PLZA'), 'za');

      expect(SpecialGameHelper.getRegionForGameKey('pokemon_box'), 'hoenn');
      expect(SpecialGameHelper.getRegionForGameKey('my_pokemon_ranch'), 'sinnoh');
      expect(SpecialGameHelper.getRegionForGameKey('pokewalker'), 'johto');
      expect(SpecialGameHelper.getRegionForGameKey('dream_world'), 'unova');
    });

    test('buildDedupKey distinguishes distinct methods in the same game', () {
      final kWild = SpecialGameHelper.buildDedupKey(
        pokemonId: 17,
        obtainType: 'underleveled',
        form: 'normal',
        specType: 'underleveled',
        gameKey: 'sm',
        method: 'wild',
      );
      final kSos = SpecialGameHelper.buildDedupKey(
        pokemonId: 17,
        obtainType: 'underleveled',
        form: 'normal',
        specType: 'underleveled',
        gameKey: 'sm',
        method: 'sos',
      );
      expect(kWild, isNot(equals(kSos)));
    });

    test('localized labels exist for underleveled and methods across 13 locales', () {
      expect(SpecialGameHelper.underleveledLabel('de'), 'Unterlevelt');
      expect(SpecialGameHelper.underleveledLabel('en'), 'Underleveled');
      expect(SpecialGameHelper.underleveledMethodLabel('sos', 'de'), 'SOS-Kampf');
      expect(SpecialGameHelper.underleveledMethodLabel('sos', 'en'), 'SOS Battle');
      expect(SpecialGameHelper.underleveledMethodLabel('sos', 'fr'), 'Combat SOS');
      expect(SpecialGameHelper.underleveledMethodLabel('sos', 'es'), 'Combate SOS');
      expect(SpecialGameHelper.underleveledMethodLabel('sos', 'ja'), '仲間呼び');
      expect(SpecialGameHelper.underleveledMethodLabel('sos', 'ko'), '동료 부르기');
      expect(SpecialGameHelper.underleveledMethodLabel('raid', 'en'), 'Raid');
      expect(SpecialGameHelper.underleveledMethodLabel('trade', 'de'), 'Tausch');
      expect(SpecialGameHelper.underleveledMethodLabel('gift', 'en'), 'Gift');
      expect(SpecialGameHelper.underleveledMethodLabel('event', 'de'), 'Event');
      expect(SpecialGameHelper.underleveledMethodLabel('event', 'fr'), 'Événement');
      expect(SpecialGameHelper.underleveledMethodLabel('spinoff', 'en'), 'Spin-Off');
      expect(SpecialGameHelper.underleveledMethodLabel('wild', 'de'), 'Wild');
      expect(SpecialGameHelper.underleveledMethodLabel('wild', 'fr'), 'Sauvage');
    });

    test('normalizes Bulbapedia gift game headings across Gen 1-9', () {
      expect(SpecialGameHelper.normalizeGameKey('Ruby, Sapphire, and Emerald'), 'rse');
      expect(SpecialGameHelper.normalizeGameKey('FireRed and LeafGreen'), 'frlg');
      expect(SpecialGameHelper.normalizeGameKey('Diamond, Pearl, and Platinum'), 'dppt');
      expect(SpecialGameHelper.normalizeGameKey('Black and White'), 'bw');
      expect(SpecialGameHelper.normalizeGameKey('Black 2 and White 2'), 'b2w2');
      expect(SpecialGameHelper.normalizeGameKey('X and Y'), 'xy');
      expect(SpecialGameHelper.normalizeGameKey('Omega Ruby and Alpha Sapphire'), 'oras');
      expect(SpecialGameHelper.normalizeGameKey('Sun and Moon'), 'sm');
      expect(SpecialGameHelper.normalizeGameKey('Ultra Sun and Ultra Moon'), 'usum');
      expect(SpecialGameHelper.normalizeGameKey("Let's Go, Pikachu! and Let's Go, Eevee!"), 'lgpe');
      expect(SpecialGameHelper.normalizeGameKey('Pokémon Sword and Shield'), 'swsh');
      expect(SpecialGameHelper.normalizeGameKey('Pokémon Brilliant Diamond and Shining Pearl'), 'bdsp');
      expect(SpecialGameHelper.normalizeGameKey('Pokémon Legends: Arceus'), 'la');
      expect(SpecialGameHelper.normalizeGameKey('Pokémon Scarlet and Violet'), 'sv');
      expect(SpecialGameHelper.normalizeGameKey('Pokémon Legends: Z-A'), 'za');
    });

    test('expectedGameKeysForDexRegion returns null for underleveled_dex', () {
      expect(SpecialGameHelper.expectedGameKeysForDexRegion('underleveled_dex'), isNull);
    });
  });

  group('CoreDexEntryBuilder glitch_dex gender split', () {
    final glitchPokemon = <Pokemon>[
      Pokemon(
        id: 151,
        nameDe: 'Mew',
        nameEn: 'Mew',
        hasGenderDifferences: false,
        genderRate: -1,
        captureRate: 45,
        evolutionChainId: -1,
        eggGroups: const [],
        weight: 40,
        speed: 100,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            imageId: 151,
            minGen: 1,
            types: const ['psychic'],
            exclusiveRegions: const [],
          ),
        ],
      ),
      for (final (id, name, hasGender) in const [
        (252, 'Treecko', false),
        (253, 'Grovyle', false),
        (254, 'Sceptile', false),
        (255, 'Torchic', true),
        (256, 'Combusken', true),
        (257, 'Blaziken', true),
      ])
        Pokemon(
          id: id,
          nameDe: name,
          nameEn: name,
          hasGenderDifferences: hasGender,
          genderRate: 1,
          captureRate: 45,
          evolutionChainId: -1,
          eggGroups: const [],
          weight: 25,
          speed: 70,
          forms: [
            PokemonForm(
              name: 'normal',
              formType: 'normal',
              imageId: id,
              minGen: 3,
              types: const ['grass'],
              exclusiveRegions: const [],
            ),
            PokemonForm(
              name: 'vc_glitch',
              formType: 'other',
              imageId: id,
              minGen: 1,
              types: const ['grass'],
              exclusiveRegions: const [],
            ),
          ],
        ),
    ];

    test('returns 7 entries without gender split and 10 entries with gender split', () {
      final noGender = CoreDexEntryBuilder.buildEntries(
        UserDex.fallback('g0').copyWith(region: 'glitch_dex', includeGenders: false),
        glitchPokemon,
      );
      expect(noGender.map((e) => e.uniqueId).toList(), [
        '151',
        '252_vc_glitch',
        '253_vc_glitch',
        '254_vc_glitch',
        '255_vc_glitch',
        '256_vc_glitch',
        '257_vc_glitch',
      ]);

      final withGender = CoreDexEntryBuilder.buildEntries(
        UserDex.fallback('g1').copyWith(region: 'glitch_dex', includeGenders: true),
        glitchPokemon,
      );
      expect(withGender.map((e) => e.uniqueId).toList(), [
        '151',
        '252_vc_glitch',
        '253_vc_glitch',
        '254_vc_glitch',
        '255_vc_glitch_m',
        '255_vc_glitch_f',
        '256_vc_glitch_m',
        '256_vc_glitch_f',
        '257_vc_glitch_m',
        '257_vc_glitch_f',
      ]);
      expect(withGender.firstWhere((e) => e.uniqueId == '255_vc_glitch_m').displaySuffix, contains('♂'));
      expect(withGender.firstWhere((e) => e.uniqueId == '255_vc_glitch_f').displaySuffix, contains('♀'));
    });
  });

  group('CoreDexEntryBuilder regular dex special obtainables parity', () {
    final samplePokemon = <Pokemon>[
      Pokemon(
        id: 25,
        nameDe: 'Pikachu',
        nameEn: 'Pikachu',
        hasGenderDifferences: false,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: -1,
        eggGroups: const [],
        weight: 60,
        speed: 90,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            imageId: 25,
            minGen: 1,
            types: const ['electric'],
            exclusiveRegions: const [],
          ),
        ],
      ),
      Pokemon(
        id: 122,
        nameDe: 'Pantimos',
        nameEn: 'Mr. Mime',
        hasGenderDifferences: false,
        genderRate: 4,
        captureRate: 45,
        evolutionChainId: -1,
        eggGroups: const [],
        weight: 545,
        speed: 90,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            imageId: 122,
            minGen: 1,
            types: const ['psychic'],
            exclusiveRegions: const [],
          ),
        ],
      ),
      Pokemon(
        id: 131,
        nameDe: 'Lapras',
        nameEn: 'Lapras',
        hasGenderDifferences: false,
        genderRate: 4,
        captureRate: 45,
        evolutionChainId: -1,
        eggGroups: const [],
        weight: 2200,
        speed: 60,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            imageId: 131,
            minGen: 1,
            types: const ['water', 'ice'],
            exclusiveRegions: const [],
          ),
        ],
      ),
      Pokemon(
        id: 101,
        nameDe: 'Lektrobal',
        nameEn: 'Electrode',
        hasGenderDifferences: false,
        genderRate: -1,
        captureRate: 60,
        evolutionChainId: -1,
        eggGroups: const [],
        weight: 666,
        speed: 150,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            imageId: 101,
            minGen: 1,
            types: const ['electric'],
            exclusiveRegions: const [],
          ),
        ],
      ),
    ];

    final specials = <Map<String, dynamic>>[
      {
        'id': 1,
        'pokemon_id': 122,
        'obtain_type': 'trade',
        'game_version': 'Rot/Blau/Gelb',
        'form': 'normal',
        'is_n_pokemon': 0,
      },
      {
        'id': 2,
        'pokemon_id': 131,
        'obtain_type': 'gift',
        'game_version': 'Rot/Blau/Gelb',
        'form': 'normal',
        'is_n_pokemon': 0,
      },
      {
        'id': 3,
        'pokemon_id': 101,
        'obtain_type': 'underleveled',
        'game_version': 'Feuerrot / Blattgrün',
        'form': 'normal',
        'level': 3,
        'level_max': 0,
        'method': 'trade',
        'is_n_pokemon': 0,
      },
      {
        // Outside Kanto (SV) — must be filtered out for kanto_regional, included for national_overall
        'id': 4,
        'pokemon_id': 25,
        'obtain_type': 'gift',
        'game_version': 'Pokémon Scarlet and Violet',
        'form': 'normal',
        'is_n_pokemon': 0,
      },
    ];

    test('regular kanto dex includes trades, gifts, and underleveled filtered to region', () {
      final dex = UserDex.fallback('k1').copyWith(
        region: 'kanto_regional',
        includeTrades: true,
        includeGifts: true,
        includeUnderleveled: true,
      );
      final entries = CoreDexEntryBuilder.buildEntries(
        dex,
        samplePokemon,
        specialObtainables: specials,
        language: 'en',
      );
      final specialIds = entries
          .map((e) => e.uniqueId)
          .where((id) => id.contains('_special_'))
          .toList();
      expect(specialIds, contains('122_special_1_trade_kanto_normal'));
      expect(specialIds, contains('131_special_2_gift_kanto_normal'));
      expect(specialIds, contains('101_special_3_underleveled_kanto_normal'));
      expect(specialIds, isNot(contains('25_special_4_gift_paldea_normal')));
    });

    test('national_overall dex includes cross-region specials when flags enabled and skips when disabled', () {
      final disabled = UserDex.fallback('n0').copyWith(region: 'national_overall');
      final entriesOff = CoreDexEntryBuilder.buildEntries(
        disabled,
        samplePokemon,
        specialObtainables: specials,
        language: 'en',
      );
      expect(entriesOff.where((e) => e.uniqueId.contains('_special_')), isEmpty);

      final enabled = disabled.copyWith(
        includeTrades: true,
        includeGifts: true,
        includeUnderleveled: true,
      );
      final entriesOn = CoreDexEntryBuilder.buildEntries(
        enabled,
        samplePokemon,
        specialObtainables: specials,
        language: 'en',
      );
      expect(entriesOn.where((e) => e.uniqueId.contains('_special_')).length, 4);
    });
  });

  group('DataGateway offline regular dex loads specialObtainables', () {
    test('showDex and listMissingDexEntries include trades/gifts/underleveled on regular dex', () async {
      final tempDir = await Directory.systemTemp.createTemp('pkscope_core_reg_special_');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      final refPath = p.join(tempDir.path, 'pokedex.sqlite');
      final refDb = await factory.openDatabase(
        refPath,
        options: OpenDatabaseOptions(
          version: 1,
          singleInstance: false,
          onCreate: (db, _) async {
            await db.execute('''
              CREATE TABLE pokemon (
                id INTEGER PRIMARY KEY,
                name_de TEXT, name_en TEXT, name_fr TEXT, name_es TEXT, name_it TEXT,
                name_ja TEXT, name_ko TEXT, name_zh_hans TEXT, name_zh_hant TEXT,
                has_gender_differences INTEGER, gender_rate INTEGER, capture_rate INTEGER,
                evolution_chain_id INTEGER, egg_groups TEXT, weight REAL, speed INTEGER,
                catch_rate_tags TEXT
              )
            ''');
            await db.execute(
              'CREATE TABLE forms (pokemon_id INTEGER, name TEXT, form_type TEXT, min_gen INTEGER, image_id INTEGER, types TEXT, exclusive_regions TEXT, forced_tera_type TEXT);',
            );
            await db.execute('CREATE TABLE dex_orders (dex_name TEXT, pokemon_id INTEGER, order_index INTEGER);');
            await db.execute('CREATE TABLE special_dexes (dex_name TEXT, pokemon_id INTEGER);');
            await db.execute('''
              CREATE TABLE special_obtainable (
                id INTEGER PRIMARY KEY, pokemon_id INTEGER, obtain_type TEXT,
                game_version TEXT, form TEXT DEFAULT 'normal', level INTEGER DEFAULT 5,
                level_max INTEGER DEFAULT 0, method TEXT DEFAULT '', is_n_pokemon INTEGER DEFAULT 0
              )
            ''');
            await db.insert('pokemon', {
              'id': 131,
              'name_de': 'Lapras',
              'name_en': 'Lapras',
              'name_fr': 'Lokhlass',
              'name_es': 'Lapras',
              'name_it': 'Lapras',
              'name_ja': 'ラプラス',
              'name_ko': '라프라스',
              'name_zh_hans': '拉普拉斯',
              'name_zh_hant': '拉普拉斯',
              'has_gender_differences': 0,
              'gender_rate': 4,
              'capture_rate': 45,
              'evolution_chain_id': 65,
              'egg_groups': 'monster,water1',
              'weight': 220.0,
              'speed': 60,
              'catch_rate_tags': '',
            });
            await db.insert('forms', {
              'pokemon_id': 131,
              'name': 'normal',
              'form_type': 'normal',
              'min_gen': 1,
              'image_id': 131,
              'types': '["water","ice"]',
              'exclusive_regions': '[]',
              'forced_tera_type': '',
            });
            await db.insert('dex_orders', {
              'dex_name': 'kanto_regional',
              'pokemon_id': 131,
              'order_index': 1,
            });
            await db.insert('special_obtainable', {
              'id': 77,
              'pokemon_id': 131,
              'obtain_type': 'gift',
              'game_version': 'Rot/Blau/Gelb',
              'form': 'normal',
            });
            await db.insert('special_obtainable', {
              'id': 78,
              'pokemon_id': 131,
              'obtain_type': 'underleveled',
              'game_version': 'Feuerrot / Blattgrün',
              'form': 'normal',
              'level': 3,
              'method': 'trade',
            });
          },
        ),
      );
      await refDb.close();

      final gateway = DataGateway.managed(
        databaseDirectory: tempDir.path,
        apiClientProvider: () => null,
      );
      addTearDown(gateway.close);

      final created = await gateway.createDex(
        title: 'Kanto Plus',
        region: 'kanto_regional',
        includeGifts: true,
        includeUnderleveled: true,
      );
      final dexId = created['id'] as String;

      final shown = await gateway.showDex(dexId);
      final shownIds = (shown['entries'] as List)
          .map((e) => (e as Map)['uniqueId'] as String)
          .toList();
      expect(shownIds, contains('131_special_77_gift_kanto_normal'));
      expect(shownIds, contains('131_special_78_underleveled_kanto_normal'));

      final missing = await gateway.listMissingDexEntries(dexId);
      final missingIds = (missing['missing'] as List)
          .map((e) => (e as Map)['uniqueId'] as String)
          .toList();
      expect(missingIds, contains('131_special_77_gift_kanto_normal'));
      expect(missingIds, contains('131_special_78_underleveled_kanto_normal'));
    });
  });
}
