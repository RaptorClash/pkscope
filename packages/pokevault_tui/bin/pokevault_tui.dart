import 'dart:async';
import 'dart:io';
import 'package:args/args.dart';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:pokevault_tui/pokevault_tui.dart';

Future<void> main(List<String> args) async {
  final parser = ArgParser()
    ..addFlag('help', abbr: 'h', negatable: false, help: 'Print usage and exit.')
    ..addFlag('version', abbr: 'v', negatable: false, help: 'Print version and exit.')
    ..addFlag('offline', negatable: false, help: 'Force direct SQLite WAL mode instead of Live GUI API.')
    ..addFlag('no-color', negatable: false, help: 'Disable ANSI colors.')
    ..addOption('db-dir', help: 'Override portable database directory.')
    ..addOption('host', help: 'Optional API server host/IP override (e.g. 127.0.0.1).')
    ..addOption('port', help: 'Optional API server port override (e.g. 59123).')
    ..addOption('token', help: 'Optional API Bearer token override.')
    ..addOption('style', allowed: ['modern', 'purist', 'classic', 'high-contrast'], help: 'Override TUI render profile.');

  ArgResults parsed;
  try {
    parsed = parser.parse(args);
  } catch (e) {
    stderr.writeln('Argument error: $e');
    stderr.writeln(parser.usage);
    exit(64);
  }

  if (parsed['help'] as bool) {
    stdout.writeln('${AppIdentity.appName} TUI (v${AppIdentity.appVersion})');
    stdout.writeln('Usage: ${AppIdentity.tuiCommand} [options]\n');
    stdout.writeln(parser.usage);
    exit(0);
  }

  if (parsed['version'] as bool) {
    stdout.writeln('${AppIdentity.tuiCommand} ${AppIdentity.appVersion}');
    exit(0);
  }

  final dbDir = CoreDatabasePathHelper.resolveDatabaseDirectory(
    overrideDirectory: parsed['db-dir'] as String?,
  );
  final noColorEnv = Platform.environment.containsKey(AppIdentity.noColorEnvVar);
  final noColor = (parsed['no-color'] as bool) || noColorEnv;
  final styleStr = parsed['style'] as String?;
  final hostOpt = parsed['host'] as String?;
  final portOpt = int.tryParse((parsed['port'] as String?) ?? '');
  final tokenOpt = parsed['token'] as String?;
  final overrideUri = (hostOpt != null || portOpt != null)
      ? Uri(
          scheme: 'http',
          host: (hostOpt != null && hostOpt.trim().isNotEmpty)
              ? hostOpt.trim()
              : AppIdentity.defaultApiHost,
          port: portOpt ?? AppIdentity.defaultApiPort,
        )
      : null;

  final cols = stdout.hasTerminal ? stdout.terminalColumns : 100;
  final rows = stdout.hasTerminal ? stdout.terminalLines : 30;

  final app = TuiApp(
    databaseDirectory: dbDir,
    forceOffline: parsed['offline'] as bool,
    noColorOverride: noColor,
    styleOverride: styleStr != null ? TuiStyle.fromId(styleStr) : null,
    overrideApiUri: overrideUri,
    overrideToken: tokenOpt,
    width: cols,
    height: rows,
    onAnsiFrame: (ansi) => stdout.write(ansi),
  );

  await app.initialize();

  if (!stdin.hasTerminal) {
    // Non-interactive fallback: print plain snapshot and exit cleanly
    stdout.writeln(app.renderFrameText());
    await app.dispose();
    exit(0);
  }

  final inputParser = InputParser();
  StreamSubscription<List<int>>? stdinSub;
  StreamSubscription<ProcessSignal>? sigintSub;
  Timer? resizeTimer;
  final exitCompleter = Completer<void>();

  var prevEcho = true;
  var prevLine = true;
  try {
    prevEcho = stdin.echoMode;
    prevLine = stdin.lineMode;
  } catch (_) {}

  void enterTerminalModes() {
    // Alternate screen, hide cursor, enable SGR mouse if configured
    stdout.write('\x1b[?1049h\x1b[?25l');
    if (app.config.tuiMouseEnabled) {
      stdout.write('\x1b[?1000h\x1b[?1006h');
    }
    try {
      stdin.echoMode = false;
      stdin.lineMode = false;
    } catch (_) {}
  }

  void restoreTerminalModes() {
    stdout.write('\x1b[?1006l\x1b[?1000l\x1b[?25h\x1b[?1049l\x1b[0m');
    try {
      stdin.lineMode = prevLine;
      stdin.echoMode = prevEcho;
    } catch (_) {}
  }

  try {
    enterTerminalModes();
    app.render(forceFullRedraw: true);

    sigintSub = ProcessSignal.sigint.watch().listen((_) {
      if (!exitCompleter.isCompleted) exitCompleter.complete();
    });

    resizeTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!stdout.hasTerminal) return;
      final nw = stdout.terminalColumns;
      final nh = stdout.terminalLines;
      if (nw != app.buffer.width || nh != app.buffer.height) {
        app.resize(nw, nh);
      }
    });

    stdinSub = stdin.listen((bytes) {
      for (final ev in inputParser.parseBytes(bytes)) {
        app.handleInput(ev);
      }
      if (app.shouldQuit) {
        if (!exitCompleter.isCompleted) exitCompleter.complete();
      } else {
        app.render();
      }
    });

    await exitCompleter.future;
  } finally {
    resizeTimer?.cancel();
    await stdinSub?.cancel();
    await sigintSub?.cancel();
    restoreTerminalModes();
    await app.dispose();
  }
}
