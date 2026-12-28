import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/pkscope_core.dart'
    show DbUpdateException, DbUpdateLocalState, DatabaseUpdateService;
import 'package:provider/provider.dart';
import '../../../../i18n/strings.g.dart';
import '../../../../i18n/language_registry.g.dart';
import '../../../../models/offline_image_models.dart';
import '../../../../providers/settings_provider.dart';
import '../../../../providers/dex_provider.dart';
import '../../../../providers/offline_image_provider.dart';
import '../../../../providers/shiny_hunt_provider.dart';
import '../../../../services/database_service.dart';
import '../../../../services/offline_image_store.dart';
import '../../../../services/google_drive_sync_service.dart';
import '../../../../utils/notification_helper.dart';
import '../../../../utils/update_helper.dart';
import '../../../../services/dex_storage_service.dart';
import '../../home/widgets/import_dex_preview_dialog.dart';
import '../../../widgets/dialogs/update_dialog.dart';
import '../downgrade_screen.dart';
import '../controls_guide_screen.dart';
import '../offline_images_screen.dart';
import '../tutorial_settings_screen.dart';
import 'settings_helper.dart';

class UpdatesCard extends StatefulWidget {
  final DatabaseUpdateService? updateServiceOverride;
  @visibleForTesting
  final Future<bool> Function()? reloadAppDatabaseOverride;

  const UpdatesCard({
    super.key,
    this.updateServiceOverride,
    this.reloadAppDatabaseOverride,
  });

  @override
  State<UpdatesCard> createState() => _UpdatesCardState();
}

class _UpdatesCardState extends State<UpdatesCard> {
  DbUpdateLocalState _dbState = const DbUpdateLocalState();
  DatabaseUpdateService? _resolvedUpdateService;
  bool _isCheckingDb = false;
  bool _isApplyingDb = false;
  double? _dbDownloadProgress;

  @override
  void initState() {
    super.initState();
    DatabaseService.instance.dbUpdateStateRevision.addListener(
      _handleDbStateRevisionChanged,
    );
    _refreshDbState();
  }

  @override
  void dispose() {
    DatabaseService.instance.dbUpdateStateRevision.removeListener(
      _handleDbStateRevisionChanged,
    );
    _resolvedUpdateService?.dispose();
    super.dispose();
  }

  void _handleDbStateRevisionChanged() {
    _refreshDbState();
  }

  Translations _trRead(BuildContext context) {
    return context
            .getInheritedWidgetOfExactType<
              InheritedLocaleData<AppLocale, Translations>
            >()
            ?.translations ??
        t;
  }

  Future<DatabaseUpdateService?> _getUpdateService() async {
    if (kIsWeb) return null;
    if (widget.updateServiceOverride != null) {
      return widget.updateServiceOverride;
    }
    _resolvedUpdateService ??=
        await DatabaseService.instance.createDatabaseUpdateService();
    return _resolvedUpdateService;
  }

  Future<void> _refreshDbState() async {
    try {
      final svc = await _getUpdateService();
      if (svc == null) return;
      final loaded = await svc.loadLocalState();
      if (mounted) {
        setState(() => _dbState = loaded);
      }
    } catch (_) {}
  }

  Future<void> _toggleAutoUpdate(bool enabled) async {
    try {
      final svc = await _getUpdateService();
      if (svc == null) return;
      final next = await svc.setAutoUpdateEnabled(enabled);
      if (mounted) setState(() => _dbState = next);
      _triggerCloudUploadIfSignedIn();
    } catch (e) {
      if (mounted) {
        NotificationHelper.showError('${_trRead(context).error} $e');
      }
    }
  }

