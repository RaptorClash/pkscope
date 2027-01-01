import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfi;

  group('SpecialGameHelper normalization', () {
    test('normalizes every DE and EN game_version from pokedex.sqlite', () {
      const expectedByGameVersion = <String, String>{
        'Rot/Blau/Gelb': 'rby',
        'Pokémon Red and Green (Japan), Pokémon Red and Blue (Western)': 'rby',
        'Pokémon Blue (Japan)': 'rby',
        'Pokémon Yellow': 'rby',
        'Pokémon Feuerrot und Blattgrün': 'frlg',
        'Pokémon FireRed and LeafGreen': 'frlg',
        "Pokémon: Let's Go, Pikachu! and Let's Go, Eevee!": 'lgpe',
        'Pokémon: Let’s Go, Pikachu! und Let’s Go, Evoli!': 'lgpe',
        'Gold/Silber/Kristall': 'gsc',
        'Pokémon Gold, Silver, and Crystal': 'gsc',
        'Pokémon HeartGold and SoulSilver': 'hgss',
        'Pokémon HeartGold und SoulSilver': 'hgss',
        'Pokémon Rubin, Saphir und Smaragd': 'rse',
        'Pokémon Ruby and Sapphire': 'rse',
        'Pokémon Emerald': 'rse',
        'Colosseum & XD: Der Dunkle Sturm': 'orre',
        'Pokémon XD: Gale of Darkness': 'orre',
        'Pokémon Omega Rubin und Alpha Saphir': 'oras',
        'Pokémon Omega Ruby and Alpha Sapphire': 'oras',
        'Pokémon Diamant, Perl und Platin': 'dppt',
        'Pokémon Diamond, Pearl, and Platinum': 'dppt',
        'Pokémon Strahlender Diamant und Leuchtende Perle': 'bdsp',
        'Pokémon Brilliant Diamond and Shining Pearl': 'bdsp',
        'Pokémon Black and White': 'bw',
        'Pokémon Schwarz und Weiß': 'bw',
        'Schwarz 2 / Weiß 2': 'b2w2',
        'Pokémon Black 2 and White 2': 'b2w2',
        'Pokémon Schwarz 2 und Weiß 2': 'b2w2',
        'Pokémon X and Y': 'xy',
        'Pokémon X und Y': 'xy',
        'Pokémon Sonne und Mond': 'sm',
        'Pokémon Sun and Moon': 'sm',
        'Pokémon Ultra Sun and Ultra Moon': 'usum',
        'Pokémon Ultrasonne und Ultramond': 'usum',
        'Pokémon Schwert und Schild': 'swsh',
        'Pokémon Sword and Shield': 'swsh',
        'Pokémon Legends: Arceus': 'la',
        'Pokémon-Legenden: Arceus': 'la',
        'Pokémon Karmesin und Purpur': 'sv',
        'Pokémon Scarlet and Violet': 'sv',
        'Pokémon Legends: Z-A': 'za',
      };

      expectedByGameVersion.forEach((raw, expectedKey) {
        expect(
          SpecialGameHelper.normalizeGameKey(raw),
          equals(expectedKey),
          reason: 'Expected "$raw" -> "$expectedKey"',
        );
      });
    });

    test('returns unknown for empty or unrecognized game version', () {
      expect(SpecialGameHelper.normalizeGameKey(''), 'unknown');
      expect(SpecialGameHelper.normalizeGameKey('   '), 'unknown');
      expect(SpecialGameHelper.normalizeGameKey('Some Mystery Game'), 'unknown');
      expect(SpecialGameHelper.getRegionFromGame('My Pokémon Ranch'), 'unknown');
      expect(SpecialGameHelper.getRegionFromGame('LeafGreen'), 'kanto');
      expect(SpecialGameHelper.getRegionFromGame('Let’s Go, Eevee!'), 'kanto');
    });

    test('maps game keys to regions consistently', () {
      expect(SpecialGameHelper.getRegionForGameKey('rby'), 'kanto');
      expect(SpecialGameHelper.getRegionForGameKey('frlg'), 'kanto');
      expect(SpecialGameHelper.getRegionForGameKey('lgpe'), 'kanto');
      expect(SpecialGameHelper.getRegionForGameKey('gsc'), 'johto');
      expect(SpecialGameHelper.getRegionForGameKey('hgss'), 'johto');
      expect(SpecialGameHelper.getRegionForGameKey('rse'), 'hoenn');
      expect(SpecialGameHelper.getRegionForGameKey('oras'), 'hoenn');
      expect(SpecialGameHelper.getRegionForGameKey('orre'), 'hoenn');
      expect(SpecialGameHelper.getRegionForGameKey('dppt'), 'sinnoh');
      expect(SpecialGameHelper.getRegionForGameKey('bdsp'), 'sinnoh');
      expect(SpecialGameHelper.getRegionForGameKey('bw'), 'unova');
      expect(SpecialGameHelper.getRegionForGameKey('b2w2'), 'unova');
      expect(SpecialGameHelper.getRegionForGameKey('xy'), 'kalos');
      expect(SpecialGameHelper.getRegionForGameKey('sm'), 'alola');
      expect(SpecialGameHelper.getRegionForGameKey('usum'), 'alola');
      expect(SpecialGameHelper.getRegionForGameKey('swsh'), 'galar');
      expect(SpecialGameHelper.getRegionForGameKey('la'), 'hisui');
      expect(SpecialGameHelper.getRegionForGameKey('sv'), 'paldea');
      expect(SpecialGameHelper.getRegionForGameKey('za'), 'lumiose');
      expect(SpecialGameHelper.getRegionForGameKey('unknown'), 'unknown');
    });
  });

  group('SpecialGameHelper regional dex matching', () {
    test('enforces edition-specific matching on regional dexes', () {
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon X and Y',
          'kalos_central_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Legends: Z-A',
          'kalos_central_regional',
        ),
        isFalse,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Legends: Z-A',
          'lumiose_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon X and Y',
          'lumiose_regional',
        ),
        isFalse,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Red and Green (Japan), Pokémon Red and Blue (Western)',
          'kanto_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon FireRed and LeafGreen',
          'kanto_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          "Pokémon: Let's Go, Pikachu! and Let's Go, Eevee!",
          'kanto_regional',
        ),
        isFalse,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          "Pokémon: Let's Go, Pikachu! and Let's Go, Eevee!",
          'letsgo_kanto_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Gold, Silver, and Crystal',
          'johto_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon HeartGold and SoulSilver',
          'johto_regional',
        ),
        isFalse,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon HeartGold and SoulSilver',
          'updated_johto_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Emerald',
          'hoenn_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Omega Ruby and Alpha Sapphire',
          'updated_hoenn_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Diamond, Pearl, and Platinum',
          'sinnoh_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Black and White',
          'unova_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Black 2 and White 2',
          'unova_regional',
        ),
        isFalse,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Black 2 and White 2',
          'updated_unova_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Sun and Moon',
          'melemele_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Ultra Sun and Ultra Moon',
          'melemele_regional',
        ),
        isFalse,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Ultra Sun and Ultra Moon',
          'updated_alola_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Sword and Shield',
          'galar_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Legends: Arceus',
          'hisui_regional',
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
          'Pokémon Scarlet and Violet',
          'paldea_regional',
        ),
        isTrue,
      );
    });

    test('allows all games in global and standalone special dexes', () {
      for (final dexRegion in [
        'national_overall',
        'trades_dex',
        'gifts_dex',
        'custom_empty',
        'event_dex',
      ]) {
        expect(
          SpecialGameHelper.doesSpecialObtainableMatchDexRegion(
            'Pokémon Scarlet and Violet',
            dexRegion,
          ),
          isTrue,
          reason: dexRegion,
        );
      }
    });

    test('empty game filter matches all games; non-empty matches strictly', () {
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchGameFilter(
          'Pokémon Scarlet and Violet',
          const [],
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchGameFilter(
          'Pokémon Karmesin und Purpur',
          const ['sv'],
        ),
        isTrue,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchGameFilter(
          'Pokémon X and Y',
          const ['sv'],
        ),
        isFalse,
      );
      expect(
        SpecialGameHelper.doesSpecialObtainableMatchGameFilter(
          'Pokémon X and Y',
          const ['la'],
        ),
        isFalse,
      );
    });
  });

  group('UserDex specialGames serialization & V16 migration', () {
    test('defaults specialGames to empty list and round-trips map/json/copyWith', () {
      final legacy = UserDex.fromMap({
        'id': 'legacy_1',
        'title': 'Legacy',
        'region': 'trades_dex',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });
      expect(legacy.specialGames, isEmpty);

      final dex = UserDex(
        id: 't1',
        title: 'Trades SV',
        region: 'trades_dex',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        specialGames: const ['sv', 'rby'],
      );

      final fromMap = UserDex.fromMap(dex.toMap());
      expect(fromMap.specialGames, ['sv', 'rby']);

      final fromJson = UserDex.fromJson(dex.toJson());
      expect(fromJson.specialGames, ['sv', 'rby']);

      final updated = dex.copyWith(specialGames: const ['za']);
      expect(updated.specialGames, ['za']);
      expect(dex.specialGames, ['sv', 'rby']);
    });

    test('migrates V15 -> V16 -> V15 -> V16 idempotently without data loss', () async {
      const dbPath = inMemoryDatabasePath;
      final db = await factory.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 15,
          onCreate: DatabaseMigrator.createUserDataTables,
        ),
      );
      // Simulate a pre-V16 user_dexes table without special_games
      await db.execute('DROP TABLE IF EXISTS user_dexes');
      await db.execute('''
        CREATE TABLE user_dexes (
          id TEXT PRIMARY KEY,
          title TEXT,
          region TEXT,
          include_genders INTEGER,
          include_regional INTEGER,
          include_mega INTEGER,
          include_gmax INTEGER,
          include_other INTEGER,
          include_trades INTEGER DEFAULT 0,
          include_gifts INTEGER DEFAULT 0,
          include_glitch INTEGER DEFAULT 0,
          include_events INTEGER DEFAULT 0,
          event_regions TEXT DEFAULT '[]',
          event_categories TEXT DEFAULT '[]',
          event_types TEXT DEFAULT '[]',
          event_view_mode TEXT DEFAULT 'by_event',
          is_shiny_dex INTEGER,
          is_alpha INTEGER DEFAULT 0,
          mega_sort TEXT DEFAULT 'origin',
          gmax_sort TEXT DEFAULT 'origin',
          regional_sort TEXT DEFAULT 'mechanic',
          view_mode TEXT DEFAULT 'list',
          custom_boxes TEXT DEFAULT '[]',
          sort_mode TEXT DEFAULT 'dex',
          updated_at INTEGER DEFAULT 0,
          deleted_at INTEGER DEFAULT 0
        )
      ''');
      await db.insert('user_dexes', {
        'id': 'existing_1',
        'title': 'Kalos',
        'region': 'kalos_central_regional',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });

      // Up: 15 -> 16
      await DatabaseMigrator.upgradeUserDataTables(db, 15, 16);
      // Idempotent repeat: 15 -> 16 again
      await DatabaseMigrator.upgradeUserDataTables(db, 15, 16);

      final cols = (await db.rawQuery("PRAGMA table_info('user_dexes')"))
          .map((r) => r['name'].toString())
          .toSet();
      expect(cols, contains('special_games'));

      final rowsUp = await db.query('user_dexes', where: 'id = ?', whereArgs: ['existing_1']);
      expect(rowsUp.length, 1);
      expect(rowsUp.first['title'], 'Kalos');
      expect(rowsUp.first['special_games'], '[]');

      await db.update(
        'user_dexes',
        {'special_games': '["sv","rby"]'},
        where: 'id = ?',
        whereArgs: ['existing_1'],
      );

      // Down: 16 -> 15
      await DatabaseMigrator.downgradeUserDataTables(db, 16, 15);
      // Up again: 15 -> 16
      await DatabaseMigrator.upgradeUserDataTables(db, 15, 16);

      final rowsFinal = await db.query('user_dexes', where: 'id = ?', whereArgs: ['existing_1']);
      expect(rowsFinal.length, 1);
      expect(rowsFinal.first['special_games'], '["sv","rby"]');

      await db.close();
    });
  });

  group('CoreDexEntryBuilder trades_dex and gifts_dex', () {
    final pikachu = Pokemon(
      id: 25,
      nameDe: 'Pikachu',
      nameEn: 'Pikachu',
      hasGenderDifferences: true,
      genderRate: 4,
      captureRate: 190,
      evolutionChainId: 10,
      eggGroups: const ['field'],
      weight: 6.0,
      speed: 90,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 25,
          types: ['electric'],
          exclusiveRegions: [],
        ),
      ],
    );
    final meowth = Pokemon(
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
          types: ['normal'],
          exclusiveRegions: [],
        ),
      ],
    );
    final zorua = Pokemon(
      id: 570,
      nameDe: 'Zorua',
      nameEn: 'Zorua',
      hasGenderDifferences: false,
      genderRate: 1,
      captureRate: 75,
      evolutionChainId: 291,
      eggGroups: const ['field'],
      weight: 12.5,
      speed: 65,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 5,
          imageId: 570,
          types: ['dark'],
          exclusiveRegions: [],
        ),
      ],
    );

    final specialRows = <Map<String, dynamic>>[
      {
        'id': 1,
        'pokemon_id': 25,
        'obtain_type': 'trade',
        'game_version': 'Pokémon Scarlet and Violet',
        'form': 'normal',
        'is_n_pokemon': 0,
      },
      {
        // Duplicate DE row for same game/pokemon
        'id': 2,
        'pokemon_id': 25,
        'obtain_type': 'trade',
        'game_version': 'Pokémon Karmesin und Purpur',
        'form': 'normal',
        'is_n_pokemon': 0,
      },
      {
        'id': 3,
        'pokemon_id': 52,
        'obtain_type': 'trade',
        'game_version': 'Pokémon Yellow',
        'form': 'normal',
        'is_n_pokemon': 0,
      },
      {
        'id': 4,
        'pokemon_id': 570,
        'obtain_type': 'gift',
        'game_version': 'Schwarz 2 / Weiß 2',
        'form': 'normal',
        'is_n_pokemon': 1,
      },
    ];

    test('isCrossGenDex recognizes trades_dex and gifts_dex', () {
      expect(CoreDexEntryBuilder.isCrossGenDex('trades_dex'), isTrue);
      expect(CoreDexEntryBuilder.isCrossGenDex('gifts_dex'), isTrue);
    });

    test('trades_dex filters strictly to trades, deduplicates DE/EN, and applies specialGames', () {
      final allDex = UserDex(
        id: 'td_all',
        title: 'All Trades',
        region: 'trades_dex',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      final allEntries = CoreDexEntryBuilder.buildEntries(
        allDex,
        [pikachu, meowth, zorua],
        specialObtainables: specialRows,
      );
      expect(allEntries.length, 2);
      expect(allEntries.map((e) => e.pokemon.id).toSet(), {25, 52});

      final svOnly = allDex.copyWith(specialGames: const ['sv']);
      final svEntries = CoreDexEntryBuilder.buildEntries(
        svOnly,
        [pikachu, meowth, zorua],
        specialObtainables: specialRows,
      );
      expect(svEntries.length, 1);
      expect(svEntries.first.pokemon.id, 25);
      expect(svEntries.first.uniqueId, '25_special_1_trade_paldea_normal');

      final multi = allDex.copyWith(specialGames: const ['rby', 'sv']);
      final multiEntries = CoreDexEntryBuilder.buildEntries(
        multi,
        [pikachu, meowth, zorua],
        specialObtainables: specialRows,
      );
      expect(multiEntries.length, 2);

      final noneMatch = allDex.copyWith(specialGames: const ['la']);
      final noneEntries = CoreDexEntryBuilder.buildEntries(
        noneMatch,
        [pikachu, meowth, zorua],
        specialObtainables: specialRows,
      );
      expect(noneEntries, isEmpty);
    });

    test('gifts_dex filters strictly to gifts including N pokemon', () {
      final giftDex = UserDex(
        id: 'gd_all',
        title: 'All Gifts',
        region: 'gifts_dex',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      final entries = CoreDexEntryBuilder.buildEntries(
        giftDex,
        [pikachu, meowth, zorua],
        specialObtainables: specialRows,
      );
      expect(entries.length, 1);
      expect(entries.first.pokemon.id, 570);
      expect(entries.first.uniqueId, '570_special_4_n_unova_normal');
      expect(entries.first.displaySuffix, contains("N's Pokémon"));
    });

    test('Colosseum & XD combined string gets specType xd and deduplicates against XD EN row', () {
      final mareep = Pokemon(
        id: 179,
        nameDe: 'Voltilamm',
        nameEn: 'Mareep',
        hasGenderDifferences: false,
        genderRate: 4,
        captureRate: 235,
        evolutionChainId: 89,
        eggGroups: const ['monster', 'field'],
        weight: 7.8,
        speed: 35,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 2,
            imageId: 179,
            types: ['electric'],
            exclusiveRegions: [],
          ),
        ],
      );
      final orreRows = [
        {
          'id': 10,
          'pokemon_id': 179,
          'obtain_type': 'trade',
          'game_version': 'Colosseum & XD: Der Dunkle Sturm',
          'form': 'normal',
          'is_n_pokemon': 0,
        },
        {
          'id': 11,
          'pokemon_id': 179,
          'obtain_type': 'trade',
          'game_version': 'Pokémon XD: Gale of Darkness',
          'form': 'normal',
          'is_n_pokemon': 0,
        },
      ];
      final tradeDex = UserDex(
        id: 'td_orre',
        title: 'Orre Trades',
        region: 'trades_dex',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      final entries = CoreDexEntryBuilder.buildEntries(
        tradeDex,
        [mareep],
        specialObtainables: orreRows,
      );
      expect(entries.length, 1);
      expect(entries.first.uniqueId, '179_special_10_xd_hoenn_normal');
    });

    test('all 19 SpecialGameHelper games provide non-empty localized labels for all 13 languages', () {
      expect(CoreI18n.supportedAppLanguages.length, 13);
      for (final game in SpecialGameHelper.allGames) {
        for (final lang in CoreI18n.supportedAppLanguages) {
          final label = game.label(lang);
          expect(
            label.trim().isNotEmpty,
            isTrue,
            reason: '${game.key} missing label for $lang',
          );
        }
      }
    });

    test('non-DE/EN locales return localized game labels instead of English fallback', () {
      const expected = <String, Map<String, String>>{
        'fr': {
          'rby': 'Rouge / Bleu / Jaune',
          'sv': 'Écarlate / Violet',
          'za': 'Légendes : Z-A',
        },
        'es': {
          'rby': 'Rojo / Azul / Amarillo',
          'sv': 'Escarlata / Púrpura',
          'za': 'Leyendas: Z-A',
        },
        'it': {
          'rby': 'Rosso / Blu / Giallo',
          'sv': 'Scarlatto / Violetto',
          'za': 'Leggende: Z-A',
        },
        'ja': {
          'rby': '赤 / 緑 / 青 / ピカチュウ',
          'sv': 'スカーレット / バイオレット',
          'za': 'LEGENDS Z-A',
        },
        'ko': {
          'rby': '레드 / 그린 / 블루 / 피카츄',
          'sv': '스칼렛 / 바이올렛',
          'za': 'LEGENDS Z-A',
        },
        'zh-Hans': {
          'rby': '红 / 绿 / 蓝 / 皮卡丘',
          'sv': '朱 / 紫',
          'za': '传说 Z-A',
        },
        'zh-Hant': {
          'rby': '紅 / 綠 / 藍 / 皮卡丘',
          'sv': '朱 / 紫',
          'za': '傳說 Z-A',
        },
        'pt': {
          'rby': 'Vermelho / Azul / Amarelo',
          'sv': 'Escarlate / Violeta',
          'za': 'Lendas: Z-A',
        },
        'nl': {
          'rby': 'Rood / Blauw / Geel',
          'sv': 'Scharlaken / Violet',
          'za': 'Legenden: Z-A',
        },
        'pl': {
          'rby': 'Czerwony / Niebieski / Żółty',
          'sv': 'Szkarłat / Fiolet',
          'za': 'Legendy: Z-A',
        },
        'ru': {
          'rby': 'Красный / Синий / Жёлтый',
          'sv': 'Алый / Фиолетовый',
          'za': 'Легенды: Z-A',
        },
      };

      for (final entry in expected.entries) {
        final lang = entry.key;
        for (final gameEntry in entry.value.entries) {
          final game = SpecialGameHelper.definitionFor(gameEntry.key)!;
          expect(
            game.label(lang),
            gameEntry.value,
            reason: '${game.key} for $lang',
          );
        }
      }
    });

    test('SpecialGameDefinition.label normalizes locale tags and falls back to EN', () {
      final sv = SpecialGameHelper.definitionFor('sv')!;
      expect(sv.label('zh_Hans'), '朱 / 紫');
      expect(sv.label('zh_Hant'), '朱 / 紫');
      expect(sv.label('FR'), 'Écarlate / Violet');
      expect(sv.label('fr-CA'), 'Écarlate / Violet');
      expect(sv.label('xx'), sv.labelEn);
      final rby = SpecialGameHelper.definitionFor('rby')!;
      expect(rby.label('zh_Hans'), '红 / 绿 / 蓝 / 皮卡丘');
      expect(rby.label('zh_Hant'), '紅 / 綠 / 藍 / 皮卡丘');
    });

    test('CoreDexEntryBuilder localizes trade/gift suffixes across non-DE/EN languages', () {
      final pikachu = Pokemon(
        id: 25,
        nameDe: 'Pikachu',
        nameEn: 'Pikachu',
        hasGenderDifferences: false,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 10,
        eggGroups: const ['field'],
        weight: 6.0,
        speed: 90,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 1,
            imageId: 25,
            types: ['electric'],
            exclusiveRegions: [],
          ),
        ],
      );
      final rows = [
        {
          'id': 1,
          'pokemon_id': 25,
          'obtain_type': 'trade',
          'game_version': 'Pokémon Scarlet and Violet',
          'form': 'normal',
          'is_n_pokemon': 0,
        },
        {
          'id': 2,
          'pokemon_id': 25,
          'obtain_type': 'gift',
          'game_version': 'Pokémon Scarlet and Violet',
          'form': 'normal',
          'is_n_pokemon': 0,
        },
      ];
      final tradeDex = UserDex(
        id: 'td_lang',
        title: 'Trades',
        region: 'trades_dex',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      final giftDex = UserDex(
        id: 'gd_lang',
        title: 'Gifts',
        region: 'gifts_dex',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );

      const expectations = <String, (String, String)>{
        'fr': ('Échange', 'Cadeau'),
        'ja': ('交換', 'プレゼント'),
        'zh-Hans': ('交换', '赠送'),
        'ru': ('Обмен', 'Подарок'),
      };
      for (final entry in expectations.entries) {
        final lang = entry.key;
        final (tradeLabel, giftLabel) = entry.value;
        final tradeEntries = CoreDexEntryBuilder.buildEntries(
          tradeDex,
          [pikachu],
          specialObtainables: rows,
          language: lang,
        );
        final giftEntries = CoreDexEntryBuilder.buildEntries(
          giftDex,
          [pikachu],
          specialObtainables: rows,
          language: lang,
        );
        expect(
          tradeEntries.first.displaySuffix,
          contains('($tradeLabel - '),
          reason: 'trade suffix for $lang',
        );
        expect(
          giftEntries.first.displaySuffix,
          contains('($giftLabel - '),
          reason: 'gift suffix for $lang',
        );
      }
    });

    test('normalizeGameKey maps single-edition Pokémon X/Y without breaking XD or Z-A', () {
      expect(SpecialGameHelper.normalizeGameKey('Pokémon X'), 'xy');
      expect(SpecialGameHelper.normalizeGameKey('Pokémon Y'), 'xy');
      expect(SpecialGameHelper.normalizeGameKey('Pokemon X'), 'xy');
      expect(
        SpecialGameHelper.normalizeGameKey('Pokémon XD: Gale of Darkness'),
        'orre',
      );
      expect(SpecialGameHelper.normalizeGameKey('Pokémon Legends: Z-A'), 'za');
    });
  });
}
