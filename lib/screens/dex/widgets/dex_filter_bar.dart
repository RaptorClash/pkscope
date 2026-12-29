import 'package:material_ui/material_ui.dart';
import '../../../i18n/strings.g.dart';
import '../../../models/dex_filter_state.dart';
import 'dex_app_bar_actions.dart';
import 'dex_filter_picker_sheet.dart';

/// Unified search bar and visual filter chip strip for [DexScreen].
///
/// Mirrors the filled search field styling of `HomeScreen` while exposing
/// structured status, type, generation, form category, and shiny-lock chips.
/// On mobile (`< 760px`), chips start collapsed behind a `Filter` toggle button;
/// on desktop (`>= 760px`), chips are shown inline.
class DexFilterBar extends StatefulWidget {
  final Key? searchBarKey;
  final TextEditingController searchController;
  final FocusNode? searchFocusNode;
  final String searchQuery;
  final DexFilterState filterState;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final VoidCallback onSearchHelp;
  final ValueChanged<DexFilterState> onFilterStateChanged;
  final int? filteredCount;
  final int? totalCount;
  final bool isBatchSelectMode;
  final VoidCallback? onToggleBatchSelectMode;
  final VoidCallback? onQuickCheckFiltered;
  final VoidCallback? onQuickUncheckFiltered;
  final VoidCallback? onQuickSelectFiltered;

  const DexFilterBar({
    super.key,
    this.searchBarKey,
    required this.searchController,
    this.searchFocusNode,
    required this.searchQuery,
    required this.filterState,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onSearchHelp,
    required this.onFilterStateChanged,
    this.filteredCount,
    this.totalCount,
    this.isBatchSelectMode = false,
    this.onToggleBatchSelectMode,
    this.onQuickCheckFiltered,
    this.onQuickUncheckFiltered,
    this.onQuickSelectFiltered,
  });

  @override
  State<DexFilterBar> createState() => _DexFilterBarState();
}

class _DexFilterBarState extends State<DexFilterBar> {
  bool _isMobileFiltersExpanded = false;

  String _typeChipLabel() {
    if (widget.filterState.types.isEmpty) return t.dex_filter_type;
    final ordered = DexFilterState.allPokemonTypes
        .where((type) => widget.filterState.types.contains(type))
        .toList();
    final first = dexLocalizedTypeLabel(
      ordered.isNotEmpty ? ordered.first : widget.filterState.types.first,
    );
    final extra = widget.filterState.types.length - 1;
    if (extra <= 0) return '${t.dex_filter_type}: $first';
    return '${t.dex_filter_type}: $first (+$extra)';
  }

  String _genChipLabel() {
    if (widget.filterState.generations.isEmpty) return t.dex_filter_gen;
    final sorted = widget.filterState.generations.toList()..sort();
    if (sorted.length <= 2) {
      return '${t.dex_filter_gen} ${sorted.join(', ')}';
    }
    final extra = sorted.length - 2;
    return '${t.dex_filter_gen} ${sorted.take(2).join(', ')} (+$extra)';
  }

  String _formChipLabel() {
    if (widget.filterState.formCategories.isEmpty) return t.dex_filter_forms;
    if (widget.filterState.formCategories.length == 1) {
      final single = widget.filterState.formCategories.first;
      return '${t.dex_filter_forms}: ${dexLocalizedFormCategoryLabel(single)}';
    }
    return '${t.dex_filter_forms} (${widget.filterState.formCategories.length})';
  }

  String _shinyLockChipLabel() {
    return switch (widget.filterState.shinyLockFilter) {
      DexShinyLockFilter.all => t.dex_filter_shiny_lock,
      DexShinyLockFilter.lockedOnly => t.dex_filter_shiny_lock_only,
      DexShinyLockFilter.unlockedOnly => t.dex_filter_shiny_lock_unlocked,
    };
  }

  void _resetAll() {
    widget.onClearSearch();
    widget.onFilterStateChanged(DexFilterState.empty);
  }