  Future<void> _checkDbUpdateNow() async {
    if (_isCheckingDb || _isApplyingDb || kIsWeb) return;
    setState(() {
      _isCheckingDb = true;
      _dbDownloadProgress = null;
    });
    final tr = _trRead(context);
    try {
      final svc = await _getUpdateService();
      if (svc == null) return;
      final check = await svc.checkForUpdate(ignorePin: false);
      if (check.availableVersion != null) {
        final target = check.availableVersion!;
        await svc.downloadAndStageVersion(
          target,
          onProgress: (p) {
            if (mounted) setState(() => _dbDownloadProgress = p);
          },
        );
        await _refreshDbState();
        if (mounted) {
          NotificationHelper.showSuccess(
            tr.db_update_staged_success.replaceAll('{version}', target.version),
          );
        }
      } else {
        await _refreshDbState();
        if (mounted) {
          if (check.isPinned) {
            final rawPin = check.localState.pinnedVersion ?? '';
            final pinLabel = rawPin == DbUpdateLocalState.bundledVersionId
                ? tr.db_update_bundled_label.replaceAll(
                    '{version}',
                    DatabaseService.currentAppDbVersion.toString(),
                  )
                : rawPin;
            NotificationHelper.showInfo(
              tr.db_update_pinned_notice.replaceAll('{version}', pinLabel),
            );
          } else {
            NotificationHelper.showInfo(tr.db_update_up_to_date);
          }
        }
      }
    } on DbUpdateException catch (e) {
      if (mounted) {
        if (e.statusCode == 404) {
          NotificationHelper.showInfo(tr.db_update_no_snapshots_published);
        } else if (e.isNetworkError) {
          NotificationHelper.showError(tr.db_update_offline_error);
        } else {
          NotificationHelper.showError(
            tr.db_update_check_failed.replaceAll('{error}', e.message),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        NotificationHelper.showError(
          tr.db_update_check_failed.replaceAll('{error}', e.toString()),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingDb = false;
          _dbDownloadProgress = null;
        });
      }
    }
  }

  Future<void> _applyPendingDbNow() async {
    if (_isApplyingDb || _isCheckingDb || kIsWeb) return;
    setState(() => _isApplyingDb = true);
    final tr = _trRead(context);
    try {
      final versionLabel = _dbState.pendingVersion ??
          tr.db_update_bundled_label.replaceAll(
            '{version}',
            DatabaseService.currentAppDbVersion.toString(),
          );
      final applied = await (widget.reloadAppDatabaseOverride?.call() ??
          DatabaseService.instance.reloadAppDatabase());
      if (applied) {
        unawaited(
          OfflineImageStore.instance.clearUnavailableUrls(
            dbVersion: DatabaseService.currentAppDbVersion,
          ),
        );
      }
      try {
        if (applied && mounted) {
          await context.read<DexProvider>().retryInit();
        }
      } catch (_) {}
      await _refreshDbState();
      if (mounted) {
        if (applied && !_dbState.hasPendingAction) {
          NotificationHelper.showSuccess(
            tr.db_update_applied_success.replaceAll(
              '{version}',
              versionLabel.isEmpty ? _dbState.activeVersion : versionLabel,
            ),
          );
        } else {
          NotificationHelper.showInfo(tr.db_update_apply_deferred_lock);
        }
      }
    } catch (e) {
      if (mounted) NotificationHelper.showError('${tr.error} $e');
    } finally {
      if (mounted) setState(() => _isApplyingDb = false);
    }
  }

  void _triggerCloudUploadIfSignedIn() {
    if (!mounted) return;
    try {
      if (GoogleDriveSyncService.instance.isSignedIn) {
        context.read<DexProvider>().syncCoordinator.triggerAutoUpload();
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final tr =
        context
            .dependOnInheritedWidgetOfExactType<
              InheritedLocaleData<AppLocale, Translations>
            >()
            ?.translations ??
        t;
    final theme = Theme.of(context);
    final activeLabel = _dbState.isBundled
        ? tr.db_update_bundled_label.replaceAll(
            '{version}',
            DatabaseService.currentAppDbVersion.toString(),
          )
        : _dbState.activeVersion;

    final String statusLabel;
    final Color statusColor;
    if (_dbState.isPinned) {
      statusLabel = tr.db_update_status_pinned;
      statusColor = Colors.purple;
    } else if (_dbState.hasPendingAction) {
      statusLabel = tr.db_update_status_ready;
      statusColor = Colors.amber;
    } else {
      statusLabel = tr.db_update_status_current;
      statusColor = Colors.green;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingsHelper.buildSectionHeader(
          context,
          tr.updates,
          Icons.system_update,
        ),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.update),
                title: Text(tr.check_for_updates),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () async {
                  showDialog(
                    context: context,
                    barrierDismissible: false,
                    builder: (context) =>
                        const Center(child: CircularProgressIndicator()),
                  );
                  try {
                    final updateInfo = await UpdateHelper.checkForUpdate();
                    if (context.mounted) {
                      Navigator.pop(context);
                      if (updateInfo != null) {
                        showDialog(
                          context: context,
                          barrierDismissible: false,
                          builder: (context) =>
                              UpdateDialog(updateInfo: updateInfo),
                        );
                      } else {
                        NotificationHelper.showInfo(
                          tr.up_to_date,
                        );
                      }
                    }
                  } catch (e) {
                    if (context.mounted) {
                      Navigator.pop(context);
                      NotificationHelper.showError(
                        '${tr.error} $e',
                      );
                    }
                  }
                },
              ),
              if (!kIsWeb) ...[
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.storage_rounded),
                  title: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(tr.db_update_section_title),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: statusColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  subtitle: Text(
                    tr.db_update_stand_label
                        .replaceAll('{version}', activeLabel)
                        .replaceAll(
                          '{schema}',
                          _dbState.activeSchemaVersion.toString(),
                        ),
                  ),
                ),
                if (_dbState.hasPendingAction) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.amber.withValues(alpha: 0.45),
                        ),
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final textScale = MediaQuery.textScalerOf(context)
                              .scale(1.0)
                              .clamp(1.0, 1.4);
                          final isNarrow =
                              constraints.maxWidth < 380 * textScale;
                          final info = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr.db_update_ready_banner_title.replaceAll(
                                  '{version}',
                                  _dbState.pendingVersion ??
                                      tr.db_update_bundled_label.replaceAll(
                                        '{version}',
                                        DatabaseService.currentAppDbVersion
                                            .toString(),
                                      ),
                                ),
                                style: theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                tr.db_update_ready_banner_sub,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          );
                          final applyButton = FilledButton.tonal(
                            onPressed: (_isApplyingDb || _isCheckingDb)
                                ? null
                                : _applyPendingDbNow,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_isApplyingDb) ...[
                                  const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Flexible(child: Text(tr.db_update_apply_now)),
                              ],
                            ),
                          );
                          if (isNarrow) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                info,
                                const SizedBox(height: 8),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: applyButton,
                                ),
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: info),
                              const SizedBox(width: 8),
                              Flexible(flex: 0, child: applyButton),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ],
                SwitchListTile(
                  secondary: const Icon(Icons.autorenew),
                  title: Text(tr.db_update_auto_title),
                  subtitle: Text(tr.db_update_auto_sub),
                  value: _dbState.autoUpdateEnabled,
                  onChanged: _toggleAutoUpdate,
                ),
                ListTile(
                  leading: _isCheckingDb
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cloud_download_outlined),
                  title: Text(tr.db_update_check_now),
                  subtitle: Text(
                    _dbState.lastCheckedAt != null
                        ? tr.db_update_last_checked.replaceAll(
                            '{time}',
                            _dbState.lastCheckedAt!.split('T').first,
                          )
                        : tr.db_update_never_checked,
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: (_isCheckingDb || _isApplyingDb)
                      ? null
                      : _checkDbUpdateNow,
                ),
                if (_isCheckingDb && _dbDownloadProgress != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: LinearProgressIndicator(value: _dbDownloadProgress),
                  ),
              ],
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  Icons.history,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  tr.downgrades_title,
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const DowngradeScreen(),
                    ),
                  );
                  await _refreshDbState();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class GeneralCard extends StatelessWidget {
  final VoidCallback? onReturnFromTutorials;

  const GeneralCard({super.key, this.onReturnFromTutorials});

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingsHelper.buildSectionHeader(
          context,
          t.general,
          Icons.language,
        ),
        Card(
          child: Column(
            children: [
              ListTile(
                title: Text(t.language),
                subtitle: Text(_getAppLanguageSubtitle(settingsProvider)),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => _showAppLanguageDialog(context, settingsProvider),
              ),
              const Divider(height: 1),
              ListTile(
                title: Text(t.pokemon_language),
                subtitle: Text(_getPokemonLanguageSubtitle(settingsProvider)),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => _showPokemonLanguageDialog(context, settingsProvider),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(
                  Icons.sports_esports_outlined,
                  color: Colors.blueAccent,
                ),
                title: Text(
                  t.controls_guide_title,
                ),
                subtitle: Text(
                  t.controls_guide_sub,
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ControlsGuideScreen(),
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(
                  Icons.school_outlined,
                  color: Colors.amber,
                ),
                title: Text(
                  t.tutorial_center_title,
                ),
                subtitle: Text(
                  t.tutorial_center_subtitle,
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const TutorialSettingsScreen(),
                  ),
                ).then((_) => onReturnFromTutorials?.call()),
              ),
              const Divider(height: 1),
              Builder(
                builder: (context) {
                  bool allowOverride = false;
                  try {
                    allowOverride = settingsProvider.allowShinyLockOverride;
                  } catch (_) {}
                  return SwitchListTile(
                    key: const Key('settings_allow_shiny_lock_override_switch'),
                    secondary: Icon(
                      allowOverride ? Icons.lock_open_outlined : Icons.lock_outline,
                      color: allowOverride ? Colors.amber : null,
                    ),
                    title: Text(t.settings_allow_shiny_lock_override),
                    subtitle: Text(t.settings_allow_shiny_lock_override_sub),
                    value: allowOverride,
                    onChanged: (val) =>
                        settingsProvider.setAllowShinyLockOverride(val),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _getAppLanguageSubtitle(SettingsProvider provider) {
    final cur = LanguageRegistry.findByCode(provider.currentLanguage);
    return cur != null
        ? '${cur.flag}  ${cur.nameNative} (${cur.code.toUpperCase()})'
        : provider.currentLanguage.toUpperCase();
  }

  String _getPokemonLanguageSubtitle(SettingsProvider provider) {
    if (provider.pokemonLanguage == 'auto') {
      final eff = LanguageRegistry.findByCode(provider.effectivePokemonLanguage);
      final effLabel = eff != null
          ? '${eff.flag} ${eff.code.toUpperCase()}'
          : provider.effectivePokemonLanguage.toUpperCase();
      return '${t.language_auto} ($effLabel)';
    }
    final cur = LanguageRegistry.findByCode(provider.pokemonLanguage);
    return cur != null
        ? '${cur.flag}  ${cur.nameNative} (${cur.code.toUpperCase()})'
        : provider.pokemonLanguage.toUpperCase();
  }

  void _showAppLanguageDialog(BuildContext context, SettingsProvider provider) {
    showDialog(
      context: context,
      builder: (context) {
        return SimpleDialog(
          title: Text(t.language),
          children: [
            SizedBox(
              width: double.maxFinite,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 400),
                child: ListView(
                  shrinkWrap: true,
                  children: LanguageRegistry.supportedAppLanguages.map((lang) {
                    final isSelected = provider.currentLanguage.toLowerCase() == lang.code.toLowerCase();
                    return SimpleDialogOption(
                      onPressed: () {
                        provider.setLanguage(lang.code);
                        Navigator.pop(context);
                      },
                      child: Row(
                        children: [
                          Text(lang.flag, style: const TextStyle(fontSize: 18)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              '${lang.nameNative} (${lang.code.toUpperCase()})',
                              style: TextStyle(
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                color: isSelected ? Theme.of(context).colorScheme.primary : null,
                              ),
                            ),
                          ),
                          if (isSelected)
                            Icon(Icons.check, size: 18, color: Theme.of(context).colorScheme.primary),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showPokemonLanguageDialog(BuildContext context, SettingsProvider provider) {
    showDialog(
      context: context,
      builder: (context) {
        final isAuto = provider.pokemonLanguage == 'auto';
        return SimpleDialog(
          title: Text(t.pokemon_language),
          children: [
            SizedBox(
              width: double.maxFinite,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 400),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    SimpleDialogOption(
                      onPressed: () {
                        provider.setPokemonLanguage('auto');
                        Navigator.pop(context);
                      },
                      child: Row(
                        children: [
                          const Text('🔄', style: TextStyle(fontSize: 18)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.language_auto,
                                  style: TextStyle(
                                    fontWeight: isAuto ? FontWeight.bold : FontWeight.normal,
                                    color: isAuto ? Theme.of(context).colorScheme.primary : null,
                                  ),
                                ),
                                Text(
                                  '${t.language_auto_desc} (${provider.effectivePokemonLanguage.toUpperCase()})',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          if (isAuto)
                            Icon(Icons.check, size: 18, color: Theme.of(context).colorScheme.primary),
                        ],
                      ),
                    ),
                    const Divider(height: 8),
                    ...LanguageRegistry.supportedPokemonLanguages.map((lang) {
                      final isSelected = !isAuto &&
                          provider.pokemonLanguage.toLowerCase() == lang.code.toLowerCase();
                      return SimpleDialogOption(
                        onPressed: () {
                          provider.setPokemonLanguage(lang.code);
                          Navigator.pop(context);
                        },
                        child: Row(
                          children: [
                            Text(lang.flag, style: const TextStyle(fontSize: 18)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                '${lang.nameNative} (${lang.code.toUpperCase()})',
                                style: TextStyle(
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                  color: isSelected ? Theme.of(context).colorScheme.primary : null,
                                ),
                              ),
                            ),
                            if (isSelected)
                              Icon(Icons.check, size: 18, color: Theme.of(context).colorScheme.primary),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class DataManagementCard extends StatefulWidget {
  final Future<String?> Function()? exportSqliteOverride;
  final Future<String?> Function()? importSqliteOverride;

  const DataManagementCard({
    super.key,
    this.exportSqliteOverride,
    this.importSqliteOverride,
  });

  @override
  State<DataManagementCard> createState() => _DataManagementCardState();
}

class _DataManagementCardState extends State<DataManagementCard> {
  bool _isExportingSqlite = false;
  bool _isImportingSqlite = false;

  bool get _isSqliteBusy => _isExportingSqlite || _isImportingSqlite;

  Future<void> _confirmFullRestore(
    BuildContext context,
    DexProvider dexProvider,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: Theme.of(ctx).colorScheme.error,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(t.backup_restore_confirm_title)),
          ],
        ),
        content: Text(t.backup_restore_confirm_body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t.cancel),
          ),
          ElevatedButton(
            key: const Key('settings_restore_confirm_button'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t.backup_restore_confirm_btn),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await dexProvider.importJsonData();
    }
  }

  Future<void> _handleSqliteExport() async {
    if (_isSqliteBusy) return;
    setState(() => _isExportingSqlite = true);
    try {
      if (widget.exportSqliteOverride != null) {
        await widget.exportSqliteOverride!();
      } else {
        await DexStorageService.exportRawSqliteDatabase();
      }
    } catch (e) {
      NotificationHelper.showError('${t.error_export} $e');
    } finally {
      if (mounted) {
        setState(() => _isExportingSqlite = false);
      }
    }
  }

  Future<void> _confirmSqliteImport(
    BuildContext context,
    DexProvider dexProvider,
  ) async {
    if (_isSqliteBusy) return;

    ShinyHuntProvider? shinyProvider;
    try {
      shinyProvider = context.read<ShinyHuntProvider>();
    } catch (_) {}

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.orange),
            const SizedBox(width: 8),
            Expanded(child: Text(t.recovery_import_sqlite_confirm_title)),
          ],
        ),
        content: Text(t.recovery_import_sqlite_confirm_body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t.cancel),
          ),
          ElevatedButton(
            key: const Key('settings_import_sqlite_confirm_button'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t.backup_restore_confirm_btn),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isImportingSqlite = true);
    try {
      if (shinyProvider != null) {
        await shinyProvider.discardPendingWrites();
      }
      final imported = widget.importSqliteOverride != null
          ? await widget.importSqliteOverride!()
          : await DexStorageService.importRawSqliteDatabase(
              showNotifications: false,
            );
      if (imported == null) return;
      await dexProvider.reloadFromDatabase();
      if (shinyProvider != null) {
        await shinyProvider.loadHunts(replaceInMemory: true);
      }
      NotificationHelper.showSuccess(t.recovery_import_sqlite_success);
    } on InvalidSqliteBackupException {
      NotificationHelper.showError(t.recovery_import_sqlite_invalid);
    } catch (e) {
      NotificationHelper.showError('${t.recovery_import_sqlite_failed}: $e');
    } finally {
      if (mounted) {
        setState(() => _isImportingSqlite = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dexProvider = context.watch<DexProvider>();
    final bool showSqliteTools =
        !kIsWeb ||
        widget.exportSqliteOverride != null ||
        widget.importSqliteOverride != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingsHelper.buildSectionHeader(
          context,
          t.data_management,
          Icons.save,
        ),
        Card(
          child: Column(
            children: [
              ListTile(
                key: const Key('settings_add_dexes_tile'),
                leading: const Icon(Icons.download, color: Colors.green),
                title: Text(t.backup_add_dexes_title),
                subtitle: Text(t.backup_add_dexes_sub),
                onTap: () => ImportDexPreviewDialog.runImportFlow(
                  context,
                  dexProvider,
                  targetFolderId: 'root',
                ),
              ),
              const Divider(height: 1),
              ListTile(
                key: const Key('settings_export_full_tile'),
                leading: const Icon(Icons.upload),
                title: Text(t.backup_export_full_title),
                subtitle: Text(t.backup_export_full_sub),
                onTap: () async {
                  if (dexProvider.userDexes.isNotEmpty) {
                    await DexStorageService.exportDexes(
                      dexProvider.userDexes,
                      dexProvider,
                    );
                  }
                },
              ),
              if (!kIsWeb) ...[
                const Divider(height: 1),
                ListTile(
                  key: const Key('settings_export_zip_tile'),
                  leading: const Icon(Icons.folder_zip_outlined),
                  title: Text('${t.backup_export_full_title} (ZIP)'),
                  subtitle: Text(t.event_backup_include_proofs),
                  onTap: () async {
                    bool includeProofs = true;
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => StatefulBuilder(
                        builder: (ctx, setDialogState) => AlertDialog(
                          title: Text('${t.backup_export_full_title} (ZIP)'),
                          content: CheckboxListTile(
                            value: includeProofs,
                            title: Text(t.event_backup_include_proofs),
                            onChanged: (v) =>
                                setDialogState(() => includeProofs = v ?? true),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: Text(t.cancel),
                            ),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: Text(t.save),
                            ),
                          ],
                        ),
                      ),
                    );
                    if (confirmed == true) {
                      await DexStorageService.exportFullBackupZip(
                        dexProvider,
                        includeProofs: includeProofs,
                      );
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  key: const Key('settings_import_zip_tile'),
                  leading: const Icon(Icons.unarchive_outlined, color: Colors.orange),
                  title: Text('${t.backup_restore_full_title} (ZIP)'),
                  subtitle: Text(t.event_backup_include_proofs),
                  onTap: () => dexProvider.importZipData(),
                ),
              ],
              if (showSqliteTools) ...[
                const Divider(height: 1),
                ListTile(
                  key: const Key('settings_export_sqlite_tile'),
                  leading: const Icon(Icons.storage_rounded),
                  title: Text(t.backup_export_sqlite_title),
                  subtitle: Text(t.backup_export_sqlite_sub),
                  trailing: _isExportingSqlite
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  onTap: _isSqliteBusy ? null : _handleSqliteExport,
                ),
                const Divider(height: 1),
                ListTile(
                  key: const Key('settings_import_sqlite_tile'),
                  leading: const Icon(Icons.restore_page_rounded, color: Colors.orange),
                  title: Text(t.backup_import_sqlite_title),
                  subtitle: Text(t.backup_import_sqlite_sub),
                  trailing: _isImportingSqlite
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  onTap: _isSqliteBusy
                      ? null
                      : () => _confirmSqliteImport(context, dexProvider),
                ),
              ],
              if (!kIsWeb) ...[
                const Divider(height: 1),
                Builder(
                  builder: (context) {
                    OfflineImageProvider? imgProv;
                    try {
                      imgProv = context.watch<OfflineImageProvider>();
                    } catch (_) {
                      imgProv = null;
                    }
                    final String subtitle;
                    if (imgProv != null &&
                        imgProv.progress.status ==
                            OfflineDownloadStatus.downloading) {
                      subtitle = t.offline_images_entry_downloading.replaceAll(
                        '{pct}',
                        '${(imgProv.progress.fraction * 100).round()}',
                      );
                    } else if (imgProv != null &&
                        imgProv.stats.totalFiles > 0) {
                      subtitle = t.offline_images_entry_summary
                          .replaceAll(
                            '{size}',
                            formatOfflineBytes(imgProv.stats.totalBytes),
                          )
                          .replaceAll(
                            '{count}',
                            '${imgProv.stats.totalFiles}',
                          );
                    } else {
                      subtitle = t.offline_images_entry_empty;
                    }
                    return ListTile(
                      key: const Key('settings_offline_images_tile'),
                      leading: const Icon(Icons.offline_pin_outlined),
                      title: Text(t.offline_images_entry_title),
                      subtitle: Text(subtitle),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const OfflineImagesScreen(),
                        ),
                      ),
                    );
                  },
                ),
              ],
              const Divider(height: 1),
              ListTile(
                key: const Key('settings_restore_full_tile'),
                leading: Icon(
                  Icons.restore,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(t.backup_restore_full_title),
                subtitle: Text(t.backup_restore_full_sub),
                onTap: () => _confirmFullRestore(context, dexProvider),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class CommunityCard extends StatelessWidget {
  const CommunityCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingsHelper.buildSectionHeader(
          context,
          t.community_support,
          Icons.people_alt,
        ),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.bug_report_outlined),
                title: Text(t.report_issue_title),
                subtitle: Text(t.report_issue_sub),
                trailing: const Icon(Icons.open_in_new, size: 16),
                onTap: () => SettingsHelper.launchURL(
                  'https://github.com/RaptorClash/pkscope/issues/new/choose',
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.code),
                title: Text(t.contribute_title),
                subtitle: Text(t.contribute_sub),
                trailing: const Icon(Icons.open_in_new, size: 16),
                onTap: () => SettingsHelper.launchURL(
                  'https://github.com/RaptorClash/pkscope',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class CreditsCard extends StatelessWidget {
  const CreditsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final trans = Translations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingsHelper.buildSectionHeader(
          context,
          trans.credits,
          Icons.favorite_rounded,
        ),
        Card(
          child: Column(
            children: [
              _buildCreditLink(
                trans,
                'credit_api_title',
                'credit_api_sub',
                Icons.api_rounded,
                'https://pokeapi.co/',
              ),
              const Divider(height: 1),
              _buildCreditLink(
                trans,
                'credit_inspi_title',
                'credit_inspi_sub',
                Icons.lightbulb_outline_rounded,
                'https://drive.google.com/drive/folders/1jgopfeGuNA8oJX6mnYearpnNti4a8W-v',
              ),
              const Divider(height: 1),
              _buildCreditLink(
                trans,
                'credit_pokewiki_title',
                'credit_pokewiki_sub',
                Icons.menu_book,
                'https://www.pokewiki.de/',
              ),
              const Divider(height: 1),
              _buildCreditLink(
                trans,
                'credit_bisafans_title',
                'credit_bisafans_sub',
                Icons.article,
                'https://www.bisafans.de/',
              ),
              const Divider(height: 1),
              _buildCreditLink(
                trans,
                'credit_shiny_gen1_title',
                'credit_shiny_gen1_sub',
                Icons.auto_awesome,
                'https://bluemoonfalls.com/pages/shinies/gen-1-shiny-hunting',
              ),
              const Divider(height: 1),
              _buildCreditLink(
                trans,
                'credit_shiny_silph_scope_title',
                'credit_shiny_silph_scope_sub',
                Icons.play_circle_filled,
                'https://youtu.be/2s6QxW-3BcE?is=T0lmNtgkVIMapARw',
              ),
              const Divider(height: 1),
              _buildCreditLink(
                trans,
                'credit_glitch_gen2_title',
                'credit_glitch_gen2_sub',
                Icons.bug_report_rounded,
                'https://glitchcity.wiki/wiki/Guides:Mail_Writer_Codes',
              ),
              const Divider(height: 1),
              _buildCreditLink(
                trans,
                'credit_balls_title',
                'credit_balls_sub',
                Icons.catching_pokemon,
                'https://docs.google.com/spreadsheets/d/1bvIx7Q2Lxp7efHRrUh48WkuwirNlKardwSHVz_R8kA0/edit',
              ),
              const Divider(height: 1),
              _buildCreditLink(
                trans,
                'credit_bulbapedia_title',
                'credit_bulbapedia_sub',
                Icons.menu_book_rounded,
                'https://bulbapedia.bulbagarden.net/wiki/Catch_rate',
              ),
              const Divider(height: 1),
              _buildCreditLink(
                trans,
                'credit_ribbons_title',
                'credit_ribbons_sub',
                Icons.workspace_premium,
                'https://github.com/SlyAceZeta/Ribbons.Guide',
              ),
              const Divider(height: 1),
              _buildCreditLink(
                trans,
                'credit_pkhex_title',
                'credit_pkhex_sub',
                Icons.code_rounded,
                'https://github.com/kwsch/PKHeX',
              ),
              const Divider(height: 1),
              _buildCreditLink(
                trans,
                'credit_ai_title',
                'credit_ai_sub',
                Icons.memory,
                'https://gemini.google.com/',
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.gavel_rounded),
                title: Text(trans.credit_licenses_title),
                subtitle: Text(trans.credit_licenses_sub),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'PKScope',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCreditLink(
    Translations trans,
    String titleKey,
    String subKey,
    IconData icon,
    String url, {
    bool isDirectText = false,
  }) {
    return ListTile(
      leading: Icon(icon),
      title: Text(isDirectText ? titleKey : (trans[titleKey] ?? titleKey)),
      subtitle: Text(isDirectText ? subKey : (trans[subKey] ?? subKey)),
      trailing: const Icon(Icons.open_in_new, size: 16),
      onTap: () => SettingsHelper.launchURL(url),
    );
  }
}
