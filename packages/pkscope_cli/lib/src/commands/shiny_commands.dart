import 'package:args/command_runner.dart';
import 'package:pkscope_core/pkscope_core.dart';
import '../render/cli_table.dart';
import 'cli_commands.dart';

class ShinyCommand extends Command<int> {
  @override
  final name = 'shiny';
  @override
  final description = 'Manage Shiny Hunts and live encounter counters.';

  ShinyCommand(CliContext ctx) {
    addSubcommand(_ShinyListCommand(ctx));
    addSubcommand(_ShinyCreateCommand(ctx));
    addSubcommand(_ShinyIncCommand(ctx));
    addSubcommand(_ShinyPhaseCommand(ctx));
    addSubcommand(_ShinyPauseCommand(ctx));
    addSubcommand(_ShinyResumeCommand(ctx));
    addSubcommand(_ShinyCompleteCommand(ctx));
    addSubcommand(_ShinyDeleteCommand(ctx));
  }
}

class _ShinyListCommand extends BaseCliCommand {
  @override
  final name = 'list';
  @override
  final description = 'List all Shiny Hunts.';
  _ShinyListCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final hunts = await gw.listShinyHunts();
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson({'hunts': hunts});
      return 0;
    }
    if (hunts.isEmpty) {
      ctx.out.writeln('No Shiny Hunts found.');
      return 0;
    }
    ctx.out.writeln(
      CliTable.render(
        headers: const ['ID', 'Title', 'Pokémon', 'Odds', 'Phase', 'Encounters', 'Time', 'Status'],
        rows: [
          for (final h in hunts)
            [
              '${h['id']}',
              '${h['title']}',
              '#${h['pokemon_id']} ${h['pokemon_name']}',
              () {
                final base = ((h['base_odds'] as num?)?.toDouble() ?? 4096.0).round();
                final eff = ((h['effective_target_odds'] as num?)?.toDouble() ??
                        ShinyTargetOddsHelper.effectiveTargetOdds(ShinyHunt.fromMap(h)))
                    .round();
                return eff != base ? '1:$eff (1:$base)' : '1:$base';
              }(),
              '${h['phase']}',
              '${h['current_encounters']}',
              ShinyHunt.formatElapsedDuration(
                ShinyHunt.fromMap(h).effectiveTotalTimeSeconds(),
              ),
              '${h['status']}',
            ],
        ],
        useColor: ctx.useColor,
      ),
    );
    return 0;
  });
}

class _ShinyCreateCommand extends BaseCliCommand {
  @override
  final name = 'create';
  @override
  final description = 'Start a new Shiny Hunt.';
  _ShinyCreateCommand(super.ctx) {
    argParser
      ..addOption('pokemon', abbr: 'p', mandatory: true, help: 'Target Pokémon ID or name.')
      ..addOption('title', help: 'Optional hunt title.')
      ..addOption('game', defaultsTo: 'Scarlet', help: 'Game edition.')
      ..addOption('gen', defaultsTo: '9.0', help: 'Generation number.')
      ..addOption('method', defaultsTo: 'Wild', help: 'Hunting method.')
      ..addOption('odds', defaultsTo: '4096', help: 'Base odds denominator (e.g. 4096, 8192).')
      ..addOption('step', defaultsTo: '1', help: 'Increment step size.')
      ..addOption('gender', allowed: ['any', 'male', 'female'], defaultsTo: 'any', help: 'Target gender.')
      ..addFlag('cute-charm', defaultsTo: false, help: 'Use Cute Charm (Gen 4-8 wild, 66.7% target gender).')
      ..addOption('forms', help: 'Comma-separated target form names (single or collection hunt).')
      ..addOption('form-odds', help: 'Optional custom form probability (e.g. 0.25 or 25%).')
      ..addFlag('charm', defaultsTo: false, help: 'Shiny Charm active.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  static double? _parseFormOdds(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final s = raw.trim().replaceAll(',', '.');
    final isPct = s.endsWith('%');
    final val = double.tryParse(isPct ? s.substring(0, s.length - 1) : s);
    if (val == null || !val.isFinite || val <= 0) return null;
    final normalized = isPct ? (val / 100.0) : (val > 1.0 && val <= 100.0 ? val / 100.0 : val);
    return (normalized > 0.0 && normalized <= 1.0) ? normalized : null;
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final r = argResults!;
    final rawForms = r['forms'] as String?;
    final forms = rawForms != null && rawForms.trim().isNotEmpty
        ? rawForms.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
        : const <String>[];
    final gender = r['gender'] as String?;
    final created = await gw.createShinyHunt(
      pokemonToken: r['pokemon'] as String,
      title: r['title'] as String?,
      game: r['game'] as String,
      generation: double.tryParse(r['gen'] as String) ?? 9.0,
      method: r['method'] as String,
      baseOdds: double.tryParse(r['odds'] as String) ?? 4096.0,
      charm: r['charm'] as bool,
      step: int.tryParse(r['step'] as String) ?? 1,
      targetGender: (gender == 'male' || gender == 'female') ? gender : null,
      useCuteCharm: r['cute-charm'] as bool,
      targetForms: forms,
      customFormProbability: _parseFormOdds(r['form-odds'] as String?),
    );
    if (ctx.isJson() || (r['json'] == true)) {
      ctx.writeJson(created);
    } else {
      ctx.out.writeln('Started Shiny Hunt "${created['title']}" (${created['id']}).');
    }
    return 0;
  });
}

