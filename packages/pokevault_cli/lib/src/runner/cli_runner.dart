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

  String? explicitDbDir;
  var globalJson = false;
  var globalNoColor = false;
  var globalOffline = false;
  var showVersion = false;

  try {
    final pre = preParser.parse(_extractLeadingOptions(args));
    explicitDbDir = pre['db-dir'] as String?;
    globalJson = pre['json'] as bool;
    globalNoColor = pre['no-color'] as bool;
    globalOffline = pre['offline'] as bool;
    showVersion = pre['version'] as bool;
  } catch (_) {
    // Let CommandRunner produce clean usage errors
  }

  if (showVersion && !args.contains('help')) {
    outSink.writeln('${AppIdentity.cliCommand} ${AppIdentity.appVersion}');
    return 0;
  }

  final dbDir = CoreDatabasePathHelper.resolveDatabaseDirectory(
    overrideDirectory: explicitDbDir,
  );
  final config = await CliConfig.loadFromDirectory(dbDir);
  if (config.defaultOutputJson) globalJson = true;

  // Separate leading global flags from command tokens before alias expansion
  final (leadingFlags, commandTokens) = _splitGlobalFlags(args);
  final expandedCommandTokens = config.resolveCommandArgs(commandTokens);
  final effectiveArgs = [...leadingFlags, ...expandedCommandTokens];

  late final PokeVaultCommandRunner runner;
  final builtInNames = <String>{
    'status',
    'dex',
    'folder',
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
      final nestedConfig = await CliConfig.loadFromDirectory(dbDir);
      final resolved = nestedConfig.resolveCommandArgs(nestedTokens);
      try {
        return await runner.run(resolved) ?? 0;
      } catch (e) {
        errSink.writeln('Error: $e');
        return 1;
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

List<String> _extractLeadingOptions(List<String> args) {
  final out = <String>[];
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '--db-dir' && i + 1 < args.length) {
      out.addAll([a, args[i + 1]]);
      i++;
    } else if (a.startsWith('--db-dir=') ||
        a == '--json' ||
        a == '--no-color' ||
        a == '--offline' ||
        a == '--version' ||
        a == '-v') {
      out.add(a);
    }
  }
  return out;
}

(List<String>, List<String>) _splitGlobalFlags(List<String> args) {
  final leading = <String>[];
  var idx = 0;
  while (idx < args.length) {
    final a = args[idx];
    if (a == '--db-dir' && idx + 1 < args.length) {
      leading.addAll([a, args[idx + 1]]);
      idx += 2;
      continue;
    }
    if (a.startsWith('--db-dir=') ||
        a == '--json' ||
        a == '--no-color' ||
        a == '--offline') {
      leading.add(a);
      idx++;
      continue;
    }
    break;
  }
  return (leading, args.sublist(idx));
}
