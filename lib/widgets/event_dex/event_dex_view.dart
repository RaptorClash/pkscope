import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/models.dart' show EventDistribution, EventInstance;
import 'package:provider/provider.dart';
import '../../i18n/strings.g.dart';
import '../../models/dex_view_models.dart';
import '../../models/pokemon.dart';
import '../../models/user_dex.dart';
import '../../providers/dex_provider.dart';
import '../../screens/dex/dex_box_view.dart';
import '../../services/shiny_lock_service.dart';
import '../../utils/dex_logic_helper.dart';
import '../../utils/notification_helper.dart';
import '../universal_poke_image.dart';
import 'event_detail_sheet.dart';
import 'event_filter_bar.dart';
import 'event_label_helper.dart';

/// Pokédex-style Event Dex supporting Sectioned Tile Grid and real 6×5 [DexBoxView].
///
/// Interactions:
/// - Tap = toggle caught (enforces [ShinyLockService] when `dex.isShinyDex` is true)
/// - Long-press / Secondary tap (right-click) = open [EventDetailSheet]
class EventDexView extends StatefulWidget {
  final UserDex dex;
  final List<EventDistribution> events;
  final List<Pokemon> allPokemon;
  final List<EventInstance> instances;
  final bool showEventsGalleryLinks;
  final String languageCode;
  final DexProvider? provider;
  final DexStatusIndex? statusIndex;
  final bool isEditMode;
  final Set<String> selectedForEdit;
  final ValueChanged<bool>? onLayoutModeChanged;
  final ValueChanged<List<CustomBoxState>>? onSaveCustomBoxes;
  final void Function(int boxIndex, int itemIndex)? onSelectionChanged;
  final ValueChanged<EventDistribution> onToggleCaught;
  final ValueChanged<EventDistribution> onToggleShiny;
  final void Function(EventDistribution event, String langCode) onToggleLanguage;
  final ValueChanged<String> onChangeViewMode;
  final void Function({
    List<String>? regions,
    List<String>? categories,
    List<String>? types,
  }) onUpdateFilters;
  final Future<void> Function() onRefreshFeed;
  final ValueChanged<EventDistribution> onOpenInstances;

  const EventDexView({
    super.key,
    required this.dex,
    required this.events,
    required this.allPokemon,
    required this.instances,
    required this.showEventsGalleryLinks,
    required this.languageCode,
    this.provider,
    this.statusIndex,
    this.isEditMode = false,
    this.selectedForEdit = const {},
    this.onLayoutModeChanged,
    this.onSaveCustomBoxes,
    this.onSelectionChanged,
    required this.onToggleCaught,
    required this.onToggleShiny,
    required this.onToggleLanguage,
    required this.onChangeViewMode,
    required this.onUpdateFilters,
    required this.onRefreshFeed,
    required this.onOpenInstances,
  });

  static String _buildArtworkUrl(
    EventDistribution ev,
    Map<int, Pokemon> pokemonById,
    bool isShinyDex,
  ) {
    final shinyPath =
        (isShinyDex || ev.shinyType == 'guaranteed_shiny') ? 'shiny/' : '';
    final p = pokemonById[ev.pokemonId];
    final form = p?.forms
        .where((f) => f.name.toLowerCase() == ev.form.toLowerCase())
        .firstOrNull;
    final imgId =
        (form != null && form.imageId > 0) ? form.imageId : ev.pokemonId;
    return 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/$shinyPath$imgId.png';
  }

  static Pokemon _fallbackPokemon(int id) => Pokemon(
    id: id,
    nameDe: '#$id',
    nameEn: '#$id',
    hasGenderDifferences: false,
    genderRate: -1,
    captureRate: 45,
    evolutionChainId: -1,
    eggGroups: const [],
    weight: 0,
    speed: 0,
    forms: const [],
  );

  static DexDisplayEntry _toDisplayEntry(
    EventDistribution ev,
    Map<int, Pokemon> pokemonById,
    String languageCode,
    bool isShinyDex,
  ) {
    final pokemon = pokemonById[ev.pokemonId] ?? _fallbackPokemon(ev.pokemonId);
    final form = pokemon.forms
        .where((f) => f.name.toLowerCase() == ev.form.toLowerCase())
        .firstOrNull;
    final title = ev.localizedTitle(languageCode);
    final versionSuffix = ev.gameVersions.isNotEmpty
        ? ' (${ev.gameVersions})'
        : '';
    return DexDisplayEntry(
      pokemon: pokemon,
      uniqueId: ev.dexUniqueId,
      displaySuffix: title.isNotEmpty ? ' ($title)' : versionSuffix,
      imageUrl: _buildArtworkUrl(ev, pokemonById, isShinyDex),
      form: form,
      eventRegionKey: ev.regionCode.toLowerCase(),
      eventId: ev.eventId,
    );
  }

