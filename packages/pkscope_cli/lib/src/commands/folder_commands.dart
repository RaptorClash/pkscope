import 'package:args/command_runner.dart';
import '../render/cli_table.dart';
import 'cli_commands.dart';

class FolderCommand extends Command<int> {
  @override
  final name = 'folder';
  @override
  final description = 'Manage Pokédex folders (list, create, delete).';

  FolderCommand(CliContext ctx) {
    addSubcommand(_FolderListCommand(ctx));
    addSubcommand(_FolderCreateCommand(ctx));
    addSubcommand(_FolderDeleteCommand(ctx));
  }
}

class _FolderListCommand extends BaseCliCommand {
  @override
  final name = 'list';
  @override
  final description = 'List all folders and tree structure.';
  _FolderListCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final data = await gw.listFolders();
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(data);
      return 0;
    }
    final folders = data['folders'] as List? ?? const [];
    if (folders.isEmpty) {
      ctx.out.writeln('No folders.');
      return 0;
    }
    ctx.out.writeln(
      CliTable.render(
        headers: const ['ID', 'Title'],
        rows: [
          for (final f in folders) ['${f['id']}', '${f['title']}'],
        ],
        useColor: ctx.useColor,
      ),
    );
    return 0;
  });
}

class _FolderCreateCommand extends BaseCliCommand {
  @override
  final name = 'create';
  @override
  final description = 'Create a new folder.';
  _FolderCreateCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: folder create <title>');
      return 64;
    }
    return withGateway((gw) async {
      final created = await gw.createFolder(rest.join(' '));
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson(created);
      } else {
        ctx.out.writeln('Created folder "${created['title']}" (${created['id']}).');
      }
      return 0;
    });
  }
}

class _FolderDeleteCommand extends BaseCliCommand {
  @override
  final name = 'delete';
  @override
  final description = 'Delete a folder by ID.';
  _FolderDeleteCommand(super.ctx) {
    argParser
      ..addFlag('recursive', defaultsTo: false, help: 'Delete nested items as well.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: folder delete <folderId>');
      return 64;
    }
    return withGateway((gw) async {
      await gw.deleteFolder(
        rest.first,
        recursive: argResults!['recursive'] as bool,
      );
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson({'deleted': true, 'id': rest.first});
      } else {
        ctx.out.writeln('Deleted folder ${rest.first}.');
      }
      return 0;
    });
  }
}