  Widget? _buildFilteredQuickActionsMenu(BuildContext context) {
    final count = widget.filteredCount ?? 0;
    if (count <= 0) return null;
    if (widget.onQuickCheckFiltered == null &&
        widget.onQuickUncheckFiltered == null &&
        widget.onQuickSelectFiltered == null) {
      return null;
    }

    return PopupMenuButton<String>(
      key: const Key('dex_filtered_quick_actions_button'),
      tooltip: t.batch_filtered_actions_label(count: count),
      onSelected: (value) {
        switch (value) {
          case 'check_all':
            widget.onQuickCheckFiltered?.call();
          case 'uncheck_all':
            widget.onQuickUncheckFiltered?.call();
          case 'select_all':
            widget.onQuickSelectFiltered?.call();
        }
      },
      itemBuilder: (_) => [
        if (widget.onQuickCheckFiltered != null)
          PopupMenuItem<String>(
            value: 'check_all',
            child: Row(
              children: [
                const Icon(Icons.check_circle_outline, size: 18),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(t.batch_filtered_check_all(count: count)),
                ),
              ],
            ),
          ),
        if (widget.onQuickUncheckFiltered != null)
          PopupMenuItem<String>(
            value: 'uncheck_all',
            child: Row(
              children: [
                const Icon(Icons.remove_circle_outline, size: 18),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(t.batch_filtered_uncheck_all(count: count)),
                ),
              ],
            ),
          ),
        if (widget.onQuickSelectFiltered != null)
          PopupMenuItem<String>(
            value: 'select_all',
            child: Row(
              children: [
                const Icon(Icons.checklist, size: 18),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(t.batch_filtered_select_all(count: count)),
                ),
              ],
            ),
          ),
      ],
      child: IgnorePointer(
        child: ActionChip(
          label: Text(t.batch_filtered_actions_label(count: count)),
          avatar: const Icon(Icons.bolt, size: 16),
          visualDensity: VisualDensity.compact,
          onPressed: () {},
        ),
      ),
    );
  }

  Widget _buildSearchField(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return TextField(
      key: widget.searchBarKey,
      focusNode: widget.searchFocusNode,
      controller: widget.searchController,
      decoration: InputDecoration(
        hintText: t.search_hint,
        prefixIcon: const Icon(Icons.search),
        filled: true,
        isDense: true,
        fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.searchQuery.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.clear, size: 20),
                tooltip: t.dex_filter_reset,
                onPressed: widget.onClearSearch,
              ),
            IconButton(
              icon: const Icon(Icons.help_outline, size: 20),
              tooltip: t.search_help_title,
              onPressed: widget.onSearchHelp,
            ),
          ],
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
      ),
      onChanged: widget.onSearchChanged,
    );
  }

  List<Widget> _buildChips(
    BuildContext context, {
    required bool isDesktop,
    required bool isSearchOrFilterActive,
  }) {
    final state = widget.filterState;

    return [
      FilterChip(
        label: Text(t.filter_missing),
        selected: state.caughtFilter == DexCaughtFilter.missing,
        visualDensity: VisualDensity.compact,
        onSelected: (selected) {
          widget.onFilterStateChanged(
            state.copyWith(
              caughtFilter:
                  selected ? DexCaughtFilter.missing : DexCaughtFilter.all,
            ),
          );
        },
      ),
      FilterChip(
        label: Text(t.filter_caught),
        selected: state.caughtFilter == DexCaughtFilter.caught,
        visualDensity: VisualDensity.compact,
        onSelected: (selected) {
          widget.onFilterStateChanged(
            state.copyWith(
              caughtFilter:
                  selected ? DexCaughtFilter.caught : DexCaughtFilter.all,
            ),
          );
        },
      ),
      FilterChip(
        label: Text(t.dex_filter_shiny),
        avatar: const Icon(Icons.auto_awesome, size: 16),
        selected: state.shinyOnly,
        visualDensity: VisualDensity.compact,
        onSelected: (selected) {
          widget.onFilterStateChanged(state.copyWith(shinyOnly: selected));
        },
      ),
      FilterChip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_typeChipLabel()),
            const Icon(Icons.arrow_drop_down, size: 16),
          ],
        ),
        selected: state.types.isNotEmpty,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        onSelected: (_) {
          showTypeFilterPicker(
            context: context,
            selectedTypes: state.types,
            isDesktop: isDesktop,
            onChanged: (next) =>
                widget.onFilterStateChanged(state.copyWith(types: next)),
          );
        },
      ),
      FilterChip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_genChipLabel()),
            const Icon(Icons.arrow_drop_down, size: 16),
          ],
        ),
        selected: state.generations.isNotEmpty,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        onSelected: (_) {
          showGenFilterPicker(
            context: context,
            selectedGens: state.generations,
            isDesktop: isDesktop,
            onChanged: (next) =>
                widget.onFilterStateChanged(state.copyWith(generations: next)),
          );
        },
      ),
      FilterChip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_formChipLabel()),
            const Icon(Icons.arrow_drop_down, size: 16),
          ],
        ),
        selected: state.formCategories.isNotEmpty,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        onSelected: (_) {
          showFormFilterPicker(
            context: context,
            selectedForms: state.formCategories,
            isDesktop: isDesktop,
            onChanged: (next) => widget.onFilterStateChanged(
              state.copyWith(formCategories: next),
            ),
          );
        },
      ),
      FilterChip(
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_shinyLockChipLabel()),
            const Icon(Icons.arrow_drop_down, size: 16),
          ],
        ),
        selected: state.shinyLockFilter != DexShinyLockFilter.all,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        onSelected: (_) {
          showShinyLockFilterPicker(
            context: context,
            currentFilter: state.shinyLockFilter,
            isDesktop: isDesktop,
            onChanged: (next) => widget.onFilterStateChanged(
              state.copyWith(shinyLockFilter: next),
            ),
          );
        },
      ),
      if (isSearchOrFilterActive)
        ActionChip(
          label: Text(t.dex_filter_reset),
          avatar: const Icon(Icons.restart_alt, size: 16),
          visualDensity: VisualDensity.compact,
          onPressed: _resetAll,
        ),
      if (isSearchOrFilterActive && _buildFilteredQuickActionsMenu(context) != null)
        _buildFilteredQuickActionsMenu(context)!,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop =
        MediaQuery.sizeOf(context).width >= DexAppBarActions.desktopBreakpoint;
    final isSearchOrFilterActive = widget.searchQuery.trim().isNotEmpty ||
        widget.filterState.hasActiveFilters;
    final activeCount = widget.filterState.activeFilterCount;
    final showCount = isSearchOrFilterActive &&
        widget.filteredCount != null &&
        widget.totalCount != null;
    final theme = Theme.of(context);

    if (isDesktop) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: _buildSearchField(context)),
                if (widget.onToggleBatchSelectMode != null) ...[
                  const SizedBox(width: 6),
                  IconButton.filledTonal(
                    key: const Key('dex_batch_mode_toggle_button'),
                    tooltip: t.batch_select_mode,
                    isSelected: widget.isBatchSelectMode,
                    icon: Icon(
                      widget.isBatchSelectMode
                          ? Icons.check_box
                          : Icons.check_box_outlined,
                    ),
                    onPressed: widget.onToggleBatchSelectMode,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _buildChips(
                      context,
                      isDesktop: true,
                      isSearchOrFilterActive: isSearchOrFilterActive,
                    ),
                  ),
                ),
                if (showCount) ...[
                  const SizedBox(width: 12),
                  Text(
                    t.dex_filter_results_count(
                      shown: widget.filteredCount!,
                      total: widget.totalCount!,
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: _buildSearchField(context)),
              if (widget.onToggleBatchSelectMode != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  key: const Key('dex_batch_mode_toggle_button'),
                  tooltip: t.batch_select_mode,
                  visualDensity: VisualDensity.compact,
                  isSelected: widget.isBatchSelectMode,
                  icon: Icon(
                    widget.isBatchSelectMode
                        ? Icons.check_box
                        : Icons.check_box_outlined,
                    size: 20,
                  ),
                  onPressed: widget.onToggleBatchSelectMode,
                ),
              ],
              const SizedBox(width: 4),
              FilterChip(
                key: const Key('dex_filter_toggle_button'),
                label: Text(t.dex_filter_button),
                avatar: activeCount > 0
                    ? Badge(
                        label: Text('$activeCount'),
                        child: const Icon(Icons.tune, size: 17),
                      )
                    : const Icon(Icons.tune, size: 17),
                selected: _isMobileFiltersExpanded || activeCount > 0,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                onSelected: (_) {
                  setState(() {
                    _isMobileFiltersExpanded = !_isMobileFiltersExpanded;
                  });
                },
              ),
            ],
          ),
          if (showCount)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    t.dex_filter_results_count(
                      shown: widget.filteredCount!,
                      total: widget.totalCount!,
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (_buildFilteredQuickActionsMenu(context) != null)
                    _buildFilteredQuickActionsMenu(context)!,
                ],
              ),
            ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            child: _isMobileFiltersExpanded
                ? Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _buildChips(
                          context,
                          isDesktop: false,
                          isSearchOrFilterActive: isSearchOrFilterActive,
                        )
                            .map(
                              (chip) => Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: chip,
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
