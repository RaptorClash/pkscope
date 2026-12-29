import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../i18n/strings.g.dart';
import '../../../providers/shiny_hunt_provider.dart';

/// Encapsulates the AppBar action buttons for [DexScreen].
///
/// In normal mode, shows exactly 3 top-level actions so long Dex titles stay
/// readable even on narrow smartphones:
/// 1. Box / List view toggle
/// 2. Stats / Progress dialog
/// 3. Grouped `Tools` menu (Bottom Sheet on mobile, Dropdown menu on desktop)
///    with an active Shiny Hunt count badge.
class DexAppBarActions extends StatelessWidget {
  static const double desktopBreakpoint = 760.0;

  final bool isEditMode;
  final int selectedCount;
  final bool isBatchSelectMode;
  final int batchSelectedCount;
  final bool isBoxView;
  final bool separateForms;

  final Key? viewToggleActionKey;
  final Key? statsActionKey;
  final Key? toolsMenuKey;
  final Key? sortMenuKey;

  final VoidCallback? onDeleteSelected;
  final VoidCallback? onAddPokemon;
  final VoidCallback? onCancelEditMode;
  final VoidCallback? onSaveEditMode;
  final VoidCallback? onToggleEditMode;
  final VoidCallback? onOpenStats;
  final VoidCallback? onShareCard;
  final VoidCallback? onOpenBoxSettings;
  final VoidCallback? onOpenRouteTracker;
  final VoidCallback? onOpenShinyHunts;
  final VoidCallback? onOpenDesktopTracker;
  final VoidCallback? onOpenMobileScanner;
  final VoidCallback? onToggleView;
  final VoidCallback? onToggleSeparateForms;
  final VoidCallback? onOpenSortSettings;
  final VoidCallback? onOpenIgnoredList;
  final VoidCallback? onDownloadDexImages;
  final VoidCallback? onDeleteDex;
  final VoidCallback? onToggleBatchSelectMode;
  final VoidCallback? onExitBatchSelectMode;
  final VoidCallback? onOpenCatchListImport;

  const DexAppBarActions({
    super.key,
    required this.isEditMode,
    this.selectedCount = 0,
    this.isBatchSelectMode = false,
    this.batchSelectedCount = 0,
    this.isBoxView = false,
    this.separateForms = false,
    this.viewToggleActionKey,
    this.statsActionKey,
    this.toolsMenuKey,
    this.sortMenuKey,
    this.onDeleteSelected,
    this.onAddPokemon,
    this.onCancelEditMode,
    this.onSaveEditMode,
    this.onToggleEditMode,
    this.onOpenStats,
    this.onShareCard,
    this.onOpenBoxSettings,
    this.onOpenRouteTracker,
    this.onOpenShinyHunts,
    this.onOpenDesktopTracker,
    this.onOpenMobileScanner,
    this.onToggleView,
    this.onToggleSeparateForms,
    this.onOpenSortSettings,
    this.onOpenIgnoredList,
    this.onDownloadDexImages,
    this.onDeleteDex,
    this.onToggleBatchSelectMode,
    this.onExitBatchSelectMode,
    this.onOpenCatchListImport,
  });

  int _readActiveHuntCount(BuildContext context) {
    try {
      return Provider.of<ShinyHuntProvider>(context).activeHunts.length;
    } catch (_) {
      return 0;
    }
  }

  List<_ToolsMenuItem> _buildViewItems() {
    return [
      if (onToggleSeparateForms != null)
        _ToolsMenuItem(
          value: 'toggle_sort',
          icon: separateForms ? Icons.format_list_numbered : Icons.category,
          label: separateForms ? t.sort_dex : t.sort_forms,
          onTap: onToggleSeparateForms!,
        ),
      if (onOpenSortSettings != null)
        _ToolsMenuItem(
          value: 'advanced_sort',
          icon: Icons.tune,
          label: t.advanced_sort_title,
          onTap: onOpenSortSettings!,
        ),
      if (onOpenIgnoredList != null)
        _ToolsMenuItem(
          value: 'ignored_list',
          icon: Icons.visibility_off,
          label: t.ignored_list_title,
          onTap: onOpenIgnoredList!,
        ),
    ];
  }

