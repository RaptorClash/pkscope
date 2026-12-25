import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../../services/scanner_core/models/route_detection_event.dart';
import '../../../services/scanner_core/models/scanner_form_sprite_helper.dart';
import '../../../utils/region_game_helper.dart';
import '../../../widgets/universal_poke_image.dart';

/// Shared, collapsible "Current Route" card used in both Desktop OCR-Tracker
/// and Mobile Camera Scanner to show wild encounters and missing Dex status.
class LiveRouteTrackerCard extends StatefulWidget {
  final ActiveRouteState? routeState;
  final bool isLoading;
  final ValueChanged<String>? onToggleGameVersion;
  final ValueChanged<int>? onMarkCaught;
  final ValueChanged<int>? onPokemonTap;
  final VoidCallback? onClearRoute;
  final List<RouteMatchResult> Function(String query)? onSearchLocations;
  final ValueChanged<RouteMatchResult>? onSelectManualRoute;
  final bool initiallyCollapsed;

  const LiveRouteTrackerCard({
    super.key,
    required this.routeState,
    this.isLoading = false,
    this.onToggleGameVersion,
    this.onMarkCaught,
    this.onPokemonTap,
    this.onClearRoute,
    this.onSearchLocations,
    this.onSelectManualRoute,
    this.initiallyCollapsed = false,
  });

  @override
  State<LiveRouteTrackerCard> createState() => _LiveRouteTrackerCardState();
}

class _LiveRouteTrackerCardState extends State<LiveRouteTrackerCard> {
  bool _onlyMissing = false;
  bool _showAllGames = false;
  late bool _collapsed;

  @override
  void initState() {
    super.initState();
    _collapsed = widget.initiallyCollapsed;
  }

  String _formatMethod(String raw, Translations i18n) {
    final cleaned = raw.trim().toLowerCase();
    if (cleaned.isEmpty) return '';
    return switch (cleaned) {
      'walk' => i18n.scanner_route_method_walk,
      'surf' => i18n.scanner_route_method_surf,
      'old-rod' => i18n.scanner_route_method_old_rod,
      'good-rod' => i18n.scanner_route_method_good_rod,
      'super-rod' => i18n.scanner_route_method_super_rod,
      'gift' => i18n.scanner_route_method_gift,
      'gift-egg' => i18n.scanner_route_method_gift_egg,
      'rock-smash' => i18n.scanner_route_method_rock_smash,
      'headbutt' => i18n.scanner_route_method_headbutt,
      'overworld' || 'overworld-special' => i18n.scanner_route_method_overworld,
      'only-one' => i18n.scanner_route_method_only_one,
      'pokeflute' => i18n.scanner_route_method_pokeflute,
      'island-scan' => i18n.scanner_route_method_island_scan,
      _ => raw
          .trim()
          .split('-')
          .map((s) => s.isNotEmpty ? '${s[0].toUpperCase()}${s.substring(1)}' : '')
          .join(' '),
    };
  }

