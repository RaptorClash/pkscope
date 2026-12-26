import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  late Database db;
  late PokemonDao dao;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE matching_balls (
              unique_id TEXT PRIMARY KEY,
              normal_balls TEXT,
              shiny_balls TEXT
            );
          ''');
        },
      ),
    );

    await db.insert('matching_balls', {
      'unique_id': '3_normal',
      'normal_balls': 'nest_ball',
      'shiny_balls': 'dusk_ball',
    });
    await db.insert('matching_balls', {
      'unique_id': '25_normal',
      'normal_balls': 'fast_ball',
      'shiny_balls': 'level_ball',
    });
    await db.insert('matching_balls', {
      'unique_id': '25_alola-cap',
      'normal_balls': 'poke_ball',
      'shiny_balls': 'any_ball',
    });
    await db.insert('matching_balls', {
      'unique_id': '252_normal',
      'normal_balls': 'friend_ball',
      'shiny_balls': 'dive_ball',
    });
    await db.insert('matching_balls', {
      'unique_id': '412_plant',
      'normal_balls': 'nest_ball',
      'shiny_balls': 'dive_ball',
    });
    await db.insert('matching_balls', {
      'unique_id': '521_normal',
      'normal_balls': 'great_ball',
      'shiny_balls': 'ultra_ball',
    });
    await db.insert('matching_balls', {
      'unique_id': '521_f',
      'normal_balls': 'luxury_ball',
      'shiny_balls': 'premier_ball',
    });
    await db.insert('matching_balls', {
      'unique_id': '638_normal',
      'normal_balls': 'dive_ball,heavy_ball',
      'shiny_balls': 'love_ball',
    });
    await db.insert('matching_balls', {
      'unique_id': '668_male',
      'normal_balls': 'repeat_ball',
      'shiny_balls': 'premier_ball',
    });

    dao = PokemonDao(() async => db);
  });

  tearDown(() async {
    await db.close();
  });

  group('PokemonDao.buildMatchingBallLookupCandidates', () {
    test('returns empty list for blank or whitespace input', () {
      expect(PokemonDao.buildMatchingBallLookupCandidates(''), isEmpty);
      expect(PokemonDao.buildMatchingBallLookupCandidates('   '), isEmpty);
    });

    test('strips instance suffix and preserves priority order', () {
      expect(
        PokemonDao.buildMatchingBallLookupCandidates('638_normal__1'),
        equals(['638_normal__1', '638_normal']),
      );
      expect(
        PokemonDao.buildMatchingBallLookupCandidates('25_alola-cap__2'),
        equals(['25_alola-cap__2', '25_alola-cap', '25_normal']),
      );
    });

    test('handles bare numeric id and special obtainable id', () {
      expect(
        PokemonDao.buildMatchingBallLookupCandidates('638'),
        equals(['638', '638_normal']),
      );
      expect(
        PokemonDao.buildMatchingBallLookupCandidates('638_special_gift'),
        equals(['638_special_gift', '638_normal']),
      );
    });

    test('resolves gender suffixes deterministically', () {
      expect(
        PokemonDao.buildMatchingBallLookupCandidates('25_normal_f'),
        equals([
          '25_normal_f',
          '25_f',
          '25_female',
          '25_normal',
        ]),
      );
      expect(
        PokemonDao.buildMatchingBallLookupCandidates('668_m'),
        equals(['668_m', '668_male', '668_normal']),
      );
      expect(
        PokemonDao.buildMatchingBallLookupCandidates('521_female'),
        equals(['521_female', '521_f', '521_normal']),
      );
      expect(
        PokemonDao.buildMatchingBallLookupCandidates('25_alola-cap_f'),
        equals([
          '25_alola-cap_f',
          '25_alola-cap_female',
          '25_alola-cap',
          '25_normal',
        ]),
      );
    });

    test('does not produce wildcard fallback or crash on malformed ids', () {
      expect(
        PokemonDao.buildMatchingBallLookupCandidates('abc'),
        equals(['abc']),
      );
      expect(
        PokemonDao.buildMatchingBallLookupCandidates('__1'),
        equals(['__1']),
      );
    });
  });

  group('PokemonDao.getMatchingBalls fallback resolution', () {
    test('returns exact match and bare numeric fallback', () async {
      final exact = await dao.getMatchingBalls('638_normal');
      expect(exact?['normal'], equals(['dive_ball', 'heavy_ball']));
      expect(exact?['shiny'], equals(['love_ball']));

      final bare = await dao.getMatchingBalls('638');
      expect(bare?['normal'], equals(['dive_ball', 'heavy_ball']));
    });

    test('resolves instance ids (__N)', () async {
      final inst1 = await dao.getMatchingBalls('638_normal__1');
      expect(inst1?['normal'], equals(['dive_ball', 'heavy_ball']));

      final inst12 = await dao.getMatchingBalls('638_normal__12');
      expect(inst12?['normal'], equals(['dive_ball', 'heavy_ball']));

      final capInst = await dao.getMatchingBalls('25_alola-cap__2');
      expect(capInst?['normal'], equals(['poke_ball']));
      expect(capInst?['shiny'], isEmpty);
    });

    test('resolves gender overrides and base fallbacks', () async {
      final overrideShort = await dao.getMatchingBalls('521_f');
      expect(overrideShort?['normal'], equals(['luxury_ball']));

      final overrideLong = await dao.getMatchingBalls('521_female');
      expect(overrideLong?['normal'], equals(['luxury_ball']));

      final pyroarShort = await dao.getMatchingBalls('668_m');
      expect(pyroarShort?['normal'], equals(['repeat_ball']));

      final venusaurM = await dao.getMatchingBalls('3_m');
      expect(venusaurM?['normal'], equals(['nest_ball']));

      final venusaurF = await dao.getMatchingBalls('3_f');
      expect(venusaurF?['normal'], equals(['nest_ball']));

      final pikachuNormalF = await dao.getMatchingBalls('25_normal_f');
      expect(pikachuNormalF?['normal'], equals(['fast_ball']));

      final pikachuCapF = await dao.getMatchingBalls('25_alola-cap_f');
      expect(pikachuCapF?['normal'], equals(['poke_ball']));
    });

    test('resolves special obtainable and glitch forms to base normal', () async {
      final special = await dao.getMatchingBalls('638_special_gift');
      expect(special?['normal'], equals(['dive_ball', 'heavy_ball']));

      final glitch = await dao.getMatchingBalls('252_vc_glitch');
      expect(glitch?['normal'], equals(['friend_ball']));
    });

    test('stops after <id>_normal and returns null if species has no normal row', () async {
      expect(await dao.getMatchingBalls('412'), isNull);
      expect(await dao.getMatchingBalls('412_special_x'), isNull);
      expect(await dao.getMatchingBalls('412_plant'), isNotNull);
    });

    test('handles empty/invalid inputs and cache invalidation', () async {
      expect(await dao.getMatchingBalls(''), isNull);
      expect(await dao.getMatchingBalls('abc'), isNull);
      expect(await dao.getMatchingBalls('__1'), isNull);
      expect(await dao.getMatchingBalls('   '), isNull);

      final first = await dao.getMatchingBalls('638_normal__1');
      expect(first?['normal'], equals(['dive_ball', 'heavy_ball']));

      await db.update(
        'matching_balls',
        {'normal_balls': 'master_ball'},
        where: 'unique_id = ?',
        whereArgs: ['638_normal'],
      );
      final cached = await dao.getMatchingBalls('638_normal__1');
      expect(cached?['normal'], equals(['dive_ball', 'heavy_ball']));

      dao.clearMemoryCache();
      final refreshed = await dao.getMatchingBalls('638_normal__1');
      expect(refreshed?['normal'], equals(['master_ball']));
    });
  });
}
