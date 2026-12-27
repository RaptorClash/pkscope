import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../i18n/strings.g.dart';
import '../../../models/app_theme_models.dart';
import '../../../providers/theme_provider.dart';
import '../../../theme/pkscope_theme_builder.dart';
import '../../../utils/notification_helper.dart';
import 'widgets/advanced_color_picker_dialog.dart';

/// Full-featured theme customization studio with live PKScope UI preview,
/// per-token overrides (light & dark), optional game-status overrides,
/// named custom presets, and copy/paste share-code export & import.
class ThemeStudioScreen extends StatefulWidget {
  const ThemeStudioScreen({super.key});

  @override
  State<ThemeStudioScreen> createState() => _ThemeStudioScreenState();
}

class _ThemeStudioScreenState extends State<ThemeStudioScreen> {
  bool? _editingDarkOverride;
  bool _previewSwitchOn = true;
  bool _previewCheckboxOn = true;
  int _previewTabIndex = 0;

  bool _isEditingDark(BuildContext context) {
    return _editingDarkOverride ??
        (Theme.of(context).brightness == Brightness.dark);
  }

  String _tokenLabel(ThemeColorToken token) => switch (token) {
    ThemeColorToken.primary => t.theme_studio_token_primary,
    ThemeColorToken.onPrimary => t.theme_studio_token_on_primary,
    ThemeColorToken.secondary => t.theme_studio_token_secondary,
    ThemeColorToken.tertiary => t.theme_studio_token_tertiary,
    ThemeColorToken.scaffoldBackground => t.theme_studio_token_scaffold,
    ThemeColorToken.surface => t.theme_studio_token_surface,
    ThemeColorToken.appBarBackground => t.theme_studio_token_appbar,
    ThemeColorToken.onSurface => t.theme_studio_token_on_surface,
    ThemeColorToken.outline => t.theme_studio_token_outline,
    ThemeColorToken.error => t.theme_studio_token_error,
    ThemeColorToken.primaryButton => t.theme_studio_token_primary_btn,
    ThemeColorToken.fab => t.theme_studio_token_fab,
    ThemeColorToken.activeToggle => t.theme_studio_token_active_toggle,
    ThemeColorToken.progressBar => t.theme_studio_token_progress_bar,
    ThemeColorToken.selectedChip => t.theme_studio_token_selected_chip,
  };

  String _semanticLabel(SemanticColorToken token) => switch (token) {
    SemanticColorToken.caught => t.theme_studio_token_caught,
    SemanticColorToken.shiny => t.theme_studio_token_shiny,
    SemanticColorToken.alpha => t.theme_studio_token_alpha,
  };

  Color _effectiveColorFor(
    ThemeData previewTheme,
    ThemeColorToken token,
  ) =>
      switch (token) {
        ThemeColorToken.primary => previewTheme.colorScheme.primary,
        ThemeColorToken.onPrimary => previewTheme.colorScheme.onPrimary,
        ThemeColorToken.secondary => previewTheme.colorScheme.secondary,
        ThemeColorToken.tertiary => previewTheme.colorScheme.tertiary,
        ThemeColorToken.scaffoldBackground =>
          previewTheme.scaffoldBackgroundColor,
        ThemeColorToken.surface =>
          previewTheme.cardTheme.color ?? previewTheme.colorScheme.surfaceContainer,
        ThemeColorToken.appBarBackground =>
          previewTheme.appBarTheme.backgroundColor ??
              previewTheme.colorScheme.surface,
        ThemeColorToken.onSurface => previewTheme.colorScheme.onSurface,
        ThemeColorToken.outline => previewTheme.colorScheme.outline,
        ThemeColorToken.error => previewTheme.colorScheme.error,
        ThemeColorToken.primaryButton =>
          previewTheme.elevatedButtonTheme.style?.backgroundColor?.resolve({}) ??
              previewTheme.colorScheme.primary,
        ThemeColorToken.fab =>
          previewTheme.floatingActionButtonTheme.backgroundColor ??
              previewTheme.colorScheme.primary,
        ThemeColorToken.activeToggle =>
          previewTheme.switchTheme.trackColor?.resolve({WidgetState.selected}) ??
              previewTheme.colorScheme.primary,
        ThemeColorToken.progressBar =>
          previewTheme.progressIndicatorTheme.color ??
              previewTheme.colorScheme.primary,
        ThemeColorToken.selectedChip =>
          previewTheme.chipTheme.selectedColor ??
              previewTheme.colorScheme.primaryContainer,
      };

