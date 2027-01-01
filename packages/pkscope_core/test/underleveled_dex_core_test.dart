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
}
