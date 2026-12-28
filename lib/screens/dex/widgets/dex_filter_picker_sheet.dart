import 'package:material_ui/material_ui.dart';
import '../../../i18n/strings.g.dart';
import '../../../models/dex_filter_state.dart';
import '../../../utils/dex_progress_helper.dart';

/// Localized label for a canonical Pokémon type key (e.g. `'fire'`).
String dexLocalizedTypeLabel(String typeKey) {
  return switch (typeKey) {
    'normal' => t.type_normal,
    'fire' => t.type_fire,
    'water' => t.type_water,
    'electric' => t.type_electric,
    'grass' => t.type_grass,
    'ice' => t.type_ice,
    'fighting' => t.type_fighting,
    'poison' => t.type_poison,
    'ground' => t.type_ground,
    'flying' => t.type_flying,
    'psychic' => t.type_psychic,
    'bug' => t.type_bug,
    'rock' => t.type_rock,
    'ghost' => t.type_ghost,
    'dragon' => t.type_dragon,
    'dark' => t.type_dark,
    'steel' => t.type_steel,
    'fairy' => t.type_fairy,
    _ => typeKey,
  };
}

/// Localized label for a [DexFormFilterCategory].
String dexLocalizedFormCategoryLabel(DexFormFilterCategory category) {
  return switch (category) {
    DexFormFilterCategory.regional => t.dex_filter_form_regional,
    DexFormFilterCategory.mega => t.dex_filter_form_mega,
    DexFormFilterCategory.gmax => t.dex_filter_form_gmax,
    DexFormFilterCategory.gender => t.dex_filter_form_gender,
    DexFormFilterCategory.alternate => t.dex_filter_form_alternate,
    DexFormFilterCategory.special => t.dex_filter_form_special,
  };
}

/// Opens a multi-select picker (Bottom Sheet on mobile, Dialog on desktop)
/// for filtering by Pokémon types.
Future<void> showTypeFilterPicker({
  required BuildContext context,
  required Set<String> selectedTypes,
  required bool isDesktop,
  required ValueChanged<Set<String>> onChanged,
}) {
  return _showMultiSelectPicker<String>(
    context: context,
    title: t.dex_filter_type,
    options: DexFilterState.allPokemonTypes,
    initialSelected: selectedTypes,
    labelBuilder: dexLocalizedTypeLabel,
    colorBuilder: (type) => DexProgressHelper.typeColors[type],
    isDesktop: isDesktop,
    onChanged: onChanged,
  );
}

/// Opens a multi-select picker for filtering by generations (1..9).
Future<void> showGenFilterPicker({
  required BuildContext context,
  required Set<int> selectedGens,
  required bool isDesktop,
  required ValueChanged<Set<int>> onChanged,
}) {
  return _showMultiSelectPicker<int>(
    context: context,
    title: t.dex_filter_gen,
    options: DexFilterState.allGenerations,
    initialSelected: selectedGens,
    labelBuilder: (gen) => '${t.dex_filter_gen} $gen',
    colorBuilder: (gen) => DexProgressHelper.generations[gen]?.color,
    isDesktop: isDesktop,
    onChanged: onChanged,
  );
}

/// Opens a multi-select picker for filtering by form categories.
Future<void> showFormFilterPicker({
  required BuildContext context,
  required Set<DexFormFilterCategory> selectedForms,
  required bool isDesktop,
  required ValueChanged<Set<DexFormFilterCategory>> onChanged,
}) {
  return _showMultiSelectPicker<DexFormFilterCategory>(
    context: context,
    title: t.dex_filter_forms,
    options: DexFormFilterCategory.values,
    initialSelected: selectedForms,
    labelBuilder: dexLocalizedFormCategoryLabel,
    isDesktop: isDesktop,
    onChanged: onChanged,
  );
}

