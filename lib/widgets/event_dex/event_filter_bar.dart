import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/models.dart' show EventDistribution;
import '../../i18n/strings.g.dart';

/// Compact, responsive live filter bar for the Event Dex.
class EventFilterBar extends StatelessWidget {
  final String searchQuery;
  final List<String> selectedRegions;
  final List<String> selectedCategories;
  final List<String> selectedTypes;
  final List<String> selectedLifecycles;
  final ValueChanged<String> onSearchChanged;
  final void Function({
    List<String>? regions,
    List<String>? categories,
    List<String>? types,
    List<String>? lifecycles,
  }) onFiltersChanged;
  final Future<void> Function() onRefreshFeed;
  final bool isRefreshingFeed;

  const EventFilterBar({
    super.key,
    required this.searchQuery,
    required this.selectedRegions,
    required this.selectedCategories,
    required this.selectedTypes,
    required this.selectedLifecycles,
    required this.onSearchChanged,
    required this.onFiltersChanged,
    required this.onRefreshFeed,
    this.isRefreshingFeed = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('event_filter_search'),
                  onChanged: onSearchChanged,
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search, size: 18),
                    hintText: t.search,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                key: const Key('event_feed_refresh_btn'),
                tooltip: t.event_feed_refresh,
                onPressed: isRefreshingFeed ? null : onRefreshFeed,
                icon: isRefreshingFeed
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync),
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          child: Row(
            children: [
              _buildGroupButton(
                context,
                label: '${t.event_dex_filter_lifecycle}${selectedLifecycles.isEmpty ? '' : ' (${selectedLifecycles.length})'}',
                options: EventDistribution.allLifecycleStatuses,
                selected: selectedLifecycles,
                onApply: (next) => onFiltersChanged(lifecycles: next),
              ),
              const SizedBox(width: 6),
              _buildGroupButton(
                context,
                label: '${t.event_dex_filter_regions}${selectedRegions.isEmpty ? '' : ' (${selectedRegions.length})'}',
                options: EventDistribution.allRegions,
                selected: selectedRegions,
                onApply: (next) => onFiltersChanged(regions: next),
              ),
              const SizedBox(width: 6),
              _buildGroupButton(
                context,
                label: '${t.event_dex_filter_categories}${selectedCategories.isEmpty ? '' : ' (${selectedCategories.length})'}',
                options: EventDistribution.allCategories,
                selected: selectedCategories,
                onApply: (next) => onFiltersChanged(categories: next),
              ),
              const SizedBox(width: 6),
              _buildGroupButton(
                context,
                label: '${t.event_dex_filter_types}${selectedTypes.isEmpty ? '' : ' (${selectedTypes.length})'}',
                options: EventDistribution.allDistributionTypes,
                selected: selectedTypes,
                onApply: (next) => onFiltersChanged(types: next),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGroupButton(
    BuildContext context, {
    required String label,
    required List<String> options,
    required List<String> selected,
    required ValueChanged<List<String>> onApply,
  }) {
    final active = selected.isNotEmpty;
    return FilterChip(
      label: Text(label, overflow: TextOverflow.ellipsis),
      selected: active,
      onSelected: (_) => _openMultiSelectDialog(
        context,
        title: label,
        options: options,
        initial: selected,
        onApply: onApply,
      ),
    );
  }

  Future<void> _openMultiSelectDialog(
    BuildContext context, {
    required String title,
    required List<String> options,
    required List<String> initial,
    required ValueChanged<List<String>> onApply,
  }) async {
    final draft = Set<String>.from(initial);
    final result = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CheckboxListTile(
                  dense: true,
                  title: Text(t.event_dex_filter_all),
                  value: draft.isEmpty,
                  onChanged: (_) => setDialogState(() => draft.clear()),
                ),
                ...options.map(
                  (opt) => CheckboxListTile(
                    dense: true,
                    title: Text(opt),
                    value: draft.contains(opt),
                    onChanged: (checked) => setDialogState(() {
                      if (checked == true) {
                        draft.add(opt);
                      } else {
                        draft.remove(opt);
                      }
                    }),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t.cancel),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, draft.toList()),
              child: Text(t.save),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      onApply(result);
    }
  }
}
