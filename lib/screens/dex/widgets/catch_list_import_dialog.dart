import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../i18n/strings.g.dart';
import '../../../models/dex_view_models.dart';
import '../../../models/user_dex.dart';
import '../../../providers/dex_provider.dart';
import '../../../services/import/catch_list_import_service.dart';
import '../../../services/import/catch_list_models.dart';

/// Unified modal dialog / sheet for importing catch lists from Pokémon HOME /
/// Tracker JSON exports, Showdown pastes, CSV/TSV files, or plain text lists.
///
/// Returns the [BatchUpdateResult] when applied so callers can surface an Undo
/// snackbar immediately.
class CatchListImportDialog extends StatefulWidget {
  final UserDex dex;
  final List<DexDisplayEntry> dexEntries;
  final DexProvider provider;

  const CatchListImportDialog({
    super.key,
    required this.dex,
    required this.dexEntries,
    required this.provider,
  });

  static Future<BatchUpdateResult?> show(
    BuildContext context, {
    required UserDex dex,
    required List<DexDisplayEntry> dexEntries,
    required DexProvider provider,
  }) {
    final isNarrow = MediaQuery.sizeOf(context).width < 640;
    if (isNarrow) {
      return Navigator.of(context).push<BatchUpdateResult>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => Scaffold(
            body: SafeArea(
              child: CatchListImportDialog(
                dex: dex,
                dexEntries: dexEntries,
                provider: provider,
              ),
            ),
          ),
        ),
      );
    }

    return showDialog<BatchUpdateResult>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720),
          child: CatchListImportDialog(
            dex: dex,
            dexEntries: dexEntries,
            provider: provider,
          ),
        ),
      ),
    );
  }

  @override
  State<CatchListImportDialog> createState() => _CatchListImportDialogState();
}

class _CatchListImportDialogState extends State<CatchListImportDialog> {
  final TextEditingController _controller = TextEditingController();
  CatchListImportMode _mode = CatchListImportMode.merge;
  late CatchListPreview _preview;
  bool _isApplying = false;

  @override
  void initState() {
    super.initState();
    _preview = _computePreview('');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  CatchListPreview _computePreview(String text) {
    return CatchListImportService.buildPreview(
      text,
      widget.dex,
      widget.dexEntries,
      _mode,
    );
  }

  void _refreshPreview() {
    setState(() {
      _preview = _computePreview(_controller.text);
    });
  }

  String _formatLabel(CatchListFormat format) {
    return switch (format) {
      CatchListFormat.csv => t.catch_import_format_csv,
      CatchListFormat.showdown => t.catch_import_format_showdown,
      CatchListFormat.homeJson => t.catch_import_format_home_json,
      CatchListFormat.plainList => t.catch_import_format_plain,
      CatchListFormat.unknown => t.catch_import_format_unknown,
    };
  }

  Future<void> _pickFile() async {
    try {
      const group = XTypeGroup(
        label: 'Catch List',
        extensions: ['csv', 'tsv', 'txt', 'json'],
      );
      final file = await openFile(acceptedTypeGroups: const [group]);
      if (file == null) return;
      final content = await file.readAsString();
      if (!mounted) return;
      _controller.text = content;
      _refreshPreview();
    } catch (_) {
      // Ignore canceled or unreadable file selection gracefully.
    }
  }

  Future<void> _pasteClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted || data?.text == null) return;
    _controller.text = data!.text!;
    _refreshPreview();
  }

  Future<void> _apply() async {
    if (_isApplying) return;
    setState(() => _isApplying = true);
    final result = await CatchListImportService.applyImport(
      widget.provider,
      widget.dex,
      _preview,
      _mode,
    );
    if (!mounted) return;
    setState(() => _isApplying = false);
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(result);
    }
  }

  Widget _buildStatCard(
    BuildContext context, {
    required String label,
    required int count,
    required Color color,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$count',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final canApply = !_isApplying &&
        (_preview.hasAnyChanges ||
            _preview.matchedRecordsByUniqueId.values.any(
              (r) => r.isShiny || r.isAlpha,
            ));

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t.catch_import_title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: t.close,
                onPressed: () {
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: _pickFile,
                icon: const Icon(Icons.upload_file, size: 18),
                label: Text(t.catch_import_pick_file),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: _pasteClipboard,
                icon: const Icon(Icons.content_paste, size: 18),
                label: Text(t.catch_import_paste),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    t.catch_import_detected_format(
                      format: _formatLabel(_preview.detectedFormat),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const Key('catch_import_input_field'),
                    controller: _controller,
                    minLines: 4,
                    maxLines: 7,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                    decoration: InputDecoration(
                      hintText: t.catch_import_input_hint,
                      filled: true,
                      fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.3),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onChanged: (_) => _refreshPreview(),
                  ),
                  const SizedBox(height: 10),
                  RadioGroup<CatchListImportMode>(
                    groupValue: _mode,
                    onChanged: (val) {
                      if (val == null) return;
                      _mode = val;
                      _refreshPreview();
                    },
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Radio<CatchListImportMode>(
                              value: CatchListImportMode.merge,
                              visualDensity: VisualDensity.compact,
                            ),
                            Flexible(child: Text(t.catch_import_mode_merge)),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Radio<CatchListImportMode>(
                              value: CatchListImportMode.overwrite,
                              visualDensity: VisualDensity.compact,
                            ),
                            Flexible(
                              child: Text(t.catch_import_mode_overwrite),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 460 ? 4 : 2;
                      const spacing = 8.0;
                      final cardWidth =
                          (constraints.maxWidth - (cols - 1) * spacing) / cols;
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          SizedBox(
                            width: cardWidth,
                            child: _buildStatCard(
                              context,
                              label: t.catch_import_stat_new,
                              count: _preview.newlyMatched.length,
                              color: Colors.green,
                            ),
                          ),
                          SizedBox(
                            width: cardWidth,
                            child: _buildStatCard(
                              context,
                              label: t.catch_import_stat_already,
                              count: _preview.alreadyCaught.length,
                              color: cs.primary,
                            ),
                          ),
                          SizedBox(
                            width: cardWidth,
                            child: _buildStatCard(
                              context,
                              label: _mode == CatchListImportMode.overwrite
                                  ? t.catch_import_stat_uncheck
                                  : t.catch_import_stat_locked,
                              count: _mode == CatchListImportMode.overwrite
                                  ? _preview.toUncheckInOverwrite.length
                                  : _preview.skippedShinyLocked.length,
                              color: Colors.amber.shade700,
                            ),
                          ),
                          SizedBox(
                            width: cardWidth,
                            child: _buildStatCard(
                              context,
                              label: t.catch_import_stat_unmatched,
                              count: _preview.unmatchedLines.length,
                              color: cs.error,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  if (_preview.unmatchedLines.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ExpansionTile(
                      tilePadding: const EdgeInsets.symmetric(horizontal: 8),
                      title: Text(
                        t.catch_import_unmatched_title(
                          count: _preview.unmatchedLines.length,
                        ),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      children: _preview.unmatchedLines
                          .take(50)
                          .map(
                            (line) => ListTile(
                              dense: true,
                              leading: const Icon(
                                Icons.warning_amber_rounded,
                                size: 16,
                              ),
                              title: Text(
                                line,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              TextButton(
                onPressed: () {
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                },
                child: Text(t.cancel),
              ),
              FilledButton.icon(
                key: const Key('catch_import_apply_button'),
                onPressed: canApply ? _apply : null,
                icon: _isApplying
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_done, size: 18),
                label: Text(t.catch_import_apply_btn),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
