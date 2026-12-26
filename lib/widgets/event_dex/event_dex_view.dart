import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/models.dart' show EventDistribution, EventInstance;
import '../../i18n/strings.g.dart';
import '../../models/pokemon.dart';
import '../../models/user_dex.dart';
import '../../services/shiny_lock_service.dart';
import '../../utils/notification_helper.dart';
import '../universal_poke_image.dart';
import 'event_detail_sheet.dart';
import 'event_filter_bar.dart';
import 'event_label_helper.dart';

/// Pokédex-style Event Dex supporting Sectioned Tile Grid and 30-slot Box View.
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
    required this.onToggleCaught,
    required this.onToggleShiny,
    required this.onToggleLanguage,
    required this.onChangeViewMode,
    required this.onUpdateFilters,
    required this.onRefreshFeed,
    required this.onOpenInstances,
  });

  @override
  State<EventDexView> createState() => _EventDexViewState();
}

class _EventDexViewState extends State<EventDexView> {
  String _searchQuery = '';
  List<String> _lifecycles = [];
  List<String> _shinyTypes = [];
  bool _isRefreshing = false;
  bool _isBoxLayout = false;
  Map<int, Pokemon> _pokemonById = const {};

  @override
  void initState() {
    super.initState();
    _rebuildPokemonIndex();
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

  String _artworkUrl(EventDistribution ev) {
    final shinyPath =
        (widget.dex.isShinyDex || ev.shinyType == 'guaranteed_shiny')
            ? 'shiny/'
            : '';
    final p = _pokemonById[ev.pokemonId];
    final form = p?.forms
        .where((f) => f.name.toLowerCase() == ev.form.toLowerCase())
        .firstOrNull;
    final imgId = (form != null && form.imageId > 0) ? form.imageId : ev.pokemonId;
    return 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/$shinyPath$imgId.png';
  }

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
                    onSelected: (_) => setState(() => _isBoxLayout = false),
                  ),
                  ChoiceChip(
                    key: const Key('event_layout_box_btn'),
                    label: Text(t.event_layout_box, overflow: TextOverflow.ellipsis),
                    selected: _isBoxLayout,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _isBoxLayout = true),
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
        if (_isBoxLayout) {
          return _buildBoxSections(label, list, caughtSet, instanceCounts);
        }
        return _buildGridSection(label, list, caughtSet, instanceCounts);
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

  Widget _buildBoxSections(
    String label,
    List<EventDistribution> list,
    Set<String> caughtSet,
    Map<String, int> instanceCounts,
  ) {
    const capacity = 30;
    final boxCount = (list.length / capacity).ceil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: List.generate(boxCount, (boxIdx) {
        final start = boxIdx * capacity;
        final end = (start + capacity > list.length) ? list.length : start + capacity;
        final chunk = list.sublist(start, end);
        final caughtCount = chunk
            .where((ev) => caughtSet.contains(ev.dexUniqueId))
            .length;
        return Card(
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$label — Event Box ${boxIdx + 1}',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '$caughtCount / ${chunk.length}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                const Divider(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth < 380 ? 3 : 6;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: 6,
                        mainAxisSpacing: 6,
                        childAspectRatio: 0.78,
                      ),
                      itemCount: chunk.length,
                      itemBuilder: (_, i) => _buildEventTile(
                        chunk[i],
                        caughtSet,
                        instanceCounts,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      }),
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
