import 'package:pkscope_core/pkscope_core.dart';
import 'cli_commands.dart';

class AnalyticsCommand extends BaseCliCommand {
  @override
  final name = 'analytics';

  @override
  final aliases = const ['stats'];

  @override
  final description =
      'Show global collector, Shiny Luck ratio, records, and activity analytics.';

  AnalyticsCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final snapshot = await gw.getGlobalAnalytics();
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(snapshot.toJson());
      return 0;
    }

    final useColor = ctx.useColor;
    String bold(String s) => useColor ? '\x1B[1m$s\x1B[0m' : s;
    String dim(String s) => useColor ? '\x1B[2m$s\x1B[0m' : s;
    String green(String s) => useColor ? '\x1B[32m$s\x1B[0m' : s;
    String yellow(String s) => useColor ? '\x1B[33m$s\x1B[0m' : s;
    String red(String s) => useColor ? '\x1B[31m$s\x1B[0m' : s;

    ctx.out.writeln(bold('PKScope Global Analytics'));
    ctx.out.writeln(dim('========================'));

    if (snapshot.isEmpty) {
      ctx.out.writeln('No dexes or shiny hunts found yet.');
      return 0;
    }

    final c = snapshot.collector;
    final l = snapshot.shinyLuck;
    final a = snapshot.activity;

    ctx.out.writeln('');
    ctx.out.writeln(bold('Collector Overview'));
    if (c.totalCatalogSpeciesCount > 0) {
      ctx.out.writeln(
        '  Species Caught : ${c.uniqueCaughtSpeciesCount} / ${c.totalCatalogSpeciesCount} (${c.speciesCompletionPercent.toStringAsFixed(1)}%)',
      );
      ctx.out.writeln(
        '  Shiny Species  : ${c.uniqueShinySpeciesCount} / ${c.totalCatalogSpeciesCount} (${c.shinySpeciesCompletionPercent.toStringAsFixed(1)}%)',
      );
    } else {
      ctx.out.writeln('  Species Caught : ${c.uniqueCaughtSpeciesCount}');
      ctx.out.writeln('  Shiny Species  : ${c.uniqueShinySpeciesCount}');
    }
    ctx.out.writeln(
      '  Unique Forms   : ${c.uniqueCaughtFormsCount} (Shiny: ${c.uniqueShinyFormsCount}, Alpha: ${c.uniqueAlphaCount})',
    );
    ctx.out.writeln('  Dexes          : ${c.totalDexCount}');

    ctx.out.writeln('');
    ctx.out.writeln(bold('Shiny Luck'));
    ctx.out.writeln(
      '  Hunts          : ${l.completedHuntCount} completed · ${l.activeHuntCount} active · ${l.pausedHuntCount} paused',
    );
    final ratio = l.overallLuckRatio;
    if (ratio != null) {
      final ratioStr = '${ratio.toStringAsFixed(2)}x';
      final colored = ratio < 1.0
          ? green('$ratioStr (Under Odds)')
          : ratio <= 2.0
              ? yellow('$ratioStr (At Odds)')
              : red('$ratioStr (Over Odds)');
      ctx.out.writeln(
        '  Overall Luck   : $colored  (${l.totalRollsCompleted} / ${l.totalExpectedRollsCompleted.round()} expected rolls)',
      );
      if (l.averageHuntLuckRatio != null) {
        ctx.out.writeln(
          '  Avg Hunt Ratio : ${l.averageHuntLuckRatio!.toStringAsFixed(2)}x  [Under: ${l.underOddsCount} | At: ${l.atOddsCount} | Over: ${l.overOddsCount}]',
        );
      }
    } else {
      ctx.out.writeln('  Overall Luck   : n/a (no completed hunts with odds yet)');
    }
    if (l.averageEncountersPerPhase != null) {
      ctx.out.writeln(
        '  Avg Enc/Phase  : ${l.averageEncountersPerPhase!.round()} (${l.totalPhasesCompleted} phases)',
      );
    }
    ctx.out.writeln(
      '  Total Volume   : ${l.totalEncountersAllHunts} encounters · ${ShinyHunt.formatElapsedDuration(l.totalHuntTimeSeconds)}',
    );

    if (l.fastestByEncounters != null ||
        l.longestByEncounters != null ||
        l.luckiestHunt != null ||
        l.unluckiestHunt != null) {
      ctx.out.writeln('');
      ctx.out.writeln(bold('Records'));
      if (l.fastestByEncounters != null) {
        ctx.out.writeln(
          '  Fastest (Enc)  : ${l.fastestByEncounters!.pokemonName} (${l.fastestByEncounters!.totalEncounters})',
        );
      }
      if (l.longestByEncounters != null) {
        ctx.out.writeln(
          '  Longest (Enc)  : ${l.longestByEncounters!.pokemonName} (${l.longestByEncounters!.totalEncounters})',
        );
      }
      if (l.fastestByDuration != null) {
        ctx.out.writeln(
          '  Fastest (Time) : ${l.fastestByDuration!.pokemonName} (${ShinyHunt.formatElapsedDuration(l.fastestByDuration!.totalTimeSeconds)})',
        );
      }
      if (l.longestByDuration != null) {
        ctx.out.writeln(
          '  Longest (Time) : ${l.longestByDuration!.pokemonName} (${ShinyHunt.formatElapsedDuration(l.longestByDuration!.totalTimeSeconds)})',
        );
      }
      if (l.luckiestHunt?.oddsRatio != null) {
        ctx.out.writeln(
          '  Luckiest       : ${l.luckiestHunt!.pokemonName} (${l.luckiestHunt!.oddsRatio!.toStringAsFixed(2)}x)',
        );
      }
      if (l.unluckiestHunt?.oddsRatio != null) {
        ctx.out.writeln(
          '  Unluckiest     : ${l.unluckiestHunt!.pokemonName} (${l.unluckiestHunt!.oddsRatio!.toStringAsFixed(2)}x)',
        );
      }
    }

    if (a.methodBreakdown.isNotEmpty) {
      ctx.out.writeln('');
      ctx.out.writeln(bold('Top Methods'));
      for (final m in a.methodBreakdown.take(5)) {
        ctx.out.writeln(
          '  - ${m.name}: ${m.completedHunts} hunts (avg ${m.averageEncounters.round()} enc)',
        );
      }
    }

    return 0;
  });
}