  /// Packs filtered [events] into 30-slot [BoxData] boxes (`crossAxisCount: 6`).
  ///
  /// When `!hasActiveAdHocFilters && dex.customBoxes.isNotEmpty`, resolves saved
  /// custom box slots against [events] and appends any unplaced events (e.g.
  /// newly synced distributions) in dynamically grouped overflow boxes; otherwise
  /// dynamically groups all [events] by `dex.eventViewMode` (`by_event` = category
  /// label, `by_pokemon` = `#id Name`).
  static List<BoxData> buildEventBoxes({
    required List<EventDistribution> events,
    required Map<int, Pokemon> pokemonById,
    required UserDex dex,
    required String languageCode,
    required bool hasActiveAdHocFilters,
    int capacity = 30,
  }) {
    final entriesByUid = <String, DexDisplayEntry>{
      for (final ev in events)
        ev.dexUniqueId: _toDisplayEntry(ev, pokemonById, languageCode, dex.isShinyDex),
    };

    if (!hasActiveAdHocFilters && dex.customBoxes.isNotEmpty) {
      final placedUids = <String>{};
      final customResult = dex.customBoxes.map((cb) {
        final cols = cb.columns > 0 ? cb.columns : 6;
        final mapped = cb.pokemonIds.map((uid) {
          if (uid.isEmpty) return DexDisplayEntry.emptyEntry;
          if (uid.startsWith('placeholder') || uid.startsWith('empty_placeholder')) {
            return DexDisplayEntry.placeholderEntry(uid);
          }
          placedUids.add(uid);
          return entriesByUid[uid] ?? DexDisplayEntry.emptyEntry;
        }).toList();
        return BoxData(cb.title, cb.regionKey, mapped, cols);
      }).toList();

      final unplaced = events
          .where((ev) => !placedUids.contains(ev.dexUniqueId))
          .toList();
      if (unplaced.isNotEmpty) {
        customResult.addAll(
          _packGroupedEvents(
            events: unplaced,
            pokemonById: pokemonById,
            dex: dex,
            languageCode: languageCode,
            entriesByUid: entriesByUid,
            capacity: capacity,
          ),
        );
      }
      return customResult;
    }

    return _packGroupedEvents(
      events: events,
      pokemonById: pokemonById,
      dex: dex,
      languageCode: languageCode,
      entriesByUid: entriesByUid,
      capacity: capacity,
    );
  }

  static List<BoxData> _packGroupedEvents({
    required List<EventDistribution> events,
    required Map<int, Pokemon> pokemonById,
    required UserDex dex,
    required String languageCode,
    required Map<String, DexDisplayEntry> entriesByUid,
    required int capacity,
  }) {
    final isByPokemon = dex.eventViewMode == 'by_pokemon';
    final grouped = <String, List<EventDistribution>>{};
    for (final ev in events) {
      final String key;
      if (isByPokemon) {
        final p = pokemonById[ev.pokemonId];
        final name = p?.getName(languageCode) ?? '#${ev.pokemonId}';
        key = '#${ev.pokemonId} $name';
      } else {
        key = EventLabelHelper.categoryLabel(ev.category);
      }
      grouped.putIfAbsent(key, () => []).add(ev);
    }

    final boxes = <BoxData>[];
    grouped.forEach((label, list) {
      final totalChunks = (list.length / capacity).ceil();
      for (var i = 0; i < totalChunks; i++) {
        final start = i * capacity;
        final end = (start + capacity > list.length) ? list.length : start + capacity;
        final chunkEntries = list
            .sublist(start, end)
            .map((ev) => entriesByUid[ev.dexUniqueId]!)
            .toList();
        final title = totalChunks > 1
            ? '$label — Event Box ${i + 1}/$totalChunks'
            : '$label — Event Box 1';
        boxes.add(BoxData(title, label, chunkEntries, 6));
      }
    });
    return boxes;
  }

  @override
  State<EventDexView> createState() => _EventDexViewState();
}

