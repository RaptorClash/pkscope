import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../providers/dex_provider.dart';
import '../../providers/shiny_hunt_provider.dart';
import '../../services/database_service.dart';
import '../../services/dex_storage_service.dart';
import '../../utils/update_helper.dart';
import '../../widgets/dialogs/update_dialog.dart';
import 'downgrade_screen.dart';

enum _RecoveryStatusKind {
  none,
  noUpdate,
  checkFailed,
  copied,
  dbResetDone,
  dbResetFailed,
  exportDone,
  exportFailed,
  importDone,
  importFailed,
}

/// Standalone recovery screen shown when app or database initialization fails,
/// or when opened manually / via crash-loop protection.
///
/// Allows users to check for a hotfix update, open the downgrade screen,
/// export their user database (JSON or raw `.sqlite`), reset the bundled DB,
/// optionally retry initialization, or continue normally without requiring
/// `DexProvider`.
class UpdateRecoveryScreen extends StatefulWidget {
  final String errorMessage;
  final Future<void> Function()? onRetry;
  final FutureOr<void> Function()? onContinueNormally;
  final bool showBackButton;
  final Future<UpdateInfo?> Function()? checkForUpdateOverride;
  final WidgetBuilder? downgradeScreenBuilder;
  final Future<void> Function()? onResetBundledDbOverride;
  final Future<String?> Function()? exportJsonOverride;
  final Future<String?> Function()? exportSqliteOverride;
  final Future<String?> Function()? importSqliteOverride;

  const UpdateRecoveryScreen({
    super.key,
    required this.errorMessage,
    this.onRetry,
    this.onContinueNormally,
    this.showBackButton = false,
    this.checkForUpdateOverride,
    this.downgradeScreenBuilder,
    this.onResetBundledDbOverride,
    this.exportJsonOverride,
    this.exportSqliteOverride,
    this.importSqliteOverride,
  });

  @override
  State<UpdateRecoveryScreen> createState() => _UpdateRecoveryScreenState();
}

class _UpdateRecoveryScreenState extends State<UpdateRecoveryScreen> {
  bool _isCheckingUpdate = false;
  bool _isRetrying = false;
  bool _isResettingDb = false;
  bool _isExporting = false;
  bool _isImporting = false;
  bool _isContinuing = false;
  _RecoveryStatusKind _statusKind = _RecoveryStatusKind.none;
  String? _statusDetail;

  bool get _isBusy =>
      _isCheckingUpdate ||
      _isResettingDb ||
      _isRetrying ||
      _isExporting ||
      _isImporting ||
      _isContinuing;

