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
    tempDir = await Directory.systemTemp.createTemp('pkscope_shiny_timer_cli_');
    final coreDb = CoreDatabaseService(databaseDirectory: tempDir.path);
    await coreDb.userDatabase;
    await coreDb.shinyHuntDao.saveShinyHunt(ShinyHunt(
      id: 'cli-timer-1',
      title: 'CLI Timer Hunt',
      pokemonId: 25,
      pokemonName: 'Pikachu',
      game: 'Scarlet',
      generation: 9.0,
      method: 'Wild',
      baseOdds: 4096.0,
      totalTimeSeconds: 3661,
      status: 'active',
      createdAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
      updatedAt: DateTime.now().toUtc(),
      timerStartedAt: DateTime.now().toUtc(),
      lastInteractionAt: DateTime.now().toUtc(),
    ));
    await coreDb.close();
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

  test('shiny list shows Time column with formatted elapsed duration', () async {
    final (code, out, err) = await runCli(['shiny', 'list']);
    expect(code, 0, reason: err);
    expect(out, contains('Time'));
    expect(out, contains('01:01:'));
  });

  test('shiny pause, resume, and complete update timer_started_at and pause_history', () async {
    final (cPause, outPause, errPause) = await runCli(['shiny', 'pause', 'cli-timer-1', '--json']);
    expect(cPause, 0, reason: errPause);
    final paused = jsonDecode(outPause) as Map<String, dynamic>;
    expect(paused['status'], 'paused');
    expect(paused['timer_started_at'], isNull);
    final pauseHistory1 = jsonDecode(paused['pause_history'] as String) as List;
    expect(pauseHistory1, hasLength(1));
    expect((pauseHistory1.first as Map)['resumed_at'], isNull);

    final (cResume, outResume, errResume) = await runCli(['shiny', 'resume', 'cli-timer-1', '--json']);
    expect(cResume, 0, reason: errResume);
    final resumed = jsonDecode(outResume) as Map<String, dynamic>;
    expect(resumed['status'], 'active');
    expect(resumed['timer_started_at'], isNotNull);
    final pauseHistory2 = jsonDecode(resumed['pause_history'] as String) as List;
    expect(pauseHistory2, hasLength(1));
    expect((pauseHistory2.first as Map)['resumed_at'], isNotNull);

    final (cDone, outDone, errDone) = await runCli(['shiny', 'complete', 'cli-timer-1', '--json']);
    expect(cDone, 0, reason: errDone);
    final done = jsonDecode(outDone) as Map<String, dynamic>;
    expect(done['status'], 'completed');
    expect(done['timer_started_at'], isNull);
    expect(done['completed_at'], isNotNull);
  });

  test('DataGateway.addShinyPhase updates lastInteractionAt and timerStartedAt on active hunt', () async {
    final oldTime = DateTime.now().toUtc().subtract(const Duration(minutes: 15));
    final coreDb = CoreDatabaseService(databaseDirectory: tempDir.path);
    await coreDb.userDatabase;
    await coreDb.shinyHuntDao.saveShinyHunt(ShinyHunt(
      id: 'cli-timer-phase',
      title: 'CLI Phase Hunt',
      pokemonId: 25,
      pokemonName: 'Pikachu',
      game: 'Scarlet',
      generation: 9.0,
      method: 'Wild',
      baseOdds: 4096.0,
      currentEncounters: 12,
      status: 'active',
      createdAt: oldTime,
      updatedAt: oldTime,
      timerStartedAt: null,
      lastInteractionAt: oldTime,
    ));
    await coreDb.close();

    final beforeMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final (code, out, err) = await runCli([
      'shiny',
      'phase',
      '--id',
      'cli-timer-phase',
      '--pokemon',
      '19',
      '--json',
    ]);
    expect(code, 0, reason: err);
    final updated = jsonDecode(out) as Map<String, dynamic>;
    expect(updated['phase'], 2);
    expect(updated['timer_started_at'], isNotNull);
    expect((updated['last_interaction_at'] as num).toInt(), greaterThanOrEqualTo(beforeMs));
  });
}