  List<_ToolsMenuItem> _buildToolItems(int activeHuntCount) {
    return [
      if (onShareCard != null)
        _ToolsMenuItem(
          value: 'share_card',
          icon: Icons.share,
          label: t.share_dex_card,
          onTap: onShareCard!,
        ),
      if (onOpenRouteTracker != null)
        _ToolsMenuItem(
          value: 'route_tracker',
          icon: Icons.location_on,
          label: t.route_tracker,
          onTap: onOpenRouteTracker!,
        ),
      if (onOpenShinyHunts != null)
        _ToolsMenuItem(
          value: 'shiny_hunts',
          icon: Icons.auto_awesome,
          label: t.shiny_hunt_badge_tooltip,
          badgeCount: activeHuntCount,
          onTap: onOpenShinyHunts!,
        ),
      if (onOpenDesktopTracker != null)
        _ToolsMenuItem(
          value: 'desktop_tracker',
          icon: Icons.track_changes,
          label: t.scanner_home_desktop_only,
          onTap: onOpenDesktopTracker!,
        ),
      if (onOpenMobileScanner != null)
        _ToolsMenuItem(
          value: 'mobile_scanner',
          icon: Icons.photo_camera_outlined,
          label: t.scanner_home_mobile_camera,
          onTap: onOpenMobileScanner!,
        ),
      if (onDownloadDexImages != null)
        _ToolsMenuItem(
          value: 'download_dex_images',
          icon: Icons.download_for_offline_outlined,
          label: t.offline_images_dex_menu_action,
          onTap: onDownloadDexImages!,
        ),
    ];
  }

  List<_ToolsMenuItem> _buildManageItems() {
    return [
      if (onToggleEditMode != null)
        _ToolsMenuItem(
          value: 'edit_content',
          icon: Icons.checklist,
          label: t.box_edit_manage_content,
          onTap: onToggleEditMode!,
        ),
      if (onOpenBoxSettings != null)
        _ToolsMenuItem(
          value: 'box_settings',
          icon: Icons.edit_note,
          label: t.box_edit_title,
          onTap: onOpenBoxSettings!,
        ),
      if (onToggleBatchSelectMode != null)
        _ToolsMenuItem(
          value: 'batch_select',
          icon: Icons.select_all,
          label: t.batch_select_mode,
          onTap: onToggleBatchSelectMode!,
        ),
      if (onOpenCatchListImport != null)
        _ToolsMenuItem(
          value: 'catch_list_import',
          icon: Icons.upload_file,
          label: t.catch_import_menu_action,
          onTap: onOpenCatchListImport!,
        ),
      if (onDeleteDex != null)
        _ToolsMenuItem(
          value: 'delete_dex',
          icon: Icons.delete_outline,
          label: t.delete,
          onTap: onDeleteDex!,
        ),
    ];
  }

