import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../i18n/strings.g.dart';
import '../../../models/user_dex.dart';
import '../../../providers/dex_provider.dart';
import '../../../providers/tutorial_provider.dart';
import '../../../models/tutorial_step.dart';
import '../../../widgets/tutorial/tutorial_overlay.dart';
import '../../../utils/notification_helper.dart';
import '../../../utils/dex_logic_helper.dart';
import '../create_dex_bottom_sheet.dart';

class FolderCard extends StatelessWidget {
  final DexFolder folder;
  final bool isRootLevel;
  final int index;
  final bool isSelected;
  final bool isSelectionMode;
  final bool initiallyExpanded;
  final bool showDragIndicator;
  final VoidCallback? onTap;
  final VoidCallback onLongPress;
  final VoidCallback onOpenFolder;
  final VoidCallback onRename;
  final VoidCallback? onExport;
  final VoidCallback onMove;
  final VoidCallback onDelete;
  final List<Widget> childrenWidgets;

  const FolderCard({
    super.key,
    required this.folder,
    required this.isRootLevel,
    required this.index,
    required this.isSelected,
    required this.isSelectionMode,
    required this.initiallyExpanded,
    required this.showDragIndicator,
    this.onTap,
    required this.onLongPress,
    required this.onOpenFolder,
    required this.onRename,
    this.onExport,
    required this.onMove,
    required this.onDelete,
    required this.childrenWidgets,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: isSelected ? 4 : 1,
      margin: EdgeInsets.symmetric(
        horizontal: isRootLevel ? 16 : 0,
        vertical: 6,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isSelected
              ? Theme.of(context).colorScheme.primary
              : Colors.transparent,
          width: 2,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onLongPress: onLongPress,
        onTap: onTap,
        child: IgnorePointer(
          ignoring: isSelectionMode,
          child: ExpansionTile(
            initiallyExpanded: initiallyExpanded,
            leading: IconButton(
              icon: const Icon(
                Icons.folder,
                color: Colors.blueAccent,
                size: 28,
              ),
              onPressed: onOpenFolder,
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    folder.title,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert),
                  onSelected: (val) {
                    if (val == 'rename') onRename();
                    if (val == 'export') onExport?.call();
                    if (val == 'move') onMove();
                    if (val == 'delete') onDelete();
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'rename',
                      child: Text(t.action_rename),
                    ),
                    if (onExport != null)
                      PopupMenuItem(
                        value: 'export',
                        child: Row(
                          children: [
                            const Icon(Icons.upload, size: 20),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                t.menu_export_folder,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    PopupMenuItem(
                      value: 'move',
                      child: Text(t.menu_move),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(
                        t.menu_delete,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
                if (showDragIndicator)
                  ReorderableDragStartListener(
                    index: index,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {},
                      onLongPress: () {},
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 16,
                        ),
                        color: Colors.transparent,
                        child: const Icon(
                          Icons.drag_indicator,
                          color: Colors.grey,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            children: [
              Padding(
                padding: const EdgeInsets.only(
                  left: 16.0,
                  right: 16.0,
                  bottom: 8.0,
                ),
                child: Column(children: childrenWidgets),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DexCard extends StatelessWidget {
  final UserDex dex;
  final String regionName;
  final int? caughtCount;
  final bool isRootLevel;
  final int index;
  final bool isSelected;
  final bool isSelectionMode;
  final bool showDragIndicator;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onEdit;
  final VoidCallback onMove;
  final VoidCallback onDelete;
  final VoidCallback? onShareCard;
  final VoidCallback? onExport;
  final GlobalKey? tutorialTargetKey;

  const DexCard({
    super.key,
    required this.dex,
    required this.regionName,
    this.caughtCount,
    required this.isRootLevel,
    required this.index,
    required this.isSelected,
    required this.isSelectionMode,
    required this.showDragIndicator,
    required this.onTap,
    required this.onLongPress,
    required this.onEdit,
    required this.onMove,
    required this.onDelete,
    this.onShareCard,
    this.onExport,
    this.tutorialTargetKey,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: isSelected ? 4 : 1,
      margin: EdgeInsets.symmetric(
        horizontal: isRootLevel ? 16 : 0,
        vertical: 6,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isSelected
              ? Theme.of(context).colorScheme.primary
              : Colors.transparent,
          width: 2,
        ),
      ),
      child: InkWell(
        key: tutorialTargetKey,
        borderRadius: BorderRadius.circular(16),
        onLongPress: onLongPress,
        onTap: onTap,
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: Theme.of(context).colorScheme.primary,
            child: Icon(
              Icons.catching_pokemon,
              color: Theme.of(context).colorScheme.onPrimary,
            ),
          ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  dex.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              if (dex.syncLinks.isNotEmpty) ...[
                const SizedBox(width: 6),
                Tooltip(
                  message: t.dex_sync_badge_tooltip(
                    count: dex.syncLinks.length,
                  ),
                  child: Container(
                    key: Key('dex_card_sync_badge_${dex.id}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primaryContainer
                          .withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.link,
                          size: 12,
                          color: Theme.of(context)
                              .colorScheme
                              .onPrimaryContainer,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${dex.syncLinks.length}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context)
                                .colorScheme
                                .onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          subtitle: Text(
            '${t.region}: $regionName | ${t.caught}: ${caughtCount ?? DexLogicHelper.getCaughtCount(dex)}',
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert),
                onSelected: (value) {
                  if (value == 'share_card') onShareCard?.call();
                  if (value == 'export') onExport?.call();
                  if (value == 'edit') onEdit();
                  if (value == 'move') onMove();
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'share_card',
                    child: Row(
                      children: [
                        const Icon(Icons.share, size: 20),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            t.share_dex_card_btn,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onExport != null)
                    PopupMenuItem(
                      value: 'export',
                      child: Row(
                        children: [
                          const Icon(Icons.upload, size: 20),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              t.menu_export_dex,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        const Icon(Icons.edit, size: 20),
                        const SizedBox(width: 8),
                        Text(t.menu_edit),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'move',
                    child: Row(
                      children: [
                        const Icon(Icons.drive_file_move_outline, size: 20),
                        const SizedBox(width: 8),
                        Text(t.menu_move),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete,
                          size: 20,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          t.menu_delete,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (showDragIndicator)
                ReorderableDragStartListener(
                  index: index,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {},
                    onLongPress: () {},
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 16,
                      ),
                      color: Colors.transparent,
                      child: const Icon(Icons.drag_indicator, color: Colors.grey),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class HomeBottomSheetMenu extends StatefulWidget {
  final DexProvider provider;
  final String currentFolderId;
  final VoidCallback onFolderCreate;
  final VoidCallback? onDexCreate;
  final VoidCallback? onImportDexes;

  const HomeBottomSheetMenu({
    super.key,
    required this.provider,
    required this.currentFolderId,
    required this.onFolderCreate,
    this.onDexCreate,
    this.onImportDexes,
  });

  @override
  State<HomeBottomSheetMenu> createState() => _HomeBottomSheetMenuState();
}

class _HomeBottomSheetMenuState extends State<HomeBottomSheetMenu> {
  final GlobalKey _createDexKey = GlobalKey();
  final GlobalKey _createFolderKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final tutProvider = Provider.of<TutorialProvider>(context, listen: false);
      if (!tutProvider.hasSeenFeature('home_bottom_sheet')) {
        Future.delayed(const Duration(milliseconds: 400), () {
          if (!mounted) return;
          TutorialOverlay.show(
            context,
            TutorialFeature(
              id: 'home_bottom_sheet',
              nameKey: 'tutorial_home_sheet_title',
              steps: [
                TutorialStep(
                  targetKey: _createDexKey,
                  titleKey: 'tutorial_home_sheet_title',
                  textKey: 'tutorial_home_sheet_text',
                  requireTargetTap: true,
                  onTargetTap: () {
                    try {
                      tutProvider.markFeatureAsSeen('home_bottom_sheet');
                      Navigator.pop(context);
                      if (widget.onDexCreate != null) {
                        widget.onDexCreate!();
                      } else {
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          builder: (context) => CreateDexBottomSheet(
                            provider: widget.provider,
                            currentFolderId: widget.currentFolderId,
                          ),
                        );
                      }
                    } catch (e) {
                      NotificationHelper.showError(
                        '${t.error} $e',
                      );
                    }
                  },
                ),
              ],
            ),
            () => tutProvider.markFeatureAsSeen('home_bottom_sheet'),
          );
        });
      } else if (tutProvider.hasSeenFeature('home_organize_part1') &&
          !tutProvider.hasSeenFeature('create_folder_step')) {
        Future.delayed(const Duration(milliseconds: 400), () {
          if (!mounted) return;
          TutorialOverlay.show(
            context,
            TutorialFeature(
              id: 'create_folder_step',
              nameKey: 'tutorial_feature_home',
              steps: [
                TutorialStep(
                  targetKey: _createFolderKey,
                  titleKey: 'tutorial_folder_option_title',
                  textKey: 'tutorial_folder_option_text',
                  rotomMood: RotomMood.explaining,
                  requireTargetTap: true,
                  onTargetTap: () {
                    tutProvider.markFeatureAsSeen('create_folder_step');
                    widget.onFolderCreate();
                  },
                ),
              ],
            ),
            () => tutProvider.markFeatureAsSeen('create_folder_step'),
          );
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          key: _createDexKey,
          leading: Icon(
            Icons.catching_pokemon,
            color: Theme.of(context).colorScheme.primary,
          ),
          title: Text(t.create_new_pokedex),
          onTap: () {
            Navigator.pop(context);
            if (widget.onDexCreate != null) {
              widget.onDexCreate!();
            } else {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (context) => CreateDexBottomSheet(
                  provider: widget.provider,
                  currentFolderId: widget.currentFolderId,
                ),
              );
            }
          },
        ),
        ListTile(
          key: _createFolderKey,
          leading: const Icon(Icons.folder, color: Colors.blueAccent),
          title: Text(
            t.folder_create_title,
          ),
          onTap: widget.onFolderCreate,
        ),
        if (widget.onImportDexes != null) ...[
          const Divider(height: 1),
          ListTile(
            key: const Key('home_sheet_import_dexes'),
            leading: const Icon(Icons.download, color: Colors.green),
            title: Text(t.home_import_dexes_title),
            subtitle: Text(t.home_import_dexes_subtitle),
            onTap: () {
              Navigator.pop(context);
              widget.onImportDexes!();
            },
          ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}
