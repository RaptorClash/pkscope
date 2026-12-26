import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/models.dart' show EventDistribution, EventInstance;
import '../../i18n/strings.g.dart';
import '../../models/pokemon.dart';
import '../../models/user_dex.dart';
import 'event_detail_sheet.dart';
import 'event_filter_bar.dart';

/// Dual-View offline-first Event Dex widget (`by_event` vs `by_pokemon`)
/// operating on the shared `dex.caughtIds` (`event_<event_id>`) backing store.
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
  bool _isRefreshing = false;

  Map<int, Pokemon> get _pokemonById => {
    for (final p in widget.allPokemon) p.id: p,
  };

  List<EventDistribution> get _filteredEvents {
    return widget.events
        .where(
          (ev) => ev.matchesFilters(
            regions: widget.dex.eventRegions,
            categories: widget.dex.eventCategories,
            types: widget.dex.eventTypes,
            lifecycles: _lifecycles,
            searchQuery: _searchQuery,
          ),
        )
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

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredEvents;
    final caughtInFiltered = filtered
        .where((e) => widget.dex.caughtIds.contains(e.dexUniqueId))
        .length;
    final isByPokemon = widget.dex.eventViewMode == 'by_pokemon';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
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
                children: [
                  ChoiceChip(
                    key: const Key('event_view_by_event_btn'),
                    label: Text(
                      t.event_dex_view_by_event,
                      overflow: TextOverflow.ellipsis,
                    ),
                    selected: !isByPokemon,
                    onSelected: (_) => widget.onChangeViewMode('by_event'),
                  ),
                  ChoiceChip(
                    key: const Key('event_view_by_pokemon_btn'),
                    label: Text(
                      t.event_dex_view_by_pokemon,
                      overflow: TextOverflow.ellipsis,
                    ),
                    selected: isByPokemon,
                    onSelected: (_) => widget.onChangeViewMode('by_pokemon'),
                  ),
                ],
              ),
            ],
          ),
        ),
        EventFilterBar(
          searchQuery: _searchQuery,
          selectedRegions: widget.dex.eventRegions,
          selectedCategories: widget.dex.eventCategories,
          selectedTypes: widget.dex.eventTypes,
          selectedLifecycles: _lifecycles,
          isRefreshingFeed: _isRefreshing,
          onSearchChanged: (q) => setState(() => _searchQuery = q),
          onFiltersChanged: ({regions, categories, types, lifecycles}) {
            if (lifecycles != null) {
              setState(() => _lifecycles = lifecycles);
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
              : isByPokemon
                  ? _buildByPokemonList(filtered)
                  : _buildByEventList(filtered),
        ),
      ],
    );
  }

  Widget _buildByEventList(List<EventDistribution> events) {
    final grouped = <String, List<EventDistribution>>{};
    for (final ev in events) {
      final key = ev.category.startsWith('MAIN_GEN')
          ? 'Gen ${ev.generation}'
          : ev.category;
      grouped.putIfAbsent(key, () => []).add(ev);
    }
    final keys = grouped.keys.toList();

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      itemCount: keys.length,
      itemBuilder: (context, idx) {
        final key = keys[idx];
        final list = grouped[key]!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
              child: Text(
                '$key (${list.length})',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            ...list.map(_buildEventCard),
          ],
        );
      },
    );
  }

  Widget _buildByPokemonList(List<EventDistribution> events) {
    final grouped = <String, List<EventDistribution>>{};
    for (final ev in events) {
      final key = '${ev.pokemonId}_${ev.form}';
      grouped.putIfAbsent(key, () => []).add(ev);
    }
    final entries = grouped.entries.toList();

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      itemCount: entries.length,
      itemBuilder: (context, idx) {
        final list = entries[idx].value;
        final first = list.first;
        final pokemon = _pokemonById[first.pokemonId];
        final caughtCount = list
            .where((ev) => widget.dex.caughtIds.contains(ev.dexUniqueId))
            .length;
        final name = pokemon?.getName(widget.languageCode) ??
            '#${first.pokemonId}';

        return Card(
          child: ExpansionTile(
            title: Text(
              '#$name'.startsWith('##') ? name : '#${first.pokemonId} $name',
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text('$caughtCount / ${list.length}'),
            children: list.map(_buildEventCard).toList(),
          ),
        );
      },
    );
  }

  Widget _buildEventCard(EventDistribution ev) {
    final isCaught = widget.dex.caughtIds.contains(ev.dexUniqueId);
    final isShiny = widget.dex.shinyIds.contains(ev.dexUniqueId) ||
        ev.shinyType == 'guaranteed_shiny';
    final status = ev.effectiveLifecycleStatus();
    final instCount = widget.instances
        .where((i) => i.eventId == ev.eventId && !i.isDeleted)
        .length;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isCaught ? Colors.green : Theme.of(context).dividerColor,
        ),
      ),
      child: ListTile(
        dense: true,
        onTap: () => _openDetail(ev),
        title: Text(
          ev.localizedTitle(widget.languageCode),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Wrap(
          spacing: 6,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${ev.regionCode} · ${ev.distributionType} · $status',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (isShiny)
              const Icon(Icons.star, size: 14, color: Colors.amber),
            if (instCount > 0)
              Text('×$instCount', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          ],
        ),
        trailing: IconButton(
          onPressed: () => widget.onToggleCaught(ev),
          icon: Icon(
            isCaught ? Icons.check_circle : Icons.radio_button_unchecked,
            color: isCaught ? Colors.green : null,
          ),
        ),
      ),
    );
  }
}