  void _showToolsBottomSheet(BuildContext context, int activeHuntCount) {
    final viewItems = _buildViewItems();
    final toolItems = _buildToolItems(activeHuntCount);
    final manageItems = _buildManageItems();
    final theme = Theme.of(context);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        Widget buildSection(String title, List<_ToolsMenuItem> items) {
          if (items.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  title,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              ...items.map(
                (item) => ListTile(
                  dense: true,
                  leading: item.badgeCount > 0
                      ? Badge(
                          label: Text('${item.badgeCount}'),
                          child: Icon(item.icon, size: 22),
                        )
                      : Icon(item.icon, size: 22),
                  title: Text(item.label),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    item.onTap();
                  },
                ),
              ),
            ],
          );
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.dex_tools_sheet_title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: t.cancel,
                        onPressed: () => Navigator.of(sheetContext).pop(),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                buildSection(t.dex_tools_group_view, viewItems),
                buildSection(t.dex_tools_group_tools, toolItems),
                buildSection(t.dex_tools_group_manage, manageItems),
              ],
            ),
          ),
        );
      },
    );
  }

  List<PopupMenuEntry<String>> _buildDesktopMenuEntries(
    BuildContext context,
    int activeHuntCount,
  ) {
    final viewItems = _buildViewItems();
    final toolItems = _buildToolItems(activeHuntCount);
    final manageItems = _buildManageItems();
    final theme = Theme.of(context);
    final entries = <PopupMenuEntry<String>>[];

    void addSection(String title, List<_ToolsMenuItem> items) {
      if (items.isEmpty) return;
      if (entries.isNotEmpty) {
        entries.add(const PopupMenuDivider());
      }
      entries.add(
        PopupMenuItem<String>(
          enabled: false,
          height: 28,
          child: Text(
            title,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
            ),
          ),
        ),
      );
      for (final item in items) {
        entries.add(
          PopupMenuItem<String>(
            value: item.value,
            height: 40,
            child: Row(
              children: [
                item.badgeCount > 0
                    ? Badge(
                        label: Text('${item.badgeCount}'),
                        child: Icon(item.icon, size: 20),
                      )
                    : Icon(item.icon, size: 20),
                const SizedBox(width: 12),
                Expanded(child: Text(item.label)),
              ],
            ),
          ),
        );
      }
    }

    addSection(t.dex_tools_group_view, viewItems);
    addSection(t.dex_tools_group_tools, toolItems);
    addSection(t.dex_tools_group_manage, manageItems);
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    if (isBatchSelectMode) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton.icon(
            icon: const Icon(Icons.close),
            label: Text(t.dex_filter_done),
            onPressed: onExitBatchSelectMode ?? onToggleBatchSelectMode,
          ),
        ],
      );
    }

    if (isEditMode) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (selectedCount > 0)
            IconButton(
              icon: const Icon(Icons.delete),
              tooltip: t.box_edit_remove_selected,
              onPressed: onDeleteSelected,
            ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: t.add_pokemon,
            onPressed: onAddPokemon,
          ),
          if (onCancelEditMode != null)
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: t.cancel,
              onPressed: onCancelEditMode,
            ),
          IconButton(
            icon: const Icon(Icons.check),
            tooltip: t.save,
            onPressed: onSaveEditMode,
          ),
        ],
      );
    }

    final isDesktop = MediaQuery.sizeOf(context).width >= desktopBreakpoint;
    final activeHuntCount = _readActiveHuntCount(context);
    final effectiveViewKey =
        viewToggleActionKey ?? const Key('_viewToggleActionKey');
    final effectiveStatsKey = statsActionKey ?? const Key('_statsActionKey');
    final effectiveToolsKey =
        toolsMenuKey ?? sortMenuKey ?? const Key('_sortMenuKey');

    if (!isDesktop) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            key: effectiveViewKey,
            icon: Icon(isBoxView ? Icons.list : Icons.grid_view),
            tooltip: isBoxView ? t.view_list : t.view_box,
            onPressed: onToggleView,
          ),
          IconButton(
            key: effectiveStatsKey,
            icon: const Icon(Icons.bar_chart),
            tooltip: t.dex_progress_tooltip,
            onPressed: onOpenStats,
          ),
          IconButton(
            key: effectiveToolsKey,
            icon: Badge(
              isLabelVisible: activeHuntCount > 0,
              label: Text('$activeHuntCount'),
              child: const Icon(Icons.more_vert),
            ),
            tooltip: t.dex_tools_button,
            onPressed: () => _showToolsBottomSheet(context, activeHuntCount),
          ),
        ],
      );
    }

    final appBarFg = AppBarTheme.of(context).foregroundColor ??
        Theme.of(context).colorScheme.onSurface;
    final buttonStyle = TextButton.styleFrom(
      foregroundColor: appBarFg,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      visualDensity: VisualDensity.compact,
      minimumSize: const Size(0, 36),
    );

    final allItems = <String, VoidCallback>{
      for (final item in [
        ..._buildViewItems(),
        ..._buildToolItems(activeHuntCount),
        ..._buildManageItems(),
      ])
        item.value: item.onTap,
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton.icon(
          key: effectiveViewKey,
          style: buttonStyle,
          icon: Icon(isBoxView ? Icons.list : Icons.grid_view, size: 19),
          label: Text(isBoxView ? t.dex_view_list_short : t.dex_view_box_short),
          onPressed: onToggleView,
        ),
        TextButton.icon(
          key: effectiveStatsKey,
          style: buttonStyle,
          icon: const Icon(Icons.bar_chart, size: 19),
          label: Text(t.dex_stats_short),
          onPressed: onOpenStats,
        ),
        PopupMenuButton<String>(
          key: effectiveToolsKey,
          tooltip: t.dex_tools_button,
          onSelected: (value) => allItems[value]?.call(),
          itemBuilder: (ctx) => _buildDesktopMenuEntries(ctx, activeHuntCount),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Badge(
                  isLabelVisible: activeHuntCount > 0,
                  label: Text('$activeHuntCount'),
                  child: Icon(Icons.tune, size: 19, color: appBarFg),
                ),
                const SizedBox(width: 6),
                Text(
                  t.dex_tools_button,
                  style: TextStyle(
                    color: appBarFg,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                Icon(Icons.arrow_drop_down, size: 18, color: appBarFg),
              ],
            ),
          ),
        ),
        const SizedBox(width: 4),
      ],
    );
  }
}

class _ToolsMenuItem {
  final String value;
  final IconData icon;
  final String label;
  final int badgeCount;
  final VoidCallback onTap;

  const _ToolsMenuItem({
    required this.value,
    required this.icon,
    required this.label,
    this.badgeCount = 0,
    required this.onTap,
  });
}
