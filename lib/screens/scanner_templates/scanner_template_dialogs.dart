import 'package:material_ui/material_ui.dart';

import '../../i18n/strings.g.dart';
import '../../services/scanner_core/models/scanner_settings.dart';
import '../../services/scanner_core/models/scanner_template.dart';

Translations _resolveTranslations(BuildContext context) {
  try {
    return Translations.of(context);
  } catch (_) {
    return t;
  }
}

/// Result returned by [showSaveScannerTemplateDialog].
class SaveTemplateDialogResult {
  final bool updateExisting;
  final String name;

  const SaveTemplateDialogResult({
    required this.updateExisting,
    required this.name,
  });
}

/// Compact template selector bar rendered at the top of [DesktopScanRegionSection].
class DesktopScannerTemplateBar extends StatelessWidget {
  final List<ScannerTemplate> templates;
  final String? activeTemplateId;
  final bool isDirty;
  final bool isDark;
  final ValueChanged<String?> onSelectTemplate;
  final VoidCallback onSavePressed;
  final VoidCallback onManagePressed;

  const DesktopScannerTemplateBar({
    super.key,
    required this.templates,
    required this.activeTemplateId,
    required this.isDirty,
    required this.isDark,
    required this.onSelectTemplate,
    required this.onSavePressed,
    required this.onManagePressed,
  });

  ScannerTemplate? get _activeTemplate {
    if (activeTemplateId == null) return null;
    for (final tpl in templates) {
      if (tpl.id == activeTemplateId) return tpl;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final tr = _resolveTranslations(context);
    final active = _activeTemplate;
    final effectiveValue = active?.id;
    final borderColor = Colors.purpleAccent.withValues(alpha: 0.45);
    final bg = isDark ? const Color(0xFF222230) : Colors.grey.shade50;
    final inputBg = isDark ? const Color(0xFF171722) : Colors.white;
    final muted = isDark ? Colors.white60 : Colors.black54;

    return Container(
      key: const Key('desktop_template_bar'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(
                Icons.layers_outlined,
                size: 14,
                color: Colors.purpleAccent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: inputBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isDark ? Colors.white24 : Colors.black12,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      key: const Key('dropdown_scanner_template'),
                      isExpanded: true,
                      isDense: true,
                      value: effectiveValue ?? '',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      dropdownColor:
                          isDark ? const Color(0xFF1F2030) : Colors.white,
                      items: [
                        DropdownMenuItem<String>(
                          value: '',
                          child: Text(
                            tr.scanner_tpl_none,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: muted),
                          ),
                        ),
                        for (final tpl in templates)
                          DropdownMenuItem<String>(
                            value: tpl.id,
                            child: Text(
                              tpl.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (val) => onSelectTemplate(
                        val == null || val.isEmpty ? null : val,
                      ),
                    ),
                  ),
                ),
              ),
              if (isDirty && active != null) ...[
                const SizedBox(width: 5),
                Container(
                  key: const Key('badge_template_dirty'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    tr.scanner_tpl_dirty_badge,
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: Colors.amber,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 5),
              IconButton(
                key: const Key('btn_save_template'),
                tooltip: tr.scanner_tpl_save_btn,
                icon: const Icon(
                  Icons.save_outlined,
                  size: 16,
                  color: Colors.greenAccent,
                ),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.greenAccent.withValues(alpha: 0.14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(
                      color: Colors.greenAccent.withValues(alpha: 0.5),
                    ),
                  ),
                  minimumSize: const Size(30, 30),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: onSavePressed,
              ),
              const SizedBox(width: 4),
              IconButton(
                key: const Key('btn_manage_templates'),
                tooltip: tr.scanner_tpl_manage_tooltip,
                icon: const Icon(Icons.settings_outlined, size: 16),
                style: IconButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(
                      color: isDark ? Colors.white24 : Colors.black12,
                    ),
                  ),
                  minimumSize: const Size(30, 30),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: onManagePressed,
              ),
            ],
          ),
          if (active != null) ...[
            const SizedBox(height: 5),
            _TemplateMetaChips(template: active, isDark: isDark),
          ],
        ],
      ),
    );
  }
}

class _TemplateMetaChips extends StatelessWidget {
  final ScannerTemplate template;
  final bool isDark;

  const _TemplateMetaChips({
    required this.template,
    required this.isDark,
  });

