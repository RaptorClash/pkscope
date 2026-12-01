import 'package:args/command_runner.dart';
import 'package:pokevault_core/pokevault_core.dart';
import '../render/cli_table.dart';
import 'cli_commands.dart';

class CalcCommand extends Command<int> {
  @override
  final name = 'calc';
  @override
  final description = 'Run PokéVault calculators (catch, breed, odds).';

  CalcCommand(CliContext ctx) {
    addSubcommand(_CalcCatchCommand(ctx));
    addSubcommand(_CalcBreedCommand(ctx));
    addSubcommand(_CalcOddsCommand(ctx));
  }
}

class _CalcCatchCommand extends BaseCliCommand {
  @override
  final name = 'catch';
  @override
  final description = 'Estimate capture probability for a Pokémon.';
  _CalcCatchCommand(super.ctx) {
    argParser
      ..addOption('pokemon', abbr: 'p', mandatory: true, help: 'Pokémon ID or name.')
      ..addOption('ball', abbr: 'b', defaultsTo: 'poke', help: 'Ball type (poke, great, ultra, quick, dusk, master).')
      ..addOption('hp', defaultsTo: '100', help: 'Remaining HP percent (1..100).')
      ..addOption('status', defaultsTo: 'none', allowed: ['none', 'para', 'burn', 'poison', 'sleep', 'freeze'], help: 'Status condition.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final r = argResults!;
    final poke = await gw.resolveSinglePokemon(r['pokemon'] as String);
    final hp = double.tryParse(r['hp'] as String) ?? 100.0;
    final ball = (r['ball'] as String).toLowerCase();
    final ballMult = CoreCalculators.ballMultiplierFor(ball);
    final status = (r['status'] as String).toLowerCase();
    final statusMult = CoreCalculators.statusMultiplierFor(status);
    final chance = CoreCalculators.estimateCatchChancePercent(
      pokemon: poke,
      ballMultiplier: ballMult,
      hpPercent: hp,
      statusMultiplier: statusMult,
    );
    final payload = {
      'pokemonId': poke.id,
      'pokemonName': poke.nameEn,
      'captureRate': poke.captureRate,
      'ball': ball,
      'hpPercent': hp,
      'status': status,
      'catchChancePercent': double.parse(chance.toStringAsFixed(2)),
    };
    if (ctx.isJson() || (r['json'] == true)) {
      ctx.writeJson(payload);
    } else {
      ctx.out.writeln('${poke.nameEn} (#${poke.id}) with $ball ball @ ${hp.toStringAsFixed(0)}% HP: ${payload['catchChancePercent']}%');
    }
    return 0;
  });
}

class _CalcBreedCommand extends BaseCliCommand {
  @override
  final name = 'breed';
  @override
  final description = 'Find shortest shiny breeding chain paths between two Pokémon.';
  _CalcBreedCommand(super.ctx) {
    argParser
      ..addOption('start', mandatory: true, help: 'Starting Pokémon ID or name.')
      ..addOption('target', mandatory: true, help: 'Target Pokémon ID or name.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final r = argResults!;
    final start = await gw.resolveSinglePokemon(r['start'] as String);
    final target = await gw.resolveSinglePokemon(r['target'] as String);
    final catalog = await gw.loadCatalogForCalc();
    final paths = CoreCalculators.findBreedingPaths(
      startId: start.id,
      targetId: target.id,
      allPokemon: catalog,
    );
    final payload = {'startId': start.id, 'targetId': target.id, 'paths': paths};
    if (ctx.isJson() || (r['json'] == true)) {
      ctx.writeJson(payload);
    } else if (paths.isEmpty) {
      ctx.out.writeln('No compatible breeding path found from #${start.id} to #${target.id}.');
    } else {
      for (final chain in paths.take(5)) {
        ctx.out.writeln(chain.map((id) => '#$id').join(' -> '));
      }
    }
    return 0;
  });
}

class _CalcOddsCommand extends Command<int> {
  @override
  final name = 'odds';
  @override
  final description = 'Calculate cumulative shiny probability for given rolls and base odds.';
  final CliContext ctx;
  _CalcOddsCommand(this.ctx) {
    argParser
      ..addOption('odds', defaultsTo: '4096', help: 'Base odds denominator.')
      ..addOption('rolls', mandatory: true, help: 'Number of encounters/rolls.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final odds = double.tryParse(argResults!['odds'] as String) ?? 4096.0;
    final rolls = int.tryParse(argResults!['rolls'] as String) ?? 0;
    final prob = CoreCalculators.shinyProbability(odds, rolls);
    final pct = double.parse((prob * 100.0).toStringAsFixed(2));
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson({'baseOdds': odds, 'rolls': rolls, 'probabilityPercent': pct});
    } else {
      ctx.out.writeln('At $rolls rolls (1:$odds): $pct% cumulative chance');
    }
    return 0;
  }
}

