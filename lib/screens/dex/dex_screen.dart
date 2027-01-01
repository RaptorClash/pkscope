import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/user_dex.dart';
import '../../models/pokemon.dart';
import '../../models/dex_view_models.dart';
import '../../models/dex_filter_state.dart';
import '../../providers/dex_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/tutorial_provider.dart';
import '../../models/tutorial_step.dart';
import '../../widgets/tutorial/tutorial_overlay.dart';
import '../../i18n/strings.g.dart';
import '../../utils/dex_logic_helper.dart';
import '../../utils/dex_search_matcher.dart';
import '../../utils/evolution_line_resolver.dart';
import '../../utils/notification_helper.dart';
import '../../screens/pokemon_info/widgets/breeding_data.dart';
import '../ignored_list/ignored_list_screen.dart';
import 'dex_box_view.dart';
import 'dex_list_view.dart';
import 'pokemon_search_selection.dart';
import 'route_tracker_screen.dart';
import '../pokemon_info/pokemon_info_screen.dart';
import '../../services/database_service.dart';
import 'dex_sort_settings_screen.dart';
import 'box_edit_screen.dart';
import '../../utils/box_sequence_manager.dart';
import '../settings/offline_images_screen.dart';
import '../shiny_hunt/shiny_hunts_hub_screen.dart';
import '../../services/google_drive_sync_service.dart';
import '../../services/proof_media_storage_service.dart';
import '../../services/shiny_lock_service.dart';
import '../../widgets/event_dex/event_dex_view.dart';
import '../../widgets/event_dex/event_instances_sheet.dart';
import 'widgets/dex_progress_dialog.dart';
import 'widgets/dex_completion_card_dialog.dart';
import 'widgets/dex_app_bar_actions.dart';
import 'widgets/dex_filter_bar.dart';
import 'widgets/dex_batch_action_bar.dart';
import 'widgets/catch_list_import_dialog.dart';
import '../../utils/tracker_platform_helper.dart';
import '../desktop_tracker/widgets/persistent_tracker_dock.dart';
import '../../services/scanner_core/scanner_launcher_helper.dart';

class DexScreen extends StatefulWidget {
  final UserDex initialDex;
  final List<Pokemon> pokemonList;

  const DexScreen({
    super.key,
    required this.initialDex,
    required this.pokemonList,
  });

  @override
  State<DexScreen> createState() => _DexScreenState();
}

