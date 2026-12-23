import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../i18n/strings.g.dart';
import '../../models/dex_view_models.dart';
import '../../models/pokemon.dart';
import '../../models/user_dex.dart';
import '../../providers/dex_provider.dart';
import '../../screens/desktop_tracker/controllers/desktop_tracker_dex_controller.dart';
import '../../screens/pokemon_info/pokemon_info_screen.dart';
import '../../utils/dex_logic_helper.dart';
import 'models/scanner_event.dart';
import 'models/scanner_form_sprite_helper.dart';

/// Resolved navigation payload for opening [PokemonInfoScreen] from an OCR event.
class ScannerPokemonNavTarget {
  final List<DexDisplayEntry> entries;
  final int initialIndex;
  final String dexId;
  final bool? initialShiny;
  final bool isFallbackSingleEntry;

  const ScannerPokemonNavTarget({
    required this.entries,
    required this.initialIndex,
    required this.dexId,
    required this.initialShiny,
    required this.isFallbackSingleEntry,
  });
}

/// Resolves and opens [PokemonInfoScreen] for a detected [ScannerEvent],
/// keeping the active target Pokédex swipeable and falling back to a single
/// entry when the Pokémon is not included in the active target dex.
class ScannerPokemonNavigationHelper {
  const ScannerPokemonNavigationHelper._();

  static bool _isPushing = false;

  /// Resolves the localized tooltip label for opening Pokémon details,
  /// registering a dependency on [Translations] when available so runtime
  /// locale switches update tooltips immediately.
  static String resolveOpenInfoTooltip(BuildContext context) {
    try {
      return Translations.of(context).scanner_open_pokemon_info_tooltip;
    } catch (_) {
      return t.scanner_open_pokemon_info_tooltip;
    }
  }

  /// Resolves the target entries and starting index for [event] inside
  /// [activeDex], or returns a single-entry fallback if missing from the dex.
  ///
  /// Returns `null` when [event] has no valid [ScannerEvent.pokemonId] or the
  /// species cannot be found in [allPokemon].
  static ScannerPokemonNavTarget? resolveNavigationTarget({
    required ScannerEvent event,
    UserDex? activeDex,
    required List<Pokemon> allPokemon,
    List<Pokemon>? activeDexPokemonList,
    List<Map<String, dynamic>> specialObtainables = const [],
    String languageCode = 'de',
  }) {
    final pid = event.pokemonId;
    if (pid == null || pid <= 0) return null;

    final pokemon = allPokemon.where((p) => p.id == pid).firstOrNull;
    if (pokemon == null) return null;

    final initialShiny = event.isShiny ? true : null;

    if (activeDex != null) {
      final sourceList = activeDexPokemonList ?? allPokemon;
      final entries = DexLogicHelper.buildDisplayEntries(
        activeDex,
        sourceList,
        specialObtainables,
        language: languageCode,
      ).where((e) => !e.isPlaceholder).toList(growable: false);

      if (entries.isNotEmpty) {
        final targetUniqueId =
            DesktopTrackerDexController.resolveTargetUniqueId(
          targetDex: activeDex,
          pokemon: pokemon,
          pokemonId: pid,
          formName: event.formName,
        );

        int idx = entries.indexWhere((e) => e.uniqueId == targetUniqueId);
        if (idx == -1) {
          idx = entries.indexWhere(
            (e) => DexLogicHelper.getBaseId(e.uniqueId) == targetUniqueId,
          );
        }
        if (idx == -1) {
          idx = entries.indexWhere((e) => e.pokemon.id == pid);
        }

        if (idx != -1) {
          return ScannerPokemonNavTarget(
            entries: entries,
            initialIndex: idx,
            dexId: activeDex.id,
            initialShiny: initialShiny,
            isFallbackSingleEntry: false,
          );
        }
      }
    }

    final rawForm = event.formName?.trim();
    final hasSpecificForm =
        rawForm != null && rawForm.isNotEmpty && rawForm != 'normal';
    final PokemonForm? matchedForm = hasSpecificForm
        ? pokemon.forms.where((f) => f.name == rawForm).firstOrNull
        : null;
    final uniqueId =
        matchedForm != null ? '${pokemon.id}_${matchedForm.name}' : '${pokemon.id}';
    final displaySuffix = matchedForm != null
        ? ScannerFormSpriteHelper.resolveFormDisplayLabel(
            event,
            languageCode: languageCode,
          )
        : '';
    final imageUrl = ScannerFormSpriteHelper.resolveImageUrl(event, pokemon);

    return ScannerPokemonNavTarget(
      entries: [
        DexDisplayEntry(
          pokemon: pokemon,
          uniqueId: uniqueId,
          displaySuffix: displaySuffix,
          imageUrl: imageUrl,
          form: matchedForm,
        ),
      ],
      initialIndex: 0,
      dexId: activeDex?.id ?? 'national_overall',
      initialShiny: initialShiny,
      isFallbackSingleEntry: true,
    );
  }

  /// Builds the [PokemonInfoScreen] widget for a resolved [target].
  static PokemonInfoScreen buildPokemonInfoScreen(
    ScannerPokemonNavTarget target,
  ) {
    return PokemonInfoScreen(
      entries: target.entries,
      initialIndex: target.initialIndex,
      dexId: target.dexId,
      initialShiny: target.initialShiny,
    );
  }

  /// Pushes [PokemonInfoScreen] onto [context]'s [Navigator] for [event]
  /// without stopping background OCR tracking.
  static Future<void> openPokemonInfo(
    BuildContext context, {
    required ScannerEvent event,
    UserDex? activeDex,
    Widget Function(ScannerPokemonNavTarget target)? pageBuilder,
  }) async {
    final currentRoute = ModalRoute.of(context);
    if (currentRoute != null && !currentRoute.isCurrent) return;
    if (_isPushing) return;

    DexProvider dexProvider;
    try {
      dexProvider = Provider.of<DexProvider>(context, listen: false);
    } catch (_) {
      return;
    }

    final lang = LocaleSettings.currentLocale == AppLocale.de ? 'de' : 'en';
    final regionPokemon =
        activeDex != null ? dexProvider.getPokemonListForDex(activeDex) : null;
    final target = resolveNavigationTarget(
      event: event,
      activeDex: activeDex,
      allPokemon: dexProvider.allPokemon,
      activeDexPokemonList: regionPokemon,
      specialObtainables: dexProvider.specialObtainables,
      languageCode: lang,
    );
    if (target == null || !context.mounted) return;

    final Future<void> pushFuture;
    try {
      _isPushing = true;
      pushFuture = Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => pageBuilder != null
              ? pageBuilder(target)
              : buildPokemonInfoScreen(target),
        ),
      );
    } finally {
      _isPushing = false;
    }
    await pushFuture;
  }
}
