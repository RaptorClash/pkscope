import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('EventDistribution model', () {
    test('parses JSON/SQLite map, lifecycle status, URLs, and filters', () {
      final ev = EventDistribution.fromMap({
        'event_id': 'g6_mew',
        'pokemon_id': 151,
        'form': 'normal',
        'generation': 6,
        'game_versions': 'xy,oras',
        'category': 'MAIN_GEN6',
        'region_code': 'EU',
        'distribution_type': 'SERIAL_CODE',
        'title_en': '20th Mew',
        'title_de': '20. Mew',
        'ot_name': 'GF',
        'trainer_id': '02016',
        'secret_id': '',
        'level': 100,
        'pokeball': 'cherish',
        'ribbons_json': '["classic"]',
        'moves_json': '{"moves":["pound"],"relearn_moves":["transform"]}',
        'ability': 'synchronize',
        'nature': 'random',
        'ivs_json': '{"min_31":3}',
        'evs_json': '{}',
        'held_item': '',
        'tera_type': '',
        'gender': 'N',
        'shiny_type': 'shiny_locked',
        'language_lock': 'FIXED:GER',
        'start_date': '2016-02-01',
        'end_date': '2016-02-24',
        'lifecycle_status': 'expired',
        'redeem_instructions_de': 'Per Code',
        'redeem_instructions_en': 'Via Code',
        'serial_code': 'MEW2016',
        'qr_code_payload': '',
        'events_gallery_path': 'Released/Gen 6/20th Mew.wc6',
      });

      expect(ev.effectiveLifecycleStatus(DateTime.utc(2026, 12, 26)), 'expired');
      expect(ev.isExpired(DateTime.utc(2026, 12, 26)), isTrue);
      expect(ev.isQrCodeEvent, isFalse);
      expect(ev.localizedTitle('de'), '20. Mew');
      expect(ev.localizedTitle('en'), '20th Mew');
      expect(ev.localizedRedeemInstructions('de'), 'Per Code');
      expect(ev.parseMoves(), ['pound']);
      expect(ev.parseRelearnMoves(), ['transform']);
      expect(ev.parseRibbons(), ['classic']);
      expect(ev.parseIvs()['min_31'], 3);
      expect(ev.eventsGalleryGithubUrl, contains('projectpokemon/EventsGallery/blob/master/Released/Gen%206/20th%20Mew.wc6'));
      expect(ev.eventsGalleryRawUrl, contains('raw.githubusercontent.com/projectpokemon/EventsGallery/master/Released/Gen%206/20th%20Mew.wc6'));
      expect(ev.hasFixedLanguageLock, isTrue);
      expect(ev.fixedLanguageCode, 'GER');

      // Filters
      expect(ev.matchesFilters(regions: ['EU']), isTrue);
      expect(ev.matchesFilters(regions: ['JP']), isFalse);
      expect(ev.matchesFilters(categories: ['MAIN_GEN6']), isTrue);
      expect(ev.matchesFilters(categories: ['HOME']), isFalse);
      expect(ev.matchesFilters(types: ['SERIAL_CODE']), isTrue);
      expect(ev.matchesFilters(types: ['QR_CODE']), isFalse);
      expect(ev.matchesFilters(searchQuery: 'mew2016'), isTrue);
      expect(ev.matchesFilters(searchQuery: 'charizard'), isFalse);
    });

    test('non-expired events report isExpired=false and expose QR state correctly', () {
      final qr = EventDistribution.fromMap({
        'event_id': 'g7_qr_magearna',
        'pokemon_id': 801,
        'generation': 7,
        'category': 'MAIN_GEN7',
        'region_code': 'EU',
        'distribution_type': 'QR_CODE',
        'title_en': 'QR Magearna',
        'title_de': 'QR Magearna',
        'start_date': '2016-12-06',
        'end_date': '',
        'lifecycle_status': 'permanent',
        'qr_code_payload': 'PKSCOPE_QR_MAGEARNA',
        'events_gallery_path': '',
      });
      expect(qr.isExpired(DateTime.utc(2026, 12, 26)), isFalse);
      expect(qr.isQrCodeEvent, isTrue);
      expect(qr.eventsGalleryGithubUrl, isNull);
    });

    test('rejects unsafe path traversal in eventsGalleryPath', () {
      final bad = EventDistribution.fromMap({
        'event_id': 'bad',
        'pokemon_id': 25,
        'generation': 6,
        'category': 'MAIN_GEN6',
        'lifecycle_status': 'expired',
        'events_gallery_path': '../../etc/passwd',
      });
      expect(bad.eventsGalleryGithubUrl, isNull);
      expect(bad.eventsGalleryRawUrl, isNull);
    });
  });

  group('EventInstance & UserDex extensions', () {
    test('EventInstance round-trips media refs and proof tags', () {
      const inst = EventInstance(
        id: 'inst_1',
        dexId: 'dex_ev',
        eventId: 'g6_mew',
        language: 'GER',
        redeemDate: '2016-02-05',
        nature: 'timid',
        ivs: {'hp': 31, 'spa': 31, 'spe': 31},
        proofTypes: ['self_redeemed', 'wondercard_proof'],
        notes: 'Self-redeemed on Omega Ruby',
        mediaRefs: [
          EventProofMediaRef(
            id: 'm1',
            fileName: 'wc.jpg',
            mimeType: 'image/jpeg',
            sha256: 'abc123',
            sizeBytes: 2048,
            relativePath: 'proofs/inst_1/abc123_wc.jpg',
            createdAt: 1000,
          ),
        ],
        createdAt: 1000,
        updatedAt: 2000,
      );

      final roundTrip = EventInstance.fromMap(inst.toMap());
      expect(roundTrip.id, 'inst_1');
      expect(roundTrip.proofTypes, ['self_redeemed', 'wondercard_proof']);
      expect(roundTrip.mediaRefs.single.sha256, 'abc123');
      expect(roundTrip.mediaRefs.single.isVideo, isFalse);
      expect(roundTrip.ivs['spe'], 31);
    });

    test('UserDex persists event fields with backward-compatible defaults', () {
      final legacy = UserDex.fromMap({'id': 'd1', 'title': 'Legacy', 'region': 'kalos'});
      expect(legacy.includeEvents, isFalse);
      expect(legacy.eventRegions, isEmpty);
      expect(legacy.eventCategories, isEmpty);
      expect(legacy.eventTypes, isEmpty);
      expect(legacy.eventViewMode, 'by_event');

      final dex = UserDex(
        id: 'ev1',
        title: 'Event Dex',
        region: 'event_dex',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        includeEvents: true,
        eventRegions: const ['EU', 'GLOBAL'],
        eventCategories: const ['MAIN_GEN9', 'HOME'],
        eventTypes: const ['WIFI', 'HOME_GIFT'],
        eventViewMode: 'by_pokemon',
        isShinyDex: false,
      );
      final fromJson = UserDex.fromJson(dex.toJson());
      expect(fromJson.includeEvents, isTrue);
      expect(fromJson.eventRegions, ['EU', 'GLOBAL']);
      expect(fromJson.eventCategories, ['MAIN_GEN9', 'HOME']);
      expect(fromJson.eventTypes, ['WIFI', 'HOME_GIFT']);
      expect(fromJson.eventViewMode, 'by_pokemon');

      final fromMap = UserDex.fromMap(dex.toMap());
      expect(fromMap.includeEvents, isTrue);
      expect(fromMap.eventRegions, ['EU', 'GLOBAL']);
      expect(fromMap.eventViewMode, 'by_pokemon');
    });
  });

  group('DB Migration V14 -> V15 -> V14 -> V15, DAOs & CloudSync', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('pkscope_event_core_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('migration is idempotent and downgrade-safe without data loss', () async {
      final dbPath = p.join(tempDir.path, 'user_data.sqlite');
      // Create v14 database
      var db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 14,
          onCreate: DatabaseMigrator.createUserDataTables,
        ),
      );
      await db.insert('user_dexes', {
        'id': 'existing_dex',
        'title': 'Existing',
        'region': 'kanto',
        'include_genders': 0,
        'include_regional': 0,
        'include_mega': 0,
        'include_gmax': 0,
        'include_other': 0,
        'is_shiny_dex': 0,
      });
      await db.close();

      // Upgrade V14 -> V15
      db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 15,
          onUpgrade: DatabaseMigrator.upgradeUserDataTables,
          onDowngrade: DatabaseMigrator.downgradeUserDataTables,
          onOpen: DatabaseMigrator.ensureUserDataIndexes,
        ),
      );
      final cols = (await db.rawQuery("PRAGMA table_info('user_dexes')"))
          .map((r) => r['name'].toString())
          .toSet();
      expect(cols, containsAll([
        'include_events',
        'event_regions',
        'event_categories',
        'event_types',
        'event_view_mode',
      ]));

      final instDao = EventInstanceDao(() async => db);
      await instDao.saveInstance(const EventInstance(
        id: 'i1',
        dexId: 'existing_dex',
        eventId: 'g6_mew',
        language: 'GER',
        createdAt: 10,
        updatedAt: 20,
      ));
      await db.close();

      // Downgrade V15 -> V14
      db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 14,
          onDowngrade: DatabaseMigrator.downgradeUserDataTables,
        ),
      );
      expect((await db.query('user_dexes')).single['id'], 'existing_dex');
      expect((await db.query('event_instances')).single['id'], 'i1');
      await db.close();

      // Re-upgrade V14 -> V15
      db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 15,
          onUpgrade: DatabaseMigrator.upgradeUserDataTables,
          onDowngrade: DatabaseMigrator.downgradeUserDataTables,
          onOpen: DatabaseMigrator.ensureUserDataIndexes,
        ),
      );
      expect((await db.query('event_instances')).length, 1);
      final idxs = (await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='index' AND tbl_name='event_instances'",
      ))
          .map((r) => r['name'].toString())
          .toSet();
      expect(idxs, contains('idx_event_instances_dex_event'));
      await db.close();
    });

    test('EventDistributionDao tolerates missing table and supports live overlay + clear', () async {
      final dbPath = p.join(tempDir.path, 'legacy_pokedex.sqlite');
      final db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            await db.execute('CREATE TABLE pokemon (id INTEGER PRIMARY KEY)');
          },
        ),
      );
      final dao = EventDistributionDao(() async => db);
      expect(await dao.getAllEvents(), isEmpty);

      dao.applyLiveOverlay([
        EventDistribution.fromMap({
          'event_id': 'live_1',
          'pokemon_id': 1007,
          'generation': 9,
          'category': 'MAIN_GEN9',
          'region_code': 'GLOBAL',
          'distribution_type': 'WIFI',
          'title_en': 'Live Koraidon',
          'lifecycle_status': 'active',
        }),
      ]);
      expect((await dao.getAllEvents()).map((e) => e.eventId), ['live_1']);

      dao.clearLiveOverlay();
      expect(await dao.getAllEvents(), isEmpty);
      await db.close();
    });

    test('CloudSyncDao exports and merges event_instances cleanly', () async {
      final db1 = await databaseFactoryFfi.openDatabase(
        p.join(tempDir.path, 'u1.sqlite'),
        options: OpenDatabaseOptions(
          version: 15,
          onCreate: DatabaseMigrator.createUserDataTables,
        ),
      );
      final db2 = await databaseFactoryFfi.openDatabase(
        p.join(tempDir.path, 'u2.sqlite'),
        options: OpenDatabaseOptions(
          version: 15,
          onCreate: DatabaseMigrator.createUserDataTables,
        ),
      );
      final dao1 = EventInstanceDao(() async => db1);
      await dao1.saveInstance(const EventInstance(
        id: 'inst_sync',
        dexId: 'd1',
        eventId: 'g9_lucario',
        language: 'GER',
        notes: 'First',
        createdAt: 100,
        updatedAt: 200,
      ));
      final sync1 = CloudSyncDao(() async => db1);
      final sync2 = CloudSyncDao(() async => db2);
      final exported = await sync1.exportCloudSyncData();
      expect((exported['event_instances'] as List).length, 1);

      await sync2.mergeCloudSyncData(exported);
      final dao2 = EventInstanceDao(() async => db2);
      final merged = await dao2.getAllInstances();
      expect(merged.single.notes, 'First');

      // Ensure unknown remote columns don't break merge
      final futurePayload = jsonDecode(jsonEncode(exported)) as Map<String, dynamic>;
      (futurePayload['event_instances'] as List).first['future_col'] = 'ignored';
      (futurePayload['event_instances'] as List).first['updated_at'] = 300;
      (futurePayload['event_instances'] as List).first['notes'] = 'Updated';
      await sync2.mergeCloudSyncData(futurePayload);
      expect((await dao2.getAllInstances()).single.notes, 'Updated');

      await db1.close();
      await db2.close();
    });

    test('EventFeedService caches overlay and resets cleanly', () async {
      final service = EventFeedService(databaseDirectory: tempDir.path);
      final sampleJson = jsonEncode({
        'schema_version': 1,
        'content_hash': 'h1',
        'events': [
          {
            'event_id': 'live_ev',
            'pokemon_id': 25,
            'generation': 9,
            'category': 'MAIN_GEN9',
            'region_code': 'GLOBAL',
            'distribution_type': 'WIFI',
            'title_en': 'Live Pikachu',
            'lifecycle_status': 'active',
          },
        ],
      });
      await service.saveCacheRaw(sampleJson);
      final cached = await service.loadCachedEvents();
      expect(cached.single.eventId, 'live_ev');

      await service.clearCache();
      expect(await service.loadCachedEvents(), isEmpty);
      expect(() => EventFeedService.validateFeedUri(Uri.parse('http://example.com/events.json')), throwsA(isA<FormatException>()));
      service.dispose();
    });

    test('EventDistribution shiny helpers and shinyOnly filter', () {
      const guaranteed = EventDistribution(
        eventId: 'ev_g',
        pokemonId: 374,
        generation: 6,
        category: 'MAIN_GEN6',
        regionCode: 'GLOBAL',
        distributionType: 'WIFI',
        titleEn: 'Shiny Beldum',
        shinyType: 'guaranteed_shiny',
      );
      const possible = EventDistribution(
        eventId: 'ev_p',
        pokemonId: 385,
        generation: 3,
        category: 'SPINOFF',
        regionCode: 'EU',
        distributionType: 'SPINOFF_TRANSFER',
        titleEn: 'Channel Jirachi',
        shinyType: 'shiny_possible',
      );
      const locked = EventDistribution(
        eventId: 'ev_l',
        pokemonId: 151,
        generation: 6,
        category: 'MAIN_GEN6',
        regionCode: 'EU',
        distributionType: 'SERIAL_CODE',
        titleEn: '20th Mew',
        shinyType: 'shiny_locked',
      );

      expect(guaranteed.isShinyLocked, isFalse);
      expect(guaranteed.isShinyEligible, isTrue);
      expect(possible.isShinyLocked, isFalse);
      expect(possible.isShinyEligible, isTrue);
      expect(locked.isShinyLocked, isTrue);
      expect(locked.isShinyEligible, isFalse);

      expect(guaranteed.matchesFilters(shinyOnly: true), isTrue);
      expect(possible.matchesFilters(shinyOnly: true), isTrue);
      expect(locked.matchesFilters(shinyOnly: true), isFalse);
      expect(locked.matchesFilters(shinyOnly: false), isTrue);
    });

    test('UserDexDao.deleteUserDex soft-deletes event_instances for that dex only', () async {
      final dbPath = p.join(tempDir.path, 'delete_dex_events.sqlite');
      final db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 15,
          onCreate: DatabaseMigrator.createUserDataTables,
          onOpen: DatabaseMigrator.ensureUserDataIndexes,
        ),
      );
      final userDexDao = UserDexDao(() async => db);
      final instanceDao = EventInstanceDao(() async => db);
      try {
        await userDexDao.saveUserDexWithPokemon(
          UserDex(
            id: 'dex_a',
            title: 'Dex A',
            region: 'event_dex',
            includeGenders: false,
            includeRegional: false,
            includeMega: false,
            includeGMax: false,
            includeOther: false,
            isShinyDex: false,
          ),
        );
        await userDexDao.saveUserDexWithPokemon(
          UserDex(
            id: 'dex_b',
            title: 'Dex B',
            region: 'event_dex',
            includeGenders: false,
            includeRegional: false,
            includeMega: false,
            includeGMax: false,
            includeOther: false,
            isShinyDex: false,
          ),
        );
        await instanceDao.saveInstance(const EventInstance(
          id: 'inst_a1',
          dexId: 'dex_a',
          eventId: 'ev_1',
          language: 'GER',
        ));
        await instanceDao.saveInstance(const EventInstance(
          id: 'inst_b1',
          dexId: 'dex_b',
          eventId: 'ev_1',
          language: 'ENG',
        ));

        await userDexDao.deleteUserDex('dex_a');

        final active = await instanceDao.getAllInstances();
        expect(active.map((i) => i.id).toList(), ['inst_b1']);

        final all = await instanceDao.getAllInstances(includeDeleted: true);
        final deletedA = all.singleWhere((i) => i.id == 'inst_a1');
        final keptB = all.singleWhere((i) => i.id == 'inst_b1');
        expect(deletedA.deletedAt, greaterThan(0));
        expect(keptB.deletedAt, 0);
      } finally {
        await db.close();
      }
    });
  });
}
