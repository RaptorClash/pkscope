import '../render/cli_table.dart';
import 'cli_commands.dart';

class InfoCommand extends BaseCliCommand {
  @override
  final name = 'info';
  @override
  final description = 'Show detailed metadata for a Pokémon by ID or name (any language).';

  InfoCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: info <pokemonId|name>');
      return 64;
    }
    return withGateway((gw) async {
      final info = await gw.getPokemonInfo(rest.join(' '));
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson(info);
        return 0;
      }
      final idStr = '#${info['id'].toString().padLeft(4, '0')}';
      final eggGroups = (info['eggGroups'] as List?)?.join(', ') ?? '-';
      ctx.out.writeln('$idStr ${info['nameEn']} (${info['nameDe']})');
      ctx.out.writeln(
        CliTable.render(
          headers: const ['Attribute', 'Value'],
          rows: [
            ['Catch Rate', '${info['captureRate']}'],
            ['Egg Groups', eggGroups.isEmpty ? '-' : eggGroups],
            ['Weight', '${info['weight']} kg'],
            ['Base Speed', '${info['speed']}'],
            ['Gender Rate', '${info['genderRate']}'],
          ],
          useColor: ctx.useColor,
        ),
      );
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
  final description =
      'Mark one or more Pokémon (or ID ranges like 1-10) as caught, uncaught, shiny, or alpha inside a Dex.';

  MarkCommand(super.ctx) {
    argParser
      ..addOption('dex', abbr: 'd', help: 'Target Dex ID (or pass as 1st positional arg).')
      ..addOption('pokemon', abbr: 'p', help: 'Pokémon ID/name or range (or pass 1+ positional args).')
      ..addFlag('caught', defaultsTo: true, help: 'Mark caught (use --no-caught to unmark).')
      ..addFlag('shiny', defaultsTo: false, help: 'Mark shiny (use --no-shiny to unmark).')
      ..addFlag('alpha', defaultsTo: false, help: 'Mark alpha.')
      ..addOption('form', defaultsTo: 'normal', help: 'Form name (e.g. normal, alola, mega).')
      ..addOption('gender', help: 'Optional gender suffix (m or f).')
      ..addFlag('sync', defaultsTo: true, help: 'Auto-sync linked Dexes (use --no-sync to disable).')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  static List<String> _expandTokens(List<String> rawTokens) {
    final rangePattern = RegExp(r'^#?(\d+)-#?(\d+)$');
    final out = <String>[];
    for (final token in rawTokens) {
      final m = rangePattern.firstMatch(token.trim());
      if (m != null) {
        final start = int.parse(m.group(1)!);
        final end = int.parse(m.group(2)!);
        if (start <= 0 || end < start || (end - start + 1) > 1025) {
          throw FormatException(
            'Invalid ID range "$token" (expected start..end within 1..1025 and start <= end).',
          );
        }
        for (var id = start; id <= end; id++) {
          out.add('$id');
        }
      } else {
        out.add(token);
      }
    }
    return out;
  }

  @override
  Future<int> run() async {
    final results = argResults!;
    final rest = results.rest;
    final dexOpt = results['dex'] as String?;
    final pokeOpt = results['pokemon'] as String?;
    final hasDexOpt = dexOpt != null && dexOpt.trim().isNotEmpty;
    final hasPokeOpt = pokeOpt != null && pokeOpt.trim().isNotEmpty;

    final dexId = hasDexOpt
        ? dexOpt.trim()
        : (rest.isNotEmpty ? rest[0] : null);
    final rawTokens = <String>[
      if (hasPokeOpt) pokeOpt.trim(),
      ...?(hasDexOpt ? rest : (rest.length > 1 ? rest.sublist(1) : null)),
    ];

    if (dexId == null || dexId.isEmpty || rawTokens.isEmpty) {
      ctx.err.writeln(
        'Usage: mark <dexId> <pokemonToken|start-end>... [options] (or --dex <dexId> --pokemon <token>)',
      );
      return 64;
    }

    final List<String> expandedTokens;
    try {
      expandedTokens = _expandTokens(rawTokens);
    } on FormatException catch (e) {
      ctx.err.writeln(e.message);
      return 64;
    }

    final caught = results.wasParsed('caught') ? (results['caught'] as bool) : true;
    final shiny = results.wasParsed('shiny') ? (results['shiny'] as bool) : null;
    final alpha = results.wasParsed('alpha') ? (results['alpha'] as bool) : null;
    final form = results['form'] as String;
    final gender = results['gender'] as String?;
    final propagateSync = results['sync'] as bool;

    return withGateway((gw) async {
      if (expandedTokens.length == 1) {
        final res = await gw.markPokemon(
          dexId: dexId,
          pokemonToken: expandedTokens.first,
          caught: caught,
          shiny: shiny,
          alpha: alpha,
          form: form,
          gender: gender,
          propagateSync: propagateSync,
        );
        if (ctx.isJson() || (results['json'] == true)) {
          ctx.writeJson(res);
        } else {
          final synced = (res['syncedDexIds'] as List?) ?? const [];
          final syncSuffix = synced.isNotEmpty
              ? ' (synced: ${synced.join(', ')})'
              : '';
          ctx.out.writeln(
            'Updated ${res['uniqueId']} in ${res['dexId']} -> caught=${res['isCaught']}, shiny=${res['isShiny']}, alpha=${res['isAlpha']}$syncSuffix',
          );
        }
        return 0;
      }

      final updated = <Map<String, dynamic>>[];
      for (final token in expandedTokens) {
        updated.add(
          await gw.markPokemon(
            dexId: dexId,
            pokemonToken: token,
            caught: caught,
            shiny: shiny,
            alpha: alpha,
            form: form,
            gender: gender,
            propagateSync: propagateSync,
          ),
        );
      }
      if (ctx.isJson() || (results['json'] == true)) {
        ctx.writeJson({'dexId': dexId, 'count': updated.length, 'updated': updated});
      } else {
        ctx.out.writeln('Updated ${updated.length} entries in $dexId.');
      }
      return 0;
    });
  }
}
