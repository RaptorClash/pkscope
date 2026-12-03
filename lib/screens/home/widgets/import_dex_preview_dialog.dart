import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/strings.g.dart';
import '../../../models/dex_import_export_models.dart';
import '../../../models/user_dex.dart';
import '../../../providers/dex_provider.dart';
import '../../../services/dex_storage_service.dart';
import '../../../utils/dex_logic_helper.dart';
import '../../../utils/notification_helper.dart';

/// User choices returned from [ImportDexPreviewDialog].
class ImportDexPreviewSelection {
  final Set<String> selectedDexIds;
  final bool wrapInNewFolder;
  final String wrapperFolderTitle;

  const ImportDexPreviewSelection({
    required this.selectedDexIds,
    required this.wrapInNewFolder,
    required this.wrapperFolderTitle,
  });
}

/// Interactive preview and selection dialog for non-destructive Dex imports.
class ImportDexPreviewDialog extends StatefulWidget {
  final ParsedDexImportBundle bundle;
  final Set<String> existingTitlesLowerInTarget;
  final String targetFolderLabel;

  const ImportDexPreviewDialog({
    super.key,
    required this.bundle,
    required this.existingTitlesLowerInTarget,
    required this.targetFolderLabel,
  });

  /// Shows the preview dialog and returns the user's [ImportDexPreviewSelection], or `null` if cancelled.
  static Future<ImportDexPreviewSelection?> show(
    BuildContext context, {
    required ParsedDexImportBundle bundle,
    required Set<String> existingTitlesLowerInTarget,
    required String targetFolderLabel,
  }) {
    return showDialog<ImportDexPreviewSelection>(
      context: context,
      builder: (ctx) => ImportDexPreviewDialog(
        bundle: bundle,
        existingTitlesLowerInTarget: existingTitlesLowerInTarget,
        targetFolderLabel: targetFolderLabel,
      ),
    );
  }

  /// Runs the end-to-end non-destructive JSON import flow (file picker -> parse -> preview -> persist).
  static Future<void> runImportFlow(
    BuildContext context,
    DexProvider provider, {
    String targetFolderId = 'root',
    String? targetFolderName,
  }) async {
    final picked = await DexStorageService.pickImportJsonFile();
    if (picked == null) return;

    final bundle = DexStorageService.parseImportPayload(
      picked.data,
      fileName: picked.fileName,
    );
    if (bundle == null || bundle.dexes.isEmpty) {
      NotificationHelper.showWarning(t.import_dexes_empty_error);
      return;
    }

    final effectiveTargetId = (targetFolderId != 'root' &&
            provider.folders.any((f) => f.id == targetFolderId))
        ? targetFolderId
        : 'root';

    final childIds =
        (provider.structure[effectiveTargetId] ?? const <String>[]).toSet();
    final existingTitlesLower = provider.userDexes
        .where((d) => childIds.contains(d.id))
        .map((d) => d.title.toLowerCase())
        .toSet();

    final resolvedTargetLabel = effectiveTargetId == 'root'
        ? t.root_folder_name
        : (targetFolderName ??
            provider.folders
                .where((f) => f.id == effectiveTargetId)
                .firstOrNull
                ?.title ??
            t.root_folder_name);

    if (!context.mounted) return;
    final selection = await ImportDexPreviewDialog.show(
      context,
      bundle: bundle,
      existingTitlesLowerInTarget: existingTitlesLower,
      targetFolderLabel: resolvedTargetLabel,
    );
    if (selection == null || selection.selectedDexIds.isEmpty) return;

    final result = await provider.importSelectedDexes(
      bundle: bundle,
      selectedSourceDexIds: selection.selectedDexIds,
      targetFolderId: effectiveTargetId,
      wrapInNewFolder: selection.wrapInNewFolder,
      wrapperFolderTitle: selection.wrapperFolderTitle,
      collisionSuffix: t.import_dexes_collision_suffix,
    );

    if (result.importedDexCount > 0) {
      NotificationHelper.showSuccess(
        t.import_dexes_success
            .replaceAll('{count}', result.importedDexCount.toString()),
      );
    }
  }

  @override
  State<ImportDexPreviewDialog> createState() => _ImportDexPreviewDialogState();
}

class _ImportDexPreviewDialogState extends State<ImportDexPreviewDialog> {
  late final Set<String> _selectedIds;
  bool _wrapInNewFolder = false;
  late final TextEditingController _folderController;

  @override
  void initState() {
    super.initState();
    _selectedIds = widget.bundle.dexes.map((d) => d.id).toSet();
    final dateStr = DateTime.now().toIso8601String().split('T').first;
    _folderController = TextEditingController(
      text: '${t.import_dexes_collision_suffix.replaceAll('(', '').replaceAll(')', '')} ($dateStr)',
    );
  }

  @override
  void dispose() {
    _folderController.dispose();
    super.dispose();
  }

  void _selectAll() {
    setState(() {
      _selectedIds
        ..clear()
        ..addAll(widget.bundle.dexes.map((d) => d.id));
    });
  }

  void _selectNone() {
    setState(() => _selectedIds.clear());
  }

