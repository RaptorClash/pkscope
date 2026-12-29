import 'dart:convert';
import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope_core/pkscope_core.dart';
import 'package:universal_io/io.dart';
import '../shell/interactive_shell.dart';
import 'cli_commands.dart';

export 'config_commands.dart';
export 'tools_commands.dart';

class StatusCommand extends BaseCliCommand {
  @override
  final name = 'status';
  @override
  final description = 'Show active connection mode (Live GUI API vs Direct SQLite WAL) and summary.';
  StatusCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final s = await gw.getStatus();
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(s);
    } else {
      ctx.out.writeln('${s['app']} v${s['version']} [${s['mode']}]');
      ctx.out.writeln('Dexes: ${s['dexCount']}  |  Active Hunts: ${s['activeHuntCount']}');
    }
    return 0;
  });
}

class ExportCommand extends BaseCliCommand {
  @override
  final name = 'export';
  @override
  final description = 'Export Dexes and Shiny Hunts as JSON, CSV, or XLSX.';
  ExportCommand(super.ctx) {
    argParser
      ..addOption(
        'format',
        abbr: 'f',
        defaultsTo: 'json',
        allowed: ['json', 'csv', 'xlsx'],
        help: 'Export format.',
      )
      ..addOption('out', abbr: 'o', help: 'Output file path (required for xlsx unless --json is passed).')
      ..addFlag(
        'include-metadata',
        negatable: false,
        help: 'Include per-entry collector metadata (ball, caught_date, origin_game, notes) in XLSX export.',
      )
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final format = argResults!['format'] as String;
    final outPath = argResults!['out'] as String?;
    final includeMetadata = argResults?['include-metadata'] == true;
    final jsonOut = ctx.isJson() || (argResults?['json'] == true);

    if (format == 'xlsx' && (outPath == null || outPath.isEmpty) && !jsonOut) {
      ctx.err.writeln(
        'XLSX export is binary; please pass --out <file.xlsx> (or --json for base64 output).',
      );
      return 2;
    }

    final data = await gw.exportData(
      format: format,
      includeMetadata: includeMetadata,
    );

    if (outPath != null && outPath.isNotEmpty) {
      final file = File(outPath);
      await file.parent.create(recursive: true);
      if (format == 'xlsx') {
        final encoded = data['content']?.toString() ?? '';
        await file.writeAsBytes(base64Decode(encoded));
      } else {
        final content = format == 'csv'
            ? (data['content']?.toString() ?? '')
            : '${const JsonEncoder.withIndent('  ').convert(data)}\n';
        await file.writeAsString(content);
      }
      if (jsonOut) {
        ctx.writeJson({'exported': true, 'path': file.path, 'format': format});
      } else {
        ctx.out.writeln('Exported $format backup to ${file.path}');
      }
      return 0;
    }

    final content = format == 'csv'
        ? (data['content']?.toString() ?? '')
        : '${const JsonEncoder.withIndent('  ').convert(data)}\n';
    ctx.out.write(content);
    return 0;
  });
}

class SyncCommand extends BaseCliCommand {
  @override
  final name = 'sync';
  @override
  final description = 'Trigger Google Drive cloud synchronization via running desktop GUI.';
  SyncCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final res = await gw.triggerSync();
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(res);
    } else {
      ctx.out.writeln('Cloud sync triggered.');
    }
    return 0;
  });
}

class ShellCommand extends Command<int> {
  @override
  final name = 'shell';
  @override
  final description = 'Start an interactive PKScope command console (REPL).';
  final CliContext ctx;
  ShellCommand(this.ctx);

  @override
  Future<int> run() => InteractiveShell(ctx).run();
}

class GuiCommand extends Command<int> {
  @override
  final name = 'gui';
  @override
  final description = 'Launch the ${AppIdentity.appName} desktop GUI application.';
  final CliContext ctx;
  GuiCommand(this.ctx);

  @override
  Future<int> run() => _launchSibling(
    ctx,
    Platform.isWindows ? AppIdentity.guiWindowsExe : AppIdentity.guiLinuxBin,
    fallbackHint: 'flutter run',
    searchParentWhenInBin: true,
  );
}

class TuiCommand extends Command<int> {
  @override
  final name = 'tui';
  @override
  final description = 'Launch the ${AppIdentity.appName} Terminal User Interface (TUI).';
  final CliContext ctx;
  TuiCommand(this.ctx);

  @override
  Future<int> run() => _launchSibling(
    ctx,
    Platform.isWindows ? '${AppIdentity.tuiCommand}.exe' : AppIdentity.tuiCommand,
    fallbackHint: 'dart run packages/pkscope_tui/bin/pkscope_tui.dart',
    inheritStdio: true,
    searchParentWhenInBin: false,
  );
}

List<String> _buildSiblingSearchDirs({
  required String? envBinDir,
  required String exeDir,
  required bool searchParentWhenInBin,
  required bool isCaseInsensitive,
}) {
  String canonical(String path) {
    final normalized = p.normalize(p.absolute(path));
    return isCaseInsensitive ? normalized.toLowerCase() : normalized;
  }

  final searchDirs = <String>[];
  final seenDirs = <String>{};
  void addDir(String dir) {
    final trimmed = dir.trim();
    if (trimmed.isEmpty) return;
    final key = canonical(trimmed);
    if (seenDirs.add(key)) {
      searchDirs.add(trimmed);
    }
  }

  void addBinAware(String dir) {
    final trimmed = dir.trim();
    if (trimmed.isEmpty) return;
    if (searchParentWhenInBin && p.basename(trimmed).toLowerCase() == 'bin') {
      addDir(Directory(trimmed).parent.path);
    }
    addDir(trimmed);
  }

  addBinAware(envBinDir ?? '');
  addBinAware(exeDir);
  return searchDirs;
}

