import 'package:args/command_runner.dart';
import 'package:pokevault_core/pokevault_core.dart';
import '../render/cli_table.dart';
import 'cli_commands.dart';

class ConfigCommand extends Command<int> {
  @override
  final name = 'config';
  @override
  final description = 'View and edit persistent CLI/TUI settings (languages, TUI style, flags).';

  ConfigCommand(CliContext ctx) {
    addSubcommand(_ConfigListCommand(ctx));
    addSubcommand(_ConfigGetCommand(ctx));
    addSubcommand(_ConfigSetCommand(ctx));
  }
}

class _ConfigListCommand extends Command<int> {
  @override
  final name = 'list';
  @override
  final description = 'Show all configuration values.';
  final CliContext ctx;
  _ConfigListCommand(this.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final cfg = await CliConfig.loadFromDirectory(ctx.databaseDirectory);
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(cfg.toJson());
    } else {
      final map = cfg.toJson();
      ctx.out.writeln(
        CliTable.render(
          headers: const ['Key', 'Value'],
          rows: [
            for (final e in map.entries) [e.key, '${e.value}'],
          ],
          useColor: ctx.useColor,
        ),
      );
    }
    return 0;
  }
}

class _ConfigGetCommand extends Command<int> {
  @override
  final name = 'get';
  @override
  final description = 'Get a single configuration value.';
  final CliContext ctx;
  _ConfigGetCommand(this.ctx);

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: config get <key>');
      return 64;
    }
    final cfg = await CliConfig.loadFromDirectory(ctx.databaseDirectory);
    final key = rest.first;
    final val = switch (key) {
      'tui.style' || 'tuiStyle' => cfg.tuiStyle.id,
      'tui.mouse' || 'tuiMouseEnabled' => '${cfg.tuiMouseEnabled}',
      'tui.pixelArt' || 'tuiPixelArtEnabled' => '${cfg.tuiPixelArtEnabled}',
      'tui.pixelArtMode' || 'tuiPixelArtMode' => cfg.tuiPixelArtMode.id,
      'ui.language' || 'uiLanguage' => cfg.uiLanguage,
      'pokemon.language' || 'pokemonLanguage' => cfg.pokemonLanguage,
      'output.json' || 'defaultOutputJson' => '${cfg.defaultOutputJson}',
      _ => null,
    };
    if (val == null) {
      ctx.err.writeln('Unknown config key "$key".');
      return 1;
    }
    ctx.out.writeln(val);
    return 0;
  }
}

class _ConfigSetCommand extends Command<int> {
  @override
  final name = 'set';
  @override
  final description = 'Set a configuration value.';
  final CliContext ctx;
  _ConfigSetCommand(this.ctx);

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.length < 2) {
      ctx.err.writeln('Usage: config set <key> <value>');
      return 64;
    }
    final key = rest[0];
    final val = rest[1];
    final cfg = await CliConfig.loadFromDirectory(ctx.databaseDirectory);

    switch (key) {
      case 'tui.style' || 'tuiStyle':
        cfg.tuiStyle = TuiStyle.fromId(val);
      case 'tui.mouse' || 'tuiMouseEnabled':
        cfg.tuiMouseEnabled = val.toLowerCase() == 'true';
      case 'tui.pixelArt' || 'tuiPixelArtEnabled':
        cfg.tuiPixelArtEnabled = val.toLowerCase() == 'true';
      case 'tui.pixelArtMode' || 'tuiPixelArtMode':
        cfg.tuiPixelArtMode = TuiPixelArtMode.fromId(val);
      case 'ui.language' || 'uiLanguage':
        cfg.uiLanguage = val;
      case 'pokemon.language' || 'pokemonLanguage':
        cfg.pokemonLanguage = val;
      case 'output.json' || 'defaultOutputJson':
        cfg.defaultOutputJson = val.toLowerCase() == 'true';
      default:
        ctx.err.writeln('Unknown config key "$key".');
        return 1;
    }

    await cfg.saveToDirectory(ctx.databaseDirectory);
    ctx.out.writeln('Saved $key = $val');
    return 0;
  }
}

class AliasCommand extends Command<int> {
  @override
  final name = 'alias';
  @override
  final description = 'Create, list, or remove custom command aliases (with collision protection).';

  AliasCommand(CliContext ctx) {
    addSubcommand(_AliasListCommand(ctx));
    addSubcommand(_AliasAddCommand(ctx));
    addSubcommand(_AliasRemoveCommand(ctx));
  }
}

class _AliasListCommand extends Command<int> {
  @override
  final name = 'list';
  @override
  final description = 'List configured aliases.';
  final CliContext ctx;
  _AliasListCommand(this.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final cfg = await CliConfig.loadFromDirectory(ctx.databaseDirectory);
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson({'aliases': cfg.aliases});
    } else if (cfg.aliases.isEmpty) {
      ctx.out.writeln('No custom aliases configured.');
    } else {
      ctx.out.writeln(
        CliTable.render(
          headers: const ['Alias', 'Command'],
          rows: [
            for (final e in cfg.aliases.entries) [e.key, e.value],
          ],
          useColor: ctx.useColor,
        ),
      );
    }
    return 0;
  }
}

