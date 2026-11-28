import 'dart:convert';
import 'package:args/command_runner.dart';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:universal_io/io.dart';
import '../gateway/data_gateway.dart';
import '../render/cli_table.dart';

/// Shared execution context passed to every CLI command.
class CliContext {
  final Future<DataGateway> Function() openGateway;
  final String databaseDirectory;
  final StringSink out;
  final StringSink err;
  final bool Function() isJson;
  final bool Function() isNoColor;
  final Set<String> builtInCommands;
  final Future<int> Function(List<String> args) dispatchNested;
  final Stream<String>? inputLines;

  CliContext({
    required this.openGateway,
    required this.databaseDirectory,
    required this.out,
    required this.err,
    required this.isJson,
    required this.isNoColor,
    required this.builtInCommands,
    required this.dispatchNested,
    this.inputLines,
  });

  bool get useColor =>
      !isNoColor() &&
      !Platform.environment.containsKey(AppIdentity.noColorEnvVar) &&
      (!identical(out, stdout) || stdout.hasTerminal);

  void writeJson(Object data) {
    const encoder = JsonEncoder.withIndent('  ');
    out.writeln(encoder.convert(data));
  }
}

abstract class BaseCliCommand extends Command<int> {
  final CliContext ctx;
  BaseCliCommand(this.ctx);

  Future<int> withGateway(Future<int> Function(DataGateway gw) fn) async {
    final gw = await ctx.openGateway();
    try {
      return await fn(gw);
    } finally {
      await gw.close();
    }
  }
}

class DexCommand extends Command<int> {
  @override
  final name = 'dex';
  @override
  final description = 'Manage user Pokédex trackers (list, show, create, rename, delete).';

  DexCommand(CliContext ctx) {
    addSubcommand(_DexListCommand(ctx));
    addSubcommand(_DexShowCommand(ctx));
    addSubcommand(_DexCreateCommand(ctx));
    addSubcommand(_DexRenameCommand(ctx));
    addSubcommand(_DexDeleteCommand(ctx));
  }
}

class _DexListCommand extends BaseCliCommand {
  @override
  final name = 'list';
  @override
  final description = 'List all user Pokédex trackers.';

  _DexListCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final dexes = await gw.listDexes();
    final jsonOut = ctx.isJson() || (argResults?['json'] == true);
    if (jsonOut) {
      ctx.writeJson({'dexes': dexes});
      return 0;
    }
    if (dexes.isEmpty) {
      ctx.out.writeln('No Dexes found. Create one with: dex create --name "Kanto"');
      return 0;
    }
    ctx.out.writeln(
      CliTable.render(
        headers: const ['ID', 'Title', 'Region', 'Caught', 'Shiny'],
        rows: [
          for (final d in dexes)
            [
              '${d['id']}',
              '${d['title']}',
              '${d['region']}',
              '${(d['caughtIds'] as List?)?.length ?? 0}',
              '${(d['shinyIds'] as List?)?.length ?? 0}',
            ],
        ],
        useColor: ctx.useColor,
      ),
    );
    return 0;
  });
}

class _DexShowCommand extends BaseCliCommand {
  @override
  final name = 'show';
  @override
  final description = 'Show details and entries for a Pokédex by ID.';

  _DexShowCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: dex show <dexId>');
      return 64;
    }
    return withGateway((gw) async {
      final data = await gw.showDex(rest.first);
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson(data);
        return 0;
      }
      final dex = data['dex'] as Map<String, dynamic>;
      ctx.out.writeln('${dex['title']} (${dex['id']}) — Region: ${dex['region']}');
      final entries = data['entries'] as List?;
      if (entries != null) {
        ctx.out.writeln('Entries: ${entries.length}');
      } else {
        ctx.out.writeln('Caught: ${data['caughtCount']} | Shiny: ${data['shinyCount']}');
      }
      return 0;
    });
  }
}

class _DexCreateCommand extends BaseCliCommand {
  @override
  final name = 'create';
  @override
  final description = 'Create a new Pokédex tracker.';