class _EventDexViewState extends State<EventDexView> {
  String _searchQuery = '';
  List<String> _lifecycles = [];
  List<String> _shinyTypes = [];
  bool _isRefreshing = false;
  bool _isBoxLayout = false;
  late final PageController _boxPageController;
  Map<int, Pokemon> _pokemonById = const {};

  @override
  void initState() {
    super.initState();
    _isBoxLayout = widget.dex.viewMode == 'box';
    _boxPageController = PageController();
    _rebuildPokemonIndex();
  }

  @override
  void dispose() {
    _boxPageController.dispose();
    super.dispose();
  }

  bool get _hasActiveAdHocFilters =>
      _searchQuery.trim().isNotEmpty ||
      _lifecycles.isNotEmpty ||
      _shinyTypes.isNotEmpty;

  DexProvider? _resolveProvider(BuildContext context) {
    if (widget.provider != null) return widget.provider;
    try {
      return Provider.of<DexProvider>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  List<CustomBoxState> _materializeCustomBoxes(List<BoxData> boxes) {
    return boxes.map((b) {
      final ids = b.entries.map((e) => e.uniqueId).toList();
      while (ids.length < 30) {
        ids.add('');
      }
      return CustomBoxState(
        title: b.title,
        regionKey: b.regionKey,
        columns: b.crossAxisCount > 0 ? b.crossAxisCount : 6,
        rows: 5,
        pokemonIds: ids,
      );
    }).toList();
  }

  void _saveBoxes(List<CustomBoxState> updated) {
    if (widget.onSaveCustomBoxes != null) {
      widget.onSaveCustomBoxes!(updated);
      return;
    }
    final p = _resolveProvider(context);
    if (p != null) {
      final updatedDex = widget.dex.copyWith(customBoxes: updated);
      p.saveUserDexAndSync(updatedDex);
    }
  }

  void _handleSwapSlots(
    List<BoxData> boxes,
    String sourceUniqueId,
    int targetBoxIndex,
    int targetIndex,
    int? sourceBoxIndex,
    int? sourceSlotIndex,
  ) {
    if (_hasActiveAdHocFilters) return;
    final custom = _materializeCustomBoxes(boxes);
    if (targetBoxIndex < 0 || targetBoxIndex >= custom.length) return;
    if (targetIndex < 0 || targetIndex >= custom[targetBoxIndex].pokemonIds.length) return;

    int srcBox = sourceBoxIndex ?? -1;
    int srcSlot = sourceSlotIndex ?? -1;
    if (srcBox == -1 || srcSlot == -1) {
      for (var bi = 0; bi < custom.length; bi++) {
        final idx = custom[bi].pokemonIds.indexOf(sourceUniqueId);
        if (idx >= 0) {
          srcBox = bi;
          srcSlot = idx;
          break;
        }
      }
    }
    if (srcBox < 0 ||
        srcBox >= custom.length ||
        srcSlot < 0 ||
        srcSlot >= custom[srcBox].pokemonIds.length) {
      return;
    }

    final targetId = custom[targetBoxIndex].pokemonIds[targetIndex];
    custom[targetBoxIndex].pokemonIds[targetIndex] = sourceUniqueId;
    custom[srcBox].pokemonIds[srcSlot] = targetId;
    _saveBoxes(custom);
  }

  void _handleMoveSlot(
    List<BoxData> boxes,
    String sourceUniqueId,
    int targetBoxIndex,
    int targetIndex,
    int? sourceBoxIndex,
    int? sourceSlotIndex,
  ) {
    if (_hasActiveAdHocFilters) return;
    final custom = _materializeCustomBoxes(boxes);
    if (targetBoxIndex < 0 || targetBoxIndex >= custom.length) return;
    if (targetIndex < 0 || targetIndex >= custom[targetBoxIndex].pokemonIds.length) return;

    int srcBox = sourceBoxIndex ?? -1;
    int srcSlot = sourceSlotIndex ?? -1;
    if (srcBox == -1 || srcSlot == -1) {
      for (var bi = 0; bi < custom.length; bi++) {
        final idx = custom[bi].pokemonIds.indexOf(sourceUniqueId);
        if (idx >= 0) {
          srcBox = bi;
          srcSlot = idx;
          break;
        }
      }
    }
    if (srcBox < 0 ||
        srcBox >= custom.length ||
        srcSlot < 0 ||
        srcSlot >= custom[srcBox].pokemonIds.length) {
      return;
    }

    custom[srcBox].pokemonIds[srcSlot] = '';
    custom[targetBoxIndex].pokemonIds[targetIndex] = sourceUniqueId;
    _saveBoxes(custom);
  }

  @override
  void didUpdateWidget(covariant EventDexView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.allPokemon, widget.allPokemon) &&
        oldWidget.allPokemon != widget.allPokemon) {
      _rebuildPokemonIndex();
    }
  }