  Widget _chip(String label, {Color? accent}) {
    final color = accent ?? (isDark ? Colors.white70 : Colors.black54);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: accent != null
            ? accent.withValues(alpha: 0.12)
            : (isDark ? const Color(0xFF171722) : Colors.grey.shade200),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: accent != null
              ? accent.withValues(alpha: 0.4)
              : (isDark ? Colors.white12 : Colors.black12),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tr = _resolveTranslations(context);
    final isRelative = template.hasWindowRelativeZones;
    final zoneCount = template.zoneCount;
    final lang = template.settings.ocrLanguage.toUpperCase();
    final intervalMs = template.settings.scanIntervalMs;

    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        if (template.kind == ScannerTemplateKind.desktop && zoneCount > 0)
          _chip(
            isRelative
                ? tr.scanner_tpl_anchor_relative
                : tr.scanner_tpl_anchor_absolute,
            accent: isRelative ? Colors.cyan : Colors.amber,
          ),
        if (zoneCount > 0)
          _chip(tr.scanner_tpl_zones_count.replaceAll('{count}', '$zoneCount')),
        _chip(
          switch (template.settings.preprocessProfile) {
            OcrPreprocessProfile.standard => tr.ocr_profile_standard,
            OcrPreprocessProfile.pixelArtDs => tr.ocr_profile_pixel_art_ds,
            OcrPreprocessProfile.cameraDisplay => tr.ocr_profile_camera_display,
          },
        ),
        _chip('${intervalMs}ms · $lang'),
      ],
    );
  }
}

/// Dialog letting the user explicitly update the active template or save a new one.
Future<SaveTemplateDialogResult?> showSaveScannerTemplateDialog(
  BuildContext context, {
  ScannerTemplate? activeTemplate,
  String? suggestedName,
}) {
  return showDialog<SaveTemplateDialogResult>(
    context: context,
    builder: (ctx) => _SaveScannerTemplateDialog(
      activeTemplate: activeTemplate,
      suggestedName: suggestedName,
    ),
  );
}

class _SaveScannerTemplateDialog extends StatefulWidget {
  final ScannerTemplate? activeTemplate;
  final String? suggestedName;

  const _SaveScannerTemplateDialog({
    this.activeTemplate,
    this.suggestedName,
  });

  @override
  State<_SaveScannerTemplateDialog> createState() =>
      _SaveScannerTemplateDialogState();
}

class _SaveScannerTemplateDialogState
    extends State<_SaveScannerTemplateDialog> {
  late bool _updateExisting;
  late final TextEditingController _nameController;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _updateExisting = widget.activeTemplate != null;
    _nameController = TextEditingController(text: widget.suggestedName ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _confirm() {
    if (_updateExisting && widget.activeTemplate != null) {
      Navigator.of(context).pop(
        SaveTemplateDialogResult(
          updateExisting: true,
          name: widget.activeTemplate!.name,
        ),
      );
      return;
    }

    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty) {
      final tr = _resolveTranslations(context);
      setState(() => _errorText = tr.scanner_tpl_name_required);
      return;
    }

    Navigator.of(context).pop(
      SaveTemplateDialogResult(
        updateExisting: false,
        name: trimmed,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tr = _resolveTranslations(context);
    final active = widget.activeTemplate;
    return AlertDialog(
      title: Text(tr.scanner_tpl_save_dialog_title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (active != null) ...[
              _SaveModeOption(
                optionKey: const Key('radio_save_template_update'),
                selected: _updateExisting,
                title: tr.scanner_tpl_update_existing,
                subtitle: tr.scanner_tpl_update_existing_sub
                    .replaceAll('{name}', active.name),
                onTap: () => setState(() {
                  _updateExisting = true;
                  _errorText = null;
                }),
              ),
              const SizedBox(height: 8),
              _SaveModeOption(
                optionKey: const Key('radio_save_template_new'),
                selected: !_updateExisting,
                title: tr.scanner_tpl_save_as_new,
                onTap: () => setState(() => _updateExisting = false),
              ),
              const SizedBox(height: 8),
            ],
            if (active == null || !_updateExisting)
              TextField(
                key: const Key('input_new_template_name'),
                controller: _nameController,
                autofocus: active == null,
                decoration: InputDecoration(
                  hintText: tr.scanner_tpl_name_hint,
                  errorText: _errorText,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (_) {
                  if (_errorText != null) setState(() => _errorText = null);
                },
                onSubmitted: (_) => _confirm(),
              ),
            const SizedBox(height: 10),
            Text(
              tr.scanner_tpl_saved_summary,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr.scanner_tpl_cancel),
        ),
        FilledButton(
          key: const Key('btn_confirm_save_template'),
          onPressed: _confirm,
          child: Text(tr.scanner_tpl_save_btn),
        ),
      ],
    );
  }
}

class _SaveModeOption extends StatelessWidget {
  final Key optionKey;
  final bool selected;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const _SaveModeOption({
    required this.optionKey,
    required this.selected,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      key: optionKey,
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? colors.primary : colors.outlineVariant,
          ),
          color: selected ? colors.primary.withValues(alpha: 0.08) : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 18,
              color: selected ? colors.primary : colors.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> _showRenameTemplateDialog(
  BuildContext context,
  String currentName,
) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _RenameTemplateDialog(currentName: currentName),
  );
}

class _RenameTemplateDialog extends StatefulWidget {
  final String currentName;

  const _RenameTemplateDialog({required this.currentName});

  @override
  State<_RenameTemplateDialog> createState() => _RenameTemplateDialogState();
}

class _RenameTemplateDialogState extends State<_RenameTemplateDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _confirm() {
    final trimmed = _controller.text.trim();
    if (trimmed.isNotEmpty) Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final tr = _resolveTranslations(context);
    return AlertDialog(
      title: Text(tr.scanner_tpl_rename),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          hintText: tr.scanner_tpl_name_hint,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        onSubmitted: (_) => _confirm(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr.scanner_tpl_cancel),
        ),
        FilledButton(
          onPressed: _confirm,
          child: Text(tr.scanner_tpl_save_btn),
        ),
      ],
    );
  }
}