  Future<void> _editToken(
    BuildContext context,
    ThemeProvider tp,
    ThemeData previewTheme,
    bool isDark,
    ThemeColorToken token,
  ) async {
    final current = _effectiveColorFor(previewTheme, token);
    final contrastBg = token == ThemeColorToken.onSurface
        ? previewTheme.scaffoldBackgroundColor
        : (token == ThemeColorToken.onPrimary
              ? previewTheme.colorScheme.primary
              : null);
    final picked = await AdvancedColorPickerDialog.show(
      context,
      title: _tokenLabel(token),
      initialColor: current,
      isDarkMode: isDark,
      showAlpha: true,
      contrastAgainst: contrastBg,
    );
    if (picked != null) {
      await tp.setTokenOverride(
        isDarkMode: isDark,
        token: token,
        color: picked,
      );
    }
  }

  Future<void> _editSemanticToken(
    BuildContext context,
    ThemeProvider tp,
    ThemeData previewTheme,
    bool isDark,
    SemanticColorToken token,
  ) async {
    final ext = previewTheme.extension<PkScopeSemanticColors>() ??
        (isDark
            ? PkScopeSemanticColors.darkDefaults
            : PkScopeSemanticColors.lightDefaults);
    final current = switch (token) {
      SemanticColorToken.caught => ext.caught,
      SemanticColorToken.shiny => ext.shiny,
      SemanticColorToken.alpha => ext.alpha,
    };
    final picked = await AdvancedColorPickerDialog.show(
      context,
      title: _semanticLabel(token),
      initialColor: current,
      isDarkMode: isDark,
      showAlpha: false,
    );
    if (picked != null) {
      await tp.setSemanticOverride(token, picked);
    }
  }

  Future<void> _showSavePresetDialog(
    BuildContext context,
    ThemeProvider tp,
  ) async {
    final saved = await showDialog<String>(
      context: context,
      builder: (_) => _TextPromptDialog(
        title: t.theme_studio_preset_save_title,
        hintText: t.theme_studio_preset_name_hint,
        confirmLabel: t.theme_studio_preset_save_btn,
        fieldKey: const Key('studio_preset_name_field'),
        confirmKey: const Key('studio_preset_confirm_save'),
      ),
    );
    if (saved != null && saved.isNotEmpty) {
      await tp.saveCustomPreset(name: saved);
      NotificationHelper.showSuccess(
        t.theme_studio_preset_saved.replaceAll('{name}', saved),
      );
    }
  }

  Future<void> _showRenamePresetDialog(
    BuildContext context,
    ThemeProvider tp,
    CustomThemePreset preset,
  ) async {
    final nextName = await showDialog<String>(
      context: context,
      builder: (_) => _TextPromptDialog(
        title: t.theme_studio_preset_rename,
        initialValue: preset.name,
        confirmLabel: t.apply,
      ),
    );
    if (nextName != null && nextName.isNotEmpty) {
      await tp.renameCustomPreset(preset.id, nextName);
    }
  }