  _DexCreateCommand(super.ctx) {
    argParser
      ..addOption('name', abbr: 'n', mandatory: true, help: 'Title of the new Dex.')
      ..addOption('region', abbr: 'r', defaultsTo: 'national_overall', help: 'Region key (e.g. kanto_regional, national_overall).')
      ..addFlag('shiny', defaultsTo: false, help: 'Enable Shiny Dex mode.')
      ..addFlag('genders', defaultsTo: false, help: 'Track gender differences.')
      ..addFlag('regional', defaultsTo: false, help: 'Include regional forms.')
      ..addFlag('mega', defaultsTo: false, help: 'Include Mega Evolutions.')
      ..addFlag('gmax', defaultsTo: false, help: 'Include Gigantamax forms.')
      ..addFlag('other', defaultsTo: false, help: 'Include other forms.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final created = await gw.createDex(
      title: argResults!['name'] as String,
      region: argResults!['region'] as String,
      isShinyDex: argResults!['shiny'] as bool,
      includeGenders: argResults!['genders'] as bool,
      includeRegional: argResults!['regional'] as bool,
      includeMega: argResults!['mega'] as bool,
      includeGMax: argResults!['gmax'] as bool,
      includeOther: argResults!['other'] as bool,
    );
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(created);
    } else {
      ctx.out.writeln('Created Dex "${created['title']}" (${created['id']}).');
    }
    return 0;
  });
}

class _DexRenameCommand extends BaseCliCommand {
  @override
  final name = 'rename';
  @override
  final description = 'Rename an existing Pokédex.';

  _DexRenameCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.length < 2) {
      ctx.err.writeln('Usage: dex rename <dexId> <newTitle>');
      return 64;
    }
    return withGateway((gw) async {
      final updated = await gw.renameDex(rest[0], rest.sublist(1).join(' '));
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson(updated);
      } else {
        ctx.out.writeln('Renamed Dex ${updated['id']} to "${updated['title']}".');
      }
      return 0;
    });
  }
}

class _DexDeleteCommand extends BaseCliCommand {
  @override
  final name = 'delete';
  @override
  final description = 'Delete a Pokédex by ID.';

  _DexDeleteCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: dex delete <dexId>');
      return 64;
    }
    return withGateway((gw) async {
      await gw.deleteDex(rest.first);
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson({'deleted': true, 'id': rest.first});
      } else {
        ctx.out.writeln('Deleted Dex ${rest.first}.');
      }
      return 0;
    });
  }
}

class FolderCommand extends Command<int> {
  @override
  final name = 'folder';
  @override
  final description = 'Manage Pokédex folders (list, create, delete).';

  FolderCommand(CliContext ctx) {
    addSubcommand(_FolderListCommand(ctx));
    addSubcommand(_FolderCreateCommand(ctx));
    addSubcommand(_FolderDeleteCommand(ctx));
  }
}

class _FolderListCommand extends BaseCliCommand {
  @override
  final name = 'list';
  @override
  final description = 'List all folders and tree structure.';
  _FolderListCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final data = await gw.listFolders();
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(data);
      return 0;
    }
    final folders = data['folders'] as List? ?? const [];
    if (folders.isEmpty) {
      ctx.out.writeln('No folders.');
      return 0;
    }
    ctx.out.writeln(
      CliTable.render(
        headers: const ['ID', 'Title'],
        rows: [
          for (final f in folders) ['${f['id']}', '${f['title']}'],
        ],
        useColor: ctx.useColor,
      ),
    );
    return 0;
  });
}

class _FolderCreateCommand extends BaseCliCommand {
  @override
  final name = 'create';
  @override
  final description = 'Create a new folder.';
  _FolderCreateCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: folder create <title>');
      return 64;
    }
    return withGateway((gw) async {
      final created = await gw.createFolder(rest.join(' '));
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson(created);
      } else {
        ctx.out.writeln('Created folder "${created['title']}" (${created['id']}).');
      }
      return 0;
    });
  }
}