Future<bool> _confirmDeleteTemplate(BuildContext context, String name) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final tr = _resolveTranslations(ctx);
      return AlertDialog(
        title: Text(tr.scanner_tpl_delete_confirm_title),
        content:
            Text(tr.scanner_tpl_delete_confirm_body.replaceAll('{name}', name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(tr.scanner_tpl_cancel),
          ),
          FilledButton(
            key: const Key('btn_confirm_delete_tpl'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(tr.scanner_tpl_delete),
          ),
        ],
      );
    },
  );
  return confirmed ?? false;
}

class _TemplateManagerBody extends StatefulWidget {
  final List<ScannerTemplate> templates;
  final String? activeTemplateId;
  final Future<void> Function(ScannerTemplate template) onApply;
  final Future<void> Function(String id, String newName) onRename;
  final Future<void> Function(ScannerTemplate template) onDuplicate;
  final Future<void> Function(String id) onDelete;
  final Future<void> Function(ScannerTemplate template) onExportSingle;
  final Future<void> Function() onExportAll;
  final Future<void> Function() onImport;
  final Future<List<ScannerTemplate>> Function()? onReload;

  const _TemplateManagerBody({
    required this.templates,
    required this.activeTemplateId,
    required this.onApply,
    required this.onRename,
    required this.onDuplicate,
    required this.onDelete,
    required this.onExportSingle,
    required this.onExportAll,
    required this.onImport,
    this.onReload,
  });

  @override
  State<_TemplateManagerBody> createState() => _TemplateManagerBodyState();
}

class _TemplateManagerBodyState extends State<_TemplateManagerBody> {
  late List<ScannerTemplate> _templates;
  String? _activeTemplateId;

  @override
  void initState() {
    super.initState();
    _templates = List<ScannerTemplate>.from(widget.templates);
    _activeTemplateId = widget.activeTemplateId;
  }