  Future<void> _handleCheckForUpdates() async {
    if (_isBusy) return;
    setState(() {
      _isCheckingUpdate = true;
      _statusKind = _RecoveryStatusKind.none;
    });

    try {
      final checker = widget.checkForUpdateOverride ?? UpdateHelper.checkForUpdate;
      final updateInfo = await checker();
      if (!mounted) return;

      setState(() => _isCheckingUpdate = false);
      if (updateInfo != null) {
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => UpdateDialog(updateInfo: updateInfo),
        );
      } else {
        setState(() => _statusKind = _RecoveryStatusKind.noUpdate);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isCheckingUpdate = false;
        _statusKind = _RecoveryStatusKind.checkFailed;
      });
    }
  }

  Future<void> _handleRetry() async {
    final onRetry = widget.onRetry;
    if (onRetry == null || _isBusy) return;
    setState(() => _isRetrying = true);
    try {
      await onRetry();
    } finally {
      if (mounted) {
        setState(() => _isRetrying = false);
      }
    }
  }

  Future<void> _handleContinueNormally() async {
    final onContinue = widget.onContinueNormally;
    if (onContinue == null || _isBusy) return;
    setState(() => _isContinuing = true);
    try {
      await onContinue();
    } finally {
      if (mounted) {
        setState(() => _isContinuing = false);
      }
    }
  }

  Future<void> _handleCopyError() async {
    await Clipboard.setData(ClipboardData(text: widget.errorMessage));
    if (!mounted) return;
    setState(() => _statusKind = _RecoveryStatusKind.copied);
  }

  Future<void> _reloadActiveProvidersIfAvailable({
    bool includeShinyHunts = true,
    bool replaceShinyHuntsInMemory = false,
  }) async {
    if (!mounted) return;
    try {
      await context.read<DexProvider>().reloadFromDatabase();
    } catch (_) {
      // Standalone recovery mode (InitErrorApp) has no DexProvider in widget tree.
    }
    if (!includeShinyHunts || !mounted) return;
    try {
      await context
          .read<ShinyHuntProvider>()
          .loadHunts(replaceInMemory: replaceShinyHuntsInMemory);
    } catch (_) {
      // Standalone recovery mode (InitErrorApp) has no ShinyHuntProvider in widget tree.
    }
  }

  Future<void> _handleResetBundledDb() async {
    if (_isBusy || kIsWeb) return;
    setState(() {
      _isResettingDb = true;
      _statusKind = _RecoveryStatusKind.none;
      _statusDetail = null;
    });
    try {
      if (widget.onResetBundledDbOverride != null) {
        await widget.onResetBundledDbOverride!();
      } else {
        await DatabaseService.instance.resetAppDatabaseToBundled();
      }
      await _reloadActiveProvidersIfAvailable(includeShinyHunts: false);
      if (!mounted) return;
      setState(() {
        _isResettingDb = false;
        _statusKind = _RecoveryStatusKind.dbResetDone;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isResettingDb = false;
        _statusKind = _RecoveryStatusKind.dbResetFailed;
      });
    }
  }

  Future<void> _handleExportDatabase(Translations tr) async {
    if (_isBusy) return;
    final bool canExportSqlite = !kIsWeb || widget.exportSqliteOverride != null;

    final format = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr.recovery_export_dialog_title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr.recovery_export_dialog_subtitle,
                style: Theme.of(dialogContext).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(dialogContext).pop('json'),
                icon: const Icon(Icons.data_object),
                label: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr.recovery_export_json_title,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr.recovery_export_json_sub,
                        style: Theme.of(dialogContext).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              if (canExportSqlite) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(dialogContext).pop('sqlite'),
                  icon: const Icon(Icons.storage_rounded),
                  label: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr.recovery_export_sqlite_title,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr.recovery_export_sqlite_sub,
                          style: Theme.of(dialogContext).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(tr.cancel),
          ),
        ],
      ),
    );

    if (!mounted || format == null) return;

    setState(() {
      _isExporting = true;
      _statusKind = _RecoveryStatusKind.none;
      _statusDetail = null;
    });

    try {
      final String? exportedPath;
      if (format == 'json') {
        exportedPath = widget.exportJsonOverride != null
            ? await widget.exportJsonOverride!()
            : await DexStorageService.exportJsonFromDatabaseService();
      } else {
        exportedPath = widget.exportSqliteOverride != null
            ? await widget.exportSqliteOverride!()
            : await DexStorageService.exportRawSqliteDatabase(
                showNotifications: false,
              );
      }

      if (!mounted) return;
      if (exportedPath == null) {
        setState(() {
          _isExporting = false;
        });
        return;
      }

      setState(() {
        _isExporting = false;
        _statusKind = _RecoveryStatusKind.exportDone;
        _statusDetail = exportedPath;
      });
    } on UserDatabaseNotFoundException {
      if (!mounted) return;
      setState(() {
        _isExporting = false;
        _statusKind = _RecoveryStatusKind.exportFailed;
        _statusDetail = tr.recovery_export_db_not_found;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isExporting = false;
        _statusKind = _RecoveryStatusKind.exportFailed;
        _statusDetail = e.toString();
      });
    }
  }

  Future<void> _handleImportSqlite(Translations tr) async {
    if (_isBusy || (kIsWeb && widget.importSqliteOverride == null)) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr.recovery_import_sqlite_confirm_title),
        content: Text(tr.recovery_import_sqlite_confirm_body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(tr.cancel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(tr.backup_restore_confirm_btn),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true) return;

    setState(() {
      _isImporting = true;
      _statusKind = _RecoveryStatusKind.none;
      _statusDetail = null;
    });

    try {
      ShinyHuntProvider? shinyProvider;
      try {
        shinyProvider = context.read<ShinyHuntProvider>();
      } catch (_) {
        // Standalone recovery mode (InitErrorApp) has no ShinyHuntProvider in widget tree.
      }
      if (shinyProvider != null) {
        await shinyProvider.discardPendingWrites();
      }
      final importedName = widget.importSqliteOverride != null
          ? await widget.importSqliteOverride!()
          : await DexStorageService.importRawSqliteDatabase(
              showNotifications: false,
            );
      if (!mounted) return;
      if (importedName == null) {
        setState(() => _isImporting = false);
        return;
      }
      await _reloadActiveProvidersIfAvailable(replaceShinyHuntsInMemory: true);
      if (!mounted) return;
      setState(() {
        _isImporting = false;
        _statusKind = _RecoveryStatusKind.importDone;
        _statusDetail = importedName;
      });
    } on InvalidSqliteBackupException {
      if (!mounted) return;
      setState(() {
        _isImporting = false;
        _statusKind = _RecoveryStatusKind.importFailed;
        _statusDetail = tr.recovery_import_sqlite_invalid;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isImporting = false;
        _statusKind = _RecoveryStatusKind.importFailed;
        _statusDetail = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inheritedLocale = context
        .dependOnInheritedWidgetOfExactType<
          InheritedLocaleData<AppLocale, Translations>
        >();
    final tr = inheritedLocale?.translations ?? t;

    final String? statusMessage = switch (_statusKind) {
      _RecoveryStatusKind.none => null,
      _RecoveryStatusKind.noUpdate => tr.recovery_no_update_found,
      _RecoveryStatusKind.checkFailed => tr.recovery_check_failed,
      _RecoveryStatusKind.copied => tr.recovery_error_copied,
      _RecoveryStatusKind.dbResetDone => widget.onRetry == null
          ? tr.recovery_reset_bundled_db_done_restart
          : tr.recovery_reset_bundled_db_done,
      _RecoveryStatusKind.dbResetFailed => tr.recovery_db_reset_failed,
      _RecoveryStatusKind.exportDone =>
        _statusDetail != null && _statusDetail!.isNotEmpty
            ? '${tr.recovery_export_success}: $_statusDetail'
            : tr.recovery_export_success,
      _RecoveryStatusKind.exportFailed =>
        _statusDetail != null && _statusDetail!.isNotEmpty
            ? (_statusDetail == tr.recovery_export_db_not_found
                ? _statusDetail!
                : '${tr.recovery_export_failed}: $_statusDetail')
            : tr.recovery_export_failed,
      _RecoveryStatusKind.importDone =>
        _statusDetail != null && _statusDetail!.isNotEmpty
            ? '${tr.recovery_import_sqlite_success}: $_statusDetail'
            : tr.recovery_import_sqlite_success,
      _RecoveryStatusKind.importFailed =>
        _statusDetail != null && _statusDetail!.isNotEmpty
            ? (_statusDetail == tr.recovery_import_sqlite_invalid
                ? _statusDetail!
                : '${tr.recovery_import_sqlite_failed}: $_statusDetail')
            : tr.recovery_import_sqlite_failed,
    };
    final bool isErrorBanner =
        _statusKind == _RecoveryStatusKind.checkFailed ||
        _statusKind == _RecoveryStatusKind.noUpdate ||
        _statusKind == _RecoveryStatusKind.dbResetFailed ||
        _statusKind == _RecoveryStatusKind.exportFailed ||
        _statusKind == _RecoveryStatusKind.importFailed;
    final bool isBusy = _isBusy;
    final bool showAppBar =
        widget.showBackButton && Navigator.of(context).canPop();

    return Scaffold(
      appBar: showAppBar
          ? AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
            )
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    color: theme.colorScheme.error,
                    size: 72,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    tr.recovery_title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    tr.recovery_subtitle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (statusMessage != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isErrorBanner
                            ? theme.colorScheme.errorContainer
                            : theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        statusMessage,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isErrorBanner
                              ? theme.colorScheme.onErrorContainer
                              : theme.colorScheme.onPrimaryContainer,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: isBusy ? null : _handleCheckForUpdates,
                      icon: _isCheckingUpdate
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.system_update),
                      label: Text(
                        tr.check_for_updates,
                        textAlign: TextAlign.center,
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: theme.colorScheme.primary,
                        foregroundColor: theme.colorScheme.onPrimary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: isBusy
                          ? null
                          : () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder:
                                      widget.downgradeScreenBuilder ??
                                      (_) => const DowngradeScreen(),
                                ),
                              );
                            },
                      icon: const Icon(Icons.history),
                      label: Text(
                        tr.downgrades_title,
                        textAlign: TextAlign.center,
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: isBusy
                          ? null
                          : () => _handleExportDatabase(tr),
                      icon: _isExporting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_alt_rounded),
                      label: Text(
                        tr.recovery_export_db_button,
                        textAlign: TextAlign.center,
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                    ),
                  ),
                  if (!kIsWeb || widget.importSqliteOverride != null) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: const Key('recovery_import_sqlite_btn'),
                        onPressed: isBusy
                            ? null
                            : () => _handleImportSqlite(tr),
                        icon: _isImporting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.restore_page_rounded),
                        label: Text(
                          tr.recovery_import_sqlite_button,
                          textAlign: TextAlign.center,
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (!kIsWeb) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: isBusy ? null : _handleResetBundledDb,
                        icon: _isResettingDb
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.storage_rounded),
                        label: Text(
                          tr.recovery_reset_bundled_db,
                          textAlign: TextAlign.center,
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (widget.onRetry != null) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        onPressed: isBusy ? null : _handleRetry,
                        icon: _isRetrying
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.refresh),
                        label: Text(
                          tr.scanner_mob_retry,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ],
                  if (widget.onContinueNormally != null) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        onPressed: isBusy ? null : _handleContinueNormally,
                        icon: _isContinuing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.play_arrow_rounded),
                        label: Text(
                          tr.recovery_continue_normally,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Card(
                    elevation: 0,
                    color: theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.4,
                    ),
                    child: ExpansionTile(
                      title: Text(
                        tr.recovery_error_details,
                        style: theme.textTheme.titleSmall,
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 180),
                          child: SingleChildScrollView(
                            child: SizedBox(
                              width: double.infinity,
                              child: SelectableText(
                                widget.errorMessage,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: _handleCopyError,
                            icon: const Icon(Icons.copy, size: 18),
                            label: Text(tr.recovery_copy_error),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
