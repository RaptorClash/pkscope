import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:pkscope_cli/pkscope_cli.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  test('pkscope events list/show/add-instance/instances/delete-instance work offline with --json', () async {
    final tempDir = Directory.systemTemp.createTempSync('pkscope_cli_ev_');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    // Seed minimal pokedex.sqlite with event_distributions
    final refDb = await databaseFactoryFfi.openDatabase(
      p.join(tempDir.path, 'pokedex.sqlite'),
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE event_distributions (
              event_id TEXT PRIMARY KEY,
              pokemon_id INTEGER NOT NULL,
              form TEXT NOT NULL DEFAULT 'normal',
              generation INTEGER NOT NULL,
              game_versions TEXT NOT NULL DEFAULT '',
              category TEXT NOT NULL,
              region_code TEXT NOT NULL DEFAULT 'GLOBAL',
              distribution_type TEXT NOT NULL DEFAULT 'WIFI',
              title_en TEXT NOT NULL DEFAULT '',
              title_de TEXT NOT NULL DEFAULT '',
              ot_name TEXT NOT NULL DEFAULT '',
              trainer_id TEXT NOT NULL DEFAULT '',
              secret_id TEXT NOT NULL DEFAULT '',
              level INTEGER NOT NULL DEFAULT 0,
              pokeball TEXT NOT NULL DEFAULT 'cherish',
              ribbons_json TEXT NOT NULL DEFAULT '[]',
              moves_json TEXT NOT NULL DEFAULT '{}',
              ability TEXT NOT NULL DEFAULT '',
              nature TEXT NOT NULL DEFAULT '',
              ivs_json TEXT NOT NULL DEFAULT '{}',
              evs_json TEXT NOT NULL DEFAULT '{}',
              held_item TEXT NOT NULL DEFAULT '',
              tera_type TEXT NOT NULL DEFAULT '',
              gender TEXT NOT NULL DEFAULT '',
              shiny_type TEXT NOT NULL DEFAULT 'shiny_locked',
              language_lock TEXT NOT NULL DEFAULT 'ANY_GAME_LANG',
              start_date TEXT NOT NULL DEFAULT '',
              end_date TEXT NOT NULL DEFAULT '',
              lifecycle_status TEXT NOT NULL DEFAULT 'expired',
              redeem_instructions_de TEXT NOT NULL DEFAULT '',
              redeem_instructions_en TEXT NOT NULL DEFAULT '',
              serial_code TEXT NOT NULL DEFAULT '',
              qr_code_payload TEXT NOT NULL DEFAULT '',
              events_gallery_path TEXT NOT NULL DEFAULT ''
            )
          ''');
          await db.insert('event_distributions', {
            'event_id': 'g6_20th_mew',
            'pokemon_id': 151,
            'generation': 6,
            'category': 'MAIN_GEN6',
            'region_code': 'EU',
            'distribution_type': 'SERIAL_CODE',
            'title_en': '20th Mew',
            'title_de': '20. Mew',
            'lifecycle_status': 'expired',
          });
        },
      ),
    );
    await refDb.close();

    Future<String> runJson(List<String> args) async {
      final out = StringBuffer();
      final err = StringBuffer();
      final code = await runPkScopeCli(
        ['--offline', '--db-dir', tempDir.path, '--json', ...args],
        out: out,
        err: err,
      );
      expect(code, 0, reason: 'stderr: $err');
      return out.toString();
    }

    final listOut = jsonDecode(await runJson(['events', 'list', '--region', 'EU']));
    expect((listOut['events'] as List).single['event_id'], 'g6_20th_mew');

    final showOut = jsonDecode(await runJson(['events', 'show', 'g6_20th_mew']));
    expect(showOut['title_en'], '20th Mew');

    final createdDex = jsonDecode(
      await runJson(['dex', 'create', '--name', 'My Events', '--region', 'event_dex']),
    );
    final dexId = createdDex['id'] as String;
    expect(createdDex['includeEvents'], isTrue);

    final added = jsonDecode(
      await runJson(['events', 'add-instance', dexId, 'g6_20th_mew', '--lang', 'GER', '--notes', 'Legit']),
    );
    final instId = added['id'] as String;

    final instList = jsonDecode(await runJson(['events', 'instances', dexId]));
    expect((instList['instances'] as List).length, 1);

    await runJson(['events', 'delete-instance', dexId, instId]);
    final emptyList = jsonDecode(await runJson(['events', 'instances', dexId]));
    expect(emptyList['instances'] as List, isEmpty);
  });
}
