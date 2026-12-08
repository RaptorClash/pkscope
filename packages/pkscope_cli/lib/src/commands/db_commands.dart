import 'package:args/command_runner.dart';
import 'package:pkscope_core/pkscope_core.dart';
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
              DatabaseUpdateService.effectiveSupportedSchemaVersion,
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
        if (local.pendingResetToBundled) {
          ctx.out.writeln('Pending:      bundled (reset)');
        } else if (local.pendingVersion != null) {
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
              DatabaseUpdateService.effectiveSupportedSchemaVersion,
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
          DatabaseUpdateService.effectiveSupportedSchemaVersion,
          minSupportedSchemaVersion:
              DatabaseUpdateService.minSupportedSchemaVersion,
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
      final unpin = argResults?['unpin'] == true;
      final check = await service.checkForUpdate(ignorePin: unpin);
      final target = check.availableVersion;
      final expectedVersion = (!unpin && check.isPinned)
          ? check.localState.pinnedVersion
          : check.manifest
                .latestCompatible(
                  DatabaseUpdateService.effectiveSupportedSchemaVersion,
                  minSupportedSchemaVersion:
                      DatabaseUpdateService.minSupportedSchemaVersion,
                )
                ?.version;
      final pendingVer = check.localState.pendingVersion;
      final pendingSchema = check.localState.pendingSchemaVersion;
      final hasApplyablePending =
          target == null &&
          pendingVer != null &&
          pendingVer.isNotEmpty &&
          pendingVer == expectedVersion &&
          (pendingSchema == null ||
              DatabaseUpdateService.isSchemaCompatible(pendingSchema)) &&
          File(service.pendingDbPath).existsSync();

      if (target == null && !hasApplyablePending) {
        var effectiveState = check.localState;
        if (unpin &&
            (check.localState.isPinned ||
                check.localState.pendingResetToBundled ||
                check.localState.pendingVersion != null)) {
          effectiveState = await service.setPinnedVersion(null);
        }
        final msg = !unpin && check.isPinned
            ? 'Database is pinned to ${effectiveState.pinnedVersion}. Pass --unpin to update.'
            : 'Pokédex database is already up to date (${effectiveState.activeVersion}).';
        if (ctx.isJson() || (argResults?['json'] == true)) {
          ctx.writeJson({
            'updated': false,
            'applied': false,
            'staged': false,
            'active_version': effectiveState.activeVersion,
            'pinned_version': effectiveState.pinnedVersion,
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
      if (unpin && check.localState.isPinned) {
        await service.setPinnedVersion(
          null,
          preservePendingVersion: targetVersion,
        );
      }
      final applied = await _tryApplyPending(service);
      final updatedState = await service.loadLocalState();
      final isAppliedTarget =
          applied &&
          updatedState.activeVersion == targetVersion &&
          !updatedState.hasPendingAction;
      final isStagedPending = !isAppliedTarget && updatedState.hasPendingAction;

      if (ctx.isJson() || (argResults?['json'] == true)) {
        if (isAppliedTarget) {
          ctx.writeJson({
            'updated': true,
            'applied': true,
            'staged': false,
            'active_version': updatedState.activeVersion,
            'pinned_version': updatedState.pinnedVersion,
          });
        } else {
          ctx.writeJson({
            'updated': false,
            'staged': isStagedPending,
            'applied': false,
            'active_version': updatedState.activeVersion,
            'pinned_version': updatedState.pinnedVersion,
            if (isStagedPending) 'pending_version': targetVersion,
          });
        }
      } else {
        if (isAppliedTarget) {
          ctx.out.writeln(
            '✓ Verified SHA-256 & quick_check. Updated Pokédex database to ${updatedState.activeVersion}.',
          );
        } else if (isStagedPending) {
          ctx.out.writeln(
            '✓ Verified SHA-256 & quick_check. Staged Pokédex database $targetVersion (locked by another process — will apply on next restart).',
          );
        } else {
          ctx.out.writeln(
            'Pokédex database remains on ${updatedState.activeVersion}.',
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
    if (rest.length != 1 || rest.first.trim().isEmpty) {
      ctx.err.writeln('Usage: ${AppIdentity.cliCommand} db downgrade <version|bundled>');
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
        final updatedState = await service.loadLocalState();
        if (ctx.isJson() || (argResults?['json'] == true)) {
          ctx.writeJson({
            'applied': false,
            'staged': true,
            'active_version': updatedState.activeVersion,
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
        DatabaseUpdateService.effectiveSupportedSchemaVersion,
        minSupportedSchemaVersion:
            DatabaseUpdateService.minSupportedSchemaVersion,
      )) {
        ctx.err.writeln(
          'Version "$targetVer" requires schema v${entry.schemaVersion} (app supports v${DatabaseUpdateService.minSupportedSchemaVersion}..v${DatabaseUpdateService.effectiveSupportedSchemaVersion}).',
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
            'pinned_version': updatedState.pinnedVersion,
            'staged': false,
            'applied': true,
          });
        } else {
          ctx.writeJson({
            'active_version': updatedState.activeVersion,
            'pinned_version': updatedState.pinnedVersion,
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
  } on FileSystemException {
    return false;
  }
}