  String _targetSummaryText() {
    if (_wrapInNewFolder) {
      final name = _folderController.text.trim();
      final effectiveName =
          name.isNotEmpty ? name : t.import_dexes_bundle_folder_hint;
      return t.import_dexes_target_label.replaceAll(
        '{target}',
        t.import_dexes_target_new_folder.replaceAll('{folder}', effectiveName),
      );
    }
    if (widget.targetFolderLabel == t.root_folder_name) {
      return t.import_dexes_target_label.replaceAll(
        '{target}',
        t.import_dexes_target_root,
      );
    }
    return t.import_dexes_target_label.replaceAll(
      '{target}',
      t.import_dexes_target_folder
          .replaceAll('{folder}', widget.targetFolderLabel),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = widget.bundle.dexes.length;
    final selectedCount = _selectedIds.length;
    final fileName = widget.bundle.sourceFileName ?? 'import.json';

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 680),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.download_rounded,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  t.import_dexes_title,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.green.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              t.import_dexes_non_destructive_badge,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.green.shade400,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            t.import_dexes_file_info
                                .replaceAll('{fileName}', fileName)
                                .replaceAll('{count}', total.toString()),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.hintColor,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                t.import_dexes_selected_count
                                    .replaceAll(
                                      '{selected}',
                                      selectedCount.toString(),
                                    )
                                    .replaceAll('{total}', total.toString()),
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              TextButton(
                                onPressed: _selectAll,
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                child: Text(t.import_dexes_select_all),
                              ),
                              TextButton(
                                onPressed: _selectNone,
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                child: Text(t.import_dexes_select_none),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),

                    // Selectable Dex List
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.all(14),
                        itemCount: widget.bundle.dexes.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final dex = widget.bundle.dexes[index];
                          final isSelected = _selectedIds.contains(dex.id);
                          final folderTitle =
                              widget.bundle.folderTitleForDex(dex.id);
                          final hasCollision = !_wrapInNewFolder &&
                              folderTitle == null &&
                              widget.existingTitlesLowerInTarget
                                  .contains(dex.title.toLowerCase());
                          return _DexImportOptionTile(
                            dex: dex,
                            isSelected: isSelected,
                            hasCollision: hasCollision,
                            sourceFolderTitle: folderTitle,
                            onChanged: (checked) {
                              setState(() {
                                if (checked == true) {
                                  _selectedIds.add(dex.id);
                                } else {
                                  _selectedIds.remove(dex.id);
                                }
                              });
                            },
                          );
                        },
                      ),
                    ),

                    const Divider(height: 1),

                    // Bundle Option + Target Summary
                    Material(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.25),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SwitchListTile(
                              key: const Key('import_bundle_folder_switch'),
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              value: _wrapInNewFolder,
                              title: Text(
                                t.import_dexes_bundle_in_folder,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                t.import_dexes_bundle_in_folder_sub,
                                style: theme.textTheme.bodySmall,
                              ),
                              onChanged: (val) =>
                                  setState(() => _wrapInNewFolder = val),
                            ),
                            if (_wrapInNewFolder) ...[
                              const SizedBox(height: 6),
                              TextField(
                                key: const Key('import_bundle_folder_field'),
                                controller: _folderController,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  isDense: true,
                                  hintText: t.import_dexes_bundle_folder_hint,
                                  prefixIcon: const Icon(
                                    Icons.folder_outlined,
                                    size: 18,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Icon(
                                  Icons.place_outlined,
                                  size: 15,
                                  color: theme.hintColor,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    _targetSummaryText(),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.hintColor,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const Divider(height: 1),

            // Footer Actions
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(t.cancel),
                  ),
                  ElevatedButton(
                    key: const Key('import_confirm_button'),
                    onPressed: selectedCount == 0
                        ? null
                        : () {
                            Navigator.pop(
                              context,
                              ImportDexPreviewSelection(
                                selectedDexIds: Set<String>.from(_selectedIds),
                                wrapInNewFolder: _wrapInNewFolder,
                                wrapperFolderTitle: _folderController.text,
                              ),
                            );
                          },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.download_done, size: 18),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            selectedCount == 1
                                ? t.import_dexes_confirm_single_btn
                                : t.import_dexes_confirm_btn.replaceAll(
                                    '{count}',
                                    selectedCount.toString(),
                                  ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DexImportOptionTile extends StatelessWidget {
  final UserDex dex;
  final bool isSelected;
  final bool hasCollision;
  final String? sourceFolderTitle;
  final ValueChanged<bool?> onChanged;

  const _DexImportOptionTile({
    required this.dex,
    required this.isSelected,
    required this.hasCollision,
    required this.sourceFolderTitle,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final regionName = (t['region_${dex.region}'] ?? dex.region).toString();
    int caughtCount;
    try {
      caughtCount = context.read<DexProvider>().getCaughtCount(dex);
    } catch (_) {
      caughtCount = DexLogicHelper.getCaughtCount(dex);
    }

    return Material(
      color: theme.colorScheme.surfaceContainerHighest.withValues(
        alpha: isSelected ? 0.35 : 0.15,
      ),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onChanged(!isSelected),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: isSelected,
                onChanged: onChanged,
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          dex.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (hasCollision)
                          _InfoBadge(
                            label: t.import_dexes_collision_badge.replaceAll(
                              '{suffix}',
                              t.import_dexes_collision_suffix,
                            ),
                            color: Colors.amber.shade700,
                          ),
                        if (dex.isShinyDex)
                          _InfoBadge(
                            label: t.import_dexes_shiny_badge,
                            color: Colors.purple,
                          ),
                        if (sourceFolderTitle != null &&
                            sourceFolderTitle!.isNotEmpty)
                          _InfoBadge(
                            label: sourceFolderTitle!,
                            color: Colors.blueAccent,
                            icon: Icons.folder_outlined,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        regionName,
                        '${t.caught}: $caughtCount',
                        if (dex.customBoxes.isNotEmpty)
                          t.import_dexes_custom_boxes_count.replaceAll(
                            '{count}',
                            dex.customBoxes.length.toString(),
                          ),
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.hintColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const _InfoBadge({
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 3),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
