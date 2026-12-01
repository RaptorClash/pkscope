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
    ..addOption('style', allowed: ['modern', 'purist', 'classic', 'high-contrast'], help: 'Override TUI render profile.')
    ..addOption('pixel-art', allowed: ['off', 'emblem', 'sprites'], help: 'Override detail-panel pixel-art mode.');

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
  final pixelArtStr = parsed['pixel-art'] as String?;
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
  final winConsole = WindowsConsole();

  void applyMouseMode(bool enabled) {
    winConsole.setMouseEnabled(enabled);
    stdout.write(enabled ? '\x1b[?1000h\x1b[?1006h' : '\x1b[?1006l\x1b[?1000l');
  }

  final app = TuiApp(
    databaseDirectory: dbDir,
    forceOffline: parsed['offline'] as bool,
    noColorOverride: noColor,
    styleOverride: styleStr != null ? TuiStyle.fromId(styleStr) : null,
    pixelArtOverride: pixelArtStr != null ? TuiPixelArtMode.fromId(pixelArtStr) : null,
    overrideApiUri: overrideUri,
    overrideToken: tokenOpt,
    width: cols,
    height: rows,
    onAnsiFrame: (ansi) => stdout.write(ansi),
    onMouseModeChanged: applyMouseMode,
  );

  await app.initialize();

  if (!stdin.hasTerminal) {
    stdout.writeln(app.renderFrameText());
    await app.dispose();
    exit(0);
  }

  final inputParser = InputParser();
  StreamSubscription<List<int>>? stdinSub;
  StreamSubscription<ProcessSignal>? sigintSub;
  StreamSubscription<ProcessSignal>? sigtermSub;
  Timer? resizeTimer;
  Timer? escapeFlushTimer;
  final exitCompleter = Completer<void>();

  var prevEcho = true;
  var prevLine = true;
  try {
    prevLine = stdin.lineMode;
  } catch (_) {}
  try {
    prevEcho = stdin.echoMode;
  } catch (_) {}

  void enterTerminalModes() {
    // CRITICAL on Windows Dart VM: lineMode MUST be disabled BEFORE echoMode,
    // and WindowsConsole.enterRawMode MUST run AFTER Dart's setters so
    // ENABLE_VIRTUAL_TERMINAL_INPUT & ENABLE_MOUSE_INPUT stay active.
    try {
      stdin.lineMode = false;
    } catch (_) {}
    try {
      stdin.echoMode = false;
    } catch (_) {}
    winConsole.enterRawMode(mouseEnabled: app.config.tuiMouseEnabled);

    // Alternate screen, hide cursor, enable SGR mouse if configured
    stdout.write('\x1b[?1049h\x1b[?25l');
    if (app.config.tuiMouseEnabled) {
      stdout.write('\x1b[?1000h\x1b[?1006h');
    }
  }

  void restoreTerminalModes() {
    try {
      stdout.write('\x1b[?1006l\x1b[?1000l\x1b[?25h\x1b[?1049l\x1b[0m');
    } catch (_) {}
    try {
      winConsole.restore();
    } catch (_) {}
    try {
      stdin.echoMode = prevEcho;
    } catch (_) {}
    try {
      stdin.lineMode = prevLine;
    } catch (_) {}
  }

  try {
    enterTerminalModes();
    app.render(forceFullRedraw: true);

    sigintSub = ProcessSignal.sigint.watch().listen((_) {
      if (!exitCompleter.isCompleted) exitCompleter.complete();
    });
    if (!Platform.isWindows) {
      sigtermSub = ProcessSignal.sigterm.watch().listen((_) {
        if (!exitCompleter.isCompleted) exitCompleter.complete();
      });
    }

    resizeTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!stdout.hasTerminal) return;
      final nw = stdout.terminalColumns;
      final nh = stdout.terminalLines;
      if (nw != app.buffer.width || nh != app.buffer.height) {
        app.resize(nw, nh);
      }
    });

    stdinSub = stdin.listen((bytes) {
      escapeFlushTimer?.cancel();
      for (final ev in inputParser.parseBytes(bytes)) {
        app.handleInput(ev);
      }
      if (inputParser.hasPending) {
        escapeFlushTimer = Timer(const Duration(milliseconds: 50), () {
          for (final ev in inputParser.flushPending()) {
            app.handleInput(ev);
          }
          if (app.shouldQuit) {
            if (!exitCompleter.isCompleted) exitCompleter.complete();
          } else {
            app.render();
          }
        });
      }
      if (app.shouldQuit) {
        if (!exitCompleter.isCompleted) exitCompleter.complete();
      } else {
        app.render();
      }
    });

    await exitCompleter.future;
  } finally {
    escapeFlushTimer?.cancel();
    resizeTimer?.cancel();
    await stdinSub?.cancel();
    await sigintSub?.cancel();
    await sigtermSub?.cancel();
    restoreTerminalModes();
    await app.dispose();
  }
}