class _ShinyIncCommand extends BaseCliCommand {
  @override
  final name = 'inc';
  @override
  final description = 'Increment a Shiny Hunt encounter counter (supports multi-emulator instance IDs).';
  _ShinyIncCommand(super.ctx) {
    argParser
      ..addOption('id', help: 'Target Hunt ID (required when multiple hunts are active).')
      ..addOption('instance', help: 'Optional emulator instance ID (e.g. emu_1).')
      ..addOption('step', defaultsTo: '1', help: 'Encounter delta (can be negative to undo).')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final r = argResults!;
    final step = int.tryParse(r['step'] as String) ?? 1;
    final updated = await gw.incrementShinyHunt(
      huntId: r['id'] as String?,
      instanceId: r['instance'] as String?,
      step: step,
    );
    if (ctx.isJson() || (r['json'] == true)) {
      ctx.writeJson(updated);
    } else {
      ctx.out.writeln(
        '${updated['title']}: ${updated['current_encounters']} encounters (Phase ${updated['phase']})',
      );
    }
    return 0;
  });
}

class _ShinyPhaseCommand extends BaseCliCommand {
  @override
  final name = 'phase';
  @override
  final description = 'Log a phase shiny and advance the hunt to the next phase.';
  _ShinyPhaseCommand(super.ctx) {
    argParser
      ..addOption('id', mandatory: true, help: 'Target Hunt ID.')
      ..addOption('pokemon', abbr: 'p', mandatory: true, help: 'Phase shiny Pokémon ID or name.')
      ..addOption('form', help: 'Optional form name caught during this phase.')
      ..addFlag('check-off', defaultsTo: false, help: 'Remove --form from remaining target_forms (collection hunt).')
      ..addOption('encounters', help: 'Optional explicit encounter count for this phase.')
      ..addFlag('caught', defaultsTo: false, help: 'Also mark the phase shiny as caught in target Dex.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final r = argResults!;
    final updated = await gw.addShinyPhase(
      huntId: r['id'] as String,
      pokemonToken: r['pokemon'] as String,
      caughtFormName: r['form'] as String?,
      removeFromTargetForms: r['check-off'] as bool,
      encounters: r['encounters'] != null ? int.tryParse(r['encounters'] as String) : null,
      caught: r['caught'] as bool,
    );
    if (ctx.isJson() || (r['json'] == true)) {
      ctx.writeJson(updated);
    } else {
      ctx.out.writeln('Logged phase shiny! Now on Phase ${updated['phase']} (Encounters reset to 0).');
    }
    return 0;
  });
}

class _ShinyPauseCommand extends BaseCliCommand {
  @override
  final name = 'pause';
  @override
  final description = 'Pause an active Shiny Hunt.';
  _ShinyPauseCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: shiny pause <huntId>');
      return 64;
    }
    return withGateway((gw) async {
      final res = await gw.setShinyHuntStatus(rest.first, 'paused');
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson(res);
      } else {
        ctx.out.writeln('Paused hunt ${res['id']}.');
      }
      return 0;
    });
  }
}

class _ShinyResumeCommand extends BaseCliCommand {
  @override
  final name = 'resume';
  @override
  final description = 'Resume a paused Shiny Hunt.';
  _ShinyResumeCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: shiny resume <huntId>');
      return 64;
    }
    return withGateway((gw) async {
      final res = await gw.setShinyHuntStatus(rest.first, 'active');
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson(res);
      } else {
        ctx.out.writeln('Resumed hunt ${res['id']}.');
      }
      return 0;
    });
  }
}

class _ShinyCompleteCommand extends BaseCliCommand {
  @override
  final name = 'complete';
  @override
  final description = 'Mark a Shiny Hunt as completed.';
  _ShinyCompleteCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: shiny complete <huntId>');
      return 64;
    }
    return withGateway((gw) async {
      final res = await gw.completeShinyHunt(rest.first);
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson(res);
      } else {
        ctx.out.writeln('Completed hunt ${res['id']}.');
      }
      return 0;
    });
  }
}

class _ShinyDeleteCommand extends BaseCliCommand {
  @override
  final name = 'delete';
  @override
  final description = 'Delete a Shiny Hunt by ID.';
  _ShinyDeleteCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: shiny delete <huntId>');
      return 64;
    }
    return withGateway((gw) async {
      await gw.deleteShinyHunt(rest.first);
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson({'deleted': true, 'id': rest.first});
      } else {
        ctx.out.writeln('Deleted hunt ${rest.first}.');
      }
      return 0;
    });
  }
}
