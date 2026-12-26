import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/strings.g.dart';
import '../../services/scanner_core/ml/ml_form_manifest.dart';
import '../../services/scanner_core/ml/ml_form_model_manager.dart';
import '../../services/scanner_core/models/scanner_settings.dart';

/// Reusable responsive card for downloading, importing, configuring, and
/// removing the optional local ONNX ML form-detection model pack.
class MlFormModelCard extends StatefulWidget {
  final MlFormModelManager modelManager;
  final ScannerSettings settings;
  final ValueChanged<ScannerSettings> onSettingsChanged;
  final Future<String?> Function()? onPickLocalZip;
  final Future<Uint8List?> Function()? onPickLocalZipBytes;

  const MlFormModelCard({
    super.key,
    required this.modelManager,
    required this.settings,
    required this.onSettingsChanged,
    this.onPickLocalZip,
    this.onPickLocalZipBytes,
  });

  @override
  State<MlFormModelCard> createState() => _MlFormModelCardState();
}

class _MlFormModelCardState extends State<MlFormModelCard> {
  bool _actionInFlight = false;

  Future<void> _handleDownload() async {
    if (_actionInFlight) return;
    _actionInFlight = true;
    try {
      await widget.modelManager.downloadFromOta();
    } catch (_) {
      // Error state is already surfaced via modelManager.status.
    } finally {
      _actionInFlight = false;
    }
  }

  Future<void> _handleCheckUpdate() async {
    if (_actionInFlight) return;
    _actionInFlight = true;
    try {
      await widget.modelManager.checkForUpdate();
    } catch (e) {
      widget.modelManager.reportError('$e');
    } finally {
      _actionInFlight = false;
    }
  }

