import 'dart:convert';
import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:pokevault_core/pokevault_core.dart';
import 'package:universal_io/io.dart';
import '../render/cli_table.dart';
import '../shell/interactive_shell.dart';
import 'cli_commands.dart';

class StatusCommand extends BaseCliCommand {
  @override
  final name = 'status';
  @override
  final description = 'Show active connection mode (Live GUI API vs Direct SQLite WAL) and summary.';
  StatusCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final s = await gw.getStatus();
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(s);
    } else {
      ctx.out.writeln('${s['app']} v${s['version']} [${s['mode']}]');
      ctx.out.writeln('Dexes: ${s['dexCount']}  |  Active Hunts: ${s['activeHuntCount']}');
    }
    return 0;
  });
}

class ExportCommand extends BaseCliCommand {
  @override
  final name = 'export';
  @override
  final description = 'Export Dexes and Shiny Hunts as JSON or CSV.';
  ExportCommand(super.ctx) {
    argParser
      ..addOption('format', abbr: 'f', defaultsTo: 'json', allowed: ['json', 'csv'], help: 'Export format.')
      ..addOption('out', abbr: 'o', help: 'Optional output file path.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final format = argResults!['format'] as String;
    final data = await gw.exportData(format: format);
    final outPath = argResults!['out'] as String?;
    final content = format == 'csv'
        ? (data['content']?.toString() ?? '')
        : '${const JsonEncoder.withIndent('  ').convert(data)}\n';

    if (outPath != null && outPath.isNotEmpty) {
      final file = File(outPath);
      await file.parent.create(recursive: true);
      await file.writeAsString(content);
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson({'exported': true, 'path': file.path, 'format': format});
      } else {
        ctx.out.writeln('Exported $format backup to ${file.path}');
      }
      return 0;
    }

    ctx.out.write(content);
    return 0;
  });
}

class SyncCommand extends BaseCliCommand {
  @override
  final name = 'sync';
  @override
  final description = 'Trigger Google Drive cloud synchronization via running desktop GUI.';
  SyncCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final res = await gw.triggerSync();
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(res);
    } else {
      ctx.out.writeln('Cloud sync triggered.');
    }
    return 0;
  });
}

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
    final ballMult = switch (ball) {
      'master' => 255.0,
      'ultra' => 2.0,
      'great' => 1.5,
      'quick' => 5.0,
      'dusk' => 3.0,
      _ => 1.0,
    };
    final status = (r['status'] as String).toLowerCase();
    final statusMult = switch (status) {
      'sleep' || 'freeze' => 2.5,
      'para' || 'burn' || 'poison' => 1.5,
      _ => 1.0,
    };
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

class ConfigCommand extends Command<int> {
  @override
  final name = 'config';
  @override
  final description = 'View and edit persistent CLI/TUI settings (languages, TUI style, flags).';

  ConfigCommand(CliContext ctx) {
    addSubcommand(_ConfigListCommand(ctx));
    addSubcommand(_ConfigGetCommand(ctx));
    addSubcommand(_ConfigSetCommand(ctx));
  }
}

class _ConfigListCommand extends Command<int> {
  @override
  final name = 'list';
  @override
  final description = 'Show all configuration values.';
  final CliContext ctx;
  _ConfigListCommand(this.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final cfg = await CliConfig.loadFromDirectory(ctx.databaseDirectory);
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(cfg.toJson());
    } else {
      final map = cfg.toJson();
      ctx.out.writeln(
        CliTable.render(
          headers: const ['Key', 'Value'],
          rows: [
            for (final e in map.entries) [e.key, '${e.value}'],
          ],
          useColor: ctx.useColor,
        ),
      );
    }
    return 0;
  }
}

class _ConfigGetCommand extends Command<int> {
  @override
  final name = 'get';
  @override
  final description = 'Get a single configuration value.';
  final CliContext ctx;
  _ConfigGetCommand(this.ctx);

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: config get <key>');
      return 64;
    }
    final cfg = await CliConfig.loadFromDirectory(ctx.databaseDirectory);
    final key = rest.first;
    final val = switch (key) {
      'tui.style' || 'tuiStyle' => cfg.tuiStyle.id,
      'tui.mouse' || 'tuiMouseEnabled' => '${cfg.tuiMouseEnabled}',
      'tui.pixelArt' || 'tuiPixelArtEnabled' => '${cfg.tuiPixelArtEnabled}',
      'tui.pixelArtMode' || 'tuiPixelArtMode' => cfg.tuiPixelArtMode.id,
      'ui.language' || 'uiLanguage' => cfg.uiLanguage,
      'pokemon.language' || 'pokemonLanguage' => cfg.pokemonLanguage,
      'output.json' || 'defaultOutputJson' => '${cfg.defaultOutputJson}',
      _ => null,
    };
    if (val == null) {
      ctx.err.writeln('Unknown config key "$key".');
      return 1;
    }
    ctx.out.writeln(val);
    return 0;
  }
}

