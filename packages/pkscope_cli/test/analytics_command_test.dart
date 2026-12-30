import 'dart:convert';
import 'dart:io';
import 'package:pkscope_cli/pkscope_cli.dart';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    sqfliteFfiInit();
    tempDir = await Directory.systemTemp.createTemp('pkscope_analytics_cli_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<(int, String, String)> runCli(List<String> args) async {
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runPkScopeCli(
      ['--db-dir', tempDir.path, '--offline', ...args],
      out: out,
      err: err,
    );
    return (code, out.toString(), err.toString());
  }

  test('analytics prints readable empty state on fresh database', () async {
    final (code, out, err) = await runCli(['analytics']);
    expect(code, 0, reason: err);
    expect(out, contains('Analytics'));
    expect(out, contains('No dexes or shiny hunts'));
  });

  test('stats alias emits structured JSON with collector, shinyLuck, and activity', () async {
    final coreDb = CoreDatabaseService(databaseDirectory: tempDir.path);
    await coreDb.userDatabase;
    await coreDb.userDexDao.saveUserDexWithPokemon(
      UserDex(
        id: 'd1',
        title: 'National',
        region: 'national',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        caughtIds: const ['1_normal', '25_normal'],
        shinyIds: const ['25_normal'],
        alphaIds: const ['25_normal'],
      ),
    );
    await coreDb.shinyHuntDao.saveShinyHunt(
      ShinyHunt(
        id: 'h1',
        title: 'Charmander',
        pokemonId: 4,
        pokemonName: 'Charmander',
        game: 'Scarlet',
        generation: 9.0,
        method: 'Masuda',
        baseOdds: 512.0,
        currentEncounters: 256,
        totalTimeSeconds: 900,
        status: 'completed',
        completedAt: DateTime.utc(2026, 3, 10),
        createdAt: DateTime.utc(2026, 3, 1),
        updatedAt: DateTime.utc(2026, 3, 10),
      ),
    );
    await coreDb.close();

    final (code, out, err) = await runCli(['stats', '--json']);
    expect(code, 0, reason: err);
    final decoded = jsonDecode(out) as Map<String, dynamic>;
    expect(decoded['isEmpty'], isFalse);
    final collector = decoded['collector'] as Map<String, dynamic>;
    // 1, 25 from dex + 4 from completed hunt = 3 species; 25 + 4 = 2 shinies
    expect(collector['uniqueCaughtSpeciesCount'], 3);
    expect(collector['uniqueShinySpeciesCount'], 2);
    expect(collector['uniqueAlphaCount'], 1);

    final luck = decoded['shinyLuck'] as Map<String, dynamic>;
    expect(luck['completedHuntCount'], 1);
    expect((luck['overallLuckRatio'] as num).toDouble(), closeTo(0.5, 0.001));
    expect(luck['underOddsCount'], 1);

    final activity = decoded['activity'] as Map<String, dynamic>;
    expect((activity['monthlyBuckets'] as List).length, 12);
    expect((activity['methodBreakdown'] as List).length, 1);

    // Also verify human-readable non-empty output
    final (tCode, tOut, tErr) = await runCli(['analytics', '--no-color']);
    expect(tCode, 0, reason: tErr);
    expect(tOut, contains('0.50x'));
    expect(tOut, contains('Charmander'));
    expect(tOut, contains('Masuda'));
  });
}
