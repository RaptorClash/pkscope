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
    tempDir = await Directory.systemTemp.createTemp('pkscope_target_odds_cli_');
    final coreDb = CoreDatabaseService(databaseDirectory: tempDir.path);
    await coreDb.userDatabase;
    await coreDb.shinyHuntDao.saveShinyHunt(
      ShinyHunt(
        id: 'unown-cli-1',
        title: 'Unown Collection',
        pokemonId: 201,
        pokemonName: 'Unown',
        game: 'HeartGold / SoulSilver',
        generation: 4.0,
        method: 'Wild',
        baseOdds: 8192.0,
        currentEncounters: 250,
        targetForms: const ['a', 'b', 'c'],
        status: 'active',
        createdAt: DateTime.utc(2026, 12, 28),
        updatedAt: DateTime.utc(2026, 12, 28),
      ),
    );
    await coreDb.shinyHuntDao.saveShinyHunt(
      ShinyHunt(
        id: 'sinistea-cli-1',
        title: 'Sinistea Antique',
        pokemonId: 854,
        pokemonName: 'Sinistea',
        game: 'Sword',
        generation: 8.0,
        method: 'Wild',
        baseOdds: 4096.0,
        currentEncounters: 50,
        targetForms: const ['antique'],
        status: 'active',
        createdAt: DateTime.utc(2026, 12, 28),
        updatedAt: DateTime.utc(2026, 12, 28),
      ),
    );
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

  test('shiny list shows Odds column with dual odds and JSON effective_target_odds', () async {
    final (code, out, err) = await runCli(['shiny', 'list']);
    expect(code, 0, reason: err);
    expect(out, contains('Odds'));
    expect(out, contains('1:409600'));
    expect(out, contains('1:4096'));

    final (jCode, jOut, jErr) = await runCli(['shiny', 'list', '--json']);
    expect(jCode, 0, reason: jErr);
    final decoded = jsonDecode(jOut) as Map<String, dynamic>;
    final hunts = (decoded['hunts'] as List).cast<Map<String, dynamic>>();
    final sinistea = hunts.firstWhere((h) => h['id'] == 'sinistea-cli-1');
    expect((sinistea['effective_target_odds'] as num).round(), 409600);
  });

  test('shiny phase --form --check-off removes caught form from target_forms', () async {
    final (code, out, err) = await runCli([
      'shiny',
      'phase',
      '--id',
      'unown-cli-1',
      '--pokemon',
      '201',
      '--form',
      'a',
      '--check-off',
      '--json',
    ]);
    expect(code, 0, reason: err);
    final decoded = jsonDecode(out) as Map<String, dynamic>;
    final rawForms = decoded['target_forms'];
    final forms = rawForms is String ? jsonDecode(rawForms) as List : rawForms as List;
    expect(forms, ['b', 'c']);
    expect(decoded['phase'], 2);
  });
}
