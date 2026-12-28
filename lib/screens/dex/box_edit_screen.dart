import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../models/user_dex.dart';
import '../../models/dex_view_models.dart';
import '../../providers/dex_provider.dart';
import '../../i18n/strings.g.dart';
import '../../services/database_service.dart';
import '../../utils/dex_logic_helper.dart';
import 'box_content_edit_screen.dart';
import '../../models/tutorial_step.dart';
import '../../widgets/tutorial/tutorial_overlay.dart';
import '../../providers/tutorial_provider.dart';

class BoxEditScreen extends StatefulWidget {
  final UserDex dex;
  final List<BoxData> initialBoxes;

  const BoxEditScreen({
    super.key, 
    required this.dex,
    required this.initialBoxes,
  });

  @override
  State<BoxEditScreen> createState() => _BoxEditScreenState();
}

class _BoxEditScreenState extends State<BoxEditScreen> {
  bool _autoShift = true;
  bool _strictLimits = true;
  bool _patternAutoCreate = true;
  bool _autoDeleteEmpty = true;

  void _saveDex() {
    try {
      context.read<DexProvider>().saveUserDexAndSync(widget.dex);
    } on ProviderNotFoundException {
      DatabaseService.instance.saveUserDex(widget.dex);
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.dex.customBoxes.isEmpty && widget.initialBoxes.isNotEmpty) {
      widget.dex.customBoxes = DexLogicHelper.initializeCustomBoxesFromEntries(
        widget.dex,
        const [],
        boxes: widget.initialBoxes,
      );
      for (var box in widget.dex.customBoxes) {
        box.autoShift = _autoShift;
        box.strictLimits = _strictLimits;
        box.patternAutoCreate = _patternAutoCreate;
        box.autoDeleteEmpty = _autoDeleteEmpty;
      }
      _saveDex();
    }

    if (widget.dex.customBoxes.isNotEmpty) {
      final first = widget.dex.customBoxes.first;
      _autoShift = first.autoShift;
      _strictLimits = first.strictLimits;
      _patternAutoCreate = first.patternAutoCreate;
      _autoDeleteEmpty = first.autoDeleteEmpty;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      TutorialProvider? tut;
      try {
        tut = Provider.of<TutorialProvider>(context, listen: false);
      } catch (_) {}
      if (tut != null && !tut.hasSeenFeature('box_edit_screen')) {
        TutorialOverlay.show(
          context,
          TutorialFeature(
            id: 'box_edit_screen',
            nameKey: 'tutorial_box_edit_intro_title',
            steps: [
              TutorialStep(
                targetKey: null,
                titleKey: 'tutorial_box_edit_intro_title',
                textKey: 'tutorial_box_edit_intro_text',
              ),
            ],
          ),
          () => tut?.markFeatureAsSeen('box_edit_screen'),
        );
      }
    });
  }

  void _updateSettings({
    bool? autoShift,
    bool? strictLimits,
    bool? patternAutoCreate,
    bool? autoDeleteEmpty,
  }) {
    setState(() {
      if (autoShift != null) {
        _autoShift = autoShift;
        for (var box in widget.dex.customBoxes) {
          box.autoShift = autoShift;
        }
      }
      if (strictLimits != null) {
        _strictLimits = strictLimits;
        for (var box in widget.dex.customBoxes) {
          box.strictLimits = strictLimits;
        }
      }
      if (patternAutoCreate != null) {
        _patternAutoCreate = patternAutoCreate;
        for (var box in widget.dex.customBoxes) {
          box.patternAutoCreate = patternAutoCreate;
        }
      }
      if (autoDeleteEmpty != null) {
        _autoDeleteEmpty = autoDeleteEmpty;
        for (var box in widget.dex.customBoxes) {
          box.autoDeleteEmpty = autoDeleteEmpty;
        }
      }
      _saveDex();
    });
  }

  void _addBox() {
    showDialog(
      context: context,
      builder: (context) {
        String newName = '';
        return AlertDialog(
          title: Text(t.box_edit_add_box),
          content: TextField(
            autofocus: true,
            onChanged: (val) => newName = val,
            decoration: InputDecoration(hintText: t.box_edit_rename_box),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(t.cancel),
            ),
            ElevatedButton(
              onPressed: () {
                if (newName.isNotEmpty) {
                  setState(() {
                    widget.dex.customBoxes.add(CustomBoxState(
                      title: newName,
                      pokemonIds: [],
                      autoShift: _autoShift,
                      strictLimits: _strictLimits,
                      patternAutoCreate: _patternAutoCreate,
                      autoDeleteEmpty: _autoDeleteEmpty,
                    ));
                    _saveDex();
                  });
                  Navigator.pop(context);
                }
              },
              child: Text(t.create),
            ),
          ],
        );
      }
    );
  }

  void _renameBox(int index) {
    showDialog(
      context: context,
      builder: (context) => _RenameBoxDialog(
        initialTitle: widget.dex.customBoxes[index].title,
        onConfirm: (newName) {
          setState(() {
            widget.dex.customBoxes[index].title = newName;
            _saveDex();
          });
        },
      ),
    );
  }

  void _showGridSettingsDialog(int index) {
    showDialog(
      context: context,
      builder: (context) => _GridSettingsDialog(
        initialColumns: widget.dex.customBoxes[index].columns,
        initialRows: widget.dex.customBoxes[index].rows,
        onSave: (cols, rows, applyToAll) {
          setState(() {
            if (applyToAll) {
              for (var box in widget.dex.customBoxes) {
                box.columns = cols;
                box.rows = rows;
              }
            } else {
              widget.dex.customBoxes[index].columns = cols;
              widget.dex.customBoxes[index].rows = rows;
            }
            if (widget.dex.customBoxes.isNotEmpty &&
                widget.dex.customBoxes.first.autoFlow) {
              DexLogicHelper.enforceAutoFlow(widget.dex);
            }
            _saveDex();
          });
        },
      ),
    );
  }

  void _deleteBox(int index) {
    setState(() {
      widget.dex.customBoxes.removeAt(index);
      final activeIds = widget.dex.customBoxes
          .expand((b) => b.pokemonIds)
          .where((id) => id.isNotEmpty && !DexLogicHelper.isPlaceholder(id))
          .toSet();
      DexLogicHelper.pruneOrphanedInstances(widget.dex, activeIds);
      _saveDex();
      DatabaseService.instance.cleanupOrphanedPokemon(widget.dex.id, activeIds);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t.box_edit_title),
        actions: [
          IconButton(
            icon: const Icon(Icons.restore),
            tooltip: t.reset_boxes_tooltip,
            onPressed: () {
              showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(t.reset_boxes_title),
                  content: Text(t.reset_boxes_content),
                  actions: [
                    TextButton(
                       onPressed: () => Navigator.pop(ctx),
                      child: Text(t.cancel),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(ctx).colorScheme.error,
                        foregroundColor: Theme.of(ctx).colorScheme.onError,
                      ),
                      onPressed: () {
                        setState(() {
                          widget.dex.customBoxes.clear();
                          DexLogicHelper.pruneOrphanedInstances(widget.dex, const {});
                          _saveDex();
                          DatabaseService.instance.cleanupOrphanedPokemon(widget.dex.id, const {});
                        });
                        Navigator.pop(ctx); // Close dialog
                        Navigator.pop(context); // Go back to dex screen to trigger recalculation
                      },
                      child: Text(t.reset_boxes_action, style: const TextStyle(color: Colors.white)),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
      body: ReorderableListView.builder(
        padding: const EdgeInsets.only(bottom: 88),
        header: Card(
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    const Icon(Icons.tune, size: 20, color: Colors.blueAccent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        t.box_edit_settings_header,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              SwitchListTile(
                dense: true,
                title: Text(t.box_edit_auto_shift_title),
                subtitle: Text(t.box_edit_auto_shift_subtitle),
                value: _autoShift,
                onChanged: (val) => _updateSettings(autoShift: val),
              ),
              SwitchListTile(
                dense: true,
                title: Text(t.box_edit_strict_limits_title),
                subtitle: Text(t.box_edit_strict_limits_subtitle),
                value: _strictLimits,
                onChanged: (val) => _updateSettings(strictLimits: val),
              ),
              SwitchListTile(
                dense: true,
                title: Text(t.box_edit_pattern_auto_create_title),
                subtitle: Text(t.box_edit_pattern_auto_create_subtitle),
                value: _patternAutoCreate,
                onChanged: (val) => _updateSettings(patternAutoCreate: val),
              ),
              SwitchListTile(
                dense: true,
                title: Text(t.box_edit_auto_delete_empty_title),
                subtitle: Text(t.box_edit_auto_delete_empty_subtitle),
                value: _autoDeleteEmpty,
                onChanged: (val) => _updateSettings(autoDeleteEmpty: val),
              ),
            ],
          ),
        ),
        itemCount: widget.dex.customBoxes.length,
        onReorderItem: (oldIndex, newIndex) {
          setState(() {
            final item = widget.dex.customBoxes.removeAt(oldIndex);
            widget.dex.customBoxes.insert(newIndex, item);
            _saveDex();
          });
        },
        itemBuilder: (context, index) {
          final box = widget.dex.customBoxes[index];
          return Card(
            key: ValueKey('box_${index}_${box.title}'),
            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            elevation: 2,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: ListTile(
              onTap: () {
                final allAvailable = widget.initialBoxes
                    .expand((b) => b.entries)
                    .where((e) => e.uniqueId.isNotEmpty)
                    .toList();
                // Remove duplicates if any
                final uniqueEntries = <String, DexDisplayEntry>{};
                for (var e in allAvailable) {
                  uniqueEntries[e.uniqueId] = e;
                }
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (ctx) => BoxContentEditScreen(
                      dex: widget.dex,
                      boxIndex: index,
                      allAvailableEntries: uniqueEntries.values.toList(),
                    ),
                  ),
                ).then((_) => setState(() {}));
              },
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: const Icon(Icons.drag_indicator, color: Colors.grey),
              title: Text(box.title, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('${box.pokemonIds.length} Pokémon'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.grid_view, size: 20),
                    onPressed: () => _showGridSettingsDialog(index),
                    tooltip: t.grid_columns_tooltip,
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit, size: 20),
                    onPressed: () => _renameBox(index),
                    tooltip: t.box_edit_rename_box,
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.delete,
                      size: 20,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    onPressed: () => _deleteBox(index),
                    tooltip: t.box_edit_delete_box,
                  ),
                ],
              ),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addBox,
        tooltip: t.box_edit_add_box,
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _RenameBoxDialog extends StatefulWidget {
  final String initialTitle;
  final ValueChanged<String> onConfirm;

  const _RenameBoxDialog({
    required this.initialTitle,
    required this.onConfirm,
  });

  @override
  State<_RenameBoxDialog> createState() => _RenameBoxDialogState();
}

class _RenameBoxDialogState extends State<_RenameBoxDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialTitle);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t.box_edit_rename_box),
      content: TextField(
        autofocus: true,
        controller: _controller,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        ElevatedButton(
          onPressed: () {
            final newName = _controller.text;
            if (newName.isNotEmpty) {
              widget.onConfirm(newName);
              Navigator.pop(context);
            }
          },
          child: Text(t.edit),
        ),
      ],
    );
  }
}

