import 'package:material_ui/material_ui.dart';
import '../../../i18n/strings.g.dart';
import '../../../models/dex_view_models.dart';
import '../../../models/user_dex.dart';
import '../../../providers/dex_provider.dart';
import '../../../utils/dex_logic_helper.dart';
import '../../../utils/evolution_line_resolver.dart';

/// Compact tonal button shown on [PokemonInfoPage] that checks or unchecks the
/// smart-matched evolution line for the current Pokémon atomically with Undo.
class EvolutionLineBatchButton extends StatelessWidget {
  final DexDisplayEntry entry;
  final List<DexDisplayEntry> allEntries;
  final UserDex liveDex;
  final DexProvider provider;

  const EvolutionLineBatchButton({
    super.key,
    required this.entry,
    required this.allEntries,
    required this.liveDex,
    required this.provider,
  });

  @override
  Widget build(BuildContext context) {
    if (allEntries.isEmpty) return const SizedBox.shrink();
    final evoLine = EvolutionLineResolver.resolveEvolutionLine(
      entry,
      allEntries,
    );
    if (evoLine.length <= 1) return const SizedBox.shrink();
    final allEvoCaught = evoLine.every(
      (e) => DexLogicHelper.isPokemonCaught(liveDex, e.uniqueId),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12.0),
      child: FilledButton.tonalIcon(
        key: const Key('evo_line_batch_toggle_btn'),
        icon: Icon(
          allEvoCaught
              ? Icons.remove_circle_outline
              : Icons.account_tree_outlined,
          size: 18,
        ),
        label: Text(
          allEvoCaught
              ? t.evo_line_uncheck_all(count: evoLine.length)
              : t.evo_line_check_all(count: evoLine.length),
        ),
        onPressed: () async {
          final ids = evoLine.map((e) => e.uniqueId).toList();
          final result = await provider.batchUpdatePokemonStatus(
            liveDex.id,
            ids,
            isCaught: !allEvoCaught,
          );
          if (!context.mounted) return;
          final messenger = ScaffoldMessenger.maybeOf(context);
          if (messenger == null) return;
          final lockedSuffix = result.skippedShinyLockedCount > 0
              ? t.batch_skipped_shiny_locked(
                  count: result.skippedShinyLockedCount,
                )
              : '';
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  '${t.batch_updated_snackbar(count: result.changedCount)}$lockedSuffix',
                ),
                action: result.changedCount > 0
                    ? SnackBarAction(
                        label: t.batch_undo,
                        onPressed: () => provider.restoreBatchSnapshot(
                          liveDex.id,
                          result.snapshot,
                        ),
                      )
                    : null,
              ),
            );
        },
      ),
    );
  }
}
