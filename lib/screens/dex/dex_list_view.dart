import 'package:material_ui/material_ui.dart';
import '../../widgets/universal_poke_image.dart';
import 'package:provider/provider.dart';
import '../../models/user_dex.dart';
import '../../models/dex_view_models.dart';
import '../../utils/dex_logic_helper.dart';
import '../../utils/sprite_url_helper.dart';
import '../../providers/dex_provider.dart';
import '../../providers/settings_provider.dart';
import '../../i18n/strings.g.dart';
import '../../services/shiny_lock_service.dart';
import '../../utils/notification_helper.dart';
import '../../widgets/event_dex/event_detail_launcher.dart';
import '../pokemon_info/pokemon_info_screen.dart';
import 'package:flutter/services.dart';

class DexListView extends StatelessWidget {
  final List<DexDisplayEntry> displayList;
  final UserDex liveDex;
  final DexProvider provider;
  final DexStatusIndex? statusIndex;
  final GlobalKey? firstItemKey;
  final String? tutorialTargetId;
  final VoidCallback? onInfoScreenReturned;
  final bool isBatchSelectMode;
  final Set<String> selectedBatchIds;
  final void Function(String uniqueId, {required bool isRangeSelect})?
      onToggleBatchSelect;

  const DexListView({
    super.key,
    required this.displayList,
    required this.liveDex,
    required this.provider,
    this.statusIndex,
    this.firstItemKey,
    this.tutorialTargetId,
    this.onInfoScreenReturned,
    this.isBatchSelectMode = false,
    this.selectedBatchIds = const {},
    this.onToggleBatchSelect,
  });

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    final currentLanguage = settingsProvider.currentLanguage;
    String effectivePokeLang = currentLanguage;
    try {
      final pokeLang = settingsProvider.effectivePokemonLanguage;
      if (pokeLang.isNotEmpty) {
        effectivePokeLang = pokeLang;
      }
    } catch (_) {
      effectivePokeLang = currentLanguage;
    }

