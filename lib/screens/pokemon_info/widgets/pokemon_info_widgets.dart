import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../models/dex_view_models.dart';
import '../../../models/user_dex.dart';
import '../../../models/pokemon.dart';
import '../../../providers/dex_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../i18n/strings.g.dart';
import '../../../utils/notification_helper.dart';
import '../../../widgets/universal_poke_image.dart';
import '../../../utils/dex_logic_helper.dart';
import '../../../utils/sprite_url_helper.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../constants/app_vectors.dart';
import '../../../services/shiny_lock_service.dart';
import '../../../theme/pkscope_theme_builder.dart';

const Map<String, Color> pokemonTypeColors = {
  'normal': Color(0xFFA8A77A),
  'fire': Color(0xFFEE8130),
  'water': Color(0xFF6390F0),
  'electric': Color(0xFFF7D02C),
  'grass': Color(0xFF7AC74C),
  'ice': Color(0xFF96D9D6),
  'fighting': Color(0xFFC22E28),
  'poison': Color(0xFFA33EA1),
  'ground': Color(0xFFE2BF65),
  'flying': Color(0xFFA98FF3),
  'psychic': Color(0xFFF95587),
  'bug': Color(0xFFA6B91A),
  'rock': Color(0xFFB6A136),
  'ghost': Color(0xFF735797),
  'dragon': Color(0xFF6F35FC),
  'dark': Color(0xFF705848),
  'steel': Color(0xFFB7B7CE),
  'fairy': Color(0xFFD685AD),
};

class PokemonHeaderWidget extends StatelessWidget {
  final DexDisplayEntry entry;
  final bool wantShiny;
  final VoidCallback onShinyToggled;
  final GlobalKey shinyToggleKey;
  final PokemonForm? currentForm;
  final List<String>? effectiveTypes;

  const PokemonHeaderWidget({
    super.key,
    required this.entry,
    required this.wantShiny,
    required this.onShinyToggled,
    required this.shinyToggleKey,
    required this.currentForm,
    this.effectiveTypes,
  });

  String _getImageUrl(DexDisplayEntry entry, bool wantShiny) {
    return SpriteUrlHelper.applyShinyVariant(
      entry.imageUrl,
      isShiny: wantShiny,
    );
  }

  @override
  Widget build(BuildContext context) {
    try {
      final List<String> displayTypes =
          effectiveTypes ?? currentForm?.types ?? const <String>[];

      final Color typeColor1 = displayTypes.isNotEmpty
          ? pokemonTypeColors[displayTypes.first] ?? Colors.grey
          : Colors.grey;

      final Color typeColor2 = displayTypes.length > 1
          ? pokemonTypeColors[displayTypes[1]] ?? typeColor1
          : typeColor1;

      String currentImageUrl = _getImageUrl(entry, wantShiny);
      String fallbackUrl =
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/${wantShiny ? 'shiny/' : ''}${entry.pokemon.id}.png';

      return Container(
        height: 240,
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              typeColor1.withValues(alpha: 0.5),
              typeColor2.withValues(alpha: 0.5),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Center(
              child: UniversalPokeImage(
                imageUrl: currentImageUrl,
                fallbackUrl: fallbackUrl,
                width: 200,
                height: 200,
                errorIconSize: 60,
                placeholder: (context, url) =>
                    const Center(child: CircularProgressIndicator()),
              ),
            ),
            Positioned(
              bottom: -4,
              right: -4,
              child: FloatingActionButton.small(
                key: shinyToggleKey,
                heroTag: 'shiny_toggle_${entry.uniqueId}',
                backgroundColor: wantShiny
                    ? Colors.amber
                    : Theme.of(context).colorScheme.surface,
                tooltip: wantShiny
                    ? (t.normal_form)
                    : (t.shiny_form),
                onPressed: onShinyToggled,
                child: Icon(
                  wantShiny ? Icons.auto_awesome : Icons.auto_awesome_outlined,
                  color: wantShiny ? Colors.white : Colors.grey,
                ),
              ),
            ),
          ],
        ),
      );
    } catch (e) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        NotificationHelper.showError(
          "${t.error_header_load} $e",
        );
      });
      return const SizedBox(height: 240, child: Icon(Icons.error));
    }
  }
}

