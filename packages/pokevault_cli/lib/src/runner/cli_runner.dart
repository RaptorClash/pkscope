import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:universal_io/io.dart';
import '../commands/cli_commands.dart';
import '../commands/system_commands.dart';
import '../gateway/data_gateway.dart';

/// Executes the PokéVault CLI with alias expansion, global flags, and clean exit codes.
Future<int> runPokeVaultCli(
  List<String> args, {
  StringSink? out,
  StringSink? err,
  Stream<String>? inputLines,
}) async {
  final outSink = out ?? stdout;
  final errSink = err ?? stderr;

  final preParser = ArgParser(allowTrailingOptions: true)
    ..addFlag('json', negatable: false)
    ..addFlag('no-color', negatable: false)
    ..addFlag('offline', negatable: false)
    ..addOption('db-dir')
    ..addFlag('version', abbr: 'v', negatable: false);

  final (initialGlobalFlags, initialCommandTokens) = _extractGlobalFlags(args);

  String? explicitDbDir;
  var globalJson = false;
  var globalNoColor = false;
  var globalOffline = false;
  var showVersion = false;

  try {
    final pre = preParser.parse(initialGlobalFlags);
    explicitDbDir = pre['db-dir'] as String?;
    globalJson = pre['json'] as bool;
    globalNoColor = pre['no-color'] as bool;
    globalOffline = pre['offline'] as bool;
    showVersion = pre['version'] as bool;
  } catch (_) {
    // Let CommandRunner produce clean usage errors
  }

  if (showVersion && !initialCommandTokens.contains('help')) {
    outSink.writeln('${AppIdentity.cliCommand} ${AppIdentity.appVersion}');
    return 0;
  }

  final dbDir = CoreDatabasePathHelper.resolveDatabaseDirectory(
    overrideDirectory: explicitDbDir,
  );
  final config = await CliConfig.loadFromDirectory(dbDir);
  if (config.defaultOutputJson) globalJson = true;

  final expandedCommandTokens = config.resolveCommandArgs(initialCommandTokens);
  final (expandedGlobalFlags, finalCommandTokens) = _extractGlobalFlags(
    expandedCommandTokens,
  );
  if (expandedGlobalFlags.contains('--json')) globalJson = true;
  if (expandedGlobalFlags.contains('--no-color')) globalNoColor = true;
  if (expandedGlobalFlags.contains('--offline')) globalOffline = true;

  final effectiveArgs = [
    ...initialGlobalFlags,
    ...expandedGlobalFlags,
    ...finalCommandTokens,
  ];

  late final PokeVaultCommandRunner runner;
  final builtInNames = <String>{
    'status',
    'dex',
    'folder',
    'info',
    'search',
    'mark',
    'shiny',
    'calc',
    'guide',
    'tracker',
    'export',
    'sync',
    'config',
    'alias',
    'shell',
    'gui',
    'tui',
    'install-path',
    'uninstall-path',
    'completion',
    'help',
  };

  final ctx = CliContext(
    openGateway: () => DataGateway.open(
      databaseDirectory: dbDir,
      forceOffline: globalOffline,
    ),
    databaseDirectory: dbDir,
    out: outSink,
    err: errSink,
    isJson: () => globalJson,
    isNoColor: () => globalNoColor,
    builtInCommands: builtInNames,
    inputLines: inputLines,
    dispatchNested: (nestedTokens) async {
      final prevJson = globalJson;
      final prevNoColor = globalNoColor;
      final prevOffline = globalOffline;
      try {
        final (nestedFlags, nestedCmd) = _extractGlobalFlags(nestedTokens);
        final nestedConfig = await CliConfig.loadFromDirectory(dbDir);
        final resolvedRaw = nestedConfig.resolveCommandArgs(nestedCmd);
        final (resolvedFlags, finalNestedCmd) = _extractGlobalFlags(resolvedRaw);
        final allFlags = [...nestedFlags, ...resolvedFlags];
        if (allFlags.contains('--json')) globalJson = true;
        if (allFlags.contains('--no-color')) globalNoColor = true;
        if (allFlags.contains('--offline')) globalOffline = true;
        return await runner.run(finalNestedCmd) ?? 0;
      } catch (e) {
        errSink.writeln('Error: $e');
        return 1;
      } finally {
        globalJson = prevJson;
        globalNoColor = prevNoColor;
        globalOffline = prevOffline;
      }
    },
  );

  runner = PokeVaultCommandRunner(ctx, outSink: outSink, errSink: errSink);

  try {
    return (await runner.run(effectiveArgs)) ?? 0;
  } on UsageException catch (e) {
    errSink.writeln(e.message);
    errSink.writeln(e.usage);
    return 64;
  } catch (e) {
    errSink.writeln('Error: $e');
    return 1;
  }
}