class _DexScreenState extends State<DexScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _searchQuery = '';
  DexFilterState _filterState = const DexFilterState();
  String _lastSearchQuery = '';
  DexFilterState _lastFilterState = const DexFilterState();

  DexCaughtFilter _mapLegacyFilter(String filter) => switch (filter) {
        'caught' => DexCaughtFilter.caught,
        'uncaught' || 'missing' => DexCaughtFilter.missing,
        _ => DexCaughtFilter.all,
      };

  bool _isBoxView = false;
  bool _separateForms = true;

  bool _isLoadingData = true;
  bool _isCalculatingBoxes = false;
  bool _pendingRecalculate = false;
  bool _isEditMode = false;
  final Set<String> _selectedForEdit = {};
  bool _isBatchSelectMode = false;
  final Set<String> _selectedForBatch = {};
  String? _lastBatchClickedId;
  bool _isMoveTargetMode = false;
  List<CustomBoxState>? _customBoxesSnapshot;
  Set<String>? _caughtIdsSnapshot;
  Set<String>? _shinyIdsSnapshot;
  Set<String>? _alphaIdsSnapshot;
  bool _wasCustomBoxesEmptyOriginally = false;
  int _lastBoxIndex = 0;
  late int _lastIgnoredCount;
  List<DexDisplayEntry> _rawEntries = [];
  List<BoxData> _boxes = [];
  Map<int, Map<String, dynamic>> _preEvolutions = {};

  final PageController _pageController = PageController();
  Timer? _debounce;

  final GlobalKey _firstPokemonKey = GlobalKey();
  final GlobalKey _sortMenuKey = GlobalKey();
  final GlobalKey _fakeMenuBoxKey = GlobalKey();
  final GlobalKey _fakeMenuFormsKey = GlobalKey();
  final GlobalKey _fakeMenuIgnoredKey = GlobalKey();
  final GlobalKey _searchBarKey = GlobalKey();
  final GlobalKey _viewToggleActionKey = GlobalKey();
  final GlobalKey _statsActionKey = GlobalKey();

  bool _showFakeMenu = false;
  String? _tutorialTargetId;
  int _lastCustomBoxesCount = 0;
  String _lastEventConfigSignature = '';

  String _eventConfigSignatureFor(UserDex dex) =>
      '${dex.includeEvents}|${dex.includeTrades}|${dex.includeGifts}|${dex.includeGlitch}|${dex.includeUnderleveled}|${dex.isShinyDex}|${dex.eventRegions.join(',')}|${dex.eventCategories.join(',')}|${dex.eventTypes.join(',')}|${dex.specialGames.join(',')}';

  Future<void> _saveDex(UserDex dex) async {
    try {
      await context.read<DexProvider>().saveUserDexAndSync(dex);
    } on ProviderNotFoundException {
      await DatabaseService.instance.saveUserDex(dex);
    }
  }

  @override
  void initState() {
    super.initState();
    _lastIgnoredCount = widget.initialDex.ignoredIds.length;
    _lastCustomBoxesCount = widget.initialDex.customBoxes.fold(0, (sum, b) => sum + b.pokemonIds.length);
    _lastEventConfigSignature = _eventConfigSignatureFor(widget.initialDex);
    _pageController.addListener(() {
      if (_pageController.hasClients && _pageController.page != null) {
        _lastBoxIndex = _pageController.page!.round();
      }
    });
    _initializeDataAsync();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _pageController.dispose();
    _customBoxesSnapshot = null;
    super.dispose();
  }

  Future<void> _initializeDataAsync({UserDex? overrideDex}) async {
    try {
      final liveDexOrInitial = overrideDex ?? widget.initialDex;
      _isBoxView = liveDexOrInitial.viewMode == 'box';
      _separateForms = liveDexOrInitial.sortMode != 'forms';

      final lang = context.read<SettingsProvider>().currentLanguage;

      _preEvolutions = await DatabaseService.instance.getGen12PreEvolutions();

      final specialObtainables = await DatabaseService.instance
          .getSpecialObtainables();
      final eventDistributions = liveDexOrInitial.includeEvents ||
              liveDexOrInitial.region == 'event_dex'
          ? await DatabaseService.instance.getAllEventDistributions()
          : const [];
      if (eventDistributions.isNotEmpty) {
        ShinyLockService.registerEvents(eventDistributions.cast());
      }

      _rawEntries = await DexLogicHelper.buildEntriesInBackground(
        liveDexOrInitial,
        widget.pokemonList,
        lang,
        specialObtainables,
        eventDistributions: eventDistributions.cast(),
      );

      final initStatusIndex = DexStatusIndex.fromDex(liveDexOrInitial);
      final baseList = _rawEntries
          .where(
            (e) => !DexLogicHelper.isEntryIgnored(
              liveDexOrInitial,
              e.uniqueId,
              statusIndex: initStatusIndex,
            ),
          )
          .toList();

      if (liveDexOrInitial.customBoxes.isNotEmpty) {
        final migrated = DexLogicHelper.migrateCustomBoxInstances(liveDexOrInitial);
        if (migrated) {
          _saveDex(liveDexOrInitial);
        }
        DexLogicHelper.enforceAutoFlow(liveDexOrInitial);
      }

      _boxes = await DexLogicHelper.generateBoxesInBackground(
        baseList,
        _separateForms,
        liveDexOrInitial,
        lang,
      );

      if (mounted) {
        setState(() {
          _isLoadingData = false;
        });

        if (baseList.isNotEmpty) {
          _tutorialTargetId = baseList.first.uniqueId;
        }

        WidgetsBinding.instance.addPostFrameCallback((_) {
          _showTutorialIfNeeded();
        });
      }
    } catch (e) {
      if (mounted) {
        NotificationHelper.showError('${t.error} $e');
        setState(() => _isLoadingData = false);
      }
    }
  }

  Future<void> _recalculateBoxesAsync(UserDex liveDex) async {
    if (!mounted) return;
    if (_isCalculatingBoxes) {
      _pendingRecalculate = true;
      return;
    }
    
    int savedPage = _pageController.hasClients
        ? (_pageController.page?.round() ?? _lastBoxIndex)
        : _lastBoxIndex;

    setState(() => _isCalculatingBoxes = true);

    try {
      final dexProvider = context.read<DexProvider>();
      dexProvider.invalidateStatusIndex(liveDex.id);
      final recalcStatusIndex = dexProvider.getStatusIndex(liveDex);
      final baseList = _rawEntries
          .where(
            (e) => !DexLogicHelper.isEntryIgnored(
              liveDex,
              e.uniqueId,
              statusIndex: recalcStatusIndex,
            ),
          )
          .toList();

      final lang = context.read<SettingsProvider>().currentLanguage;

      if (liveDex.customBoxes.isNotEmpty) {
        final migrated = DexLogicHelper.migrateCustomBoxInstances(liveDex);
        if (migrated && !_isEditMode) {
          _saveDex(liveDex);
        }
        DexLogicHelper.enforceAutoFlow(liveDex);
      }

      final newBoxes = await DexLogicHelper.generateBoxesInBackground(
        baseList,
        _separateForms,
        liveDex,
        lang,
      );

      if (mounted) {
        setState(() {
          _boxes = newBoxes;
          _isCalculatingBoxes = false;
        });

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (_pageController.hasClients && _boxes.isNotEmpty) {
            int targetPage = savedPage;
            if (targetPage >= _boxes.length) {
              targetPage = _boxes.length - 1;
            }
            if (targetPage < 0) {
              targetPage = 0;
            }
            if (_pageController.page?.round() != targetPage) {
              _pageController.jumpToPage(targetPage);
            }
            _lastBoxIndex = targetPage;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        NotificationHelper.showError('${t.error} $e');
        setState(() => _isCalculatingBoxes = false);
      }
    } finally {
      if (mounted && _pendingRecalculate) {
        _pendingRecalculate = false;
        _recalculateBoxesAsync(liveDex);
      }
    }
  }

  Future<void> _handleSaveEditMode(UserDex liveDex) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.edit_mode_save_title),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(t.yes),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final activeIds = liveDex.customBoxes
          .expand((b) => b.pokemonIds)
          .where((id) => id.isNotEmpty && !DexLogicHelper.isPlaceholder(id))
          .toSet();

      final caughtSnapshot = _caughtIdsSnapshot;
      final shinySnapshot = _shinyIdsSnapshot;
      final alphaSnapshot = _alphaIdsSnapshot;

      setState(() {
        _isEditMode = false;
        _selectedForEdit.clear();
        _isMoveTargetMode = false;
        _customBoxesSnapshot = null;
        _caughtIdsSnapshot = null;
        _shinyIdsSnapshot = null;
        _alphaIdsSnapshot = null;
        _wasCustomBoxesEmptyOriginally = false;
      });

      DexLogicHelper.pruneOrphanedInstances(liveDex, activeIds);

      final Map<String, ({bool? isCaught, bool? isShiny, bool? isAlpha})>
          pendingStatus = {};
      void recordStatus(
        String id, {
        bool? isCaught,
        bool? isShiny,
        bool? isAlpha,
      }) {
        final prev = pendingStatus[id];
        pendingStatus[id] = (
          isCaught: isCaught ?? prev?.isCaught,
          isShiny: isShiny ?? prev?.isShiny,
          isAlpha: isAlpha ?? prev?.isAlpha,
        );
      }

      if (caughtSnapshot != null) {
        for (final id in liveDex.caughtIds) {
          if (!caughtSnapshot.contains(id)) {
            recordStatus(id, isCaught: true);
          }
        }
      }
      if (shinySnapshot != null) {
        for (final id in liveDex.shinyIds) {
          if (!shinySnapshot.contains(id)) {
            recordStatus(id, isShiny: true);
          }
        }
        for (final id in shinySnapshot) {
          if (!liveDex.shinyIds.contains(id) &&
              (!id.contains('__') || activeIds.contains(id))) {
            recordStatus(id, isShiny: false);
          }
        }
      }
      if (alphaSnapshot != null) {
        for (final id in liveDex.alphaIds) {
          if (!alphaSnapshot.contains(id)) {
            recordStatus(id, isAlpha: true);
          }
        }
      }
      for (final entry in pendingStatus.entries) {
        await DatabaseService.instance.savePokemonStatus(
          liveDex.id,
          entry.key,
          isCaught: entry.value.isCaught,
          isShiny: entry.value.isShiny,
          isAlpha: entry.value.isAlpha,
        );
      }

      await _saveDex(liveDex);
      await DatabaseService.instance.cleanupOrphanedPokemon(liveDex.id, activeIds);
      if (mounted) {
        await _recalculateBoxesAsync(liveDex);
      }
    }
  }

  Future<void> _handleCancelEditMode(UserDex liveDex) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.edit_mode_discard_title),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t.cancel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(t.discard),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final activeIds = <String>{};
      setState(() {
        if (_wasCustomBoxesEmptyOriginally) {
          liveDex.customBoxes = [];
        } else if (_customBoxesSnapshot != null) {
          liveDex.customBoxes =
              _customBoxesSnapshot!.map((b) => b.copyWith()).toList();
          activeIds.addAll(
            liveDex.customBoxes
                .expand((b) => b.pokemonIds)
                .where((id) => id.isNotEmpty && !DexLogicHelper.isPlaceholder(id)),
          );
        }
        if (_caughtIdsSnapshot != null) {
          liveDex.caughtIds
            ..clear()
            ..addAll(_caughtIdsSnapshot!);
        }
        if (_shinyIdsSnapshot != null) {
          liveDex.shinyIds
            ..clear()
            ..addAll(_shinyIdsSnapshot!);
        }
        if (_alphaIdsSnapshot != null) {
          liveDex.alphaIds
            ..clear()
            ..addAll(_alphaIdsSnapshot!);
        }
        _customBoxesSnapshot = null;
        _caughtIdsSnapshot = null;
        _shinyIdsSnapshot = null;
        _alphaIdsSnapshot = null;
        _wasCustomBoxesEmptyOriginally = false;
        _selectedForEdit.clear();
        _isMoveTargetMode = false;
        _isEditMode = false;
      });

      DexLogicHelper.pruneOrphanedInstances(liveDex, activeIds);
      if (mounted) {
        context.read<DexProvider>().invalidateStatusIndex(liveDex.id);
      }

      await _saveDex(liveDex);
      await DatabaseService.instance.cleanupOrphanedPokemon(liveDex.id, activeIds);
      if (mounted) {
        await _recalculateBoxesAsync(liveDex);
      }
    }
  }

  void _handleDeleteSelected(UserDex liveDex) {
    setState(() {
      _ensureCustomBoxesInitialized(liveDex);

      BoxSequenceManager.batchRemoveWithShiftBack(
        dex: liveDex,
        selectedKeys: _selectedForEdit.toList(),
      );

      if (!_isEditMode) {
        _saveDex(liveDex);
      }
      _selectedForEdit.clear();
    });
    _recalculateBoxesAsync(liveDex);
  }

  Future<void> _handleAddPokemonInEditMode(UserDex liveDex) async {
    final targetBoxIndex = _pageController.hasClients
        ? (_pageController.page?.round() ?? _lastBoxIndex)
        : _lastBoxIndex;

    final selectedId = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (ctx) => PokemonSearchSelectionScreen(
          allAvailableEntries: _rawEntries,
          dexId: liveDex.id,
          initialShiny: liveDex.isShinyDex,
        ),
      ),
    );
    if (selectedId != null && selectedId.isNotEmpty && mounted) {
      setState(() {
        int currentBoxIndex = targetBoxIndex;
        _ensureCustomBoxesInitialized(liveDex);

        if (currentBoxIndex < liveDex.customBoxes.length) {
          final box = liveDex.customBoxes[currentBoxIndex];
          int targetSlot = box.pokemonIds.indexOf("");
          if (targetSlot == -1) {
            targetSlot = box.pokemonIds.length;
          }

          if (selectedId == 'placeholder') {
            final instanceId =
                'placeholder__${DateTime.now().millisecondsSinceEpoch}_${UniqueKey().hashCode}';

            if (targetSlot < box.pokemonIds.length && box.pokemonIds[targetSlot].isEmpty) {
              box.pokemonIds[targetSlot] = instanceId;
            } else {
              BoxSequenceManager.insertWithShiftAndOverflow(
                dex: liveDex,
                boxIndex: currentBoxIndex,
                slotIndex: targetSlot,
                pokemonId: instanceId,
              );
            }

            if (!_isEditMode) {
              _saveDex(liveDex);
            }
          } else {
            final isShinySelection = selectedId.startsWith('shiny:');
            final cleanSelectedId = isShinySelection ? selectedId.substring(6) : selectedId;
            DexLogicHelper.ensurePrimaryInstancePersisted(
              liveDex,
              cleanSelectedId,
              null,
              !_isEditMode,
            );
            final instanceId =
                '${cleanSelectedId}__${DateTime.now().millisecondsSinceEpoch}_${UniqueKey().hashCode}';

            if (targetSlot < box.pokemonIds.length && box.pokemonIds[targetSlot].isEmpty) {
              box.pokemonIds[targetSlot] = instanceId;
            } else {
              BoxSequenceManager.insertWithShiftAndOverflow(
                dex: liveDex,
                boxIndex: currentBoxIndex,
                slotIndex: targetSlot,
                pokemonId: instanceId,
              );
            }

            if (isShinySelection && !liveDex.shinyIds.contains(instanceId)) {
              liveDex.shinyIds.add(instanceId);
              if (!_isEditMode) {
                DatabaseService.instance.savePokemonStatus(liveDex.id, instanceId, isShiny: true);
              }
            } else if (!isShinySelection && liveDex.shinyIds.contains(instanceId)) {
              liveDex.shinyIds.remove(instanceId);
              if (!_isEditMode) {
                DatabaseService.instance.savePokemonStatus(liveDex.id, instanceId, isShiny: false);
              }
            }
          }
        }
      });
      _recalculateBoxesAsync(liveDex);
    }
  }

  void _handleEnterEditMode(UserDex liveDex) {
    setState(() {
      _isBatchSelectMode = false;
      _selectedForBatch.clear();
      _lastBatchClickedId = null;
      _wasCustomBoxesEmptyOriginally = liveDex.customBoxes.isEmpty;
      if (liveDex.customBoxes.isEmpty) {
        _ensureCustomBoxesInitialized(liveDex);
      }
      _customBoxesSnapshot =
          liveDex.customBoxes.map((b) => b.copyWith()).toList();
      _caughtIdsSnapshot = Set<String>.from(liveDex.caughtIds);
      _shinyIdsSnapshot = Set<String>.from(liveDex.shinyIds);
      _alphaIdsSnapshot = Set<String>.from(liveDex.alphaIds);
      _isEditMode = true;
      _isBoxView = true;
    });
  }

  void _ensureCustomBoxesInitialized(UserDex liveDex) {
    if (liveDex.customBoxes.isNotEmpty) return;
    liveDex.customBoxes = DexLogicHelper.initializeCustomBoxesFromEntries(
      liveDex,
      const [],
      boxes: _boxes,
    );
    if (mounted) {
      context.read<DexProvider>().invalidateStatusIndex(liveDex.id);
    }
  }

  void _executeMoveMultipleToSlot(
    UserDex liveDex,
    List<String> sourceIds,
    int targetBoxIndex,
    int? targetSlotIndex,
  ) {
    if (sourceIds.isEmpty) return;

    _ensureCustomBoxesInitialized(liveDex);

    BoxSequenceManager.moveMultiplePokemon(
      dex: liveDex,
      sourceIds: sourceIds,
      targetBoxIndex: targetBoxIndex,
      targetSlotIndex: targetSlotIndex,
    );

    if (liveDex.customBoxes.isNotEmpty && liveDex.customBoxes.first.autoFlow) {
      for (var b in liveDex.customBoxes) {
        b.autoFlow = false;
      }
    }

    if (!_isEditMode) {
      _saveDex(liveDex);
    }

    _selectedForEdit.clear();
    _isMoveTargetMode = false;
    _lastBoxIndex = targetBoxIndex;
    if (_pageController.hasClients && targetBoxIndex < _boxes.length) {
      _pageController.jumpToPage(targetBoxIndex);
    }
    _recalculateBoxesAsync(liveDex);
  }

  void _executeMoveSelectedToSlot(UserDex liveDex, int targetBoxIndex, int targetSlotIndex) {
    if (_selectedForEdit.isEmpty) return;

    final sortedKeys = _selectedForEdit.toList()
      ..sort((a, b) {
        final pA = a.split('_').map(int.parse).toList();
        final pB = b.split('_').map(int.parse).toList();
        if (pA[0] != pB[0]) return pA[0].compareTo(pB[0]);
        return pA[1].compareTo(pB[1]);
      });

    final selectedIds = <String>[];
    for (final key in sortedKeys) {
      final parts = key.split('_').map(int.parse).toList();
      final bIdx = parts[0];
      final sIdx = parts[1];
      if (bIdx < liveDex.customBoxes.length && sIdx < liveDex.customBoxes[bIdx].pokemonIds.length) {
        final id = liveDex.customBoxes[bIdx].pokemonIds[sIdx];
        if (id.isNotEmpty) {
          selectedIds.add(id);
        }
      } else if (bIdx < _boxes.length && sIdx < _boxes[bIdx].entries.length) {
        final id = _boxes[bIdx].entries[sIdx].uniqueId;
        if (id.isNotEmpty) {
          selectedIds.add(id);
        }
      }
    }

    _executeMoveMultipleToSlot(liveDex, selectedIds, targetBoxIndex, targetSlotIndex);
  }

  void _executeMoveSelectedToBox(UserDex liveDex, int targetBoxIndex) {
    if (_selectedForEdit.isEmpty) return;

    final sortedKeys = _selectedForEdit.toList()
      ..sort((a, b) {
        final pA = a.split('_').map(int.parse).toList();
        final pB = b.split('_').map(int.parse).toList();
        if (pA[0] != pB[0]) return pA[0].compareTo(pB[0]);
        return pA[1].compareTo(pB[1]);
      });

    final selectedIds = <String>[];
    for (final key in sortedKeys) {
      final parts = key.split('_').map(int.parse).toList();
      final bIdx = parts[0];
      final sIdx = parts[1];
      if (bIdx < liveDex.customBoxes.length && sIdx < liveDex.customBoxes[bIdx].pokemonIds.length) {
        final id = liveDex.customBoxes[bIdx].pokemonIds[sIdx];
        if (id.isNotEmpty) {
          selectedIds.add(id);
        }
      } else if (bIdx < _boxes.length && sIdx < _boxes[bIdx].entries.length) {
        final id = _boxes[bIdx].entries[sIdx].uniqueId;
        if (id.isNotEmpty) {
          selectedIds.add(id);
        }
      }
    }

    _executeMoveMultipleToSlot(liveDex, selectedIds, targetBoxIndex, null);
  }

  Future<void> _showMoveToBoxDialog(UserDex liveDex) async {
    final boxCount = liveDex.customBoxes.isNotEmpty
        ? liveDex.customBoxes.length
        : _boxes.length;

    final selectedBox = await showDialog<int>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(t.select_target_box),
          content: SizedBox(
            width: 320,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: boxCount,
              itemBuilder: (context, i) {
                final title = liveDex.customBoxes.isNotEmpty
                    ? liveDex.customBoxes[i].title
                    : _boxes[i].title;
                return ListTile(
                  leading: const Icon(Icons.inbox),
                  title: Text(title),
                  onTap: () => Navigator.of(ctx).pop(i),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: Text(t.cancel),
            ),
          ],
        );
      },
    );

    if (selectedBox != null && mounted) {
      setState(() {
        _executeMoveSelectedToBox(liveDex, selectedBox);
      });
    }
  }

  void _showTutorialIfNeeded() {
    final tutProvider = Provider.of<TutorialProvider>(context, listen: false);
    final dexProvider = Provider.of<DexProvider>(context, listen: false);
    final liveDex = dexProvider.userDexes.firstWhere(
      (d) => d.id == widget.initialDex.id,
      orElse: () => widget.initialDex,
    );

    if (!tutProvider.hasSeenFeature('dex_screen')) {
      TutorialOverlay.show(
        context,
        TutorialFeature(
          id: 'dex_screen',
          nameKey: 'tutorial_feature_details',
          steps: [
            TutorialStep(
              targetKey: null,
              titleKey: 'tutorial_dex_intro_title',
              textKey: 'tutorial_dex_intro_text',
            ),
            TutorialStep(
              targetKey: _firstPokemonKey,
              titleKey: 'tutorial_dex_tap_title',
              textKey: 'tutorial_dex_tap_text',
              requireTargetTap: true,
              onTargetTap: () {
                try {
                  final tutStatusIndex =
                      dexProvider.getStatusIndex(widget.initialDex);
                  final baseList = _rawEntries
                      .where(
                        (e) => !DexLogicHelper.isEntryIgnored(
                          widget.initialDex,
                          e.uniqueId,
                          statusIndex: tutStatusIndex,
                        ),
                      )
                      .toList();
                  if (baseList.isNotEmpty) {
                    dexProvider.togglePokemon(
                      widget.initialDex.id,
                      baseList.first.uniqueId,
                    );
                  }
                } catch (e) {
                  NotificationHelper.showError('${t.error} $e');
                }
              },
            ),
            TutorialStep(
              targetKey: _sortMenuKey,
              titleKey: 'tutorial_dex_menu_title',
              textKey: 'tutorial_dex_menu_text',
              requireTargetTap: true,
              onTargetTap: () {
                setState(() => _showFakeMenu = true);
              },
            ),
            TutorialStep(
              targetKey: _fakeMenuFormsKey,
              titleKey: 'tutorial_dex_menu_forms_title',
              textKey: 'tutorial_dex_menu_forms_text',
              requireTargetTap: true,
              onTargetTap: () {
                _toggleSeparateForms();
              },
            ),
            TutorialStep(
              targetKey: _fakeMenuBoxKey,
              titleKey: 'tutorial_dex_menu_box_title',
              textKey: 'tutorial_dex_menu_box_text',
              requireTargetTap: true,
              onTargetTap: () {
                setState(() => _showFakeMenu = false);
                _toggleBoxView();
              },
            ),
            TutorialStep(
              targetKey: _searchBarKey,
              titleKey: 'tutorial_dex_search_title',
              textKey: 'tutorial_dex_search_text',
              requireTargetTap: true,
              onTargetTap: () {
                final tutStatusIndex = dexProvider.getStatusIndex(liveDex);
                final baseList = _rawEntries
                    .where(
                      (e) => !DexLogicHelper.isEntryIgnored(
                        liveDex,
                        e.uniqueId,
                        statusIndex: tutStatusIndex,
                      ),
                    )
                    .toList();
                String targetSearch = 'Gengar';
                final hasGengar = baseList.any((e) =>
                    e.pokemon.nameEn.toLowerCase() == 'gengar' ||
                    e.pokemon.nameDe.toLowerCase() == 'gengar');
                if (!hasGengar && baseList.isNotEmpty) {
                  final target = baseList.length > 30 ? baseList[30] : baseList.last;
                  final settings = context.read<SettingsProvider>();
                  targetSearch = target.pokemon.getName(settings.effectivePokemonLanguage);
                }
                _searchController.text = targetSearch;
                setState(() => _searchQuery = targetSearch);
                Future.delayed(const Duration(milliseconds: 700), () {
                  if (mounted) _showPikachuFoundTutorial();
                });
              },
            ),
          ],
        ),
        () => tutProvider.markFeatureAsSeen('dex_screen'),
      );
    } else if (tutProvider.hasSeenFeature('pokemon_details') &&
        !tutProvider.hasSeenFeature('ignored_pokemon') &&
        liveDex.ignoredIds.isNotEmpty) {
      TutorialOverlay.show(
        context,
        TutorialFeature(
          id: 'ignored_pokemon',
          nameKey: 'tutorial_feature_details',
          steps: [
            TutorialStep(
              targetKey: _sortMenuKey,
              titleKey: 'tutorial_dex_menu_ignored_title',
              textKey: 'tutorial_dex_menu_ignored_text',
              requireTargetTap: true,
              onTargetTap: () {
                setState(() => _showFakeMenu = true);
              },
            ),
            TutorialStep(
              targetKey: _fakeMenuIgnoredKey,
              titleKey: 'tutorial_dex_menu_ignored_btn_title',
              textKey: 'tutorial_dex_menu_ignored_btn_text',
              requireTargetTap: true,
              onTargetTap: () {
                setState(() => _showFakeMenu = false);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => IgnoredListScreen(
                      dexId: widget.initialDex.id,
                      allRawEntries: _rawEntries,
                    ),
                  ),
                ).then((_) {
                  TutorialOverlay.resetShowing();
                  Future.delayed(const Duration(milliseconds: 350), () {
                    if (mounted) _showTutorialIfNeeded();
                  });
                });
              },
            ),
          ],
        ),
        () => tutProvider.markFeatureAsSeen('ignored_pokemon'),
      );
    } else if ((tutProvider.hasSeenFeature('ignored_pokemon') ||
            (tutProvider.hasSeenFeature('pokemon_details') &&
                liveDex.ignoredIds.isEmpty)) &&
        !tutProvider.hasSeenFeature('dex_appbar_tools')) {
      TutorialOverlay.show(
        context,
        TutorialFeature(
          id: 'dex_appbar_tools',
          nameKey: 'tutorial_feature_details',
          steps: [
            TutorialStep(
              targetKey: _viewToggleActionKey,
              titleKey: 'tutorial_appbar_view_title',
              textKey: 'tutorial_appbar_view_text',
              rotomMood: RotomMood.explaining,
            ),
            TutorialStep(
              targetKey: _statsActionKey,
              titleKey: 'tutorial_appbar_stats_title',
              textKey: 'tutorial_appbar_stats_text',
              rotomMood: RotomMood.explaining,
            ),
            TutorialStep(
              targetKey: _sortMenuKey,
              titleKey: 'tutorial_appbar_tools_title',
              textKey: 'tutorial_appbar_tools_text',
              rotomMood: RotomMood.happy,
            ),
          ],
        ),
        () {
          tutProvider.markFeatureAsSeen('dex_appbar_tools');
          tutProvider.markFeatureAsSeen('ignored_pokemon');
          tutProvider.markFeatureAsSeen('dex_statistics');
          tutProvider.markFeatureAsSeen('completion_card');
          tutProvider.markFeatureAsSeen('box_management');
          tutProvider.markFeatureAsSeen('box_drag_shift');
          tutProvider.markFeatureAsSeen('route_tracker');
          tutProvider.markFeatureAsSeen('shiny_hunt_hub');
          tutProvider.markFeatureAsSeen('shiny_hunt_counter');
          tutProvider.markFeatureAsSeen('controls_guide');
          tutProvider.markFeatureAsSeen('cloud_sync');
          tutProvider.markFeatureAsSeen('data_backup');
          tutProvider.completeV16Tutorial();
        },
      );
    }
  }

  void _showPikachuFoundTutorial() {
    final tutProvider = Provider.of<TutorialProvider>(context, listen: false);
    final dexProvider = Provider.of<DexProvider>(context, listen: false);
    final settingsProvider = Provider.of<SettingsProvider>(
      context,
      listen: false,
    );
    final lang = settingsProvider.currentLanguage;

    final liveDex = dexProvider.userDexes.firstWhere(
      (d) => d.id == widget.initialDex.id,
      orElse: () => widget.initialDex,
    );

    final tutStatusIndex = dexProvider.getStatusIndex(liveDex);
    final baseList = _rawEntries
        .where(
          (e) => !DexLogicHelper.isEntryIgnored(
            liveDex,
            e.uniqueId,
            statusIndex: tutStatusIndex,
          ),
        )
        .toList();
    final tutSearch = CompiledDexSearchQuery.parse(
      query: _searchQuery,
      pokemonList: widget.pokemonList,
      currentLanguage: lang,
      preEvolutions: _preEvolutions,
      resolveFamilyIds: (targetId) =>
          BreedingData.getFullFamily(targetId, dexProvider, _preEvolutions),
    );
    final filtered = baseList
        .where((e) => tutSearch.matches(e, liveDex, tutStatusIndex))
        .toList();

    if (filtered.isNotEmpty) {
      setState(() {
        _tutorialTargetId = filtered.first.uniqueId;
      });
    }

    TutorialOverlay.show(
      context,
      TutorialFeature(
        id: 'dex_pikachu_found',
        nameKey: 'tutorial_feature_details',
        steps: [
          TutorialStep(
            targetKey: _firstPokemonKey,
            titleKey: 'tutorial_longpress_title',
            textKey: 'tutorial_longpress_text',
            requireTargetTap: true,
            requireLongPress: true,
            preCalculateDelayMilliseconds: 800,
            onTargetTap: () {
              try {
                final listToUse = filtered.isNotEmpty ? filtered : baseList;
                if (listToUse.isNotEmpty) {
                  int targetIndex = listToUse.indexWhere(
                    (e) => e.uniqueId == _tutorialTargetId,
                  );
                  if (targetIndex == -1) targetIndex = 0;

                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      fullscreenDialog: true,
                      builder: (context) => PokemonInfoScreen(
                        entries: listToUse,
                        initialIndex: targetIndex,
                        dexId: liveDex.id,
                        isBoxView: _isBoxView,
                        boxes: _boxes,
                      ),
                    ),
                  ).then((_) {
                    _onInfoScreenReturned();
                  });
                }
              } catch (e) {
                NotificationHelper.showError('${t.error} $e');
              }
            },
          ),
        ],
      ),
      () {
        tutProvider.markFeatureAsSeen('dex_pikachu_found');
        tutProvider.markFeatureAsSeen('dex_machomei_found');
      },
    );
  }

  void _toggleBatchSelectMode({UserDex? liveDex}) {
    if (_isEditMode) return;
    setState(() {
      _isBatchSelectMode = !_isBatchSelectMode;
      _selectedForBatch.clear();
      _lastBatchClickedId = null;
    });
  }

  void _toggleBatchSelectEntry(
    String uniqueId,
    List<DexDisplayEntry> visibleList, {
    required bool isRangeSelect,
  }) {
    setState(() {
      if (isRangeSelect && _lastBatchClickedId != null) {
        final a = visibleList.indexWhere((e) => e.uniqueId == _lastBatchClickedId);
        final b = visibleList.indexWhere((e) => e.uniqueId == uniqueId);
        if (a != -1 && b != -1) {
          final start = a < b ? a : b;
          final end = a < b ? b : a;
          for (int i = start; i <= end; i++) {
            final id = visibleList[i].uniqueId;
            if (id.isNotEmpty && !visibleList[i].isPlaceholder) {
              _selectedForBatch.add(id);
            }
          }
          _lastBatchClickedId = uniqueId;
          return;
        }
      }
      if (_selectedForBatch.contains(uniqueId)) {
        _selectedForBatch.remove(uniqueId);
      } else {
        _selectedForBatch.add(uniqueId);
      }
      _lastBatchClickedId = uniqueId;
    });
  }

  Future<void> _executeBatchMutation({
    required DexProvider provider,
    required UserDex liveDex,
    required Iterable<String> targetIds,
    bool? isCaught,
    bool? isShiny,
    bool? isAlpha,
  }) async {
    final uniqueTargets = targetIds
        .where((id) => id.isNotEmpty && !DexLogicHelper.isPlaceholder(id))
        .toSet();
    if (uniqueTargets.isEmpty) return;

    if (isCaught == false) {
      final statusIdx = DexStatusIndex.fromDex(liveDex);
      final caughtAffected = uniqueTargets
          .where(
            (id) => DexLogicHelper.isPokemonCaught(
              liveDex,
              id,
              statusIndex: statusIdx,
            ),
          )
          .length;
      if (caughtAffected >= 20 && mounted) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(t.batch_confirm_uncheck_title(count: caughtAffected)),
            content: Text(t.batch_confirm_uncheck_body(count: caughtAffected)),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(t.cancel),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                ),
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(t.batch_unmark_caught),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
      }
    }

    final result = await provider.batchUpdatePokemonStatus(
      liveDex.id,
      uniqueTargets,
      isCaught: isCaught,
      isShiny: isShiny,
      isAlpha: isAlpha,
    );
    if (!mounted) return;
    _showBatchUndoSnackbar(provider, liveDex.id, result);
  }

  void _showBatchUndoSnackbar(
    DexProvider provider,
    String dexId,
    BatchUpdateResult result,
  ) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    final lockedSuffix = result.skippedShinyLockedCount > 0
        ? t.batch_skipped_shiny_locked(count: result.skippedShinyLockedCount)
        : '';
    final message = result.changedCount > 0
        ? '${t.batch_updated_snackbar(count: result.changedCount)}$lockedSuffix'
        : '${t.batch_no_changes_toast}$lockedSuffix';

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: result.changedCount > 0
              ? SnackBarAction(
                  label: t.batch_undo,
                  onPressed: () => provider.restoreBatchSnapshot(
                    dexId,
                    result.snapshot,
                  ),
                )
              : null,
        ),
      );
  }

  Future<void> _openCatchListImport(
    DexProvider provider,
    UserDex liveDex,
  ) async {
    final result = await CatchListImportDialog.show(
      context,
      dex: liveDex,
      dexEntries: _rawEntries,
      provider: provider,
    );
    if (!mounted || result == null) return;
    _showBatchUndoSnackbar(provider, liveDex.id, result);
  }

  void _onInfoScreenReturned() {
    _searchController.clear();
    setState(() {
      _searchQuery = "";
      _tutorialTargetId = null;
    });
    final dexProvider = Provider.of<DexProvider>(context, listen: false);
    final liveDex = dexProvider.userDexes.firstWhere(
      (d) => d.id == widget.initialDex.id,
      orElse: () => widget.initialDex,
    );
    _recalculateBoxesAsync(liveDex);
    TutorialOverlay.resetShowing();
    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) _showTutorialIfNeeded();
    });
  }

  void _openDesktopTracker(UserDex liveDex) {
    final dexProvider = Provider.of<DexProvider>(context, listen: false);
    ScannerLauncherHelper.openDesktopOverlayTracker(
      context,
      allPokemon: dexProvider.allPokemon,
      dexId: liveDex.id,
    );
  }

  void _openTrackerSelector(UserDex liveDex) {
    final dexProvider = Provider.of<DexProvider>(context, listen: false);
    ScannerLauncherHelper.openPlatformTracker(
      context,
      allPokemon: dexProvider.allPokemon,
      dexId: liveDex.id,
    );
  }

  void _openPlatformTracker(UserDex liveDex) => _openTrackerSelector(liveDex);

  Future<void> _toggleBoxView() async {
    setState(() {
      _isBoxView = !_isBoxView;
    });

    final provider = context.read<DexProvider>();
    final liveDex = provider.userDexes.firstWhere(
      (d) => d.id == widget.initialDex.id,
      orElse: () => widget.initialDex,
    );

    liveDex.viewMode = _isBoxView ? 'box' : 'list';
    await _saveDex(liveDex);
  }

  Future<void> _toggleSeparateForms() async {
    if (_isCalculatingBoxes) return;

    setState(() {
      _separateForms = !_separateForms;
    });

    final provider = context.read<DexProvider>();
    final liveDex = provider.userDexes.firstWhere(
      (d) => d.id == widget.initialDex.id,
      orElse: () => widget.initialDex,
    );

    liveDex.sortMode = _separateForms ? 'dex' : 'forms';
    await _saveDex(liveDex);

    await _recalculateBoxesAsync(liveDex);
  }

  void _showSearchHelpDialog(BuildContext context) {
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
              _helpItem(
                '15 / #15',
                t.search_help_id,
              ),
              _helpItem(
                '1-151',
                t.search_help_range,
              ),
              _helpItem(
                'shiny, caught, missing',
                t.search_help_status,
              ),
              _helpItem(
                'kanto, alola, mega',
                t.search_help_forms,
              ),
              _helpItem(
                '+Bisasam',
                t.search_help_family,
              ),
              _helpItem(
                'Pika* / *chu',
                t.search_help_wildcard,
              ),
              _helpItem(
                'shiny & kanto',
                t.search_help_and,
              ),
              _helpItem(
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

  Widget _helpItem(String title, String desc) {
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
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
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

  @override
  Widget build(BuildContext context) {
    if (_isLoadingData) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final provider = context.watch<DexProvider>();
    final settingsProvider = context.watch<SettingsProvider>();

    final liveDex = provider.userDexes.firstWhere(
      (d) => d.id == widget.initialDex.id,
      orElse: () => widget.initialDex,
    );

    if (liveDex.region == 'event_dex') {
      return Scaffold(
        appBar: AppBar(
          title: Text(liveDex.title),
          actions: [
            if (_isBoxView)
              IconButton(
                tooltip: t.box_edit_title,
                icon: Icon(
                  _isEditMode ? Icons.check : Icons.edit_outlined,
                ),
                onPressed: () {
                  setState(() {
                    _isEditMode = !_isEditMode;
                    if (!_isEditMode) _selectedForEdit.clear();
                  });
                },
              ),
          ],
        ),
        body: EventDexView(
          dex: liveDex,
          events: provider.eventDistributions,
          allPokemon: provider.allPokemon.isNotEmpty
              ? provider.allPokemon
              : widget.pokemonList,
          instances: provider.getEventInstancesForDex(liveDex.id),
          showEventsGalleryLinks: settingsProvider.showEventsGalleryLinks,
          languageCode: settingsProvider.currentLanguage,
          provider: provider,
          statusIndex: provider.getStatusIndex(liveDex),
          isEditMode: _isEditMode,
          selectedForEdit: _selectedForEdit,
          onLayoutModeChanged: (isBox) {
            if (_isBoxView != isBox) {
              setState(() {
                _isBoxView = isBox;
                if (!isBox) {
                  _isEditMode = false;
                  _selectedForEdit.clear();
                }
              });
            }
            final nextViewMode = isBox ? 'box' : 'list';
            if (liveDex.viewMode != nextViewMode) {
              provider.saveUserDexAndSync(liveDex.copyWith(viewMode: nextViewMode));
            }
          },
          onSaveCustomBoxes: (customBoxes) {
            final updated = liveDex.copyWith(customBoxes: customBoxes);
            provider.saveUserDexAndSync(updated);
          },
          onSelectionChanged: (boxIndex, itemIndex) {
            setState(() {
              final key = '${boxIndex}_$itemIndex';
              if (_selectedForEdit.contains(key)) {
                _selectedForEdit.remove(key);
              } else {
                _selectedForEdit.add(key);
              }
            });
          },
          onToggleCaught: (ev) {
            final uid = ev.dexUniqueId;
            final next = List<String>.from(liveDex.caughtIds);
            final nowCaught = !next.contains(uid);
            if (nowCaught) {
              next.add(uid);
            } else {
              next.remove(uid);
            }
            liveDex.caughtIds = next;
            provider.db.savePokemonStatus(liveDex.id, uid, isCaught: nowCaught);
            provider.triggerAutoUpload();
            provider.saveUserDexAndSync(liveDex);
          },
          onToggleShiny: (ev) {
            final uid = ev.dexUniqueId;
            final next = List<String>.from(liveDex.shinyIds);
            final nowShiny = !next.contains(uid);
            if (nowShiny) {
              next.add(uid);
            } else {
              next.remove(uid);
            }
            liveDex.shinyIds = next;
            provider.db.savePokemonStatus(liveDex.id, uid, isShiny: nowShiny);
            provider.triggerAutoUpload();
            provider.saveUserDexAndSync(liveDex);
          },
          onToggleLanguage: (ev, langCode) {
            final uid = ev.dexUniqueId;
            final current = List<String>.from(liveDex.caughtLanguages[uid] ?? const []);
            if (current.contains(langCode)) {
              current.remove(langCode);
            } else {
              current.add(langCode);
            }
            liveDex.caughtLanguages[uid] = current;
            provider.db.savePokemonStatus(liveDex.id, uid, languages: current);
            provider.saveUserDexAndSync(liveDex);
          },
          onChangeViewMode: (mode) {
            final updated = liveDex.copyWith(eventViewMode: mode);
            provider.saveUserDexAndSync(updated);
          },
          onUpdateFilters: ({regions, categories, types}) {
            final updated = liveDex.copyWith(
              eventRegions: regions,
              eventCategories: categories,
              eventTypes: types,
            );
            provider.saveUserDexAndSync(updated);
          },
          onRefreshFeed: () async {
            await provider.refreshEventFeed();
          },
          onOpenInstances: (ev) {
            final storageService = ProofMediaStorageService();
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => EventInstancesSheet(
                dexId: liveDex.id,
                event: ev,
                initialInstances: provider
                    .getEventInstancesForDex(liveDex.id)
                    .where((i) => i.eventId == ev.eventId)
                    .toList(),
                storageService: storageService,
                onSaveInstance: provider.saveEventInstanceAndSync,
                onDeleteInstance: (instanceId) =>
                    provider.deleteEventInstanceAndSync(liveDex.id, instanceId),
                onDownloadRemoteProof: (ref) =>
                    GoogleDriveSyncService.instance.downloadProofMediaLazy(
                  mediaRef: ref,
                  storageService: storageService,
                ),
              ),
            );
          },
        ),
      );
    }

    final currentEventSig = _eventConfigSignatureFor(liveDex);
    if (currentEventSig != _lastEventConfigSignature) {
      _lastEventConfigSignature = currentEventSig;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _initializeDataAsync(overrideDex: liveDex);
      });
    }

    int currentCustomBoxesCount = liveDex.customBoxes.fold(0, (sum, b) => sum + b.pokemonIds.length);
    if (liveDex.ignoredIds.length != _lastIgnoredCount || currentCustomBoxesCount != _lastCustomBoxesCount) {
      final ignoredChanged = liveDex.ignoredIds.length != _lastIgnoredCount;
      _lastIgnoredCount = liveDex.ignoredIds.length;
      _lastCustomBoxesCount = currentCustomBoxesCount;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _recalculateBoxesAsync(liveDex);
        if (ignoredChanged) {
          Future.delayed(const Duration(milliseconds: 350), () {
            if (mounted) _showTutorialIfNeeded();
          });
        }
      });
    }

    final statusIndex = provider.getStatusIndex(liveDex);

    List<DexDisplayEntry> baseList = _rawEntries
        .where(
          (e) => !DexLogicHelper.isEntryIgnored(
            liveDex,
            e.uniqueId,
            statusIndex: statusIndex,
          ),
        )
        .toList();
        
    if (liveDex.customBoxes.isNotEmpty) {
      baseList = _boxes
          .expand((b) => b.entries)
          .where((e) => e.uniqueId.isNotEmpty && !e.isPlaceholder)
          .toList();
    }

    final occupiedCustomPokemonIds = liveDex.customBoxes
        .expand((b) => b.pokemonIds)
        .where(
          (id) =>
              id.isNotEmpty &&
              !DexLogicHelper.isPlaceholder(id) &&
              !DexLogicHelper.isEntryIgnored(
                liveDex,
                id,
                statusIndex: statusIndex,
              ),
        )
        .toList();

    int caughtCount = baseList
        .where(
          (e) => DexLogicHelper.isPokemonCaught(
            liveDex,
            e.uniqueId,
            statusIndex: statusIndex,
          ),
        )
        .length;
    int totalCount = baseList.length;

    if (liveDex.region == 'custom_empty') {
      totalCount = baseList.isNotEmpty
          ? baseList.length
          : occupiedCustomPokemonIds.length;
      caughtCount = baseList.isNotEmpty
          ? baseList
              .where(
                (e) => DexLogicHelper.isPokemonCaught(
                  liveDex,
                  e.uniqueId,
                  statusIndex: statusIndex,
                ),
              )
              .length
          : occupiedCustomPokemonIds
              .where(
                (id) => DexLogicHelper.isPokemonCaught(
                  liveDex,
                  id,
                  statusIndex: statusIndex,
                ),
              )
              .length;
    } else if (liveDex.customBoxes.isNotEmpty) {
      if (occupiedCustomPokemonIds.length > totalCount) {
        totalCount = occupiedCustomPokemonIds.length;
      }
    }
    if (caughtCount > totalCount) {
      totalCount = caughtCount;
    }

    final double progressRatio = totalCount > 0 ? (caughtCount / totalCount).clamp(0.0, 1.0) : 0.0;
    final String progressPercent = (progressRatio * 100).toStringAsFixed(1);

    String effectivePokeLang = settingsProvider.currentLanguage;
    try {
      final eff = settingsProvider.effectivePokemonLanguage;
      if (eff.isNotEmpty) effectivePokeLang = eff;
    } catch (_) {}

    final compiledSearch = CompiledDexSearchQuery.parse(
      query: _searchQuery,
      pokemonList: widget.pokemonList,
      currentLanguage: settingsProvider.currentLanguage,
      effectivePokemonLanguage: effectivePokeLang,
      preEvolutions: _preEvolutions,
      resolveFamilyIds: (targetId) =>
          BreedingData.getFullFamily(targetId, provider, _preEvolutions),
    );

    final filteredList = baseList.where((entry) {
      if (!_filterState.matches(entry, liveDex, statusIndex)) return false;
      return compiledSearch.matches(entry, liveDex, statusIndex);
    }).toList();

    final bool isSearchActive =
        _searchQuery.trim().isNotEmpty || _filterState.hasActiveFilters;
    final Set<String> highlightedIds = filteredList
        .map((e) => e.uniqueId)
        .toSet();

    if (isSearchActive &&
        (_searchQuery != _lastSearchQuery || _filterState != _lastFilterState)) {
      _lastSearchQuery = _searchQuery;
      _lastFilterState = _filterState;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_isBoxView && _pageController.hasClients) {
          int currentPage = _pageController.page?.round() ?? 0;
          if (_boxes.isNotEmpty && currentPage < _boxes.length) {
            bool currentHasMatch = _boxes[currentPage].entries.any(
              (e) => highlightedIds.contains(e.uniqueId),
            );
            if (!currentHasMatch) {
              int firstMatchIndex = _boxes.indexWhere(
                (box) =>
                    box.entries.any((e) => highlightedIds.contains(e.uniqueId)),
              );
              if (firstMatchIndex != -1) {
                _pageController.animateToPage(
                  firstMatchIndex,
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeInOut,
                );
              }
            }
          }
        }
      });
    } else if (!isSearchActive) {
      _lastSearchQuery = _searchQuery;
      _lastFilterState = _filterState;
    }

    Widget bodyContent = Column(
      children: [
        DexFilterBar(
          searchBarKey: _searchBarKey,
          searchController: _searchController,
          searchFocusNode: _searchFocusNode,
          searchQuery: _searchQuery,
          filterState: _filterState,
          filteredCount: filteredList.length,
          totalCount: baseList.length,
          isBatchSelectMode: _isBatchSelectMode,
          onToggleBatchSelectMode: _isEditMode
              ? null
              : () => _toggleBatchSelectMode(liveDex: liveDex),
          onQuickCheckFiltered: _isEditMode
              ? null
              : () => _executeBatchMutation(
                    provider: provider,
                    liveDex: liveDex,
                    targetIds: filteredList.map((e) => e.uniqueId),
                    isCaught: true,
                  ),
          onQuickUncheckFiltered: _isEditMode
              ? null
              : () => _executeBatchMutation(
                    provider: provider,
                    liveDex: liveDex,
                    targetIds: filteredList.map((e) => e.uniqueId),
                    isCaught: false,
                  ),
          onQuickSelectFiltered: _isEditMode
              ? null
              : () {
                  setState(() {
                    _isBatchSelectMode = true;
                    _selectedForBatch
                      ..clear()
                      ..addAll(
                        filteredList
                            .where(
                              (e) => e.uniqueId.isNotEmpty && !e.isPlaceholder,
                            )
                            .map((e) => e.uniqueId),
                      );
                  });
                },
          onClearSearch: () {
            _debounce?.cancel();
            _searchController.clear();
            setState(() => _searchQuery = '');
          },
          onSearchHelp: () => _showSearchHelpDialog(context),
          onSearchChanged: (val) {
            if (_debounce?.isActive ?? false) _debounce!.cancel();
            _debounce = Timer(const Duration(milliseconds: 300), () {
              setState(() => _searchQuery = val);

              final tutProvider = Provider.of<TutorialProvider>(
                context,
                listen: false,
              );
              if (tutProvider.hasSeenFeature('dex_screen') &&
                  !tutProvider.hasSeenFeature('dex_pikachu_found') &&
                  !tutProvider.hasSeenFeature('dex_machomei_found')) {
                final q = val.toLowerCase().trim();
                if (q == 'gengar' ||
                    q == '094' ||
                    q == '94' ||
                    q == '#094' ||
                    q == 'pikachu' ||
                    q == '025' ||
                    q == '25' ||
                    q == '#025' ||
                    q == 'machomei' ||
                    q == 'machamp' ||
                    q == '068' ||
                    q == '68' ||
                    q == '#068') {
                  _showPikachuFoundTutorial();
                }
              }
            });
          },
          onFilterStateChanged: (next) =>
              setState(() => _filterState = next),
        ),
        Expanded(
          child: Stack(
            children: [
              _isBoxView
                  ? DexBoxView(
                      firstItemKey: _firstPokemonKey,
                      tutorialTargetId: _tutorialTargetId,
                      boxes: _boxes,
                      liveDex: liveDex,
                      provider: provider,
                      statusIndex: statusIndex,
                      pageController: _pageController,
                      separateForms: _separateForms,
                      highlightedIds: highlightedIds,
                      isSearchActive: isSearchActive,
                      isEditMode: _isEditMode,
                      selectedForEdit: _selectedForEdit,
                      isBatchSelectMode: _isBatchSelectMode,
                      selectedBatchIds: _selectedForBatch,
                      onToggleBatchSelect: (uid, {required bool isRangeSelect}) {
                        final boxOrdered = _boxes
                            .expand((b) => b.entries)
                            .where(
                              (e) => e.uniqueId.isNotEmpty && !e.isPlaceholder,
                            )
                            .toList();
                        _toggleBatchSelectEntry(
                          uid,
                          boxOrdered,
                          isRangeSelect: isRangeSelect,
                        );
                      },
                      onToggleBoxBatchSelect: (boxUniqueIds, selectAll) {
                        setState(() {
                          if (selectAll) {
                            _selectedForBatch.addAll(boxUniqueIds);
                          } else {
                            _selectedForBatch.removeAll(boxUniqueIds);
                          }
                        });
                      },
                      onToggleBoxCaught: (boxUniqueIds, markCaught) {
                        _executeBatchMutation(
                          provider: provider,
                          liveDex: liveDex,
                          targetIds: boxUniqueIds,
                          isCaught: markCaught,
                        );
                      },
                      actionDelegate: DefaultBoxActionDelegate(
                        onInfoScreenReturnedHandler: _onInfoScreenReturned,
                        onSelectionChangedHandler: (boxIndex, itemIndex) {
                        if (_isMoveTargetMode) {
                          setState(() {
                            _executeMoveSelectedToSlot(liveDex, boxIndex, itemIndex);
                          });
                          return;
                        }
                        setState(() {
                          final key = '${boxIndex}_$itemIndex';
                          if (_selectedForEdit.contains(key)) {
                            _selectedForEdit.remove(key);
                          } else {
                            _selectedForEdit.add(key);
                          }
                        });
                      },
                        onInsertPokemonHandler: (boxIndex, insertIndex) async {
                        if (_isEditMode && _selectedForEdit.isNotEmpty) {
                          setState(() {
                            _executeMoveSelectedToSlot(liveDex, boxIndex, insertIndex);
                          });
                          return;
                        }
                        final selectedId = await Navigator.of(context).push<String>(
                          MaterialPageRoute(
                            builder: (ctx) => PokemonSearchSelectionScreen(
                              allAvailableEntries: _rawEntries,
                              dexId: liveDex.id,
                              initialShiny: liveDex.isShinyDex,
                            ),
                          ),
                        );
                        if (selectedId != null && selectedId.isNotEmpty && mounted) {
                          setState(() {
                            _ensureCustomBoxesInitialized(liveDex);

                            if (selectedId == 'placeholder') {
                              final instanceId =
                                  'placeholder__${DateTime.now().millisecondsSinceEpoch}_${UniqueKey().hashCode}';

                              if (boxIndex < liveDex.customBoxes.length) {
                                final box = liveDex.customBoxes[boxIndex];
                                if (insertIndex < box.pokemonIds.length &&
                                    (DexLogicHelper.isPlaceholder(box.pokemonIds[insertIndex]) ||
                                     box.pokemonIds[insertIndex].isEmpty)) {
                                  box.pokemonIds[insertIndex] = instanceId;
                                } else {
                                  BoxSequenceManager.insertWithShiftAndOverflow(
                                    dex: liveDex,
                                    boxIndex: boxIndex,
                                    slotIndex: insertIndex,
                                    pokemonId: instanceId,
                                  );
                                }
                              }

                              if (!_isEditMode) {
                                _saveDex(liveDex);
                              }
                            } else {
                              final isShinySelection = selectedId.startsWith('shiny:');
                              final cleanSelectedId = isShinySelection ? selectedId.substring(6) : selectedId;
                              DexLogicHelper.ensurePrimaryInstancePersisted(
                                liveDex,
                                cleanSelectedId,
                                null,
                                !_isEditMode,
                              );
                              final instanceId = '${cleanSelectedId}__${DateTime.now().millisecondsSinceEpoch}_${UniqueKey().hashCode}';

                              if (boxIndex < liveDex.customBoxes.length) {
                                final box = liveDex.customBoxes[boxIndex];
                                if (insertIndex < box.pokemonIds.length &&
                                    (DexLogicHelper.isPlaceholder(box.pokemonIds[insertIndex]) ||
                                     box.pokemonIds[insertIndex].isEmpty)) {
                                  box.pokemonIds[insertIndex] = instanceId;
                                } else {
                                  BoxSequenceManager.insertWithShiftAndOverflow(
                                    dex: liveDex,
                                    boxIndex: boxIndex,
                                    slotIndex: insertIndex,
                                    pokemonId: instanceId,
                                  );
                                }
                              }

                              if (isShinySelection && !liveDex.shinyIds.contains(instanceId)) {
                                liveDex.shinyIds.add(instanceId);
                                if (!_isEditMode) {
                                  DatabaseService.instance.savePokemonStatus(liveDex.id, instanceId, isShiny: true);
                                }
                              } else if (!isShinySelection && liveDex.shinyIds.contains(instanceId)) {
                                liveDex.shinyIds.remove(instanceId);
                                if (!_isEditMode) {
                                  DatabaseService.instance.savePokemonStatus(liveDex.id, instanceId, isShiny: false);
                                }
                              }
                              if (!_isEditMode) {
                                _saveDex(liveDex);
                              }
                            }
                          });
                          _recalculateBoxesAsync(liveDex);
                        }
                      },
                        onMovePokemonWithSourceHandler: (sourceId, targetBox, targetIndex, sourceBox, sourceSlot) {
                        final slotDrag = BoxSlotDragData.tryParse(sourceId);
                        final actualSourceId = slotDrag != null ? slotDrag.uniqueId : sourceId;
                        final actualSourceBox = sourceBox ?? slotDrag?.boxIndex;
                        final actualSourceSlot = sourceSlot ?? slotDrag?.slotIndex;
                        setState(() {
                          _ensureCustomBoxesInitialized(liveDex);

                          BoxSequenceManager.movePokemon(
                            dex: liveDex,
                            sourceId: actualSourceId,
                            sourceBoxIndex: actualSourceBox,
                            sourceSlotIndex: actualSourceSlot,
                            targetBoxIndex: targetBox,
                            targetSlotIndex: targetIndex,
                          );

                          if (liveDex.customBoxes.isNotEmpty && liveDex.customBoxes.first.autoFlow) {
                            for (var b in liveDex.customBoxes) {
                              b.autoFlow = false;
                            }
                          }

                          if (!_isEditMode) {
                            _saveDex(liveDex);
                          } else if (_selectedForEdit.isNotEmpty) {
                            _selectedForEdit.clear();
                          }
                        });
                        _recalculateBoxesAsync(liveDex);
                      },
                        onSwapPokemonWithSourceHandler: (sourceId, targetBox, targetIndex, sourceBox, sourceSlot) {
                        final slotDrag = BoxSlotDragData.tryParse(sourceId);
                        final actualSourceId = slotDrag != null ? slotDrag.uniqueId : sourceId;
                        final actualSourceBox = sourceBox ?? slotDrag?.boxIndex;
                        final actualSourceSlot = sourceSlot ?? slotDrag?.slotIndex;
                        setState(() {
                          _ensureCustomBoxesInitialized(liveDex);

                          if (actualSourceBox != null && actualSourceSlot != null) {
                            BoxSequenceManager.swapPokemonByIndices(
                              dex: liveDex,
                              sourceBoxIndex: actualSourceBox,
                              sourceSlotIndex: actualSourceSlot,
                              targetBoxIndex: targetBox,
                              targetSlotIndex: targetIndex,
                            );
                          } else {
                            BoxSequenceManager.swapPokemon(
                              dex: liveDex,
                              sourceId: actualSourceId,
                              targetBoxIndex: targetBox,
                              targetSlotIndex: targetIndex,
                            );
                          }

                          if (liveDex.customBoxes.isNotEmpty && liveDex.customBoxes.first.autoFlow) {
                            for (var b in liveDex.customBoxes) {
                              b.autoFlow = false;
                            }
                          }

                          if (!_isEditMode) {
                            _saveDex(liveDex);
                          } else if (_selectedForEdit.isNotEmpty) {
                            _selectedForEdit.clear();
                          }
                        });
                        _recalculateBoxesAsync(liveDex);
                      },
                        onMoveMultiplePokemonHandler: (sourceIds, targetBox, targetIndex) {
                          setState(() {
                            _executeMoveMultipleToSlot(liveDex, sourceIds, targetBox, targetIndex);
                          });
                        },
                      ),
                    )
                  : DexListView(
                      firstItemKey: _firstPokemonKey,
                      tutorialTargetId: _tutorialTargetId,
                      displayList: filteredList,
                      liveDex: liveDex,
                      provider: provider,
                      statusIndex: statusIndex,
                      onInfoScreenReturned: _onInfoScreenReturned,
                      isBatchSelectMode: _isBatchSelectMode,
                      selectedBatchIds: _selectedForBatch,
                      onToggleBatchSelect: (uid, {required bool isRangeSelect}) {
                        _toggleBatchSelectEntry(
                          uid,
                          filteredList,
                          isRangeSelect: isRangeSelect,
                        );
                      },
                    ),
              if (_isCalculatingBoxes)
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              if (_isEditMode && _selectedForEdit.isNotEmpty)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: Material(
                    elevation: 6,
                    borderRadius: BorderRadius.circular(16),
                    color: Theme.of(context).cardColor,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.primary.withAlpha(80),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${_selectedForEdit.length} Pokémon ${t.selected}',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                                if (_isMoveTargetMode)
                                  Text(
                                    t.tap_target_slot,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Theme.of(context).colorScheme.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              _isMoveTargetMode ? Icons.check_circle : Icons.open_with,
                              color: _isMoveTargetMode ? Theme.of(context).colorScheme.primary : null,
                            ),
                            tooltip: t.move_selected_block,
                            onPressed: () {
                              setState(() {
                                _isMoveTargetMode = !_isMoveTargetMode;
                              });
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.drive_file_move_outlined),
                            tooltip: t.move_selected_to_box,
                            onPressed: () => _showMoveToBoxDialog(liveDex),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip: t.box_edit_remove_selected,
                            onPressed: () {
                              setState(() {
                                _ensureCustomBoxesInitialized(liveDex);

                                BoxSequenceManager.batchRemoveWithShiftBack(
                                  dex: liveDex,
                                  selectedKeys: _selectedForEdit.toList(),
                                );

                                if (!_isEditMode) {
                                  _saveDex(liveDex);
                                }
                                _selectedForEdit.clear();
                                _isMoveTargetMode = false;
                              });
                              _recalculateBoxesAsync(liveDex);
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            tooltip: t.cancel_selection,
                            onPressed: () {
                              setState(() {
                                _selectedForEdit.clear();
                                _isMoveTargetMode = false;
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
          _searchFocusNode.requestFocus();
        },
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true): () {
          _searchFocusNode.requestFocus();
        },
        const SingleActivator(LogicalKeyboardKey.keyO, control: true, shift: true): () {
          _openPlatformTracker(liveDex);
        },
        const SingleActivator(LogicalKeyboardKey.keyO, meta: true, shift: true): () {
          _openPlatformTracker(liveDex);
        },
      },
      child: PopScope(
      canPop: !_isEditMode && !_isBatchSelectMode,
      onPopInvokedWithResult: (bool didPop, dynamic result) async {
        if (didPop) return;
        if (_isBatchSelectMode) {
          _toggleBatchSelectMode(liveDex: liveDex);
          return;
        }
        if (_isEditMode) {
          await _handleCancelEditMode(liveDex);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: _isBatchSelectMode
              ? IconButton(
                  icon: const BackButtonIcon(),
                  tooltip: t.dex_filter_done,
                  onPressed: () => _toggleBatchSelectMode(liveDex: liveDex),
                )
              : (_isEditMode
                  ? IconButton(
                      icon: const BackButtonIcon(),
                      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                      onPressed: () => _handleCancelEditMode(liveDex),
                    )
                  : null),
          title: Tooltip(
            message: t.dex_progress_tooltip,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                DexProgressDialog.show(
                  context,
                  liveDex: liveDex,
                  entries: baseList,
                  onFilterSelected: (filter) {
                    setState(() {
                      _filterState = _filterState.copyWith(
                        caughtFilter: _mapLegacyFilter(filter),
                      );
                    });
                  },
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2.0, horizontal: 4.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            liveDex.title,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.arrow_drop_down, size: 18, color: Colors.white70),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '$caughtCount / $totalCount ${t.caught} ($progressPercent%)',
                      style: const TextStyle(fontSize: 11, color: Colors.white70),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 140),
                        child: LinearProgressIndicator(
                          value: progressRatio,
                          minHeight: 3.5,
                          backgroundColor: Colors.white24,
                          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            DexAppBarActions(
              isEditMode: _isEditMode,
              selectedCount: _selectedForEdit.length,
              isBatchSelectMode: _isBatchSelectMode,
              batchSelectedCount: _selectedForBatch.length,
              isBoxView: _isBoxView,
              separateForms: _separateForms,
              onToggleBatchSelectMode: () => _toggleBatchSelectMode(liveDex: liveDex),
              onExitBatchSelectMode: () => _toggleBatchSelectMode(liveDex: liveDex),
              onOpenCatchListImport: () => _openCatchListImport(provider, liveDex),
              viewToggleActionKey: _viewToggleActionKey,
              statsActionKey: _statsActionKey,
              toolsMenuKey: _sortMenuKey,
              sortMenuKey: _sortMenuKey,
              onDeleteSelected: () => _handleDeleteSelected(liveDex),
              onAddPokemon: () => _handleAddPokemonInEditMode(liveDex),
              onCancelEditMode: () => _handleCancelEditMode(liveDex),
              onSaveEditMode: () => _handleSaveEditMode(liveDex),
              onToggleEditMode: () => _handleEnterEditMode(liveDex),
              onOpenStats: () {
                DexProgressDialog.show(
                  context,
                  liveDex: liveDex,
                  entries: baseList,
                  onFilterSelected: (filter) {
                    setState(() {
                      _filterState = _filterState.copyWith(
                        caughtFilter: _mapLegacyFilter(filter),
                      );
                    });
                  },
                );
              },
              onShareCard: () {
                DexCompletionCardDialog.show(
                  context,
                  liveDex: liveDex,
                  entries: baseList,
                );
              },
              onOpenBoxSettings: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        BoxEditScreen(dex: liveDex, initialBoxes: _boxes),
                  ),
                );
                if (mounted) {
                  setState(() {});
                  _recalculateBoxesAsync(liveDex);
                }
              },
              onOpenRouteTracker: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => RouteTrackerScreen(
                      liveDex: liveDex,
                      displayEntries: _rawEntries,
                    ),
                  ),
                );
              },
              onOpenShinyHunts: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ShinyHuntsHubScreen(),
                  ),
                );
              },
              onOpenDesktopTracker:
                  TrackerPlatformHelper.isDesktopOverlaySupported
                      ? () => _openTrackerSelector(liveDex)
                      : null,
              onOpenMobileScanner:
                  (!TrackerPlatformHelper.isDesktopOverlaySupported &&
                          TrackerPlatformHelper.isCameraTrackerSupported)
                      ? () => _openTrackerSelector(liveDex)
                      : null,
              onToggleView: _toggleBoxView,
              onToggleSeparateForms: _toggleSeparateForms,
              onOpenSortSettings: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        DexSortSettingsScreen(dex: liveDex),
                  ),
                ).then((_) {
                  _recalculateBoxesAsync(liveDex);
                });
              },
              onDownloadDexImages: kIsWeb
                  ? null
                  : () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => OfflineImagesScreen(
                            initialDexId: liveDex.id,
                          ),
                        ),
                      );
                    },
              onOpenIgnoredList: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => IgnoredListScreen(
                      dexId: liveDex.id,
                      allRawEntries: _rawEntries,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      body: Stack(
        children: [
          bodyContent,
          if (_showFakeMenu)
            Positioned(
              top: 0,
              right: 8,
              child: Material(
                elevation: 8,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 250,
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        key: _fakeMenuBoxKey,
                        onTap: () {
                          setState(() => _showFakeMenu = false);
                          _toggleBoxView();
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Icon(
                                _isBoxView ? Icons.list : Icons.grid_view,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _isBoxView
                                    ? t.view_list
                                    : t.view_box,
                              ),
                            ],
                          ),
                        ),
                      ),
                      InkWell(
                        key: _fakeMenuFormsKey,
                        onTap: () {
                          _toggleSeparateForms();
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Icon(
                                _separateForms
                                    ? Icons.format_list_numbered
                                    : Icons.category,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _separateForms
                                    ? t.sort_dex
                                    : t.sort_forms,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      InkWell(
                        onTap: () {
                          setState(() => _showFakeMenu = false);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  DexSortSettingsScreen(dex: liveDex),
                            ),
                          ).then((_) {
                            _recalculateBoxesAsync(liveDex);
                          });
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              const Icon(Icons.tune, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                t.advanced_sort_title,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      InkWell(
                        key: _fakeMenuIgnoredKey,
                        onTap: () {
                          setState(() => _showFakeMenu = false);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => IgnoredListScreen(
                                dexId: liveDex.id,
                                allRawEntries: _rawEntries,
                              ),
                            ),
                          ).then((_) {
                            if (mounted) _showTutorialIfNeeded();
                          });
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              const Icon(Icons.visibility_off, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                t.ignored_list_title,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_isBatchSelectMode)
            DexBatchActionBar(
              selectedCount: _selectedForBatch.length,
              showShinyAction: !liveDex.isShinyDex,
              showAlphaAction: const {
                'hisui',
                'legends_arceus',
                'plza',
                'national',
                'custom',
              }.contains(liveDex.region),
              onSelectAllVisible: () {
                final visibleIds = filteredList
                    .where((e) => e.uniqueId.isNotEmpty && !e.isPlaceholder)
                    .map((e) => e.uniqueId)
                    .toList();
                final allSelected = visibleIds.isNotEmpty &&
                    visibleIds.every(_selectedForBatch.contains);
                setState(() {
                  if (allSelected) {
                    _selectedForBatch.removeAll(visibleIds);
                  } else {
                    _selectedForBatch.addAll(visibleIds);
                  }
                });
              },
              onClearSelection: () {
                setState(() {
                  _selectedForBatch.clear();
                  _lastBatchClickedId = null;
                });
              },
              onExpandEvoLine: () {
                final selectedEntries = _rawEntries
                    .where((e) => _selectedForBatch.contains(e.uniqueId))
                    .toList();
                final expanded = EvolutionLineResolver.resolveForSelection(
                  selectedEntries,
                  baseList,
                );
                setState(() {
                  _selectedForBatch.addAll(expanded.map((e) => e.uniqueId));
                });
              },
              onMarkCaught: () => _executeBatchMutation(
                provider: provider,
                liveDex: liveDex,
                targetIds: _selectedForBatch,
                isCaught: true,
              ),
              onUnmarkCaught: () => _executeBatchMutation(
                provider: provider,
                liveDex: liveDex,
                targetIds: _selectedForBatch,
                isCaught: false,
              ),
              onMarkShiny: () => _executeBatchMutation(
                provider: provider,
                liveDex: liveDex,
                targetIds: _selectedForBatch,
                isShiny: true,
              ),
              onMarkAlpha: () => _executeBatchMutation(
                provider: provider,
                liveDex: liveDex,
                targetIds: _selectedForBatch,
                isAlpha: true,
              ),
            ),
          PersistentTrackerDockHost(
            fallbackDex: liveDex,
            onOpenSetup: () => _openDesktopTracker(liveDex),
          ),
        ],
      ),
    ),
  ),
);
}
}





