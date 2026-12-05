import 'package:args/command_runner.dart';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:universal_io/io.dart';
import 'cli_commands.dart';

class DbCommand extends Command<int> {
  /// Test hook to simulate file locks during `applyPendingUpdateIfPresent`.
  static Future<bool> Function(DatabaseUpdateService)?
      applyPendingOverrideForTesting;
  @override
  final name = 'db';
  @override
  final description = 'Inspect, update, or downgrade the offline Pokédex reference database (OTA).';

  DbCommand(CliContext ctx) {
    addSubcommand(_DbStatusCommand(ctx));
    addSubcommand(_DbListCommand(ctx));
    addSubcommand(_DbUpdateCommand(ctx));
    addSubcommand(_DbDowngradeCommand(ctx));
  }
}

class _DbStatusCommand extends BaseCliCommand {
  @override
  final name = 'status';
  @override
  final description = 'Show active Pokédex database version, pin, and auto-update status.';

  _DbStatusCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final service = DatabaseUpdateService(
      databaseDirectory: ctx.databaseDirectory,
      manifestUrl: ctx.dbManifestUrl,
    );
    try {
      final local = await service.loadLocalState();
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson({
          ...local.toJson(),
          'supported_schema_version':
              DatabaseUpdateService.supportedSchemaVersion,
        });
      } else {
        ctx.out.writeln(
          'Active DB:    ${local.activeVersion} (schema v${local.activeSchemaVersion})',
        );
        ctx.out.writeln(
          'Auto-Update:  ${local.autoUpdateEnabled ? 'enabled' : 'disabled'}',
        );
        ctx.out.writeln(
          'Pinned:       ${local.pinnedVersion ?? 'none (tracking latest)'}',
        );
        if (local.pendingVersion != null) {
          ctx.out.writeln('Pending:      ${local.pendingVersion}');
        }
      }
      return 0;
    } finally {
      service.dispose();
    }
  }
}

class _DbListCommand extends BaseCliCommand {
  @override
  final name = 'list';
  @override
  final description = 'List available Pokédex database snapshots from GitHub.';

  _DbListCommand(super.ctx) {
    argParser
      ..addOption('search', abbr: 's', help: 'Filter versions by version, date, or diff.')
      ..addFlag('all', negatable: false, help: 'Include incompatible future schema versions.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final service = DatabaseUpdateService(
      databaseDirectory: ctx.databaseDirectory,
      manifestUrl: ctx.dbManifestUrl,
    );
    try {
      final manifest = await service.fetchManifest();
      final local = await service.loadLocalState();
      final includeAll = argResults?['all'] == true;
      final q = (argResults?['search'] as String? ?? '').trim().toLowerCase();

      final entries = manifest.versions.where((v) {
        if (!includeAll &&
            !v.isCompatibleWith(
              DatabaseUpdateService.supportedSchemaVersion,
              minSupportedSchemaVersion:
                  DatabaseUpdateService.minSupportedSchemaVersion,
            )) {
          return false;
        }
        if (q.isEmpty) return true;
        return v.version.toLowerCase().contains(q) ||
            v.publishedAt.toLowerCase().contains(q) ||
            v.diffSummary.toLowerCase().contains(q);
      }).toList();

      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson({
          'active_version': local.activeVersion,
          'pinned_version': local.pinnedVersion,
          'versions': entries.map((e) => e.toJson()).toList(),
        });
        return 0;
      }

      if (entries.isEmpty) {
        ctx.out.writeln('No matching database snapshots found.');
        return 0;
      }

      for (final entry in entries) {
        final marker = entry.version == local.activeVersion ? '*' : ' ';
        final sizeStr = '${entry.sizeMb.toStringAsFixed(1)} MB';
        final compat = entry.isCompatibleWith(
          DatabaseUpdateService.supportedSchemaVersion,
        )
            ? ''
            : ' [requires schema v${entry.schemaVersion}]';
        ctx.out.writeln(
          '  $marker ${entry.version.padRight(12)} ($sizeStr)  ${entry.diffSummary}$compat',
        );
      }
      return 0;
    } finally {
      service.dispose();
    }
  }
}

class _DbUpdateCommand extends BaseCliCommand {
  @override
  final name = 'update';
  @override
  final description = 'Check for, verify, and apply the latest compatible Pokédex database.';