  Future<void> _openManualSearchDialog(
    BuildContext context,
    Translations i18n,
  ) async {
    final searchFn = widget.onSearchLocations;
    if (searchFn == null) return;

    final picked = await showDialog<RouteMatchResult>(
      context: context,
      builder: (_) => _ManualRouteSearchDialog(
        i18n: i18n,
        onSearchLocations: searchFn,
      ),
    );
    if (picked != null) {
      widget.onSelectManualRoute?.call(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    Translations i18n;
    try {
      i18n = Translations.of(context);
    } catch (_) {
      i18n = t;
    }
    final langCode = LocaleSettings.currentLocale.languageCode;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final route = widget.routeState;

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: route != null
              ? Colors.amber.withValues(alpha: 0.45)
              : colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(context, i18n, route, theme),
            if (route == null) ...[
              const SizedBox(height: 8),
              Text(
                i18n.scanner_route_waiting,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ] else if (!_collapsed) ...[
              if (widget.isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(child: LinearProgressIndicator()),
                )
              else ...[
                const SizedBox(height: 8),
                _buildFilterRow(i18n, route, colorScheme),
                const SizedBox(height: 10),
                _buildEncounterList(i18n, langCode, route, theme),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    Translations i18n,
    ActiveRouteState? route,
    ThemeData theme,
  ) {
    final colorScheme = theme.colorScheme;
    final isComplete = route?.isComplete ?? false;
    final missingCount = route?.missingCount ?? 0;

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.place_outlined,
                size: 16,
                color: Colors.amber,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                route?.displayName ?? i18n.scanner_route_tracker_title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (route != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (isComplete ? Colors.green : Colors.redAccent)
                      .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: (isComplete ? Colors.green : Colors.redAccent)
                        .withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  isComplete
                      ? i18n.scanner_route_complete_badge
                      : i18n.scanner_route_missing_badge
                          .replaceAll('{count}', '$missingCount'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isComplete ? Colors.green : Colors.redAccent,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                key: const Key('route_card_collapse_btn'),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                padding: EdgeInsets.zero,
                icon: Icon(
                  _collapsed
                      ? Icons.keyboard_arrow_down
                      : Icons.keyboard_arrow_up,
                  size: 18,
                ),
                onPressed: () => setState(() => _collapsed = !_collapsed),
              ),
              if (widget.onClearRoute != null)
                IconButton(
                  tooltip: i18n.scanner_route_clear_tooltip,
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 28),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.close,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  onPressed: widget.onClearRoute,
                ),
            ] else if (widget.onSearchLocations != null) ...[
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.search, size: 15),
                label: Text(
                  i18n.scanner_route_manual_select,
                  style: const TextStyle(fontSize: 12),
                ),
                onPressed: () => _openManualSearchDialog(context, i18n),
              ),
            ],
          ],
        ),
        if (route != null && widget.onSearchLocations != null)
          IconButton(
            tooltip: i18n.scanner_route_manual_select,
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
            icon: Icon(
              Icons.search,
              size: 16,
              color: colorScheme.onSurfaceVariant,
            ),
            onPressed: () => _openManualSearchDialog(context, i18n),
          ),
      ],
    );
  }

  Widget _buildFilterRow(
    Translations i18n,
    ActiveRouteState route,
    ColorScheme colorScheme,
  ) {
    const collapsedLimit = 8;
    final hasOverflowGames = route.availableVersions.length > collapsedLimit;
    final visibleGames = _showAllGames || !hasOverflowGames
        ? route.availableVersions
        : route.availableVersions.take(collapsedLimit).toList();
    final hiddenCount = route.availableVersions.length - visibleGames.length;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final game in visibleGames)
          FilterChip(
            label: Text(
              RegionGameHelper.getTranslatedGameName(game, i18n: i18n),
              style: const TextStyle(fontSize: 11),
            ),
            selected: route.selectedVersions.contains(game),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            onSelected: widget.onToggleGameVersion == null
                ? null
                : (_) => widget.onToggleGameVersion!(game),
          ),
        if (hasOverflowGames)
          ActionChip(
            key: const Key('route_card_toggle_all_games'),
            label: Text(
              _showAllGames
                  ? i18n.scanner_route_less_games
                  : i18n.scanner_route_more_games
                      .replaceAll('{count}', '$hiddenCount'),
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            onPressed: () => setState(() => _showAllGames = !_showAllGames),
          ),
        FilterChip(
          label: Text(
            i18n.scanner_route_only_missing,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          ),
          selected: _onlyMissing,
          selectedColor: Colors.amber.withValues(alpha: 0.25),
          checkmarkColor: Colors.amber,
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          onSelected: (val) => setState(() => _onlyMissing = val),
        ),
      ],
    );
  }

  Widget _buildEncounterList(
    Translations i18n,
    String langCode,
    ActiveRouteState route,
    ThemeData theme,
  ) {
    final colorScheme = theme.colorScheme;
    final visible = _onlyMissing
        ? route.encounters.where((e) => !e.isCaughtInDex).toList()
        : route.encounters;

    if (route.encounters.isEmpty) {
      return Text(
        i18n.scanner_route_no_encounters,
        style: theme.textTheme.bodySmall?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      );
    }

    if (visible.isEmpty) {
      return Row(
        children: [
          const Icon(Icons.check_circle, size: 16, color: Colors.green),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              i18n.scanner_route_all_caught,
              style: theme.textTheme.bodySmall?.copyWith(
                color: Colors.green,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final tileWidth = constraints.maxWidth >= 520
            ? (constraints.maxWidth - 16) / 3
            : constraints.maxWidth >= 340
                ? (constraints.maxWidth - 8) / 2
                : constraints.maxWidth;

        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final enc in visible)
              SizedBox(
                width: tileWidth,
                child: _buildEncounterTile(enc, i18n, langCode, theme),
              ),
          ],
        );
      },
    );
  }

  Widget _buildEncounterTile(
    RouteEncounterPokemon enc,
    Translations i18n,
    String langCode,
    ThemeData theme,
  ) {
    final colorScheme = theme.colorScheme;
    final displayName = enc.pokemon?.getName(langCode) ?? '#${enc.pokemonId}';
    final methodLabel = enc.methods
        .map((m) => _formatMethod(m, i18n))
        .where((m) => m.isNotEmpty)
        .take(2)
        .join(' · ');

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: widget.onPokemonTap == null
          ? null
          : () => widget.onPokemonTap!(enc.pokemonId),
      child: Opacity(
        opacity: enc.isCaughtInDex ? 0.65 : 1.0,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: enc.isCaughtInDex
                  ? Colors.green.withValues(alpha: 0.4)
                  : colorScheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Row(
            children: [
              UniversalPokeImage(
                imageUrl: ScannerFormSpriteHelper.resolveImageUrlForForm(
                  pokemonId: enc.pokemonId,
                ),
                width: 32,
                height: 32,
                errorIconSize: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (methodLabel.isNotEmpty)
                      Text(
                        methodLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (enc.isCaughtInDex)
                const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.check_circle,
                    size: 18,
                    color: Colors.green,
                  ),
                )
              else
                IconButton(
                  tooltip: i18n.scanner_route_mark_caught_tooltip,
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 28),
                  padding: EdgeInsets.zero,
                  icon: const Icon(
                    Icons.add_circle_outline,
                    size: 18,
                    color: Colors.redAccent,
                  ),
                  onPressed: widget.onMarkCaught == null
                      ? null
                      : () => widget.onMarkCaught!(enc.pokemonId),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ManualRouteSearchDialog extends StatefulWidget {
  final Translations i18n;
  final List<RouteMatchResult> Function(String query) onSearchLocations;

  const _ManualRouteSearchDialog({
    required this.i18n,
    required this.onSearchLocations,
  });

  @override
  State<_ManualRouteSearchDialog> createState() =>
      _ManualRouteSearchDialogState();
}

class _ManualRouteSearchDialogState extends State<_ManualRouteSearchDialog> {
  final TextEditingController _controller = TextEditingController();
  late List<RouteMatchResult> _results;

  @override
  void initState() {
    super.initState();
    _results = widget.onSearchLocations('');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.place_outlined, color: Colors.amber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              i18n.scanner_route_manual_select,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(
                hintText: i18n.scanner_route_search_hint,
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                border: const OutlineInputBorder(),
              ),
              onChanged: (value) {
                setState(() {
                  _results = widget.onSearchLocations(value);
                });
              },
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 240,
              child: _results.isEmpty
                  ? Center(
                      child: Text(
                        i18n.scanner_route_no_results,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    )
                  : ListView.builder(
                      itemCount: _results.length,
                      itemBuilder: (_, idx) {
                        final item = _results[idx];
                        return ListTile(
                          dense: true,
                          leading: const Icon(
                            Icons.location_on_outlined,
                            size: 18,
                            color: Colors.amber,
                          ),
                          title: Text(
                            item.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: item.displayName != item.canonicalLocation
                              ? Text(
                                  item.canonicalLocation,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11),
                                )
                              : null,
                          onTap: () => Navigator.of(context).pop(item),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(i18n.cancel),
        ),
      ],
    );
  }
}
