import 'package:material_ui/material_ui.dart';
import '../../../i18n/strings.g.dart';

/// Responsive sticky bottom bar shown when Batch Multi-Select Mode is active
/// in `DexListView` or `DexBoxView`.
///
/// Adapts safely down to `320×480` viewports via horizontal scrolling so action
/// buttons never cause `RenderFlex` overflows.
class DexBatchActionBar extends StatelessWidget {
  final int selectedCount;
  final bool showShinyAction;
  final bool showAlphaAction;
  final VoidCallback onSelectAllVisible;
  final VoidCallback onClearSelection;
  final VoidCallback onExpandEvoLine;
  final VoidCallback onMarkCaught;
  final VoidCallback onUnmarkCaught;
  final VoidCallback? onMarkShiny;
  final VoidCallback? onMarkAlpha;

  const DexBatchActionBar({
    super.key,
    required this.selectedCount,
    this.showShinyAction = false,
    this.showAlphaAction = false,
    required this.onSelectAllVisible,
    required this.onClearSelection,
    required this.onExpandEvoLine,
    required this.onMarkCaught,
    required this.onUnmarkCaught,
    this.onMarkShiny,
    this.onMarkAlpha,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasSelection = selectedCount > 0;

    return Material(
      elevation: 8,
      color: cs.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: cs.outlineVariant)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    t.batch_selected_count(count: selectedCount),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    onPressed: onSelectAllVisible,
                    child: Text(t.batch_select_all_visible),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    onPressed: hasSelection ? onClearSelection : null,
                    child: Text(t.batch_clear_selection),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    FilledButton.icon(
                      key: const Key('batch_mark_caught_button'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: hasSelection ? onMarkCaught : null,
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: Text(t.batch_mark_caught),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton.icon(
                      key: const Key('batch_unmark_caught_button'),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: hasSelection ? cs.error : null,
                      ),
                      onPressed: hasSelection ? onUnmarkCaught : null,
                      icon: const Icon(Icons.remove_circle_outline, size: 18),
                      label: Text(t.batch_unmark_caught),
                    ),
                    const SizedBox(width: 6),
                    FilledButton.tonalIcon(
                      key: const Key('batch_expand_evo_button'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: hasSelection ? onExpandEvoLine : null,
                      icon: const Icon(Icons.account_tree_outlined, size: 18),
                      label: Text(t.batch_expand_evo_line),
                    ),
                    if (showShinyAction && onMarkShiny != null) ...[
                      const SizedBox(width: 6),
                      OutlinedButton.icon(
                        key: const Key('batch_mark_shiny_button'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: hasSelection ? onMarkShiny : null,
                        icon: const Icon(Icons.auto_awesome, size: 18),
                        label: Text(t.batch_mark_shiny),
                      ),
                    ],
                    if (showAlphaAction && onMarkAlpha != null) ...[
                      const SizedBox(width: 6),
                      OutlinedButton.icon(
                        key: const Key('batch_mark_alpha_button'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: hasSelection ? onMarkAlpha : null,
                        icon: const Icon(Icons.workspace_premium, size: 18),
                        label: Text(t.batch_mark_alpha),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