class PokemonBasicInfoWidget extends StatelessWidget {
  final DexDisplayEntry entry;
  final DexProvider provider;
  final GlobalKey basicInfoKey;
  final PokemonForm? currentForm;
  final List<String>? effectiveTypes;
  final bool showPastTypesHint;

  const PokemonBasicInfoWidget({
    super.key,
    required this.entry,
    required this.provider,
    required this.basicInfoKey,
    required this.currentForm,
    this.effectiveTypes,
    this.showPastTypesHint = false,
  });

  Widget _buildTypeBadge(String type, {bool compact = false}) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 9 : 12,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: pokemonTypeColors[type] ?? Colors.grey,
        borderRadius: BorderRadius.circular(compact ? 12 : 16),
        border: Border.all(color: Colors.black26),
      ),
      child: Text(
        (t['type_$type'] ?? type).toUpperCase(),
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: compact ? 10.5 : 12,
          shadows: const [Shadow(color: Colors.black45, blurRadius: 2)],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<SettingsProvider>();
    String pokeLang = settingsProvider.currentLanguage;
    try {
      final eff = settingsProvider.effectivePokemonLanguage;
      if (eff.isNotEmpty) pokeLang = eff;
    } catch (_) {}

    final List<String> displayTypes =
        effectiveTypes ?? currentForm?.types ?? const <String>[];
    final List<PastTypeEntry> pastTypes = showPastTypesHint && currentForm != null
        ? currentForm!.pastTypes
        : const <PastTypeEntry>[];

    try {
      return Container(
        key: basicInfoKey,
        child: Column(
          children: [
            Text(
              '#${entry.pokemon.id.toString().padLeft(3, '0')}',
              style: TextStyle(
                fontSize: 20,
                color: Theme.of(context).hintColor,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              entry.pokemon.getName(pokeLang),
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            if (displayTypes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: displayTypes.map((type) => _buildTypeBadge(type)).toList(),
              ),
            ],
            if (pastTypes.isNotEmpty) ...[
              const SizedBox(height: 6),
              Column(
                children: pastTypes.map((pastEntry) {
                  final label = pastEntry.maxGen <= (currentForm?.minGen ?? 0)
                      ? t.type_past_gen(gen: pastEntry.maxGen)
                      : t.type_past_until_gen(gen: pastEntry.maxGen);
                  return Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).hintColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        ...pastEntry.types.map(
                          (type) => _buildTypeBadge(type, compact: true),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],

            if (entry.displaySuffix.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Builder(
                builder: (context) {
                  final cleanSuffix = entry.displaySuffix
                      .replaceAll('(', '')
                      .replaceAll(')', '')
                      .trim();
                  final isSpecial = entry.uniqueId.contains('_special_');
                  final label = isSpecial
                      ? t.special_info
                      : t.form;

                  return Text(
                    '$label: $cleanSuffix',
                    style: const TextStyle(
                      fontSize: 18,
                      fontStyle: FontStyle.italic,
                    ),
                    textAlign: TextAlign.center,
                  );
                },
              ),
            ],
          ],
        ),
      );
    } catch (e) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        NotificationHelper.showError(
          "${t.error_basic_info} $e",
        );
      });
      return const SizedBox.shrink();
    }
  }
}

class PokemonStatusTogglesWidget extends StatelessWidget {
  final String dexId;
  final DexDisplayEntry entry;
  final bool isCaught;
  final bool isShiny;
  final bool isAlpha;
  final DexProvider provider;
  final GlobalKey caughtStatusKey;
  final GlobalKey shinyStatusKey;
  final GlobalKey alphaToggleKey;

  const PokemonStatusTogglesWidget({
    super.key,
    required this.dexId,
    required this.entry,
    required this.isCaught,
    required this.isShiny,
    required this.isAlpha,
    required this.provider,
    required this.caughtStatusKey,
    required this.shinyStatusKey,
    required this.alphaToggleKey,
  });

