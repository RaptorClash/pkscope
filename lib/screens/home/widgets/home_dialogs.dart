import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../providers/tutorial_provider.dart';
import '../../../models/tutorial_step.dart';
import '../../../widgets/tutorial/tutorial_overlay.dart';
import '../../../models/user_dex.dart';
import '../../../providers/dex_provider.dart';
import '../../../i18n/strings.g.dart';
import '../../../utils/notification_helper.dart';

class HomeDialogs {
  static String getParentId(DexProvider provider, String id) {
    for (var entry in provider.structure.entries) {
      if (entry.value.contains(id)) return entry.key;
    }
    return 'root';
  }

  static Future<void> recursiveDelete(DexProvider provider, String itemId) async {
    if (itemId.startsWith('folder_')) {
      await provider.deleteFolder(itemId, true);
    } else {
      await provider.deleteDex(itemId);
    }
  }

  static Future<void> showCreateFolderDialog(
    BuildContext context,
    DexProvider provider,
    String currentFolderId,
  ) async {
    await showDialog(
      context: context,
      builder: (_) => _CreateFolderDialog(
        parentContext: context,
        provider: provider,
        currentFolderId: currentFolderId,
      ),
    );
  }

  static void showRenameFolderDialog(
    BuildContext context,
    DexProvider provider,
    DexFolder folder,
  ) {
    showDialog(
      context: context,
      builder: (_) => _RenameFolderDialog(
        provider: provider,
        folder: folder,
      ),
    );
  }