class _ConfigSetCommand extends Command<int> {
  @override
  final name = 'set';
  @override
  final description = 'Set a configuration value.';
  final CliContext ctx;
  _ConfigSetCommand(this.ctx);

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.length < 2) {
      ctx.err.writeln('Usage: config set <key> <value>');
      return 64;
    }
    final key = rest[0];
    final val = rest[1];
    final cfg = await CliConfig.loadFromDirectory(ctx.databaseDirectory);

    switch (key) {
      case 'tui.style' || 'tuiStyle':
        cfg.tuiStyle = TuiStyle.fromId(val);
      case 'tui.mouse' || 'tuiMouseEnabled':
        cfg.tuiMouseEnabled = val.toLowerCase() == 'true';
      case 'tui.pixelArt' || 'tuiPixelArtEnabled':
        cfg.tuiPixelArtEnabled = val.toLowerCase() == 'true';
      case 'tui.pixelArtMode' || 'tuiPixelArtMode':
        cfg.tuiPixelArtMode = TuiPixelArtMode.fromId(val);
      case 'ui.language' || 'uiLanguage':
        cfg.uiLanguage = val;
      case 'pokemon.language' || 'pokemonLanguage':
        cfg.pokemonLanguage = val;
      case 'output.json' || 'defaultOutputJson':
        cfg.defaultOutputJson = val.toLowerCase() == 'true';
      default:
        ctx.err.writeln('Unknown config key "$key".');
        return 1;
    }

    await cfg.saveToDirectory(ctx.databaseDirectory);
    ctx.out.writeln('Saved $key = $val');
    return 0;
  }
}

class AliasCommand extends Command<int> {
  @override
  final name = 'alias';
  @override
  final description = 'Create, list, or remove custom command aliases (with collision protection).';

  AliasCommand(CliContext ctx) {
    addSubcommand(_AliasListCommand(ctx));
    addSubcommand(_AliasAddCommand(ctx));
    addSubcommand(_AliasRemoveCommand(ctx));
  }
}

class _AliasListCommand extends Command<int> {
  @override
  final name = 'list';
  @override
  final description = 'List configured aliases.';
  final CliContext ctx;
  _AliasListCommand(this.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final cfg = await CliConfig.loadFromDirectory(ctx.databaseDirectory);
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson({'aliases': cfg.aliases});
    } else if (cfg.aliases.isEmpty) {
      ctx.out.writeln('No custom aliases configured.');
    } else {
      ctx.out.writeln(
        CliTable.render(
          headers: const ['Alias', 'Command'],
          rows: [
            for (final e in cfg.aliases.entries) [e.key, e.value],
          ],
          useColor: ctx.useColor,
        ),
      );
    }
    return 0;
  }
}

class _AliasAddCommand extends Command<int> {
  @override
  final name = 'add';
  @override
  final description = 'Add a custom alias: alias add <name> <target command...>';
  final CliContext ctx;
  _AliasAddCommand(this.ctx) {
    argParser.addFlag('force', abbr: 'f', defaultsTo: false, help: 'Overwrite existing alias.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.length < 2) {
      ctx.err.writeln('Usage: alias add <name> <target command...>');
      return 64;
    }
    final cfg = await CliConfig.loadFromDirectory(ctx.databaseDirectory);
    cfg.addAlias(
      rest[0],
      rest.sublist(1).join(' '),
      ctx.builtInCommands,
      overwrite: argResults!['force'] as bool,
    );
    await cfg.saveToDirectory(ctx.databaseDirectory);
    ctx.out.writeln('Added alias "${rest[0]}" -> "${cfg.aliases[rest[0]]}"');
    return 0;
  }
}

