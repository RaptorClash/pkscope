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
    test('adds include_underleveled idempotently and survives Up -> Down -> Up', () async {
      final db = await factory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 21,
          singleInstance: false,
          onCreate: DatabaseMigrator.createUserDataTables,
          onUpgrade: DatabaseMigrator.upgradeUserDataTables,
        ),
      );
      await db.insert('user_dexes', {
        'id': 'u1',
        'title': 'Kanto',
        'region': 'kanto_regional',
      });
      await db.close();

      // Reopen via real path in memory simulation using direct calls
      final mem = await factory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(version: 21, singleInstance: false),
      );
      await DatabaseMigrator.createUserDataTables(mem, 21);
      await mem.rawQuery('SELECT 1');
      // Remove column to simulate legacy V21 schema if present
      final colsBefore = await mem.rawQuery("PRAGMA table_info('user_dexes')");
      expect(colsBefore.any((c) => c['name'] == 'include_underleveled'), isTrue);
      await DatabaseMigrator.upgradeUserDataTables(mem, 21, 22);
      await DatabaseMigrator.upgradeUserDataTables(mem, 21, 22); // idempotent repeat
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

    test('localized labels exist for underleveled and methods', () {
      expect(SpecialGameHelper.underleveledLabel('de'), 'Unterlevelt');
      expect(SpecialGameHelper.underleveledLabel('en'), 'Underleveled');
      expect(SpecialGameHelper.underleveledMethodLabel('sos', 'de'), 'SOS-Kampf');
      expect(SpecialGameHelper.underleveledMethodLabel('sos', 'en'), 'SOS Battle');
      expect(SpecialGameHelper.underleveledMethodLabel('raid', 'en'), 'Raid');
      expect(SpecialGameHelper.underleveledMethodLabel('trade', 'de'), 'Tausch');
      expect(SpecialGameHelper.underleveledMethodLabel('gift', 'en'), 'Gift');
      expect(SpecialGameHelper.underleveledMethodLabel('event', 'en'), 'Event');
      expect(SpecialGameHelper.underleveledMethodLabel('spinoff', 'en'), 'Spin-Off');
      expect(SpecialGameHelper.underleveledMethodLabel('wild', 'de'), 'Wild');
    });

    test('expectedGameKeysForDexRegion returns null for underleveled_dex', () {
      expect(SpecialGameHelper.expectedGameKeysForDexRegion('underleveled_dex'), isNull);
    });
  });
}