class _AliasAddCommand extends Command<int> {
  @override
  final name = 'add';
  @override
  final description = 'Add a custom alias: alias add <name> <target command...>';
  final CliContext ctx;
  _AliasAddCommand(this.ctx) {
    argParser.addFlag('force', abbr: 'f', defaultsTo: false, help: 'Overwrite existing alias.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.length < 2) {
      ctx.err.writeln('Usage: alias add <name> <target command...>');
      return 64;
    }
    final cfg = await CliConfig.loadFromDirectory(ctx.databaseDirectory);
    cfg.addAlias(
      rest[0],
      rest.sublist(1).join(' '),
      ctx.builtInCommands,
      overwrite: argResults!['force'] as bool,
    );
    await cfg.saveToDirectory(ctx.databaseDirectory);
    ctx.out.writeln('Added alias "${rest[0]}" -> "${cfg.aliases[rest[0]]}"');
    return 0;
  }
}

class _AliasRemoveCommand extends Command<int> {
  @override
  final name = 'remove';
  @override
  final description = 'Remove a custom alias.';
  final CliContext ctx;
  _AliasRemoveCommand(this.ctx);

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: alias remove <name>');
      return 64;
    }
    final cfg = await CliConfig.loadFromDirectory(ctx.databaseDirectory);
    final removed = cfg.removeAlias(rest.first);
    if (!removed) {
      ctx.err.writeln('Alias "${rest.first}" does not exist.');
      return 1;
    }
    await cfg.saveToDirectory(ctx.databaseDirectory);
    ctx.out.writeln('Removed alias "${rest.first}".');
    return 0;
  }
}

class CompletionCommand extends Command<int> {
  @override
  final name = 'completion';
  @override
  final description = 'Generate shell autocompletion script (powershell, bash, zsh).';
  final CliContext ctx;

  CompletionCommand(this.ctx);

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: completion <powershell|bash|zsh>');
      return 64;
    }
    final shell = rest.first.trim().toLowerCase();
    final topCommands = (runner?.commands.keys.toList() ?? ctx.builtInCommands.toList())
      ..sort();
    final subcommandMap = <String, List<String>>{};
    final runnerCmds = runner?.commands ?? const <String, Command<int>>{};
    for (final cmdName in topCommands) {
      final sub = runnerCmds[cmdName]?.subcommands.keys.toList() ?? const <String>[];
      if (sub.isNotEmpty) {
        subcommandMap[cmdName] = [...sub]..sort();
      }
    }
    final cmdList = topCommands.join(' ');

    switch (shell) {
      case 'powershell' || 'pwsh':
        final psTop = topCommands.map((c) => "'$c'").join(', ');
        final psSubEntries = subcommandMap.entries
            .map((e) => "    '${e.key}' = @(${e.value.map((s) => "'$s'").join(', ')})")
            .join('\n');
        ctx.out.writeln('''
Register-ArgumentCompleter -Native -CommandName ${AppIdentity.cliCommand} -ScriptBlock {
  param(\$wordToComplete, \$commandAst, \$cursorPosition)
  \$topCommands = @($psTop)
  \$subcommands = @{
$psSubEntries
  }
  \$tokens = @(\$commandAst.CommandElements | ForEach-Object { \$_.Extent.Text })
  \$candidates = if (\$tokens.Count -ge 2 -and \$subcommands.ContainsKey(\$tokens[1])) {
    \$subcommands[\$tokens[1]]
  } else {
    \$topCommands
  }
  \$candidates | Where-Object { \$_ -like "\$wordToComplete*" } | ForEach-Object {
    [System.Management.Automation.CompletionResult]::new(\$_, \$_, 'ParameterValue', \$_)
  }
}''');
        return 0;
      case 'bash':
        final bashCases = subcommandMap.entries
            .map((e) => '      ${e.key})\n        COMPREPLY=( \$(compgen -W "${e.value.join(' ')}" -- "\$cur") )\n        return 0\n        ;;')
            .join('\n');
        ctx.out.writeln('''
_${AppIdentity.cliCommand}_completions() {
  local cur="\${COMP_WORDS[COMP_CWORD]}"
  local prev="\${COMP_WORDS[1]:-}"
  if [[ \$COMP_CWORD -ge 2 ]]; then
    case "\$prev" in
$bashCases
    esac
  fi
  COMPREPLY=( \$(compgen -W "$cmdList" -- "\$cur") )
}
complete -F _${AppIdentity.cliCommand}_completions ${AppIdentity.cliCommand}''');
        return 0;
      case 'zsh':
        final zshCases = subcommandMap.entries
            .map((e) => '        ${e.key}) local -a sub; sub=(${e.value.join(' ')}); _describe "subcommand" sub ;;')
            .join('\n');
        ctx.out.writeln('''
#compdef ${AppIdentity.cliCommand}
_${AppIdentity.cliCommand}() {
  local -a commands
  commands=($cmdList)
  if (( CURRENT == 2 )); then
    _describe 'command' commands
    return
  fi
  if (( CURRENT >= 3 )); then
    case "\$words[2]" in
$zshCases
    esac
  fi
}
compdef _${AppIdentity.cliCommand} ${AppIdentity.cliCommand}''');
        return 0;
      default:
        ctx.err.writeln('Unsupported shell "$shell". Expected: powershell, bash, zsh.');
        return 64;
    }
  }
}