/// Opens a 3-state selector for Shiny-Lock filtering (All / Locked only / Unlocked only).
Future<void> showShinyLockFilterPicker({
  required BuildContext context,
  required DexShinyLockFilter currentFilter,
  required bool isDesktop,
  required ValueChanged<DexShinyLockFilter> onChanged,
}) {
  Widget buildBody(BuildContext pickerContext) {
    final options = [
      (
        value: DexShinyLockFilter.all,
        label: t.dex_filter_shiny_lock_all,
        icon: Icons.filter_alt_off_outlined,
      ),
      (
        value: DexShinyLockFilter.lockedOnly,
        label: t.dex_filter_shiny_lock_only,
        icon: Icons.lock_outline,
      ),
      (
        value: DexShinyLockFilter.unlockedOnly,
        label: t.dex_filter_shiny_lock_unlocked,
        icon: Icons.lock_open_outlined,
      ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: options.map((opt) {
        final selected = opt.value == currentFilter;
        return ListTile(
          dense: true,
          leading: Icon(
            opt.icon,
            color: selected ? Theme.of(pickerContext).colorScheme.primary : null,
          ),
          title: Text(
            opt.label,
            style: TextStyle(
              fontWeight: selected ? FontWeight.w700 : FontWeight.normal,
            ),
          ),
          trailing: selected
              ? Icon(
                  Icons.check,
                  color: Theme.of(pickerContext).colorScheme.primary,
                )
              : null,
          onTap: () {
            Navigator.of(pickerContext).pop();
            onChanged(opt.value);
          },
        );
      }).toList(),
    );
  }

  if (isDesktop) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t.dex_filter_shiny_lock),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: SingleChildScrollView(
            child: buildBody(dialogContext),
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7,
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  t.dex_filter_shiny_lock,
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  child: buildBody(sheetContext),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<void> _showMultiSelectPicker<T>({
  required BuildContext context,
  required String title,
  required List<T> options,
  required Set<T> initialSelected,
  required String Function(T option) labelBuilder,
  Color? Function(T option)? colorBuilder,
  required bool isDesktop,
  required ValueChanged<Set<T>> onChanged,
}) {
  final draft = Set<T>.from(initialSelected);

  Widget buildContent(BuildContext pickerContext) {
    return StatefulBuilder(
      builder: (stateContext, setModalState) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: options.map((option) {
                    final isSelected = draft.contains(option);
                    final Color? chipColor = colorBuilder?.call(option);
                    if (chipColor == null) {
                      return FilterChip(
                        label: Text(labelBuilder(option)),
                        selected: isSelected,
                        onSelected: (selected) {
                          setModalState(() {
                            if (selected) {
                              draft.add(option);
                            } else {
                              draft.remove(option);
                            }
                          });
                        },
                      );
                    }
                    final theme = Theme.of(stateContext);
                    final isDark = theme.brightness == Brightness.dark;
                    final onSelectedColor =
                        ThemeData.estimateBrightnessForColor(chipColor) ==
                                Brightness.dark
                            ? Colors.white
                            : Colors.black87;
                    return FilterChip(
                      label: Text(labelBuilder(option)),
                      selected: isSelected,
                      backgroundColor:
                          chipColor.withValues(alpha: isDark ? 0.24 : 0.18),
                      selectedColor: chipColor,
                      checkmarkColor: onSelectedColor,
                      side: BorderSide(
                        color: isSelected
                            ? chipColor
                            : chipColor.withValues(alpha: isDark ? 0.65 : 0.75),
                        width: isSelected ? 1.5 : 1.0,
                      ),
                      labelStyle: TextStyle(
                        color: isSelected
                            ? onSelectedColor
                            : theme.colorScheme.onSurface,
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.w500,
                      ),
                      onSelected: (selected) {
                        setModalState(() {
                          if (selected) {
                            draft.add(option);
                          } else {
                            draft.remove(option);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  TextButton(
                    onPressed: draft.isEmpty
                        ? null
                        : () => setModalState(() => draft.clear()),
                    child: Text(t.dex_filter_reset),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () {
                      Navigator.of(pickerContext).pop();
                      onChanged(Set<T>.unmodifiable(draft));
                    },
                    child: Text(t.dex_filter_done),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  if (isDesktop) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440, maxHeight: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(dialogContext)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: t.cancel,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(child: buildContent(dialogContext)),
            ],
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(sheetContext)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: t.cancel,
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(child: buildContent(sheetContext)),
          ],
        ),
      ),
    ),
  );
}