  _DbUpdateCommand(super.ctx) {
    argParser
      ..addFlag('unpin', negatable: false, help: 'Clear any pinned version before updating.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final service = DatabaseUpdateService(
      databaseDirectory: ctx.databaseDirectory,
      manifestUrl: ctx.dbManifestUrl,
    );
    try {
      if (argResults?['unpin'] == true) {
        await service.setPinnedVersion(null);
      }
      final check = await service.checkForUpdate();
      final target = check.availableVersion;
      final pendingVer = check.localState.pendingVersion;
      final hasApplyablePending =
          target == null &&
          pendingVer != null &&
          pendingVer.isNotEmpty &&
          (!check.isPinned || check.localState.pinnedVersion == pendingVer) &&
          File(service.pendingDbPath).existsSync();

      if (target == null && !hasApplyablePending) {
        final msg = check.isPinned
            ? 'Database is pinned to ${check.localState.pinnedVersion}. Pass --unpin to update.'
            : 'Pokédex database is already up to date (${check.localState.activeVersion}).';
        if (ctx.isJson() || (argResults?['json'] == true)) {
          ctx.writeJson({
            'updated': false,
            'active_version': check.localState.activeVersion,
            'pinned_version': check.localState.pinnedVersion,
          });
        } else {
          ctx.out.writeln(msg);
        }
        return 0;
      }

      if (target != null) {
        await service.downloadAndStageVersion(target);
      }
      final targetVersion = target?.version ?? pendingVer!;
      final applied = await _tryApplyPending(service);
      final updatedState = await service.loadLocalState();

      if (ctx.isJson() || (argResults?['json'] == true)) {
        if (applied) {
          ctx.writeJson({
            'updated': true,
            'applied': true,
            'active_version': updatedState.activeVersion,
          });
        } else {
          ctx.writeJson({
            'updated': false,
            'staged': true,
            'applied': false,
            'active_version': updatedState.activeVersion,
            'pending_version': targetVersion,
          });
        }
      } else {
        if (applied) {
          ctx.out.writeln(
            '✓ Verified SHA-256 & quick_check. Updated Pokédex database to ${updatedState.activeVersion}.',
          );
        } else {
          ctx.out.writeln(
            '✓ Verified SHA-256 & quick_check. Staged Pokédex database $targetVersion (locked by another process — will apply on next restart).',
          );
        }
      }
      return 0;
    } finally {
      service.dispose();
    }
  }
}

class _DbDowngradeCommand extends BaseCliCommand {
  @override
  final name = 'downgrade';
  @override
  final description = 'Switch and pin the Pokédex database to a specific version or "bundled".';

  _DbDowngradeCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const <String>[];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: pokevault db downgrade <version|bundled>');
      return 64;
    }
    final targetVer = rest.first.trim();
    final service = DatabaseUpdateService(
      databaseDirectory: ctx.databaseDirectory,
      manifestUrl: ctx.dbManifestUrl,
    );
    try {
      if (targetVer == DbUpdateLocalState.bundledVersionId) {
        await service.stageResetToBundled(pinBundled: true);
        if (ctx.isJson() || (argResults?['json'] == true)) {
          ctx.writeJson({
            'pinned_version': DbUpdateLocalState.bundledVersionId,
            'pending_reset_to_bundled': true,
          });
        } else {
          ctx.out.writeln(
            '✓ Staged reset to bundled app database (pinned). Reopen app to extract bundled asset.',
          );
        }
        return 0;
      }

      final manifest = await service.fetchManifest();
      final entry = manifest.findVersion(targetVer);
      if (entry == null) {
        ctx.err.writeln('Version "$targetVer" not found in manifest.');
        return 1;
      }
      if (!entry.isCompatibleWith(
        DatabaseUpdateService.supportedSchemaVersion,
        minSupportedSchemaVersion:
            DatabaseUpdateService.minSupportedSchemaVersion,
      )) {
        ctx.err.writeln(
          'Version "$targetVer" requires schema v${entry.schemaVersion} (app supports v${DatabaseUpdateService.minSupportedSchemaVersion}..v${DatabaseUpdateService.supportedSchemaVersion}).',
        );
        return 1;
      }

      await service.downloadAndStageVersion(entry);
      await service.setPinnedVersion(entry.version);
      final applied = await _tryApplyPending(service);
      final updatedState = await service.loadLocalState();

      if (ctx.isJson() || (argResults?['json'] == true)) {
        if (applied) {
          ctx.writeJson({
            'active_version': updatedState.activeVersion,
            'pinned_version': entry.version,
            'applied': true,
          });
        } else {
          ctx.writeJson({
            'active_version': updatedState.activeVersion,
            'pinned_version': entry.version,
            'staged': true,
            'applied': false,
            'pending_version': entry.version,
          });
        }
      } else {
        if (applied) {
          ctx.out.writeln(
            '✓ Verified SHA-256 & quick_check. Switched Pokédex database to ${entry.version} (pinned).',
          );
        } else {
          ctx.out.writeln(
            '✓ Verified SHA-256 & quick_check. Staged Pokédex database ${entry.version} (pinned; locked by another process — will apply on next restart).',
          );
        }
      }
      return 0;
    } finally {
      service.dispose();
    }
  }
}

Future<bool> _tryApplyPending(DatabaseUpdateService service) async {
  try {
    if (DbCommand.applyPendingOverrideForTesting != null) {
      return await DbCommand.applyPendingOverrideForTesting!(service);
    }
    return await service.applyPendingUpdateIfPresent();
  } catch (_) {
    return false;
  }
}