class _GridSettingsDialog extends StatefulWidget {
  final int initialColumns;
  final int initialRows;
  final void Function(int columns, int rows, bool applyToAll) onSave;

  const _GridSettingsDialog({
    required this.initialColumns,
    required this.initialRows,
    required this.onSave,
  });

  @override
  State<_GridSettingsDialog> createState() => _GridSettingsDialogState();
}

class _GridSettingsDialogState extends State<_GridSettingsDialog> {
  late final TextEditingController _colsController;
  late final TextEditingController _rowsController;
  late int _currentCols;
  late int _currentRows;
  bool _applyToAll = false;

  @override
  void initState() {
    super.initState();
    _currentCols = widget.initialColumns;
    _currentRows = widget.initialRows;
    _colsController = TextEditingController(text: _currentCols.toString());
    _rowsController = TextEditingController(text: _currentRows.toString());
  }

  @override
  void dispose() {
    _colsController.dispose();
    _rowsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t.grid_size_title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _colsController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: t.grid_columns,
                  ),
                  onChanged: (val) {
                    final parsed = int.tryParse(val);
                    if (parsed != null && parsed > 0) _currentCols = parsed;
                  },
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: TextField(
                  controller: _rowsController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: t.grid_rows,
                  ),
                  onChanged: (val) {
                    final parsed = int.tryParse(val);
                    if (parsed != null && parsed > 0) _currentRows = parsed;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          CheckboxListTile(
            title: Text(t.grid_apply_all),
            value: _applyToAll,
            onChanged: (val) {
              setState(() => _applyToAll = val ?? false);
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
          onPressed: () {
            widget.onSave(_currentCols, _currentRows, _applyToAll);
            Navigator.pop(context);
          },
          child: Text(t.save),
        ),
      ],
    );
  }
}





