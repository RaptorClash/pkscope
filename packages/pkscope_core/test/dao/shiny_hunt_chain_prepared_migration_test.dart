import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  sqfliteFfiInit();

  Future<Database> openV20Database() async {
    return databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 20,
        onCreate: (db, version) async {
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
              special_games TEXT DEFAULT '[]',
              is_shiny_dex INTEGER,
              is_alpha INTEGER DEFAULT 0,
              mega_sort TEXT DEFAULT 'origin',
              gmax_sort TEXT DEFAULT 'origin',
              regional_sort TEXT DEFAULT 'mechanic',
              view_mode TEXT DEFAULT 'list',
              custom_boxes TEXT DEFAULT '[]',
              sync_links TEXT DEFAULT '[]',
              sort_mode TEXT DEFAULT 'dex',
              updated_at INTEGER DEFAULT 0,
              deleted_at INTEGER DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE folders (
              id TEXT PRIMARY KEY,
              title TEXT,
              updated_at INTEGER DEFAULT 0,
              deleted_at INTEGER DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE folder_structure (
              parent_id TEXT,
              child_id TEXT,
              order_index INTEGER,
              updated_at INTEGER DEFAULT 0,
              deleted_at INTEGER DEFAULT 0,
              PRIMARY KEY (parent_id, child_id)
            )
          ''');
          await db.execute('''
            CREATE TABLE user_pokemon (
              dex_id TEXT,
              unique_id TEXT,
              is_caught INTEGER DEFAULT 0,
              is_shiny INTEGER DEFAULT 0,
              is_ignored INTEGER DEFAULT 0,
              is_alpha INTEGER DEFAULT 0,
              caught_ribbons TEXT DEFAULT '',
              caught_tera_types TEXT DEFAULT '',
              caught_languages TEXT DEFAULT '',
              caught_ball TEXT DEFAULT '',
              caught_date TEXT DEFAULT '',
              origin_game TEXT DEFAULT '',
              notes TEXT DEFAULT '',
              updated_at INTEGER DEFAULT 0,
              PRIMARY KEY (dex_id, unique_id)
            )
          ''');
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
              target_gender TEXT,
              use_cute_charm INTEGER DEFAULT 0,
              target_forms TEXT DEFAULT '[]',
              custom_form_probability REAL,
              created_at INTEGER,
              updated_at INTEGER,
              completed_at INTEGER,
              timer_started_at INTEGER,
              last_interaction_at INTEGER,
              deleted_at INTEGER DEFAULT 0
            )
          ''');
        },
      ),
    );
  }

  group('ShinyHunt isChainPrepared & SQLite V21 migration', () {
    test('toMap, fromMap, and copyWith round-trip isChainPrepared safely', () {
      final now = DateTime.utc(2026, 12, 31);
      final huntDefault = ShinyHunt(
        id: 'h1',
        title: 'Chain Test',
        pokemonId: 25,
        pokemonName: 'Pikachu',
        game: 'Karmesin / Purpur',
        generation: 9.0,
        method: 'Massenausbruch 60+',
        baseOdds: 1365.33,
        createdAt: now,
        updatedAt: now,
      );
      expect(huntDefault.isChainPrepared, isFalse);
      expect(huntDefault.toMap()['is_chain_prepared'], equals(0));

      final prepared = huntDefault.copyWith(isChainPrepared: true);
      expect(prepared.isChainPrepared, isTrue);
      final map = prepared.toMap();
      expect(map['is_chain_prepared'], equals(1));
      expect(ShinyHunt.fromMap(map).isChainPrepared, isTrue);

      // Missing key defaults to false for legacy payloads
      final legacyMap = Map<String, dynamic>.from(map)..remove('is_chain_prepared');
      expect(ShinyHunt.fromMap(legacyMap).isChainPrepared, isFalse);

      // Boolean true accepted from JSON payloads
      final boolMap = Map<String, dynamic>.from(map)..['is_chain_prepared'] = true;
      expect(ShinyHunt.fromMap(boolMap).isChainPrepared, isTrue);
    });

    test('upgrades v20 -> v21 idempotently and supports Up -> Down -> Up safely', () async {
      final db = await openV20Database();
      addTearDown(() => db.close());

      await db.insert('shiny_hunts', {
        'id': 'legacy_prepared_radar',
        'title': 'Legacy Prepared Radar',
        'pokemon_id': 25,
        'pokemon_name': 'Pikachu',
        'game': 'Diamant / Perl / Platin',
        'generation': 4.0,
        'method': 'Poké-Radar (Kette 40+)',
        'base_odds': 200.0,
        'created_at': 100,
        'updated_at': 100,
      });
      await db.insert('shiny_hunts', {
        'id': 'legacy_unprepared_radar',
        'title': 'Legacy Unprepared Radar',
        'pokemon_id': 25,
        'pokemon_name': 'Pikachu',
        'game': 'Diamant / Perl / Platin',
        'generation': 4.0,
        'method': 'Poké-Radar (Kette 40+)',
        'base_odds': 8192.0,
        'created_at': 100,
        'updated_at': 100,
      });
      await db.insert('shiny_hunts', {
        'id': 'legacy_pla_outbreak',
        'title': 'Legacy PLA Outbreak',
        'pokemon_id': 25,
        'pokemon_name': 'Pikachu',
        'game': 'Pokémon-Legenden: Arceus',
        'generation': 8.5,
        'method': 'Massenausbruch (Outbreak)',
        'base_odds': 158.0,
        'created_at': 100,
        'updated_at': 100,
      });
      await db.insert('shiny_hunts', {
        'id': 'legacy_sv_sandwich',
        'title': 'Legacy SV Sandwich',
        'pokemon_id': 25,
        'pokemon_name': 'Pikachu',
        'game': 'Karmesin / Purpur',
        'generation': 9.0,
        'method': 'Massenausbruch + Schillerkraft-Sandwich',
        'base_odds': 512.0,
        'created_at': 100,
        'updated_at': 100,
      });

      await DatabaseMigrator.upgradeUserDataTables(db, 20, 21);
      final cols = (await db.rawQuery("PRAGMA table_info('shiny_hunts')"))
          .map((r) => r['name'].toString())
          .toSet();
      expect(cols, contains('is_chain_prepared'));

      Future<int> flagFor(String id) async {
        final row = (await db.query(
          'shiny_hunts',
          where: 'id = ?',
          whereArgs: [id],
        )).single;
        return (row['is_chain_prepared'] as num).toInt();
      }

      expect(await flagFor('legacy_prepared_radar'), equals(1));
      expect(await flagFor('legacy_unprepared_radar'), equals(0));
      expect(await flagFor('legacy_pla_outbreak'), equals(0));
      expect(await flagFor('legacy_sv_sandwich'), equals(0));

      // Backfill must NOT re-run when the column already exists
      await db.update(
        'shiny_hunts',
        {'is_chain_prepared': 0},
        where: 'id = ?',
        whereArgs: ['legacy_prepared_radar'],
      );

      await DatabaseMigrator.downgradeUserDataTables(db, 21, 20);
      await DatabaseMigrator.upgradeUserDataTables(db, 20, 21);
      await DatabaseMigrator.upgradeUserDataTables(db, 21, 21);

      expect(await flagFor('legacy_prepared_radar'), equals(0));
    });
  });
}