  @override
  Widget build(BuildContext context) {
    try {
      UserDex? dex;
      try {
        dex = provider.userDexes.where((d) => d.id == dexId).firstOrNull;
      } catch (_) {
        dex = null;
      }
      final isLocked = ShinyLockService.isShinyLocked(
        entry,
        dexRegion: dex?.region,
      );
      bool allowOverride = ShinyLockService.allowOverride;
      try {
        allowOverride = context.watch<SettingsProvider>().allowShinyLockOverride;
      } catch (_) {}
      final isBlocked = isLocked && !allowOverride;
      final isShinyBlocked = isBlocked && !isShiny;
      final isCaughtBlocked =
          (dex?.isShinyDex ?? false) && isBlocked && !isCaught;

      return Column(
        children: [
          Card(
            key: caughtStatusKey,
            margin: const EdgeInsets.symmetric(vertical: 4),
            child: SwitchListTile(
              title: Text(
                t.caught_status,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                isCaughtBlocked
                    ? ShinyLockService.getShinyLockReason(
                        entry,
                        dexRegion: dex?.region,
                        lang: LocaleSettings.currentLocale.languageCode,
                      )
                    : t.mark_as_caught,
              ),
              secondary: Icon(
                Icons.catching_pokemon,
                color: isCaught
                    ? PkScopeSemanticColors.of(context).caught
                    : Colors.grey,
              ),
              value: isCaught,
              activeThumbColor: PkScopeSemanticColors.of(context).caught,
              onChanged: isCaughtBlocked
                  ? null
                  : (val) {
                      provider.togglePokemon(
                        dexId,
                        entry.uniqueId,
                        targetState: val,
                      );
                    },
            ),
          ),
          Card(
            key: shinyStatusKey,
            margin: const EdgeInsets.symmetric(vertical: 4),
            child: SwitchListTile(
              title: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    t.shiny_status,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  if (isLocked)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.error.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.error,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.lock,
                            size: 12,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            t.shiny_lock_badge,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              subtitle: Text(
                isLocked
                    ? ShinyLockService.getShinyLockReason(
                        entry,
                        dexRegion: dex?.region,
                        lang: LocaleSettings.currentLocale.languageCode,
                      )
                    : t.mark_as_shiny,
              ),
              secondary: Icon(
                isLocked ? Icons.lock : Icons.star,
                color: isLocked
                    ? Theme.of(context).colorScheme.error
                    : (isShiny
                          ? PkScopeSemanticColors.of(context).shiny
                          : Colors.grey),
              ),
              value: isShiny,
              activeThumbColor: PkScopeSemanticColors.of(context).shiny,
              onChanged: isShinyBlocked
                  ? null
                  : (val) {
                      provider.toggleShiny(
                        dexId,
                        entry.uniqueId,
                        targetState: val,
                      );
                    },
            ),
          ),
          FutureBuilder<bool>(
            future: DexLogicHelper.isAlphaEligible(entry),
            builder: (context, snapshot) {
              if (!snapshot.hasData || snapshot.data == false) {
                return const SizedBox.shrink();
              }

              return Card(
                key: alphaToggleKey,
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: SwitchListTile(
                  title: Text(
                    t.alpha_status,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    t.alpha_status_sub,
                  ),
                  secondary: SvgPicture.string(
                    AppVectors.alphaSymbol,
                    width: 24,
                    height: 24,
                  ),
                  value: isAlpha,
                  activeThumbColor: PkScopeSemanticColors.of(context).alpha,
                  onChanged: (val) {
                    provider.toggleAlpha(dexId, entry.uniqueId, targetState: val);
                  },
                ),
              );
            },
          ),
        ],
      );
    } catch (e) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        NotificationHelper.showError(
          "${t.error_status_toggles} $e",
        );
      });
      return const SizedBox.shrink();
    }
  }
}

class IgnorePokemonButton extends StatelessWidget {
  final GlobalKey ignoreBtnKey;
  final VoidCallback onIgnore;

  const IgnorePokemonButton({
    super.key,
    required this.ignoreBtnKey,
    required this.onIgnore,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: ignoreBtnKey,
      width: double.infinity,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.errorContainer,
          foregroundColor: Theme.of(context).colorScheme.onErrorContainer,
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
        icon: const Icon(Icons.delete_outline),
        label: Text(
          t.ignore_pokemon,
        ),
        onPressed: onIgnore,
      ),
    );
  }
}