  Future<void> _showShareDialog(
    BuildContext context,
    ThemeProvider tp,
  ) async {
    final activePreset = tp.activePresets
        .where((p) => p.id == tp.activePresetId)
        .firstOrNull;
    final snapshot = tp.buildSnapshotPreset(
      activePreset?.name ?? 'PKScope Custom Theme',
    );
    final shareCode = ThemeShareCodec.encodePreset(snapshot);
    final jsonCode = ThemeShareCodec.encodePresetJson(snapshot);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.theme_studio_share_title),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SelectableText(
                  shareCode,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      icon: const Icon(Icons.copy, size: 16),
                      label: Text(t.theme_studio_share_copy),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: shareCode));
                        NotificationHelper.showSuccess(
                          t.theme_studio_share_copied,
                        );
                      },
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.data_object, size: 16),
                      label: Text(t.theme_studio_share_copy_json),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: jsonCode));
                        NotificationHelper.showSuccess(
                          t.theme_studio_share_copied,
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t.close),
          ),
        ],
      ),
    );
  }

  Future<void> _showImportDialog(
    BuildContext context,
    ThemeProvider tp,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ImportThemeDialog(themeProvider: tp),
    );
  }

  Widget _buildPreviewTabContent(ThemeData previewTheme) {
    final cs = previewTheme.colorScheme;
    final sem = previewTheme.extension<PkScopeSemanticColors>() ??
        (previewTheme.brightness == Brightness.dark
            ? PkScopeSemanticColors.darkDefaults
            : PkScopeSemanticColors.lightDefaults);

    return switch (_previewTabIndex) {
      // Tab 0: Home Screen (Folder, Dex card + progress bar, mini FAB)
      0 => Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.folder, color: cs.primary),
                    title: Text(
                      t.theme_studio_preview_folder_title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      t.theme_studio_preview_folder_sub,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right, size: 18),
                  ),
                ),
                const SizedBox(height: 10),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: cs.primary,
                              child: Icon(
                                Icons.catching_pokemon,
                                size: 18,
                                color: cs.onPrimary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.theme_studio_preview_sample_dex,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: cs.onSurface,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    t.theme_studio_preview_sample_sub,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: cs.onSurfaceVariant,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '698 / 1025',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: cs.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: const LinearProgressIndicator(
                            value: 0.68,
                            minHeight: 8,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 44),
              ],
            ),
            Positioned(
              right: 2,
              bottom: 0,
              child: FloatingActionButton.small(
                heroTag: null,
                onPressed: () {},
                child: const Icon(Icons.add),
              ),
            ),
          ],
        ),

      // Tab 1: Pokédex (Search bar, FilterChips, 3x2 PC-Box slot grid)
      1 => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(Icons.search, size: 18, color: cs.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t.theme_studio_preview_search_hint,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                FilterChip(
                  label: Text(t.theme_studio_preview_chip_all),
                  selected: true,
                  onSelected: (_) {},
                ),
                FilterChip(
                  label: Text(t.theme_studio_preview_chip_missing),
                  selected: false,
                  onSelected: (_) {},
                ),
                FilterChip(
                  label: Text(t.theme_studio_preview_shiny),
                  selected: false,
                  onSelected: (_) {},
                ),
              ],
            ),
            const SizedBox(height: 10),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.05,
              children: [
                _MiniBoxSlot(
                  numLabel: '#001',
                  badge: t.theme_studio_preview_caught,
                  accent: sem.caught,
                  cardColor: previewTheme.cardTheme.color ?? cs.surfaceContainer,
                  borderColor: sem.caught,
                ),
                _MiniBoxSlot(
                  numLabel: '#025',
                  badge: t.theme_studio_preview_shiny,
                  accent: sem.shiny,
                  cardColor: previewTheme.cardTheme.color ?? cs.surfaceContainer,
                  borderColor: sem.shiny,
                ),
                _MiniBoxSlot(
                  numLabel: '#143',
                  badge: t.theme_studio_preview_alpha,
                  accent: sem.alpha,
                  cardColor: previewTheme.cardTheme.color ?? cs.surfaceContainer,
                  borderColor: sem.alpha,
                ),
                _MiniBoxSlot(
                  numLabel: '#004',
                  badge: t.theme_studio_preview_chip_missing,
                  accent: cs.onSurfaceVariant,
                  cardColor: cs.surfaceContainerLowest,
                  borderColor: cs.outlineVariant,
                  muted: true,
                ),
                _MiniBoxSlot(
                  numLabel: '#007',
                  badge: t.theme_studio_preview_caught,
                  accent: sem.caught,
                  cardColor: previewTheme.cardTheme.color ?? cs.surfaceContainer,
                  borderColor: sem.caught,
                ),
                _MiniBoxSlot(
                  numLabel: '#133',
                  badge: t.theme_studio_preview_shiny,
                  accent: sem.shiny,
                  cardColor: previewTheme.cardTheme.color ?? cs.surfaceContainer,
                  borderColor: sem.shiny,
                ),
              ],
            ),
          ],
        ),

      // Tab 2: Shiny Hunt Tracker
      2 => Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.theme_studio_preview_hunt_title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            t.theme_studio_preview_hunt_sub,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _StatusBadge(
                      label: t.theme_studio_preview_hunt_phase,
                      color: sem.shiny,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '1.428',
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                          color: cs.primary,
                        ),
                      ),
                      Text(
                        t.theme_studio_preview_hunt_encounters,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: const LinearProgressIndicator(
                    value: 0.42,
                    minHeight: 7,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () {},
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('+1'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {},
                      icon: const Icon(Icons.pause, size: 16),
                      label: Text(t.shiny_hunt_pause),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: cs.error,
                        foregroundColor: cs.onError,
                      ),
                      onPressed: () {},
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: Text(t.theme_studio_preview_error_btn),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

      // Tab 3: Controls, Switches, Checkboxes & Error Banner
      _ => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  SwitchListTile(
                    dense: true,
                    title: Text(t.theme_studio_preview_switch),
                    value: _previewSwitchOn,
                    onChanged: (v) => setState(() => _previewSwitchOn = v),
                  ),
                  const Divider(height: 1),
                  CheckboxListTile(
                    dense: true,
                    title: Text(t.theme_studio_preview_checkbox),
                    value: _previewCheckboxOn,
                    onChanged: (v) =>
                        setState(() => _previewCheckboxOn = v ?? false),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cs.errorContainer,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cs.error.withValues(alpha: 0.45)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: cs.onErrorContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t.theme_studio_preview_warning,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: cs.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton(
                  onPressed: () {},
                  child: Text(t.theme_studio_preview_primary_btn),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: cs.secondary,
                    side: BorderSide(color: cs.secondary),
                  ),
                  onPressed: () {},
                  child: Text(t.theme_studio_preview_secondary_btn),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: cs.error,
                    foregroundColor: cs.onError,
                  ),
                  onPressed: () {},
                  child: Text(t.theme_studio_preview_error_btn),
                ),
              ],
            ),
          ],
        ),
    };
  }

  Widget _buildPreviewCard(ThemeData previewTheme) {
    final cs = previewTheme.colorScheme;
    final contrast = PkScopeThemeBuilder.contrastRatio(
      cs.onSurface,
      previewTheme.scaffoldBackgroundColor,
    );
    final contrastOk = contrast >= 4.5;

    return Theme(
      data: previewTheme,
      child: Container(
        decoration: BoxDecoration(
          color: previewTheme.scaffoldBackgroundColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cs.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Preview AppBar
            Container(
              color: previewTheme.appBarTheme.backgroundColor,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      t.theme_studio_preview_title,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: cs.onSurface,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: (contrastOk
                              ? const Color(0xFF4CAF50)
                              : const Color(0xFFFFB300))
                          .withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      (contrastOk
                              ? t.theme_studio_wcag_ok
                              : t.theme_studio_wcag_warn)
                          .replaceAll('{ratio}', contrast.toStringAsFixed(1)),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: contrastOk
                            ? const Color(0xFF4CAF50)
                            : const Color(0xFFFFB300),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // 4-tab preview selector
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<int>(
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                  segments: [
                    ButtonSegment<int>(
                      value: 0,
                      label: Text(
                        t.theme_studio_preview_tab_home,
                        key: const Key('preview_tab_home'),
                      ),
                    ),
                    ButtonSegment<int>(
                      value: 1,
                      label: Text(
                        t.theme_studio_preview_tab_dex,
                        key: const Key('preview_tab_dex'),
                      ),
                    ),
                    ButtonSegment<int>(
                      value: 2,
                      label: Text(
                        t.theme_studio_preview_tab_hunt,
                        key: const Key('preview_tab_hunt'),
                      ),
                    ),
                    ButtonSegment<int>(
                      value: 3,
                      label: Text(
                        t.theme_studio_preview_tab_controls,
                        key: const Key('preview_tab_controls'),
                      ),
                    ),
                  ],
                  selected: {_previewTabIndex},
                  onSelectionChanged: (sel) {
                    setState(() => _previewTabIndex = sel.first);
                  },
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: _buildPreviewTabContent(previewTheme),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTokenSection(
    BuildContext context,
    ThemeProvider tp,
    ThemeData previewTheme,
    bool isDark,
    String title,
    List<ThemeColorToken> tokens,
  ) {
    final overrides = tp.overridesFor(isDark);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            const SizedBox(height: 8),
            for (final token in tokens)
              _TokenRow(
                tileKey: Key('studio_token_${token.name}'),
                resetKey: Key('studio_reset_${token.name}'),
                label: _tokenLabel(token),
                color: _effectiveColorFor(previewTheme, token),
                isOverridden: overrides.valueFor(token) != null,
                onTap: () => _editToken(context, tp, previewTheme, isDark, token),
                onReset: () => tp.setTokenOverride(
                  isDarkMode: isDark,
                  token: token,
                  color: null,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlsColumn(
    BuildContext context,
    ThemeProvider tp,
    ThemeData previewTheme,
    bool isDark,
  ) {
    final semExt = previewTheme.extension<PkScopeSemanticColors>() ??
        (isDark
            ? PkScopeSemanticColors.darkDefaults
            : PkScopeSemanticColors.lightDefaults);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Preset action bar
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ElevatedButton.icon(
              key: const Key('studio_save_preset_btn'),
              icon: const Icon(Icons.save_outlined, size: 18),
              label: Text(t.theme_studio_preset_save_btn),
              onPressed: () => _showSavePresetDialog(context, tp),
            ),
            OutlinedButton.icon(
              key: const Key('studio_share_btn'),
              icon: const Icon(Icons.share_outlined, size: 18),
              label: Text(t.theme_studio_share_copy),
              onPressed: () => _showShareDialog(context, tp),
            ),
            OutlinedButton.icon(
              key: const Key('studio_import_btn'),
              icon: const Icon(Icons.file_download_outlined, size: 18),
              label: Text(t.theme_studio_import_title),
              onPressed: () => _showImportDialog(context, tp),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Saved custom presets list
        if (tp.activePresets.isNotEmpty) ...[
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.theme_presets_title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final preset in tp.activePresets)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        tp.activePresetId == preset.id
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        color: tp.activePresetId == preset.id
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                      title: Text(
                        preset.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => tp.applyPreset(preset),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: t.theme_studio_preset_rename,
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () =>
                                _showRenamePresetDialog(context, tp, preset),
                          ),
                          IconButton(
                            tooltip: t.theme_studio_preset_delete,
                            icon: Icon(
                              Icons.delete_outline,
                              size: 18,
                              color: Theme.of(context).colorScheme.error,
                            ),
                            onPressed: () async {
                              await tp.deleteCustomPreset(preset.id);
                              NotificationHelper.showInfo(
                                t.theme_studio_preset_deleted,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],

        _buildTokenSection(
          context,
          tp,
          previewTheme,
          isDark,
          t.theme_studio_group_core,
          const [
            ThemeColorToken.primary,
            ThemeColorToken.onPrimary,
            ThemeColorToken.secondary,
            ThemeColorToken.tertiary,
          ],
        ),
        _buildTokenSection(
          context,
          tp,
          previewTheme,
          isDark,
          t.theme_studio_group_surfaces,
          const [
            ThemeColorToken.scaffoldBackground,
            ThemeColorToken.surface,
            ThemeColorToken.appBarBackground,
          ],
        ),
        _buildTokenSection(
          context,
          tp,
          previewTheme,
          isDark,
          t.theme_studio_group_text,
          const [
            ThemeColorToken.onSurface,
            ThemeColorToken.outline,
            ThemeColorToken.error,
          ],
        ),

        // Optional Granular Buttons & Components section (collapsible)
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ExpansionTile(
            key: const Key('studio_components_expansion'),
            title: Text(
              t.theme_studio_group_components,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            subtitle: Text(
              t.theme_studio_group_components_hint,
              style: const TextStyle(fontSize: 12),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            children: [
              for (final token in const [
                ThemeColorToken.primaryButton,
                ThemeColorToken.fab,
                ThemeColorToken.activeToggle,
                ThemeColorToken.progressBar,
                ThemeColorToken.selectedChip,
              ])
                _TokenRow(
                  tileKey: Key('studio_token_${token.name}'),
                  resetKey: Key('studio_reset_${token.name}'),
                  label: _tokenLabel(token),
                  color: _effectiveColorFor(previewTheme, token),
                  isOverridden:
                      tp.overridesFor(isDark).valueFor(token) != null,
                  onTap: () =>
                      _editToken(context, tp, previewTheme, isDark, token),
                  onReset: () => tp.setTokenOverride(
                    isDarkMode: isDark,
                    token: token,
                    color: null,
                  ),
                ),
            ],
          ),
        ),

        // Optional Game Status Colors (collapsible)
        Card(
          margin: const EdgeInsets.only(bottom: 16),
          child: ExpansionTile(
            title: Text(
              t.theme_studio_group_game,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            subtitle: Text(
              t.theme_studio_group_game_hint,
              style: const TextStyle(fontSize: 12),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            children: [
              for (final token in SemanticColorToken.values)
                _TokenRow(
                  tileKey: Key('studio_semantic_${token.name}'),
                  resetKey: Key('studio_semantic_reset_${token.name}'),
                  label: _semanticLabel(token),
                  color: switch (token) {
                    SemanticColorToken.caught => semExt.caught,
                    SemanticColorToken.shiny => semExt.shiny,
                    SemanticColorToken.alpha => semExt.alpha,
                  },
                  isOverridden: tp.semanticOverrides.valueFor(token) != null,
                  onTap: () => _editSemanticToken(
                    context,
                    tp,
                    previewTheme,
                    isDark,
                    token,
                  ),
                  onReset: () => tp.setSemanticOverride(token, null),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tp = context.watch<ThemeProvider>();
    final isDark = _isEditingDark(context);
    final previewTheme = tp.buildThemeData(
      isDark ? Brightness.dark : Brightness.light,
    );

    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                t.theme_studio_title,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: cs.tertiaryContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                t.theme_studio_experimental_badge,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: cs.onTertiaryContainer,
                ),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton(
              tooltip: t.reset_theme,
              icon: const Icon(Icons.restore),
              onPressed: () => tp.resetToDefault(),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 860;
          final modeToggle = Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: cs.tertiaryContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: cs.tertiary.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.science_outlined,
                        size: 16,
                        color: cs.onTertiaryContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          t.theme_studio_experimental_hint,
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onTertiaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SegmentedButton<bool>(
              segments: [
                ButtonSegment<bool>(
                  value: false,
                  label: Text(t.theme_studio_editing_light),
                  icon: const Icon(Icons.light_mode, size: 16),
                ),
                ButtonSegment<bool>(
                  value: true,
                  label: Text(t.theme_studio_editing_dark),
                  icon: const Icon(Icons.dark_mode, size: 16),
                ),
              ],
              selected: {isDark},
              onSelectionChanged: (sel) {
                setState(() => _editingDarkOverride = sel.first);
              },
            ),
              ],
            ),
          );

          if (isWide) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                modeToggle,
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: SingleChildScrollView(
                            child: _buildPreviewCard(previewTheme),
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          flex: 6,
                          child: SingleChildScrollView(
                            child: _buildControlsColumn(
                              context,
                              tp,
                              previewTheme,
                              isDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                modeToggle,
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: _buildPreviewCard(previewTheme),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _buildControlsColumn(
                    context,
                    tp,
                    previewTheme,
                    isDark,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TokenRow extends StatelessWidget {
  final Key tileKey;
  final Key resetKey;
  final String label;
  final Color color;
  final bool isOverridden;
  final VoidCallback onTap;
  final VoidCallback onReset;

  const _TokenRow({
    required this.tileKey,
    required this.resetKey,
    required this.label,
    required this.color,
    required this.isOverridden,
    required this.onTap,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        key: tileKey,
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isOverridden ? cs.primary : cs.outlineVariant,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: cs.outline),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${ColorInputParser.toHex(color)} · ${isOverridden ? t.theme_presets_custom_badge : t.theme_studio_auto}',
                      style: TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                        color: cs.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (isOverridden)
                IconButton(
                  key: resetKey,
                  tooltip: t.theme_studio_reset_auto,
                  icon: const Icon(Icons.restore, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: onReset,
                )
              else
                const Icon(Icons.chevron_right, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniBoxSlot extends StatelessWidget {
  final String numLabel;
  final String badge;
  final Color accent;
  final Color cardColor;
  final Color borderColor;
  final bool muted;

  const _MiniBoxSlot({
    required this.numLabel,
    required this.badge,
    required this.accent,
    required this.cardColor,
    required this.borderColor,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor.withValues(alpha: muted ? 0.5 : 0.9)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.catching_pokemon,
            size: 16,
            color: muted ? accent.withValues(alpha: 0.45) : accent,
          ),
          const SizedBox(height: 2),
          Text(
            numLabel,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
              color: muted ? accent.withValues(alpha: 0.65) : null,
            ),
          ),
          Text(
            badge,
            style: TextStyle(
              fontSize: 9.5,
              color: muted ? accent.withValues(alpha: 0.65) : accent,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.65)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}

class _TextPromptDialog extends StatefulWidget {
  final String title;
  final String? hintText;
  final String initialValue;
  final String confirmLabel;
  final Key? fieldKey;
  final Key? confirmKey;

  const _TextPromptDialog({
    required this.title,
    this.hintText,
    this.initialValue = '',
    required this.confirmLabel,
    this.fieldKey,
    this.confirmKey,
  });

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: widget.fieldKey,
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(
          hintText: widget.hintText,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        ElevatedButton(
          key: widget.confirmKey,
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _ImportThemeDialog extends StatefulWidget {
  final ThemeProvider themeProvider;

  const _ImportThemeDialog({required this.themeProvider});

  @override
  State<_ImportThemeDialog> createState() => _ImportThemeDialogState();
}

class _ImportThemeDialogState extends State<_ImportThemeDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _errorMsg;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t.theme_studio_import_title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('studio_import_field'),
                controller: _controller,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText: t.theme_studio_import_hint,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_errorMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorMsg!,
                  key: const Key('studio_import_error_text'),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        ElevatedButton(
          key: const Key('studio_import_confirm_btn'),
          onPressed: () async {
            try {
              final preset = ThemeShareCodec.decodePreset(_controller.text);
              await widget.themeProvider.importCustomPreset(
                preset,
                applyImmediately: true,
              );
              if (context.mounted) Navigator.pop(context);
              NotificationHelper.showSuccess(
                t.theme_studio_import_success.replaceAll('{name}', preset.name),
              );
            } catch (e) {
              if (!mounted) return;
              setState(() {
                _errorMsg = t.theme_studio_import_error.replaceAll(
                  '{error}',
                  e.toString(),
                );
              });
            }
          },
          child: Text(t.theme_studio_import_btn),
        ),
      ],
    );
  }
}
