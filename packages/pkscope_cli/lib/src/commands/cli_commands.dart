import 'dart:convert';
import 'package:args/command_runner.dart';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:universal_io/io.dart';
import '../gateway/data_gateway.dart';

export 'analytics_commands.dart';
export 'db_commands.dart';
export 'dex_commands.dart';
export 'folder_commands.dart';
export 'pokemon_commands.dart';
export 'shiny_commands.dart';

/// Shared execution context passed to every CLI command.
class CliContext {
  final Future<DataGateway> Function() openGateway;
  final String databaseDirectory;
  final String dbManifestUrl;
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
    this.dbManifestUrl = DatabaseUpdateService.defaultManifestUrl,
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
