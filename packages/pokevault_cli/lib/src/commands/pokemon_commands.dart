import '../render/cli_table.dart';
import 'cli_commands.dart';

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
      'Mark a Pokémon as caught, uncaught, shiny, or alpha inside a Dex (mark <dexId> <pokemonToken>).';

  MarkCommand(super.ctx) {
    argParser
      ..addOption('dex', abbr: 'd', help: 'Target Dex ID (or pass as 1st positional arg).')
      ..addOption('pokemon', abbr: 'p', help: 'Pokémon ID or name (or pass as 2nd positional arg).')
      ..addFlag('caught', defaultsTo: true, help: 'Mark caught (use --no-caught to unmark).')
      ..addFlag('shiny', defaultsTo: false, help: 'Mark shiny (use --no-shiny to unmark).')
      ..addFlag('alpha', defaultsTo: false, help: 'Mark alpha.')
      ..addOption('form', defaultsTo: 'normal', help: 'Form name (e.g. normal, alola, mega).')
      ..addOption('gender', help: 'Optional gender suffix (m or f).')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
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
    final pokemonToken = hasPokeOpt
        ? pokeOpt.trim()
        : (hasDexOpt
              ? (rest.isNotEmpty ? rest[0] : null)
              : (rest.length > 1 ? rest[1] : null));

    if (dexId == null || dexId.isEmpty || pokemonToken == null || pokemonToken.isEmpty) {
      ctx.err.writeln(
        'Usage: mark <dexId> <pokemonToken> [options] (or --dex <dexId> --pokemon <pokemonToken>)',
      );
      return 64;
    }

    return withGateway((gw) async {
      final res = await gw.markPokemon(
        dexId: dexId,
        pokemonToken: pokemonToken,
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
}