  static void showMoveDialog(
    BuildContext context,
    DexProvider provider,
    Set<String> itemIds,
    VoidCallback clearSelection,
  ) {
    Set<String>? commonAllowed;
    for (String itemId in itemIds) {
      String currentParentId = getParentId(provider, itemId);
      Set<String> allowed = {'root'};
      if (currentParentId != 'root') {
        allowed.add(getParentId(provider, currentParentId));
      }
      final childrenOfParent = provider.structure[currentParentId] ?? [];
      for (var childId in childrenOfParent) {
        if (childId.startsWith('folder_')) {
          allowed.add(childId);
        }
      }
      allowed.remove(currentParentId);
      if (itemId.startsWith('folder_')) {
        allowed.removeWhere((id) => provider.isDescendant(itemId, id));
        allowed.remove(itemId);
      }
      if (commonAllowed == null) {
        commonAllowed = allowed;
      } else {
        commonAllowed = commonAllowed.intersection(allowed);
      }
    }

    if (commonAllowed == null || commonAllowed.isEmpty) {
      NotificationHelper.showInfo(
        'Kein gemeinsames gültiges Ziel zum Verschieben verfügbar.',
      );
      return;
    }

    List<MapEntry<String, String>> targets = [];
    if (commonAllowed.contains('root')) {
      targets.add(const MapEntry('root', 'Hauptverzeichnis'));
    }
    for (var folder in provider.folders) {
      if (commonAllowed.contains(folder.id)) {
        targets.add(MapEntry(folder.id, folder.title));
      }
    }

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Verschieben nach...'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: targets.length,
              itemBuilder: (context, i) {
                return ListTile(
                  leading: Icon(
                    targets[i].key == 'root' ? Icons.home : Icons.folder,
                    color: targets[i].key == 'root'
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.secondary,
                  ),
                  title: Text(targets[i].value),
                  onTap: () {
                    try {
                      for (String id in itemIds) {
                        provider.moveItem(id, targets[i].key);
                      }
                      clearSelection();
                      Navigator.pop(ctx);
                      NotificationHelper.showSuccess(t.moved_successfully);
                    } catch (e) {
                      Navigator.pop(ctx);
                      NotificationHelper.showError(
                        '${t.error_move_item} $e',
                      );
                    }
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t.cancel),
            ),
          ],
        );
      },
    );
  }

  static void confirmDeleteDex(
    BuildContext context,
    DexProvider provider,
    UserDex dex,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          t.dex_delete_title,
        ),
        content: Text(
          t.dex_delete_text,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t.cancel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () async {
              try {
                await provider.deleteDex(dex.id);
                if (context.mounted) Navigator.pop(context);
                NotificationHelper.showSuccess(t.deleted_successfully);
              } catch (e) {
                if (context.mounted) Navigator.pop(context);
                NotificationHelper.showError(
                  '${t.error_delete_dex} $e',
                );
              }
            },
            child: Text(t.delete),
          ),
        ],
      ),
    );
  }

  static void confirmDeleteFolder(
    BuildContext context,
    DexProvider provider,
    DexFolder folder,
  ) {
    bool doRecursiveDelete = false;
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateSB) {
          return AlertDialog(
            title: Text(
              t.delete_folder_title,
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.delete_folder_text,
                ),
                const SizedBox(height: 16),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    'Inhalt rekursiv löschen',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  value: doRecursiveDelete,
                  onChanged: (val) {
                    setStateSB(() => doRecursiveDelete = val ?? false);
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(t.cancel),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                ),
                onPressed: () async {
                  try {
                    if (doRecursiveDelete) {
                      await HomeDialogs.recursiveDelete(provider, folder.id);
                    } else {
                      await provider.deleteFolder(folder.id, false);
                    }
                    if (context.mounted) Navigator.pop(context);
                    NotificationHelper.showSuccess(t.deleted_successfully);
                  } catch (e) {
                    if (context.mounted) Navigator.pop(context);
                    NotificationHelper.showError(
                      '${t.error_delete_folder} $e',
                    );
                  }
                },
                child: Text(t.delete),
              ),
            ],
          );
        },
      ),
    );
  }

  static void confirmMultipleDelete(
    BuildContext context,
    DexProvider provider,
    Set<String> selectedItemIds,
    VoidCallback clearSelection,
  ) {
    bool hasFolder = selectedItemIds.any((id) => id.startsWith('folder_'));
    bool doRecursiveDelete = false;
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateSB) {
          return AlertDialog(
            title: Text(t.delete_multiple_confirm_title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.delete_multiple_confirm_text),
                if (hasFolder) ...[
                  const SizedBox(height: 16),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(
                      'Ordnerinhalte rekursiv löschen',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    value: doRecursiveDelete,
                    onChanged: (val) {
                      setStateSB(() => doRecursiveDelete = val ?? false);
                    },
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(t.cancel),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                ),
                onPressed: () async {
                  try {
                    for (String id in selectedItemIds) {
                      if (id.startsWith('folder_')) {
                        if (doRecursiveDelete) {
                          await HomeDialogs.recursiveDelete(provider, id);
                        } else {
                          await provider.deleteFolder(id, false);
                        }
                      } else {
                        await provider.deleteDex(id);
                      }
                    }
                    clearSelection();
                    if (context.mounted) Navigator.pop(context);
                    NotificationHelper.showSuccess(t.items_deleted);
                  } catch (e) {
                    if (context.mounted) Navigator.pop(context);
                    NotificationHelper.showError(
                      '${t.error} $e',
                    );
                  }
                },
                child: Text(t.delete),
              ),
            ],
          );
        },
      ),
    );
  }

  static void showSearchHelpDialog(BuildContext context) {
    Widget helpItem(String title, String desc) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12.0),
        child: RichText(
          text: TextSpan(
            style: TextStyle(
              color: Theme.of(context).textTheme.bodyMedium?.color,
            ),
            children: [
              TextSpan(
                text: '$title\n',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              TextSpan(
                text: desc,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
      );
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          t.search_help_title,
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              helpItem(
                '15 / #15',
                t.search_help_id,
              ),
              helpItem(
                '1-151',
                t.search_help_range,
              ),
              helpItem(
                'shiny, caught, missing',
                t.search_help_status,
              ),
              helpItem(
                'kanto, alola, mega',
                t.search_help_forms,
              ),
              helpItem(
                '+Bisasam',
                t.search_help_family,
              ),
              helpItem(
                'Pika* / *chu',
                t.search_help_wildcard,
              ),
              helpItem(
                'shiny & kanto',
                t.search_help_and,
              ),
              helpItem(
                '1-9, Evoli',
                t.search_help_or,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

class _CreateFolderDialog extends StatefulWidget {
  final BuildContext parentContext;
  final DexProvider provider;
  final String currentFolderId;

  const _CreateFolderDialog({
    required this.parentContext,
    required this.provider,
    required this.currentFolderId,
  });

  @override
  State<_CreateFolderDialog> createState() => _CreateFolderDialogState();
}

class _CreateFolderDialogState extends State<_CreateFolderDialog> {
  late final TextEditingController _controller;
  final GlobalKey _okKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      TutorialProvider? tut;
      try {
        tut = Provider.of<TutorialProvider>(
          widget.parentContext,
          listen: false,
        );
      } catch (_) {}
      if (tut != null && !tut.hasSeenFeature('create_folder_dialog')) {
        TutorialOverlay.show(
          context,
          TutorialFeature(
            id: 'create_folder_dialog',
            nameKey: 'tutorial_folder_dialog_title',
            steps: [
              TutorialStep(
                targetKey: _okKey,
                titleKey: 'tutorial_folder_dialog_title',
                textKey: 'tutorial_folder_dialog_text',
              ),
            ],
          ),
          () => tut?.markFeatureAsSeen('create_folder_dialog'),
        );
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Neuer Ordner'),
      content: TextField(
        controller: _controller,
        decoration: const InputDecoration(hintText: 'Ordnername'),
        autofocus: true,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        ElevatedButton(
          key: _okKey,
          onPressed: () {
            if (_controller.text.isNotEmpty) {
              try {
                widget.provider.createFolder(
                  _controller.text,
                  widget.currentFolderId,
                );
                Navigator.pop(context);
              } catch (e) {
                Navigator.pop(context);
                NotificationHelper.showError('${t.error} $e');
              }
            }
          },
          child: const Text('OK'),
        ),
      ],
    );
  }
}

class _RenameFolderDialog extends StatefulWidget {
  final DexProvider provider;
  final DexFolder folder;

  const _RenameFolderDialog({
    required this.provider,
    required this.folder,
  });

  @override
  State<_RenameFolderDialog> createState() => _RenameFolderDialogState();
}

class _RenameFolderDialogState extends State<_RenameFolderDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.folder.title);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ordner umbenennen'),
      content: TextField(controller: _controller, autofocus: true),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        ElevatedButton(
          onPressed: () {
            if (_controller.text.isNotEmpty) {
              try {
                widget.provider.renameFolder(
                  widget.folder.id,
                  _controller.text,
                );
                Navigator.pop(context);
              } catch (e) {
                Navigator.pop(context);
                NotificationHelper.showError('${t.error} $e');
              }
            }
          },
          child: const Text('OK'),
        ),
      ],
    );
  }
}