  @override
  void didUpdateWidget(covariant _TemplateManagerBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.templates != widget.templates) {
      _templates = List<ScannerTemplate>.from(widget.templates);
    }
    if (oldWidget.activeTemplateId != widget.activeTemplateId) {
      _activeTemplateId = widget.activeTemplateId;
    }
  }

  Future<void> _refreshTemplates() async {
    final reload = widget.onReload;
    if (reload == null) return;
    final next = await reload();
    if (!mounted) return;
    setState(() {
      _templates = List<ScannerTemplate>.from(next);
      if (_activeTemplateId != null &&
          !_templates.any((tpl) => tpl.id == _activeTemplateId)) {
        _activeTemplateId = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tr = _resolveTranslations(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_templates.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
            child: Text(
              tr.scanner_tpl_empty,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
            ),
          )
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: _templates.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (ctx, index) {
                final tpl = _templates[index];
                final isActive = tpl.id == _activeTemplateId;
                return Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isActive
                        ? Colors.purpleAccent.withValues(alpha: 0.1)
                        : colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isActive
                          ? Colors.purpleAccent
                          : colors.outlineVariant,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              tpl.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          FilledButton.tonal(
                            key: Key('btn_apply_tpl_${tpl.id}'),
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                            ),
                            onPressed: () async {
                              await widget.onApply(tpl);
                              if (context.mounted) Navigator.of(context).pop();
                            },
                            child: Text(
                              tr.scanner_tpl_apply,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      _TemplateMetaChips(template: tpl, isDark: isDark),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          IconButton(
                            key: Key('btn_rename_tpl_${tpl.id}'),
                            tooltip: tr.scanner_tpl_rename,
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            visualDensity: VisualDensity.compact,
                            onPressed: () async {
                              final next =
                                  await _showRenameTemplateDialog(ctx, tpl.name);
                              if (next != null) {
                                await widget.onRename(tpl.id, next);
                                await _refreshTemplates();
                              }
                            },
                          ),
                          IconButton(
                            key: Key('btn_dup_tpl_${tpl.id}'),
                            tooltip: tr.scanner_tpl_duplicate,
                            icon: const Icon(Icons.copy_outlined, size: 16),
                            visualDensity: VisualDensity.compact,
                            onPressed: () async {
                              await widget.onDuplicate(tpl);
                              await _refreshTemplates();
                            },
                          ),
                          IconButton(
                            key: Key('btn_export_tpl_${tpl.id}'),
                            tooltip: tr.scanner_tpl_export_single,
                            icon: const Icon(Icons.ios_share_outlined, size: 16),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => widget.onExportSingle(tpl),
                          ),
                          IconButton(
                            key: Key('btn_delete_tpl_${tpl.id}'),
                            tooltip: tr.scanner_tpl_delete,
                            icon: Icon(
                              Icons.delete_outline,
                              size: 16,
                              color: colors.error,
                            ),
                            visualDensity: VisualDensity.compact,
                            onPressed: () async {
                              final ok =
                                  await _confirmDeleteTemplate(ctx, tpl.name);
                              if (ok) {
                                await widget.onDelete(tpl.id);
                                await _refreshTemplates();
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 12),
        const Divider(height: 1),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const Key('btn_import_templates'),
              onPressed: () async {
                await widget.onImport();
                await _refreshTemplates();
              },
              icon: const Icon(Icons.file_download_outlined, size: 16),
              label: Text(
                tr.scanner_tpl_import,
                style: const TextStyle(fontSize: 12),
              ),
            ),
            if (_templates.isNotEmpty)
              OutlinedButton.icon(
                key: const Key('btn_export_all_templates'),
                onPressed: widget.onExportAll,
                icon: const Icon(Icons.file_upload_outlined, size: 16),
                label: Text(
                  tr.scanner_tpl_export_all,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Desktop modal dialog for managing, exporting, and importing OCR-Scanner templates.
Future<void> showScannerTemplateManagerDialog(
  BuildContext context, {
  required String title,
  required List<ScannerTemplate> templates,
  required String? activeTemplateId,
  required Future<void> Function(ScannerTemplate template) onApply,
  required Future<void> Function(String id, String newName) onRename,
  required Future<void> Function(ScannerTemplate template) onDuplicate,
  required Future<void> Function(String id) onDelete,
  required Future<void> Function(ScannerTemplate template) onExportSingle,
  required Future<void> Function() onExportAll,
  required Future<void> Function() onImport,
  Future<List<ScannerTemplate>> Function()? onReload,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) {
      final tr = _resolveTranslations(ctx);
      return AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 460,
          child: _TemplateManagerBody(
            templates: templates,
            activeTemplateId: activeTemplateId,
            onApply: onApply,
            onRename: onRename,
            onDuplicate: onDuplicate,
            onDelete: onDelete,
            onExportSingle: onExportSingle,
            onExportAll: onExportAll,
            onImport: onImport,
            onReload: onReload,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr.scanner_tpl_close),
          ),
        ],
      );
    },
  );
}

/// Mobile/Webcam bottom sheet for selecting, saving, managing, and sharing camera templates.
Future<void> showScannerTemplateBottomSheet(
  BuildContext context, {
  required String title,
  required List<ScannerTemplate> templates,
  required String? activeTemplateId,
  required Future<void> Function() onSaveCurrent,
  required Future<void> Function(ScannerTemplate template) onApply,
  required Future<void> Function(String id, String newName) onRename,
  required Future<void> Function(ScannerTemplate template) onDuplicate,
  required Future<void> Function(String id) onDelete,
  required Future<void> Function(ScannerTemplate template) onExportSingle,
  required Future<void> Function() onExportAll,
  required Future<void> Function() onImport,
  Future<List<ScannerTemplate>> Function()? onReload,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      final tr = _resolveTranslations(ctx);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      key: const Key('btn_sheet_save_template'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        await onSaveCurrent();
                      },
                      icon: const Icon(Icons.save_outlined, size: 16),
                      label: Text(
                        tr.scanner_tpl_save_btn,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _TemplateManagerBody(
                  templates: templates,
                  activeTemplateId: activeTemplateId,
                  onApply: onApply,
                  onRename: onRename,
                  onDuplicate: onDuplicate,
                  onDelete: onDelete,
                  onExportSingle: onExportSingle,
                  onExportAll: onExportAll,
                  onImport: onImport,
                  onReload: onReload,
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
