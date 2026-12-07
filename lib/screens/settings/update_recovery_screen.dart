import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/strings.g.dart';
import '../../services/database_service.dart';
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
}

/// Standalone recovery screen shown when app or database initialization fails.
///
/// Allows users to check for a hotfix update, open the downgrade screen,
/// optionally retry initialization, or inspect/copy technical error details
/// without requiring SQLite or [DexProvider].
class UpdateRecoveryScreen extends StatefulWidget {
  final String errorMessage;
  final Future<void> Function()? onRetry;
  final Future<UpdateInfo?> Function()? checkForUpdateOverride;
  final WidgetBuilder? downgradeScreenBuilder;
  final Future<void> Function()? onResetBundledDbOverride;

  const UpdateRecoveryScreen({
    super.key,
    required this.errorMessage,
    this.onRetry,
    this.checkForUpdateOverride,
    this.downgradeScreenBuilder,
    this.onResetBundledDbOverride,
  });

  @override
  State<UpdateRecoveryScreen> createState() => _UpdateRecoveryScreenState();
}

class _UpdateRecoveryScreenState extends State<UpdateRecoveryScreen> {
  bool _isCheckingUpdate = false;
  bool _isRetrying = false;
  bool _isResettingDb = false;
  _RecoveryStatusKind _statusKind = _RecoveryStatusKind.none;

  Future<void> _handleCheckForUpdates() async {
    if (_isCheckingUpdate) return;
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
    if (onRetry == null || _isRetrying || _isResettingDb) return;
    setState(() => _isRetrying = true);
    try {
      await onRetry();
    } finally {
      if (mounted) {
        setState(() => _isRetrying = false);
      }
    }
  }

  Future<void> _handleCopyError() async {
    await Clipboard.setData(ClipboardData(text: widget.errorMessage));
    if (!mounted) return;
    setState(() => _statusKind = _RecoveryStatusKind.copied);
  }

  Future<void> _handleResetBundledDb() async {
    if (_isResettingDb || _isRetrying || kIsWeb) return;
    setState(() {
      _isResettingDb = true;
      _statusKind = _RecoveryStatusKind.none;
    });
    try {
      if (widget.onResetBundledDbOverride != null) {
        await widget.onResetBundledDbOverride!();
      } else {
        await DatabaseService.instance.resetAppDatabaseToBundled();
      }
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
    };
    final bool isErrorBanner =
        _statusKind == _RecoveryStatusKind.checkFailed ||
        _statusKind == _RecoveryStatusKind.noUpdate ||
        _statusKind == _RecoveryStatusKind.dbResetFailed;

    return Scaffold(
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
                      onPressed: (_isCheckingUpdate || _isResettingDb || _isRetrying)
                          ? null
                          : _handleCheckForUpdates,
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
                      onPressed: (_isResettingDb || _isRetrying)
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
                  if (!kIsWeb) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: (_isResettingDb || _isRetrying)
                            ? null
                            : _handleResetBundledDb,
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
                        onPressed: (_isRetrying || _isResettingDb)
                            ? null
                            : _handleRetry,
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