/// Resolves a sibling (or parent-root, when running inside `bin/`) executable
/// without ever returning the currently running [resolvedExecutable] itself.
File? resolveSiblingBinary(
  String binaryName, {
  String? envBinDir,
  String? resolvedExecutable,
  bool searchParentWhenInBin = false,
  bool? caseInsensitiveFs,
}) {
  final isCaseInsensitive = caseInsensitiveFs ?? Platform.isWindows;
  String canonical(String path) {
    final normalized = p.normalize(p.absolute(path));
    return isCaseInsensitive ? normalized.toLowerCase() : normalized;
  }

  final exePath = resolvedExecutable ?? Platform.resolvedExecutable;
  final exeCanonical = canonical(exePath);
  final exeDir = File(exePath).parent.path;

  final searchDirs = _buildSiblingSearchDirs(
    envBinDir: envBinDir,
    exeDir: exeDir,
    searchParentWhenInBin: searchParentWhenInBin,
    isCaseInsensitive: isCaseInsensitive,
  );

  for (final dir in searchDirs) {
    final f = File(p.join(dir, binaryName));
    if (!f.existsSync()) continue;
    if (canonical(f.path) == exeCanonical) continue;
    // On case-insensitive filesystems (Windows), `bin/pkscope.exe` must not
    // masquerade as `PKScope.exe` when `PKScope.exe` is absent from `<root>`.
    if (isCaseInsensitive && p.basename(dir).toLowerCase() == 'bin') {
      final hasExactEntry = Directory(dir)
          .listSync(followLinks: false)
          .any((e) => p.basename(e.path) == binaryName);
      if (!hasExactEntry) continue;
    }
    return f;
  }
  return null;
}

Future<int> _launchSibling(
  CliContext ctx,
  String binaryName, {
  required String fallbackHint,
  bool inheritStdio = false,
  bool searchParentWhenInBin = false,
}) async {
  final envBinDir = Platform.environment['PKSCOPE_BIN_DIR']?.trim() ?? '';
  final exeDir = File(Platform.resolvedExecutable).parent.path;
  final candidate = resolveSiblingBinary(
    binaryName,
    envBinDir: envBinDir,
    searchParentWhenInBin: searchParentWhenInBin,
  );
  if (candidate == null) {
    final searched = _buildSiblingSearchDirs(
      envBinDir: envBinDir,
      exeDir: exeDir,
      searchParentWhenInBin: searchParentWhenInBin,
      isCaseInsensitive: Platform.isWindows,
    );
    final exeBase = p.basename(Platform.resolvedExecutable).toLowerCase();
    final isDevDart = exeBase == 'dart' || exeBase == 'dart.exe';
    ctx.err.writeln(
      isDevDart
          ? 'Could not find "$binaryName" (running via Dart SDK). '
                'Set PKSCOPE_BIN_DIR or run in dev mode: $fallbackHint'
          : 'Could not find "$binaryName" in ${searched.join(', ')}. '
                'In dev mode run: $fallbackHint',
    );
    return 1;
  }
  if (inheritStdio) {
    final proc = await Process.start(
      candidate.path,
      ['--db-dir', ctx.databaseDirectory],
      mode: ProcessStartMode.inheritStdio,
    );
    return proc.exitCode;
  }
  await Process.start(
    candidate.path,
    const [],
    mode: ProcessStartMode.detached,
  );
  ctx.out.writeln('Launched $binaryName.');
  return 0;
}

class InstallPathCommand extends Command<int> {
  @override
  final name = 'install-path';
  @override
  final description = 'Add the PKScope CLI/TUI directory to your user PATH.';
  final CliContext ctx;
  InstallPathCommand(this.ctx) {
    argParser.addFlag('dry-run', defaultsTo: false, help: 'Preview PATH changes without modifying system settings.');
  }

  @override
  Future<int> run() async {
    final res = await PathInstaller.installToUserPath(
      PathInstaller.defaultBinDirectory(),
      dryRun: argResults!['dry-run'] as bool,
    );
    if (res.success) {
      ctx.out.writeln(res.message);
      return 0;
    }
    ctx.err.writeln(res.message);
    return 1;
  }
}

class UninstallPathCommand extends Command<int> {
  @override
  final name = 'uninstall-path';
  @override
  final description = 'Remove the PKScope CLI/TUI directory from your user PATH.';
  final CliContext ctx;
  UninstallPathCommand(this.ctx) {
    argParser.addFlag('dry-run', defaultsTo: false, help: 'Preview PATH removal without modifying system settings.');
  }

  @override
  Future<int> run() async {
    final res = await PathInstaller.uninstallFromUserPath(
      PathInstaller.defaultBinDirectory(),
      dryRun: argResults!['dry-run'] as bool,
    );
    if (res.success) {
      ctx.out.writeln(res.message);
      return 0;
    }
    ctx.err.writeln(res.message);
    return 1;
  }
}
