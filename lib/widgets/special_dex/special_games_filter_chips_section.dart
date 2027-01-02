import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/models.dart'
    show SpecialGameDefinition, SpecialGameHelper;
import '../../i18n/strings.g.dart';

/// Reusable multi-select game/generation filter widget for `trades_dex` and `gifts_dex`.
///
/// An empty [selectedGames] list means "All games".
class SpecialGamesFilterChipsSection extends StatelessWidget {
  final List<String> selectedGames;
  final ValueChanged<List<String>> onGamesChanged;
  final Set<String>? availableGameKeys;

  const SpecialGamesFilterChipsSection({
    super.key,
    required this.selectedGames,
    required this.onGamesChanged,
    this.availableGameKeys,
  });

  void _toggleGame(String key) {
    final next = List<String>.from(selectedGames);
    if (next.contains(key)) {
      next.remove(key);
    } else {
      next.add(key);
    }
    onGamesChanged(next);
  }

  void _toggleGeneration(List<SpecialGameDefinition> games) {
    final keys = games.map((g) => g.key).toList();
    final allSelected = keys.every(selectedGames.contains);
    final next = List<String>.from(selectedGames);
    if (allSelected) {
      next.removeWhere(keys.contains);
    } else {
      for (final k in keys) {
        if (!next.contains(k)) next.add(k);
      }
    }
    onGamesChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final lang = LocaleSettings.currentLocale.languageTag;
    final allowed = (availableGameKeys != null && availableGameKeys!.isNotEmpty)
        ? availableGameKeys!
        : null;

    final grouped = <int, List<SpecialGameDefinition>>{};
    for (final game in SpecialGameHelper.allGames) {
      if (allowed != null && !allowed.contains(game.key)) continue;
      grouped.putIfAbsent(game.generation, () => []).add(game);
    }
    final sortedGens = grouped.keys.toList()..sort();

    final countLabel = selectedGames.isEmpty
        ? t.special_dex_filter_all
        : '${selectedGames.length}';

    return SizedBox(
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                '${t.special_dex_filter_games} ($countLabel)',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              if (selectedGames.isNotEmpty)
                TextButton(
                  key: const Key('special_games_reset_btn'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => onGamesChanged(const []),
                  child: Text(t.special_dex_filter_reset),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (final gen in sortedGens) ...[
            Builder(
              builder: (context) {
                final games = grouped[gen]!;
                final allGenSelected =
                    games.every((g) => selectedGames.contains(g.key));
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            t.special_dex_gen_label.replaceAll('{gen}', '$gen'),
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).hintColor,
                                ),
                          ),
                          if (games.length > 1)
                            InkWell(
                              key: Key('special_gen_toggle_$gen'),
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _toggleGeneration(games),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                child: Text(
                                  allGenSelected
                                      ? t.special_dex_gen_deselect_all
                                      : t.special_dex_gen_select_all,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(
                                        color: allGenSelected
                                            ? Theme.of(context).colorScheme.error
                                            : Theme.of(context)
                                                .colorScheme
                                                .primary,
                                      ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: games
                            .map(
                              (game) => FilterChip(
                                key: Key('special_game_chip_${game.key}'),
                                label: Text(game.label(lang)),
                                selected: selectedGames.contains(game.key),
                                onSelected: (_) => _toggleGame(game.key),
                                visualDensity: VisualDensity.compact,
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
          ],
        ),
      ),
    );
  }
}