  Future<void> _handleImportZip() async {
    if (_actionInFlight) return;
    _actionInFlight = true;
    try {
      if (widget.onPickLocalZipBytes != null) {
        final bytes = await widget.onPickLocalZipBytes!();
        if (bytes == null || bytes.isEmpty) return;
        await widget.modelManager.importFromZipBytes(bytes);
      } else if (widget.onPickLocalZip != null) {
        final filePath = await widget.onPickLocalZip!();
        if (filePath == null || filePath.trim().isEmpty) return;
        await widget.modelManager.importFromZipFile(filePath);
      } else {
        final file = await openFile(
          acceptedTypeGroups: const [
            XTypeGroup(label: 'ZIP Model Pack', extensions: ['zip']),
          ],
        );
        if (file == null) return;
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty) return;
        await widget.modelManager.importFromZipBytes(bytes);
      }
    } catch (_) {
      // Error state is surfaced via modelManager.status.
    } finally {
      _actionInFlight = false;
    }
  }

  Future<void> _handleDelete() async {
    if (_actionInFlight) return;
    _actionInFlight = true;
    try {
      await widget.modelManager.deleteModel();
      if (mounted && widget.settings.enableMlFormDetection) {
        widget.onSettingsChanged(
          widget.settings.copyWith(enableMlFormDetection: false),
        );
      }
    } finally {
      _actionInFlight = false;
    }
  }

  Future<void> _handleSwitchVersion(
    BuildContext dialogContext,
    MlFormManifest target,
  ) async {
    if (_actionInFlight) return;
    Navigator.of(dialogContext).pop();
    _actionInFlight = true;
    try {
      await widget.modelManager.switchToVersion(target);
    } catch (_) {
      // Error state is already surfaced via modelManager.status.
    } finally {
      _actionInFlight = false;
    }
  }

  Future<void> _openVersionsDialog(Translations tr) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFFB388FF) : const Color(0xFF7C4DFF);
    final green = isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A);

    bool loading = true;
    String? fetchError;
    bool startedFetch = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            if (!startedFetch) {
              startedFetch = true;
              widget.modelManager.fetchAvailableVersions().then((_) {
                if (!dialogContext.mounted) return;
                setDialogState(() {
                  loading = false;
                });
              }).catchError((Object e) {
                if (!dialogContext.mounted) return;
                setDialogState(() {
                  loading = false;
                  fetchError = '$e';
                });
              });
            }

            return ValueListenableBuilder<MlModelStatus>(
              valueListenable: widget.modelManager.status,
              builder: (context, status, _) {
                final versions = status.availableVersions;
                final activeVersion = status.installedManifest?.modelVersion;

                return AlertDialog(
                  key: const Key('dialog_ml_form_versions'),
                  title: Text(
                    tr.scanner_ml_form_versions_title,
                    style: const TextStyle(fontSize: 16),
                  ),
                  content: SizedBox(
                    width: 420,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (loading) ...[
                            Row(
                              children: [
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    tr.scanner_ml_form_versions_loading,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                          ],
                          if (fetchError != null) ...[
                            Text(
                              '${tr.scanner_ml_form_error_prefix} $fetchError',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: isDark
                                    ? Colors.red.shade300
                                    : Colors.red.shade700,
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          if (versions.isEmpty && !loading)
                            Text(
                              tr.scanner_ml_form_versions_empty,
                              style: const TextStyle(fontSize: 12),
                            )
                          else
                            for (final entry in versions)
                              _buildVersionTile(
                                dialogContext: dialogContext,
                                tr: tr,
                                entry: entry,
                                isActive: entry.modelVersion == activeVersion,
                                isCached:
                                    status.isVersionCached(entry.modelVersion),
                                accent: accent,
                                green: green,
                                isDark: isDark,
                              ),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: Text(tr.close),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildVersionTile({
    required BuildContext dialogContext,
    required Translations tr,
    required MlFormManifest entry,
    required bool isActive,
    required bool isCached,
    required Color accent,
    required Color green,
    required bool isDark,
  }) {
    final borderMuted = isDark ? const Color(0xFF2F2F42) : Colors.grey.shade300;
    final subColor = isDark ? Colors.white60 : Colors.black54;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isActive ? green.withValues(alpha: 0.55) : borderMuted,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'v${entry.modelVersion}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (isActive)
                _buildMiniBadge(tr.scanner_ml_form_version_active, green),
              if (isCached)
                _buildMiniBadge(tr.scanner_ml_form_version_cached, accent),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${entry.displayName} · ${entry.mode.name} · '
            '${_formatMb(entry.totalBytes)}'
            '${entry.publishedAt != null ? ' · ${entry.publishedAt}' : ''}',
            style: TextStyle(fontSize: 10, color: subColor),
          ),
          if (entry.releaseNotes != null && entry.releaseNotes!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              entry.releaseNotes!,
              style: TextStyle(fontSize: 10, color: subColor),
            ),
          ],
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              key: Key('btn_ml_version_switch_${entry.modelVersion}'),
              onPressed: isActive
                  ? null
                  : () => _handleSwitchVersion(dialogContext, entry),
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
              ),
              child: Text(
                tr.scanner_ml_form_version_switch_btn,
                style: const TextStyle(fontSize: 10.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  String _formatMb(int bytes) {
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tr = context
            .dependOnInheritedWidgetOfExactType<
              InheritedLocaleData<AppLocale, Translations>
            >()
            ?.translations ??
        t;
    final accent = isDark ? const Color(0xFFB388FF) : const Color(0xFF7C4DFF);
    final cardBg = isDark ? const Color(0xFF222230) : Colors.grey.shade50;
    final borderMuted = isDark ? const Color(0xFF2F2F42) : Colors.grey.shade300;
    final subColor = isDark ? Colors.white60 : Colors.black54;

    return ValueListenableBuilder<MlModelStatus>(
      valueListenable: widget.modelManager.status,
      builder: (context, status, _) {
        final isActiveBorder =
            status.isReady && widget.settings.enableMlFormDetection;

        return Container(
          key: const Key('ml_form_model_card'),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isActiveBorder
                  ? accent.withValues(alpha: 0.55)
                  : borderMuted,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(tr, status, accent, isDark),
              if (status.state == MlModelLifecycleState.unsupported) ...[
                const SizedBox(height: 6),
                Text(
                  tr.scanner_ml_form_web_unsupported,
                  style: TextStyle(fontSize: 10.5, color: subColor),
                ),
              ] else if (status.state == MlModelLifecycleState.downloading ||
                  status.state == MlModelLifecycleState.verifying) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: status.progress.clamp(0.0, 1.0),
                    minHeight: 6,
                    color: accent,
                    backgroundColor: borderMuted,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  status.state == MlModelLifecycleState.verifying
                      ? tr.scanner_ml_form_verifying
                      : tr.scanner_ml_form_downloading.replaceAll(
                          '{percent}',
                          (status.progress * 100).round().toString(),
                        ),
                  style: TextStyle(fontSize: 10.5, color: subColor),
                ),
              ] else if (status.isReady) ...[
                _buildReadyBody(
                  tr,
                  status,
                  accent,
                  borderMuted,
                  subColor,
                  isDark,
                ),
              ] else ...[
                const SizedBox(height: 6),
                Text(
                  tr.scanner_ml_form_subtitle,
                  style: TextStyle(fontSize: 10.5, color: subColor),
                ),
                if (status.state == MlModelLifecycleState.error &&
                    status.errorMessage != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${tr.scanner_ml_form_error_prefix} ${status.errorMessage}',
                    style: TextStyle(
                      fontSize: 10,
                      color: isDark ? Colors.red.shade300 : Colors.red.shade700,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    FilledButton.icon(
                      key: const Key('btn_ml_form_download'),
                      onPressed: _handleDownload,
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      icon: const Icon(Icons.download_rounded, size: 14),
                      label: Text(
                        tr.scanner_ml_form_download_btn,
                        style: const TextStyle(fontSize: 10.5),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const Key('btn_ml_form_import_zip'),
                      onPressed: _handleImportZip,
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      icon: const Icon(Icons.folder_zip_outlined, size: 14),
                      label: Text(
                        tr.scanner_ml_form_import_btn,
                        style: const TextStyle(fontSize: 10.5),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const Key('btn_ml_form_versions'),
                      onPressed: () => _openVersionsDialog(tr),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      icon: const Icon(Icons.history_rounded, size: 14),
                      label: Text(
                        tr.scanner_ml_form_versions_btn,
                        style: const TextStyle(fontSize: 10.5),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader(
    Translations t,
    MlModelStatus status,
    Color accent,
    bool isDark,
  ) {
    final badgeText = switch (status.state) {
      MlModelLifecycleState.unsupported => 'Web',
      MlModelLifecycleState.ready => t.scanner_ml_form_installed,
      MlModelLifecycleState.downloading ||
      MlModelLifecycleState.verifying =>
        '${(status.progress * 100).round()}%',
      _ => t.scanner_ml_form_not_installed,
    };

    final badgeColor = status.state == MlModelLifecycleState.ready
        ? (isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A))
        : accent;

    return Row(
      children: [
        Icon(Icons.psychology_outlined, size: 15, color: accent),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            t.scanner_ml_form_title,
            overflow: TextOverflow.ellipsis,
            maxLines: 2,
            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: badgeColor.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            badgeText,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
              color: badgeColor,
            ),
          ),
        ),
        if (status.isReady) ...[
          const SizedBox(width: 4),
          SizedBox(
            height: 28,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Switch(
                key: const Key('switch_ml_form_enabled'),
                value: widget.settings.enableMlFormDetection,
                activeThumbColor: accent,
                onChanged: (enabled) => widget.onSettingsChanged(
                  widget.settings.copyWith(enableMlFormDetection: enabled),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildReadyBody(
    Translations t,
    MlModelStatus status,
    Color accent,
    Color borderMuted,
    Color subColor,
    bool isDark,
  ) {
    final manifest = status.installedManifest!;
    final settings = widget.settings;
    final amber = isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
    final red = isDark ? Colors.red.shade300 : Colors.red.shade700;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (status.errorMessage != null && status.errorMessage!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            key: const Key('banner_ml_form_error'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: red.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: red.withValues(alpha: 0.35)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    '${t.scanner_ml_form_error_prefix} ${status.errorMessage}',
                    style: TextStyle(fontSize: 10, color: red),
                  ),
                ),
                IconButton(
                  key: const Key('btn_ml_form_dismiss_error'),
                  onPressed: widget.modelManager.clearError,
                  icon: Icon(Icons.close_rounded, size: 14, color: red),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 22,
                    minHeight: 22,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        ],
        if (status.hasUpdate) ...[
          const SizedBox(height: 8),
          Container(
            key: const Key('banner_ml_form_update'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: amber.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: amber.withValues(alpha: 0.35)),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Text(
                  t.scanner_ml_form_update_available.replaceAll(
                    '{version}',
                    status.availableUpdate!.modelVersion,
                  ),
                  style: TextStyle(fontSize: 10, color: amber),
                ),
                TextButton(
                  key: const Key('btn_ml_form_update'),
                  onPressed: _handleDownload,
                  style: TextButton.styleFrom(
                    foregroundColor: amber,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(
                    t.scanner_ml_form_update_btn,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 4),
        Text(
          '${manifest.displayName} · ${manifest.mode.name} · '
          'v${manifest.modelVersion} · ${_formatMb(manifest.totalBytes)}',
          style: TextStyle(fontSize: 10, color: subColor),
        ),
        if (settings.enableMlFormDetection) ...[
          Divider(height: 16, color: borderMuted),
          Text(
            t.scanner_ml_form_priority_label,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                key: const Key('chip_ml_priority_after'),
                label: Text(
                  t.scanner_ml_form_priority_after_hsv,
                  style: const TextStyle(fontSize: 10),
                ),
                selected: !settings.preferMlOverColor,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => widget.onSettingsChanged(
                  settings.copyWith(preferMlOverColor: false),
                ),
              ),
              ChoiceChip(
                key: const Key('chip_ml_priority_prefer'),
                label: Text(
                  t.scanner_ml_form_priority_prefer_ml,
                  style: const TextStyle(fontSize: 10),
                ),
                selected: settings.preferMlOverColor,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => widget.onSettingsChanged(
                  settings.copyWith(preferMlOverColor: true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  t.scanner_ml_form_confidence_label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${(settings.mlFormConfidenceThreshold * 100).round()}%',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: accent,
                ),
              ),
            ],
          ),
          Slider(
            key: const Key('slider_ml_confidence'),
            value: settings.mlFormConfidenceThreshold.clamp(
              ScannerSettings.minMlConfidenceThreshold,
              ScannerSettings.maxMlConfidenceThreshold,
            ),
            min: ScannerSettings.minMlConfidenceThreshold,
            max: ScannerSettings.maxMlConfidenceThreshold,
            divisions: 45,
            activeColor: accent,
            onChanged: (val) => widget.onSettingsChanged(
              settings.copyWith(mlFormConfidenceThreshold: val),
            ),
          ),
        ],
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            OutlinedButton.icon(
              key: const Key('btn_ml_form_check_updates'),
              onPressed: _handleCheckUpdate,
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 13),
              label: Text(
                t.scanner_ml_form_check_updates,
                style: const TextStyle(fontSize: 10),
              ),
            ),
            OutlinedButton.icon(
              key: const Key('btn_ml_form_versions'),
              onPressed: () => _openVersionsDialog(t),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              icon: const Icon(Icons.history_rounded, size: 13),
              label: Text(
                t.scanner_ml_form_versions_btn,
                style: const TextStyle(fontSize: 10),
              ),
            ),
            OutlinedButton.icon(
              key: const Key('btn_ml_form_import_zip'),
              onPressed: _handleImportZip,
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              icon: const Icon(Icons.folder_zip_outlined, size: 13),
              label: Text(
                t.scanner_ml_form_import_btn,
                style: const TextStyle(fontSize: 10),
              ),
            ),
            OutlinedButton.icon(
              key: const Key('btn_ml_form_remove'),
              onPressed: _handleDelete,
              style: OutlinedButton.styleFrom(
                foregroundColor:
                    isDark ? Colors.red.shade300 : Colors.red.shade700,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              icon: const Icon(Icons.delete_outline_rounded, size: 13),
              label: Text(
                t.scanner_ml_form_remove_btn,
                style: const TextStyle(fontSize: 10),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