class _AliasRemoveCommand extends Command<int> {
  @override
  final name = 'remove';
  @override
  final description = 'Remove a custom alias.';
  final CliContext ctx;
  _AliasRemoveCommand(this.ctx);

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: alias remove <name>');
      return 64;
    }
    final cfg = await CliConfig.loadFromDirectory(ctx.databaseDirectory);
    final removed = cfg.removeAlias(rest.first);
    if (!removed) {
      ctx.err.writeln('Alias "${rest.first}" does not exist.');
      return 1;
    }
    await cfg.saveToDirectory(ctx.databaseDirectory);
    ctx.out.writeln('Removed alias "${rest.first}".');
    return 0;
  }
}

class ShellCommand extends Command<int> {
  @override
  final name = 'shell';
  @override
  final description = 'Start an interactive PokéVault command console (REPL).';
  final CliContext ctx;
  ShellCommand(this.ctx);

  @override
  Future<int> run() => InteractiveShell(ctx).run();
}

class GuiCommand extends Command<int> {
  @override
  final name = 'gui';
  @override
  final description = 'Launch the ${AppIdentity.appName} desktop GUI application.';
  final CliContext ctx;
  GuiCommand(this.ctx);

  @override
  Future<int> run() => _launchSibling(
    ctx,
    Platform.isWindows ? AppIdentity.guiWindowsExe : AppIdentity.guiLinuxBin,
    fallbackHint: 'flutter run',
  );
}

class TuiCommand extends Command<int> {
  @override
  final name = 'tui';
  @override
  final description = 'Launch the ${AppIdentity.appName} Terminal User Interface (TUI).';
  final CliContext ctx;
  TuiCommand(this.ctx);

  @override
  Future<int> run() => _launchSibling(
    ctx,
    Platform.isWindows ? '${AppIdentity.tuiCommand}.exe' : AppIdentity.tuiCommand,
    fallbackHint: 'dart run packages/pokevault_tui/bin/pokevault_tui.dart',
    inheritStdio: true,
  );
}

Future<int> _launchSibling(
  CliContext ctx,
  String binaryName, {
  required String fallbackHint,
  bool inheritStdio = false,
}) async {
  final envBinDir = Platform.environment['POKEVAULT_BIN_DIR']?.trim() ?? '';
  final exeDir = File(Platform.resolvedExecutable).parent.path;
  final searchDirs = <String>[
    if (envBinDir.isNotEmpty) envBinDir,
    exeDir,
  ];
  File? candidate;
  for (final dir in searchDirs) {
    final f = File(p.join(dir, binaryName));
    if (f.existsSync()) {
      candidate = f;
      break;
    }
  }
  if (candidate == null) {
    final exeBase = p.basename(Platform.resolvedExecutable).toLowerCase();
    final isDevDart = exeBase == 'dart' || exeBase == 'dart.exe';
    ctx.err.writeln(
      isDevDart
          ? 'Could not find "$binaryName" (running via Dart SDK). '
                'Set POKEVAULT_BIN_DIR or run in dev mode: $fallbackHint'
          : 'Could not find "$binaryName" in ${searchDirs.join(', ')}. '
                'In dev mode run: $fallbackHint',
    );
    return 1;
  }
  if (inheritStdio) {
    final proc = await Process.start(
      candidate.path,
      ['--db-dir', ctx.databaseDirectory],
      mode: ProcessStartMode.inheritStdio,
    );
    return proc.exitCode;
  }
  await Process.start(
    candidate.path,
    const [],
    mode: ProcessStartMode.detached,
  );
  ctx.out.writeln('Launched $binaryName.');
  return 0;
}

class InstallPathCommand extends Command<int> {
  @override
  final name = 'install-path';
  @override
  final description = 'Add the PokéVault CLI/TUI directory to your user PATH.';
  final CliContext ctx;
  InstallPathCommand(this.ctx) {
    argParser.addFlag('dry-run', defaultsTo: false, help: 'Preview PATH changes without modifying system settings.');
  }

  @override
  Future<int> run() async {
    final res = await PathInstaller.installToUserPath(
      PathInstaller.defaultBinDirectory(),
      dryRun: argResults!['dry-run'] as bool,
    );
    if (res.success) {
      ctx.out.writeln(res.message);
      return 0;
    }
    ctx.err.writeln(res.message);
    return 1;
  }
}