  void _rebuildPokemonIndex() {
    _pokemonById = {
      for (final p in widget.allPokemon) p.id: p,
    };
  }

  List<EventDistribution> get _filteredEvents {
    return widget.events
        .where((ev) {
          if (_shinyTypes.isNotEmpty && !_shinyTypes.contains(ev.shinyType)) {
            return false;
          }
          return ev.matchesFilters(
            regions: widget.dex.eventRegions,
            categories: widget.dex.eventCategories,
            types: widget.dex.eventTypes,
            lifecycles: _lifecycles,
            shinyOnly: widget.dex.isShinyDex ? true : null,
            searchQuery: _searchQuery,
          );
        })
        .toList(growable: false);
  }

  Future<void> _handleRefresh() async {
    setState(() => _isRefreshing = true);
    try {
      await widget.onRefreshFeed();
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  void _handleTapTile(EventDistribution ev) {
    final isCaught = widget.dex.caughtIds.contains(ev.dexUniqueId);
    if (!isCaught &&
        widget.dex.isShinyDex &&
        ev.isShinyLocked &&
        !ShinyLockService.allowOverride) {
      NotificationHelper.showError(t.event_shiny_locked);
      return;
    }
    widget.onToggleCaught(ev);
  }

  void _openDetail(EventDistribution ev) {
    final pokemon = _pokemonById[ev.pokemonId];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => EventDetailSheet(
        event: ev,
        pokemon: pokemon,
        isCaught: widget.dex.caughtIds.contains(ev.dexUniqueId),
        caughtLanguages:
            widget.dex.caughtLanguages[ev.dexUniqueId] ?? const [],
        instances: widget.instances
            .where((i) => i.eventId == ev.eventId && !i.isDeleted)
            .toList(),
        showEventsGalleryLinks: widget.showEventsGalleryLinks,
        languageCode: widget.languageCode,
        onToggleCaught: () {
          widget.onToggleCaught(ev);
          Navigator.pop(context);
        },
        onToggleLanguage: (lang) => widget.onToggleLanguage(ev, lang),
        onOpenInstances: () {
          Navigator.pop(context);
          widget.onOpenInstances(ev);
        },
      ),
    );
  }

  String _artworkUrl(EventDistribution ev) => EventDexView._buildArtworkUrl(
    ev,
    _pokemonById,
    widget.dex.isShinyDex,
  );

  Color _lifecycleColor(String status) => switch (status) {
    'active' => Colors.green,
    'upcoming' => Colors.blue,
    'permanent' => Colors.deepPurple,
    _ => Colors.grey,
  };

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredEvents;
    final caughtSet = widget.dex.caughtIds.toSet();
    final instanceCounts = <String, int>{};
    for (final inst in widget.instances) {
      if (!inst.isDeleted) {
        instanceCounts[inst.eventId] = (instanceCounts[inst.eventId] ?? 0) + 1;
      }
    }
    final caughtInFiltered = filtered
        .where((e) => caughtSet.contains(e.dexUniqueId))
        .length;
    final isByPokemon = widget.dex.eventViewMode == 'by_pokemon';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '$caughtInFiltered / ${filtered.length}',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  ChoiceChip(
                    key: const Key('event_layout_grid_btn'),
                    label: Text(t.event_layout_grid, overflow: TextOverflow.ellipsis),
                    selected: !_isBoxLayout,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) {
                      setState(() => _isBoxLayout = false);
                      widget.onLayoutModeChanged?.call(false);
                    },
                  ),
                  ChoiceChip(
                    key: const Key('event_layout_box_btn'),
                    label: Text(t.event_layout_box, overflow: TextOverflow.ellipsis),
                    selected: _isBoxLayout,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) {
                      setState(() => _isBoxLayout = true);
                      widget.onLayoutModeChanged?.call(true);
                    },
                  ),
                  ChoiceChip(
                    key: const Key('event_view_by_event_btn'),
                    label: Text(
                      t.event_dex_view_by_event,
                      overflow: TextOverflow.ellipsis,
                    ),
                    selected: !isByPokemon,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => widget.onChangeViewMode('by_event'),
                  ),
                  ChoiceChip(
                    key: const Key('event_view_by_pokemon_btn'),
                    label: Text(
                      t.event_dex_view_by_pokemon,
                      overflow: TextOverflow.ellipsis,
                    ),
                    selected: isByPokemon,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => widget.onChangeViewMode('by_pokemon'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          child: Text(
            t.event_dex_long_press_hint,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).hintColor,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        EventFilterBar(
          searchQuery: _searchQuery,
          selectedRegions: widget.dex.eventRegions,
          selectedCategories: widget.dex.eventCategories,
          selectedTypes: widget.dex.eventTypes,
          selectedLifecycles: _lifecycles,
          selectedShinyTypes: _shinyTypes,
          isRefreshingFeed: _isRefreshing,
          onSearchChanged: (q) => setState(() => _searchQuery = q),
          onFiltersChanged: ({regions, categories, types, lifecycles, shinyTypes}) {
            if (lifecycles != null) {
              setState(() => _lifecycles = lifecycles);
            }
            if (shinyTypes != null) {
              setState(() => _shinyTypes = shinyTypes);
            }
            if (regions != null || categories != null || types != null) {
              widget.onUpdateFilters(
                regions: regions,
                categories: categories,
                types: types,
              );
            }
          },
          onRefreshFeed: _handleRefresh,
        ),
        const SizedBox(height: 4),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      t.event_dex_empty,
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : _buildGroupedContent(
                  filtered,
                  isByPokemon,
                  caughtSet,
                  instanceCounts,
                ),
        ),
      ],
    );
  }

  Widget _buildGroupedContent(
    List<EventDistribution> events,
    bool isByPokemon,
    Set<String> caughtSet,
    Map<String, int> instanceCounts,
  ) {
    if (_isBoxLayout) {
      return _buildRealBoxView(events, caughtSet, instanceCounts);
    }

    final grouped = <String, List<EventDistribution>>{};
    for (final ev in events) {
      final String key;
      if (isByPokemon) {
        final p = _pokemonById[ev.pokemonId];
        final name = p?.getName(widget.languageCode) ?? '#${ev.pokemonId}';
        key = '#${ev.pokemonId} $name';
      } else {
        key = EventLabelHelper.categoryLabel(ev.category);
      }
      grouped.putIfAbsent(key, () => []).add(ev);
    }
    final keys = grouped.keys.toList();

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      itemCount: keys.length,
      itemBuilder: (context, idx) {
        final label = keys[idx];
        final list = grouped[label]!;
        return _buildGridSection(label, list, caughtSet, instanceCounts);
      },
    );
  }

  Widget _buildRealBoxView(
    List<EventDistribution> events,
    Set<String> caughtSet,
    Map<String, int> instanceCounts,
  ) {
    final boxes = EventDexView.buildEventBoxes(
      events: events,
      pokemonById: _pokemonById,
      dex: widget.dex,
      languageCode: widget.languageCode,
      hasActiveAdHocFilters: _hasActiveAdHocFilters,
    );
    if (boxes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(t.event_dex_empty, textAlign: TextAlign.center),
        ),
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_boxPageController.hasClients) return;
      final current = _boxPageController.page?.round() ?? 0;
      if (current >= boxes.length) {
        _boxPageController.jumpToPage(boxes.length - 1);
      }
    });

    final effectiveProvider = _resolveProvider(context);
    if (effectiveProvider != null) {
      return DexBoxView(
        boxes: boxes,
        liveDex: widget.dex,
        provider: effectiveProvider,
        statusIndex: widget.statusIndex,
        pageController: _boxPageController,
        separateForms: true,
        highlightedIds: const {},
        isSearchActive: _hasActiveAdHocFilters,
        isEditMode: widget.isEditMode && !_hasActiveAdHocFilters,
        selectedForEdit: widget.selectedForEdit,
        actionDelegate: DefaultBoxActionDelegate(
          onSelectionChangedHandler: widget.onSelectionChanged,
          onMovePokemonWithSourceHandler: (src, tgtBox, tgtIdx, srcBox, srcSlot) =>
              _handleMoveSlot(boxes, src, tgtBox, tgtIdx, srcBox, srcSlot),
          onSwapPokemonWithSourceHandler: (src, tgtBox, tgtIdx, srcBox, srcSlot) =>
              _handleSwapSlots(boxes, src, tgtBox, tgtIdx, srcBox, srcSlot),
        ),
      );
    }

    // Standalone fallback (when no DexProvider is mounted in widget tests)
    final eventByUid = <String, EventDistribution>{
      for (final ev in events) ev.dexUniqueId: ev,
    };
    return PageView.builder(
      controller: _boxPageController,
      itemCount: boxes.length,
      itemBuilder: (context, boxIdx) {
        final box = boxes[boxIdx];
        final caughtInBox = box.entries
            .where((e) => e.uniqueId.isNotEmpty && caughtSet.contains(e.uniqueId))
            .length;
        final totalInBox = box.entries.where((e) => e.uniqueId.isNotEmpty).length;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        box.title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '$caughtInBox / $totalInBox',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: GridView.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: box.crossAxisCount,
                    crossAxisSpacing: 4,
                    mainAxisSpacing: 4,
                    childAspectRatio: 1.0,
                  ),
                  itemCount: box.entries.length,
                  itemBuilder: (_, i) {
                    final entry = box.entries[i];
                    final ev = eventByUid[entry.uniqueId];
                    if (ev == null) {
                      return Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Theme.of(context).dividerColor.withValues(alpha: 0.3),
                          ),
                        ),
                      );
                    }
                    return _buildEventTile(ev, caughtSet, instanceCounts);
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildGridSection(
    String label,
    List<EventDistribution> list,
    Set<String> caughtSet,
    Map<String, int> instanceCounts,
  ) {
    final caughtCount = list
        .where((ev) => caughtSet.contains(ev.dexUniqueId))
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '$caughtCount / ${list.length}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final cols = width < 360
                ? 3
                : width < 600
                    ? 4
                    : width < 900
                        ? 6
                        : 8;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 0.78,
              ),
              itemCount: list.length,
              itemBuilder: (_, i) => _buildEventTile(
                list[i],
                caughtSet,
                instanceCounts,
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildEventTile(
    EventDistribution ev,
    Set<String> caughtSet,
    Map<String, int> instanceCounts,
  ) {
    final isCaught = caughtSet.contains(ev.dexUniqueId);
    final status = ev.effectiveLifecycleStatus();
    final instCount = instanceCounts[ev.eventId] ?? 0;
    final subtitle = ev.gameVersions.isNotEmpty
        ? ev.gameVersions
        : EventLabelHelper.regionLabel(ev.regionCode);

    return GestureDetector(
      key: Key('event_tile_${ev.eventId}'),
      onTap: () => _handleTapTile(ev),
      onLongPress: () => _openDetail(ev),
      onSecondaryTap: () => _openDetail(ev),
      child: Container(
        decoration: BoxDecoration(
          color: isCaught
              ? Colors.green.withValues(alpha: 0.16)
              : Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isCaught ? Colors.green : Theme.of(context).dividerColor,
            width: isCaught ? 1.5 : 1,
          ),
        ),
        padding: const EdgeInsets.fromLTRB(5, 6, 5, 5),
        child: Stack(
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: Opacity(
                    opacity: isCaught ? 1.0 : 0.72,
                    child: UniversalPokeImage(
                      imageUrl: _artworkUrl(ev),
                      width: 68,
                      height: 68,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  ev.localizedTitle(widget.languageCode),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 9.5,
                    color: Theme.of(context).hintColor,
                  ),
                ),
              ],
            ),
            Positioned(
              top: 0,
              left: 0,
              child: _buildShinyBadge(ev),
            ),
            Positioned(
              top: 2,
              right: 2,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: _lifecycleColor(status),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            if (instCount > 0)
              Positioned(
                bottom: 24,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '×$instCount',
                    style: const TextStyle(
                      fontSize: 9,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildShinyBadge(EventDistribution ev) {
    if (ev.shinyType == 'guaranteed_shiny') {
      return Tooltip(
        message: t.event_shiny_guaranteed,
        child: const Icon(Icons.auto_awesome, size: 13, color: Colors.amber),
      );
    }
    if (ev.shinyType == 'shiny_possible') {
      return Tooltip(
        message: t.event_shiny_possible,
        child: const Icon(Icons.star_outline, size: 13, color: Colors.lightBlueAccent),
      );
    }
    return Tooltip(
      message: t.event_shiny_locked,
      child: Icon(Icons.lock_outline, size: 12, color: Colors.redAccent.withValues(alpha: 0.85)),
    );
  }
}