class _FolderDeleteCommand extends BaseCliCommand {
  @override
  final name = 'delete';
  @override
  final description = 'Delete a folder by ID.';
  _FolderDeleteCommand(super.ctx) {
    argParser
      ..addFlag('recursive', defaultsTo: false, help: 'Delete nested items as well.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: folder delete <folderId>');
      return 64;
    }
    return withGateway((gw) async {
      await gw.deleteFolder(
        rest.first,
        recursive: argResults!['recursive'] as bool,
      );
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson({'deleted': true, 'id': rest.first});
      } else {
        ctx.out.writeln('Deleted folder ${rest.first}.');
      }
      return 0;
    });
  }
}

class SearchCommand extends BaseCliCommand {
  @override
  final name = 'search';
  @override
  final description = 'Search Pokémon across National Dex ID and all 9 franchise languages.';

  SearchCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: search <query>');
      return 64;
    }
    return withGateway((gw) async {
      final results = await gw.searchPokemon(rest.join(' '));
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson({'results': results});
        return 0;
      }
      if (results.isEmpty) {
        ctx.out.writeln('No Pokémon matched "${rest.join(' ')}".');
        return 0;
      }
      ctx.out.writeln(
        CliTable.render(
          headers: const ['ID', 'Name', 'DE', 'EN', 'CatchRate'],
          rows: [
            for (final p in results)
              [
                '#${p['id'].toString().padLeft(4, '0')}',
                '${p['name'] ?? p['nameEn']}',
                '${p['nameDe']}',
                '${p['nameEn']}',
                '${p['captureRate']}',
              ],
          ],
          useColor: ctx.useColor,
        ),
      );
      return 0;
    });
  }
}

class MarkCommand extends BaseCliCommand {
  @override
  final name = 'mark';
  @override
  final description = 'Mark a Pokémon as caught, uncaught, shiny, or alpha inside a Dex.';

  MarkCommand(super.ctx) {
    argParser
      ..addOption('dex', abbr: 'd', mandatory: true, help: 'Target Dex ID.')
      ..addOption('pokemon', abbr: 'p', mandatory: true, help: 'Pokémon ID or name (any language).')
      ..addFlag('caught', defaultsTo: true, help: 'Mark caught (use --no-caught to unmark).')
      ..addFlag('shiny', defaultsTo: false, help: 'Mark shiny (use --no-shiny to unmark).')
      ..addFlag('alpha', defaultsTo: false, help: 'Mark alpha.')
      ..addOption('form', defaultsTo: 'normal', help: 'Form name (e.g. normal, alola, mega).')
      ..addOption('gender', help: 'Optional gender suffix (m or f).')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final results = argResults!;
    final res = await gw.markPokemon(
      dexId: results['dex'] as String,
      pokemonToken: results['pokemon'] as String,
      caught: results.wasParsed('caught') ? (results['caught'] as bool) : true,
      shiny: results.wasParsed('shiny') ? (results['shiny'] as bool) : null,
      alpha: results.wasParsed('alpha') ? (results['alpha'] as bool) : null,
      form: results['form'] as String,
      gender: results['gender'] as String?,
    );
    if (ctx.isJson() || (results['json'] == true)) {
      ctx.writeJson(res);
    } else {
      ctx.out.writeln(
        'Updated ${res['uniqueId']} in ${res['dexId']} -> caught=${res['isCaught']}, shiny=${res['isShiny']}, alpha=${res['isAlpha']}',
      );
    }
    return 0;
  });
}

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
        headers: const ['ID', 'Title', 'Pokémon', 'Phase', 'Encounters', 'Status'],
        rows: [
          for (final h in hunts)
            [
              '${h['id']}',
              '${h['title']}',
              '#${h['pokemon_id']} ${h['pokemon_name']}',
              '${h['phase']}',
              '${h['current_encounters']}',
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
      ..addFlag('charm', defaultsTo: false, help: 'Shiny Charm active.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final r = argResults!;
    final created = await gw.createShinyHunt(
      pokemonToken: r['pokemon'] as String,
      title: r['title'] as String?,
      game: r['game'] as String,
      generation: double.tryParse(r['gen'] as String) ?? 9.0,
      method: r['method'] as String,
      baseOdds: double.tryParse(r['odds'] as String) ?? 4096.0,
      charm: r['charm'] as bool,
      step: int.tryParse(r['step'] as String) ?? 1,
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
      ..addOption('id', help: 'Target Hunt ID (defaults to first active hunt).')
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