class GuideCommand extends Command<int> {
  @override
  final name = 'guide';
  @override
  final description = 'Browse built-in Shiny Hunting Guides.';

  GuideCommand(CliContext ctx) {
    addSubcommand(_GuideListCommand(ctx));
    addSubcommand(_GuideShowCommand(ctx));
  }
}

class _GuideListCommand extends Command<int> {
  @override
  final name = 'list';
  @override
  final description = 'List all available Shiny Hunting Guides.';
  final CliContext ctx;
  _GuideListCommand(this.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson({'guides': CoreCalculators.shinyGuides});
    } else {
      ctx.out.writeln(
        CliTable.render(
          headers: const ['ID', 'Title', 'Odds'],
          rows: [
            for (final g in CoreCalculators.shinyGuides)
              ['${g['id']}', '${g['title']}', '${g['odds']}'],
          ],
          useColor: ctx.useColor,
        ),
      );
    }
    return 0;
  }
}

class _GuideShowCommand extends Command<int> {
  @override
  final name = 'show';
  @override
  final description = 'Show details for a specific guide ID (e.g. gen1, gen9).';
  final CliContext ctx;
  _GuideShowCommand(this.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: guide show <id>');
      return 64;
    }
    final id = rest.first.toLowerCase();
    final match = CoreCalculators.shinyGuides
        .where((g) => g['id'] == id)
        .firstOrNull;
    if (match == null) {
      ctx.err.writeln('Guide "$id" not found.');
      return 1;
    }
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(match);
    } else {
      ctx.out.writeln('${match['title']}\nOdds: ${match['odds']}\n\n${match['summary']}');
    }
    return 0;
  }
}

class TrackerCommand extends Command<int> {
  @override
  final name = 'tracker';
  @override
  final description = 'Control the Desktop OCR / Auto-Counter tracker on a running GUI.';

  TrackerCommand(CliContext ctx) {
    addSubcommand(_TrackerStatusCommand(ctx));
    addSubcommand(_TrackerWindowsCommand(ctx));
    addSubcommand(_TrackerStartCommand(ctx));
    addSubcommand(_TrackerStopCommand(ctx));
  }
}

class _TrackerStatusCommand extends BaseCliCommand {
  @override
  final name = 'status';
  @override
  final description = 'Show Desktop Tracker status.';
  _TrackerStatusCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }
  @override
  Future<int> run() => withGateway((gw) async {
    final res = await gw.getTrackerStatus();
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(res);
    } else {
      ctx.out.writeln('Tracker running: ${res['running']}');
    }
    return 0;
  });
}

class _TrackerWindowsCommand extends BaseCliCommand {
  @override
  final name = 'windows';
  @override
  final description = 'List detectable emulator/desktop windows via running GUI.';
  _TrackerWindowsCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }
  @override
  Future<int> run() => withGateway((gw) async {
    final res = await gw.listTrackerWindows();
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(res);
    } else {
      final list = res['windows'] as List? ?? const [];
      for (final w in list) {
        ctx.out.writeln('${w['title']} (${w['emulatorType']})');
      }
    }
    return 0;
  });
}

class _TrackerStartCommand extends BaseCliCommand {
  @override
  final name = 'start';
  @override
  final description = 'Start Desktop Tracker via running GUI.';
  _TrackerStartCommand(super.ctx) {
    argParser
      ..addOption('window', help: 'Optional window title.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }
  @override
  Future<int> run() => withGateway((gw) async {
    final res = await gw.startTracker(window: argResults?['window'] as String?);
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(res);
    } else {
      ctx.out.writeln('Tracker: $res');
    }
    return 0;
  });
}

class _TrackerStopCommand extends BaseCliCommand {
  @override
  final name = 'stop';
  @override
  final description = 'Stop Desktop Tracker via running GUI.';
  _TrackerStopCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }
  @override
  Future<int> run() => withGateway((gw) async {
    final res = await gw.stopTracker();
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(res);
    } else {
      ctx.out.writeln('Tracker stopped.');
    }
    return 0;
  });
}