class PokeVaultCommandRunner extends CommandRunner<int> {
  final StringSink outSink;
  final StringSink errSink;

  PokeVaultCommandRunner(
    CliContext ctx, {
    required this.outSink,
    required this.errSink,
  }) : super(
         AppIdentity.cliCommand,
         '${AppIdentity.appName} CLI & Live Automation Tool (v${AppIdentity.appVersion})',
       ) {
    argParser
      ..addFlag('json', negatable: false, help: 'Emit machine-readable JSON output.')
      ..addFlag('no-color', negatable: false, help: 'Disable ANSI colors.')
      ..addFlag('offline', negatable: false, help: 'Force direct SQLite WAL mode instead of Live GUI API.')
      ..addOption('db-dir', help: 'Override portable database directory.')
      ..addFlag('version', abbr: 'v', negatable: false, help: 'Print version and exit.');

    addCommand(StatusCommand(ctx));
    addCommand(DexCommand(ctx));
    addCommand(FolderCommand(ctx));
    addCommand(InfoCommand(ctx));
    addCommand(SearchCommand(ctx));
    addCommand(MarkCommand(ctx));
    addCommand(ShinyCommand(ctx));
    addCommand(CalcCommand(ctx));
    addCommand(GuideCommand(ctx));
    addCommand(TrackerCommand(ctx));
    addCommand(ExportCommand(ctx));
    addCommand(SyncCommand(ctx));
    addCommand(ConfigCommand(ctx));
    addCommand(AliasCommand(ctx));
    addCommand(ShellCommand(ctx));
    addCommand(GuiCommand(ctx));
    addCommand(TuiCommand(ctx));
    addCommand(InstallPathCommand(ctx));
    addCommand(UninstallPathCommand(ctx));
    addCommand(CompletionCommand(ctx));
  }

  @override
  void printUsage() {
    outSink.writeln(usage);
  }
}

/// Extracts global CLI flags from anywhere before `--` so trailing flags
/// like `pokevault dex list --json` work reliably alongside alias expansion.
(List<String>, List<String>) _extractGlobalFlags(List<String> args) {
  final globalFlags = <String>[];
  final remaining = <String>[];
  var idx = 0;
  var pastEndOfOptions = false;
  while (idx < args.length) {
    final a = args[idx];
    if (pastEndOfOptions) {
      remaining.add(a);
      idx++;
      continue;
    }
    if (a == '--') {
      pastEndOfOptions = true;
      remaining.add(a);
      idx++;
      continue;
    }
    if (a == '--db-dir' && idx + 1 < args.length) {
      globalFlags.addAll([a, args[idx + 1]]);
      idx += 2;
      continue;
    }
    if (a.startsWith('--db-dir=') ||
        a == '--json' ||
        a == '--no-color' ||
        a == '--offline' ||
        a == '--version' ||
        a == '-v') {
      globalFlags.add(a);
      idx++;
      continue;
    }
    remaining.add(a);
    idx++;
  }
  return (globalFlags, remaining);
}
