import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/models.dart' show EventDistribution;
import '../../i18n/strings.g.dart';
import 'event_label_helper.dart';

/// Reusable multi-select Event Dex filter section for CreateDexBottomSheet and EditDexDialog.
class EventFilterChipsSection extends StatelessWidget {
  final List<String> selectedRegions;
  final List<String> selectedCategories;
  final List<String> selectedTypes;
  final ValueChanged<List<String>> onRegionsChanged;
  final ValueChanged<List<String>> onCategoriesChanged;
  final ValueChanged<List<String>> onTypesChanged;
  final String? viewMode;
  final ValueChanged<String>? onViewModeChanged;

  const EventFilterChipsSection({
    super.key,
    required this.selectedRegions,
    required this.selectedCategories,
    required this.selectedTypes,
    required this.onRegionsChanged,
    required this.onCategoriesChanged,
    required this.onTypesChanged,
    this.viewMode,
    this.onViewModeChanged,
  });

  void _toggle(List<String> list, String value, ValueChanged<List<String>> onChanged) {
    final next = List<String>.from(list);
    if (next.contains(value)) {
      next.remove(value);
    } else {
      next.add(value);
    }
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (viewMode != null && onViewModeChanged != null) ...[
            Wrap(
              spacing: 6,
              children: [
                ChoiceChip(
                  label: Text(t.event_dex_view_by_event),
                  selected: viewMode != 'by_pokemon',
                  onSelected: (_) => onViewModeChanged!('by_event'),
                ),
                ChoiceChip(
                  label: Text(t.event_dex_view_by_pokemon),
                  selected: viewMode == 'by_pokemon',
                  onSelected: (_) => onViewModeChanged!('by_pokemon'),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Text(
            '${t.event_dex_filter_regions} (${selectedRegions.isEmpty ? t.event_dex_filter_all : selectedRegions.length})',
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: EventDistribution.allRegions
                .map(
                  (r) => FilterChip(
                    label: Text(EventLabelHelper.regionLabel(r)),
                    selected: selectedRegions.contains(r),
                    onSelected: (_) => _toggle(selectedRegions, r, onRegionsChanged),
                    visualDensity: VisualDensity.compact,
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
          Text(
            '${t.event_dex_filter_categories} (${selectedCategories.isEmpty ? t.event_dex_filter_all : selectedCategories.length})',
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: EventDistribution.allCategories
                .map(
                  (c) => FilterChip(
                    label: Text(EventLabelHelper.categoryLabel(c)),
                    selected: selectedCategories.contains(c),
                    onSelected: (_) => _toggle(selectedCategories, c, onCategoriesChanged),
                    visualDensity: VisualDensity.compact,
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
          Text(
            '${t.event_dex_filter_types} (${selectedTypes.isEmpty ? t.event_dex_filter_all : selectedTypes.length})',
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: EventDistribution.allDistributionTypes
                .map(
                  (tp) => FilterChip(
                    label: Text(EventLabelHelper.typeLabel(tp)),
                    selected: selectedTypes.contains(tp),
                    onSelected: (_) => _toggle(selectedTypes, tp, onTypesChanged),
                    visualDensity: VisualDensity.compact,
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}