class UninstallPathCommand extends Command<int> {
  @override
  final name = 'uninstall-path';
  @override
  final description = 'Remove the PokéVault CLI/TUI directory from your user PATH.';
  final CliContext ctx;
  UninstallPathCommand(this.ctx) {
    argParser.addFlag('dry-run', defaultsTo: false, help: 'Preview PATH removal without modifying system settings.');
  }

  @override
  Future<int> run() async {
    final res = await PathInstaller.uninstallFromUserPath(
      PathInstaller.defaultBinDirectory(),
      dryRun: argResults!['dry-run'] as bool,
    );
    if (res.success) {
      ctx.out.writeln(res.message);
      return 0;
    }
    ctx.err.writeln(res.message);
    return 1;
  }
}

class CompletionCommand extends Command<int> {
  @override
  final name = 'completion';
  @override
  final description = 'Generate shell autocompletion script (powershell, bash, zsh).';
  final CliContext ctx;

  CompletionCommand(this.ctx);

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: completion <powershell|bash|zsh>');
      return 64;
    }
    final shell = rest.first.trim().toLowerCase();
    final topCommands = (runner?.commands.keys.toList() ?? ctx.builtInCommands.toList())
      ..sort();
    final subcommandMap = <String, List<String>>{};
    final runnerCmds = runner?.commands ?? const <String, Command<int>>{};
    for (final cmdName in topCommands) {
      final sub = runnerCmds[cmdName]?.subcommands.keys.toList() ?? const <String>[];
      if (sub.isNotEmpty) {
        subcommandMap[cmdName] = [...sub]..sort();
      }
    }
    final cmdList = topCommands.join(' ');

    switch (shell) {
      case 'powershell' || 'pwsh':
        final psTop = topCommands.map((c) => "'$c'").join(', ');
        final psSubEntries = subcommandMap.entries
            .map((e) => "    '${e.key}' = @(${e.value.map((s) => "'$s'").join(', ')})")
            .join('\n');
        ctx.out.writeln('''
Register-ArgumentCompleter -Native -CommandName ${AppIdentity.cliCommand} -ScriptBlock {
  param(\$wordToComplete, \$commandAst, \$cursorPosition)
  \$topCommands = @($psTop)
  \$subcommands = @{
$psSubEntries
  }
  \$tokens = @(\$commandAst.CommandElements | ForEach-Object { \$_.Extent.Text })
  \$candidates = if (\$tokens.Count -ge 2 -and \$subcommands.ContainsKey(\$tokens[1])) {
    \$subcommands[\$tokens[1]]
  } else {
    \$topCommands
  }
  \$candidates | Where-Object { \$_ -like "\$wordToComplete*" } | ForEach-Object {
    [System.Management.Automation.CompletionResult]::new(\$_, \$_, 'ParameterValue', \$_)
  }
}''');
        return 0;
      case 'bash':
        final bashCases = subcommandMap.entries
            .map((e) => '      ${e.key})\n        COMPREPLY=( \$(compgen -W "${e.value.join(' ')}" -- "\$cur") )\n        return 0\n        ;;')
            .join('\n');
        ctx.out.writeln('''
_${AppIdentity.cliCommand}_completions() {
  local cur="\${COMP_WORDS[COMP_CWORD]}"
  local prev="\${COMP_WORDS[1]:-}"
  if [[ \$COMP_CWORD -ge 2 ]]; then
    case "\$prev" in
$bashCases
    esac
  fi
  COMPREPLY=( \$(compgen -W "$cmdList" -- "\$cur") )
}
complete -F _${AppIdentity.cliCommand}_completions ${AppIdentity.cliCommand}''');
        return 0;
      case 'zsh':
        final zshCases = subcommandMap.entries
            .map((e) => '        ${e.key}) local -a sub; sub=(${e.value.join(' ')}); _describe "subcommand" sub ;;')
            .join('\n');
        ctx.out.writeln('''
#compdef ${AppIdentity.cliCommand}
_${AppIdentity.cliCommand}() {
  local -a commands
  commands=($cmdList)
  if (( CURRENT == 2 )); then
    _describe 'command' commands
    return
  fi
  if (( CURRENT >= 3 )); then
    case "\$words[2]" in
$zshCases
    esac
  fi
}
compdef _${AppIdentity.cliCommand} ${AppIdentity.cliCommand}''');
        return 0;
      default:
        ctx.err.writeln('Unsupported shell "$shell". Expected: powershell, bash, zsh.');
        return 64;
    }
  }
}