    if (displayList.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Text(
            t.dex_empty_hint,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    double screenWidth = MediaQuery.of(context).size.width;
    int listColumns = screenWidth > 1200
        ? 8
        : (screenWidth > 900 ? 6 : (screenWidth > 600 ? 5 : 3));

    return GridView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(8),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: listColumns,
        childAspectRatio: 0.80,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: displayList.length,
      itemBuilder: (context, index) {
        try {
          final entry = displayList[index];
          final isCaught = DexLogicHelper.isPokemonCaught(
            liveDex,
            entry.uniqueId,
            statusIndex: statusIndex,
          );
          final isShiny = DexLogicHelper.isPokemonShiny(
            liveDex,
            entry.uniqueId,
            statusIndex: statusIndex,
          );
          final isShinyLocked = ShinyLockService.isShinyLocked(entry, dexRegion: liveDex.region);
          final isBatchSelected =
              isBatchSelectMode && selectedBatchIds.contains(entry.uniqueId);
          void openInfoScreen() {
            if (EventDetailLauncher.tryOpenForEntry(
              context: context,
              entry: entry,
              liveDex: liveDex,
              provider: provider,
            )) {
              return;
            }
            Navigator.push(
              context,
              MaterialPageRoute(
                fullscreenDialog: true,
                builder: (context) => PokemonInfoScreen(
                  entries: displayList,
                  initialIndex: index,
                  dexId: liveDex.id,
                  isBoxView: false,
                ),
              ),
            ).then((_) {
              onInfoScreenReturned?.call();
            });
          }

          return Focus(
            canRequestFocus:
                false,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent) {
                if (event.logicalKey == LogicalKeyboardKey.keyI ||
                    (event.logicalKey == LogicalKeyboardKey.enter &&
                        HardwareKeyboard.instance.isControlPressed)) {
                  openInfoScreen();
                  return KeyEventResult.handled;
                }
              }
              return KeyEventResult.ignored;
            },
            child: InkWell(
              key: (tutorialTargetId != null && entry.uniqueId == tutorialTargetId)
                  ? firstItemKey
                  : (tutorialTargetId == null && index == 0)
                      ? firstItemKey
                      : null,
              onTap: () {
                if (isBatchSelectMode) {
                  final isShift = HardwareKeyboard.instance.isShiftPressed;
                  onToggleBatchSelect?.call(
                    entry.uniqueId,
                    isRangeSelect: isShift,
                  );
                  return;
                }
                if (liveDex.isShinyDex &&
                    !isCaught &&
                    isShinyLocked &&
                    !ShinyLockService.allowOverride) {
                  NotificationHelper.showError(
                    ShinyLockService.getShinyLockReason(
                      entry,
                      dexRegion: liveDex.region,
                      lang: currentLanguage,
                    ),
                  );
                  return;
                }
                provider.togglePokemon(liveDex.id, entry.uniqueId);
              },
              onSecondaryTap: openInfoScreen,
              onLongPress: openInfoScreen,
              child: Card(
                color: isBatchSelected
                    ? Theme.of(context)
                        .colorScheme
                        .primaryContainer
                        .withValues(alpha: 0.45)
                    : (isCaught
                        ? Colors.green.withValues(alpha: 0.15)
                        : Theme.of(context).cardColor),
                elevation: (isCaught || isBatchSelected) ? 4 : 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: isBatchSelected
                        ? Theme.of(context).colorScheme.primary
                        : (isCaught ? Colors.green : Colors.transparent),
                    width: isBatchSelected ? 2.5 : 2,
                  ),
                ),
                child: Stack(
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '#${entry.pokemon.id.toString().padLeft(3, '0')}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).hintColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Expanded(
                          child: Builder(
                            builder: (context) {
                              final showShiny = liveDex.isShinyDex ||
                                  isShiny ||
                                  (entry.isEventEntry &&
                                      entry.imageUrl.contains('/shiny/'));
                              final displayImageUrl =
                                  SpriteUrlHelper.applyShinyVariant(
                                entry.imageUrl,
                                isShiny: showShiny,
                              );
                              final imageWidget = UniversalPokeImage(
                                imageUrl: displayImageUrl,
                                fallbackUrl:
                                    SpriteUrlHelper.buildOfficialArtworkUrl(
                                  entry.pokemon.id,
                                  isShiny: showShiny,
                                ),
                                cacheWidth: 200,
                                fit: BoxFit.contain,
                                errorIconSize: 24,
                                placeholder: (context, url) => const Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              );

                              if (isCaught) {
                                return imageWidget;
                              }

                              return ColorFiltered(
                                colorFilter: const ColorFilter.matrix(<double>[
                                  0.2126,
                                  0.7152,
                                  0.0722,
                                  0,
                                  0,
                                  0.2126,
                                  0.7152,
                                  0.0722,
                                  0,
                                  0,
                                  0.2126,
                                  0.7152,
                                  0.0722,
                                  0,
                                  0,
                                  0,
                                  0,
                                  0,
                                  1,
                                  0,
                                ]),
                                child: imageWidget,
                              );
                            },
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4.0,
                            vertical: 4.0,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              entry.pokemon.getName(effectivePokeLang) +
                                  entry.displaySuffix,
                              style: TextStyle(
                                fontWeight: isCaught
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (isCaught || isShiny)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Column(
                          children: [
                            if (isCaught)
                              const Icon(
                                Icons.catching_pokemon,
                                color: Colors.green,
                                size: 20,
                              ),
                            if (isShiny)
                              const Icon(
                                Icons.star,
                                color: Colors.amber,
                                size: 20,
                              ),
                          ],
                        ),
                      ),
                    if (isBatchSelectMode)
                      Positioned(
                        top: 6,
                        left: 6,
                        child: Container(
                          key: Key('batch_check_${entry.uniqueId}'),
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: isBatchSelected
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context)
                                    .colorScheme
                                    .surface
                                    .withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isBatchSelected
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).colorScheme.outline,
                              width: 1.5,
                            ),
                          ),
                          child: isBatchSelected
                              ? Icon(
                                  Icons.check,
                                  size: 15,
                                  color: Theme.of(context).colorScheme.onPrimary,
                                )
                              : null,
                        ),
                      )
                    else if (isShinyLocked)
                      Positioned(
                        top: 6,
                        left: 6,
                        child: Tooltip(
                          message: ShinyLockService.getShinyLockReason(
                            entry,
                            dexRegion: liveDex.region,
                            lang: currentLanguage,
                          ),
                          child: Container(
                            key: Key('shiny_lock_badge_${entry.uniqueId}'),
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: Colors.red, width: 1),
                            ),
                            child: const Icon(
                              Icons.lock,
                              size: 14,
                              color: Colors.red,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        } catch (e) {
          debugPrint('Fehler beim Rendern in DexListView: $e');
          return const Card(
            child: Center(child: Icon(Icons.error_outline, color: Colors.red)),
          );
        }
      },
    );
  }
}
