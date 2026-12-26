import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/strings.g.dart';
import '../../services/scanner_core/ml/ml_form_model_manager.dart';
import '../../services/scanner_core/models/scanner_settings.dart';

/// Reusable responsive card for downloading, importing, configuring, and
/// removing the optional local ONNX ML form-detection model pack.
class MlFormModelCard extends StatefulWidget {
  final MlFormModelManager modelManager;
  final ScannerSettings settings;
  final ValueChanged<ScannerSettings> onSettingsChanged;
  final Future<String?> Function()? onPickLocalZip;

  const MlFormModelCard({
    super.key,
    required this.modelManager,
    required this.settings,
    required this.onSettingsChanged,
    this.onPickLocalZip,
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
    } catch (_) {
      // Non-fatal; keep current UI state responsive.
    } finally {
      _actionInFlight = false;
    }
  }

  Future<void> _handleImportZip() async {
    if (_actionInFlight) return;
    _actionInFlight = true;
    try {
      String? filePath;
      if (widget.onPickLocalZip != null) {
        filePath = await widget.onPickLocalZip!();
      } else {
        final file = await openFile(
          acceptedTypeGroups: const [
            XTypeGroup(label: 'ZIP Model Pack', extensions: ['zip']),
          ],
        );
        filePath = file?.path;
      }
      if (filePath == null || filePath.trim().isEmpty) return;
      await widget.modelManager.importFromZipFile(filePath);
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
      if (widget.settings.enableMlFormDetection) {
        widget.onSettingsChanged(
          widget.settings.copyWith(enableMlFormDetection: false),
        );
      }
    } finally {
      _actionInFlight = false;
    }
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
