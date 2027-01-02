import 'package:args/command_runner.dart';
import '../render/cli_table.dart';
import 'cli_commands.dart';

class DexCommand extends Command<int> {
  @override
  final name = 'dex';
  @override
  final description = 'Manage user Pokédex trackers (list, show, create, rename, delete).';

  DexCommand(CliContext ctx) {
    addSubcommand(_DexListCommand(ctx));
    addSubcommand(_DexShowCommand(ctx));
    addSubcommand(_DexMissingCommand(ctx));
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

class _DexMissingCommand extends BaseCliCommand {
  @override
  final name = 'missing';
  @override
  final description = 'List missing Pokémon (or missing Shinies) in a Pokédex.';

  _DexMissingCommand(super.ctx) {
    argParser
      ..addFlag('shiny', defaultsTo: false, help: 'Show missing Shiny Pokémon instead of caught.')
      ..addOption('limit', defaultsTo: '50', help: 'Max entries to display (0 = all).')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: dex missing <dexId> [--shiny] [--limit 50]');
      return 64;
    }
    final shiny = argResults!['shiny'] as bool;
    final limit = int.tryParse(argResults!['limit'] as String) ?? 50;
    return withGateway((gw) async {
      final data = await gw.listMissingDexEntries(
        rest.first,
        shiny: shiny,
        limit: limit,
      );
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson(data);
        return 0;
      }
      final items = (data['missing'] as List).cast<Map<String, dynamic>>();
      final modeLabel = shiny ? 'Shiny' : 'Caught';
      ctx.out.writeln(
        '${data['title']} (${data['dexId']}) — $modeLabel: ${data['presentCount']}/${data['totalCount']}, Missing: ${data['missingCount']}',
      );
      if (items.isEmpty) {
        ctx.out.writeln('All entries complete!');
        return 0;
      }
      ctx.out.writeln(
        CliTable.render(
          headers: const ['ID', 'UniqueID', 'Name'],
          rows: [
            for (final e in items)
              ['#${e['id'].toString().padLeft(4, '0')}', '${e['uniqueId']}', '${e['name']}'],
          ],
          useColor: ctx.useColor,
        ),
      );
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
      ..addFlag('trades', defaultsTo: false, help: 'Include in-game trade Pokémon.')
      ..addFlag('gifts', defaultsTo: false, help: 'Include gift Pokémon.')
      ..addFlag('glitch', defaultsTo: false, help: 'Include glitch Pokémon.')
      ..addFlag('underleveled', defaultsTo: false, help: 'Include underleveled Pokémon.')
      ..addFlag('include-events', defaultsTo: false, help: 'Include Event Pokémon.')
      ..addOption('folder', defaultsTo: 'root', help: 'Target folder ID (defaults to root).')
      ..addOption('event-regions', help: 'Comma-separated event regions (e.g. EU,GLOBAL).')
      ..addOption('event-categories', help: 'Comma-separated event categories (e.g. MAIN_GEN9,HOME).')
      ..addOption('event-types', help: 'Comma-separated event types (e.g. WIFI,SERIAL_CODE).')
      ..addOption('special-games', help: 'Comma-separated canonical game keys for trades_dex/gifts_dex/underleveled_dex (e.g. rby,sv,za).')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    List<String> splitCsv(String? raw) => (raw ?? '')
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final created = await gw.createDex(
      title: argResults!['name'] as String,
      region: argResults!['region'] as String,
      isShinyDex: argResults!['shiny'] as bool,
      includeGenders: argResults!['genders'] as bool,
      includeRegional: argResults!['regional'] as bool,
      includeMega: argResults!['mega'] as bool,
      includeGMax: argResults!['gmax'] as bool,
      includeOther: argResults!['other'] as bool,
      includeTrades: argResults!['trades'] as bool,
      includeGifts: argResults!['gifts'] as bool,
      includeGlitch: argResults!['glitch'] as bool,
      includeUnderleveled: argResults!['underleveled'] as bool,
      includeEvents: (argResults!['include-events'] as bool) ||
          argResults!['region'] == 'event_dex',
      eventRegions: splitCsv(argResults!['event-regions']?.toString()),
      eventCategories: splitCsv(argResults!['event-categories']?.toString()),
      eventTypes: splitCsv(argResults!['event-types']?.toString()),
      specialGames: splitCsv(argResults!['special-games']?.toString()),
      folderId: argResults!['folder'] as String,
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
