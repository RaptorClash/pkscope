import 'dart:async';
import 'dart:convert';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:universal_io/io.dart';
import '../commands/cli_commands.dart';

/// Interactive REPL console reusing the exact same CLI command parser & alias expansion.
class InteractiveShell {
  final CliContext ctx;

  InteractiveShell(this.ctx);

  Future<int> run() async {
    ctx.out.writeln(
      '${AppIdentity.appName} Interactive Console (type "help" for commands, "exit" to quit)',
    );

    final Stream<String> lines =
        ctx.inputLines ??
        stdin.transform(utf8.decoder).transform(const LineSplitter());

    var isInteractiveStdin = ctx.inputLines == null && stdin.hasTerminal;
    if (isInteractiveStdin) {
      ctx.out.write('${AppIdentity.cliCommand}> ');
    }

    await for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isNotEmpty) {
        final lower = line.toLowerCase();
        if (lower == 'exit' || lower == 'quit') {
          ctx.out.writeln('Bye!');
          break;
        }
        final tokens = CliConfig.splitCommandTokens(line);
        if (tokens.isNotEmpty) {
          await ctx.dispatchNested(tokens);
        }
      }
      if (isInteractiveStdin) {
        ctx.out.write('${AppIdentity.cliCommand}> ');
      }
    }

    return 0;
  }
}
