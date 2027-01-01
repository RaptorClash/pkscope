import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/models.dart' show SpecialGameHelper;
import 'package:provider/provider.dart';
import '../../data/dex_groups_data.dart';
import '../../i18n/strings.g.dart';
import '../../models/user_dex.dart';
import '../../providers/dex_provider.dart';
import '../../providers/tutorial_provider.dart';
import '../../models/tutorial_step.dart';
import '../../theme/pkscope_theme_builder.dart';
import '../../widgets/tutorial/tutorial_overlay.dart';
import '../../utils/notification_helper.dart';
import '../../widgets/event_dex/event_filter_chips_section.dart';
import '../../widgets/special_dex/special_games_filter_chips_section.dart';
import '../../widgets/universal_poke_image.dart';
import '../../services/database_service.dart';
import '../../utils/dex_logic_helper.dart';
import '../dex/widgets/catch_list_import_dialog.dart';

class CreateDexBottomSheet extends StatefulWidget {
  final DexProvider provider;
  final String currentFolderId;

  const CreateDexBottomSheet({
    super.key,
    required this.provider,
    required this.currentFolderId,
  });

  @override
  State<CreateDexBottomSheet> createState() => _CreateDexBottomSheetState();
}

class _CreateDexBottomSheetState extends State<CreateDexBottomSheet> {
  final GlobalKey _groupListKey = GlobalKey();
  final GlobalKey _kalosKey = GlobalKey();
  final GlobalKey _dropdownKey = GlobalKey();
  final GlobalKey _fakeDropdownKey = GlobalKey();
  final GlobalKey _nationalKey = GlobalKey();
  final GlobalKey _shinyKey = GlobalKey();
  final GlobalKey _genderKey = GlobalKey();
  final GlobalKey _tradesKey = GlobalKey();
  final GlobalKey _giftsKey = GlobalKey();
  final GlobalKey _glitchKey = GlobalKey();
  final GlobalKey _formsExpansionKey = GlobalKey();
  final GlobalKey _regionalKey = GlobalKey();
  final GlobalKey _megaKey = GlobalKey();
  final GlobalKey _gmaxKey = GlobalKey();
  final GlobalKey _otherKey = GlobalKey();
  final GlobalKey _saveKey = GlobalKey();

  final ExpansibleController _expansionController =
      ExpansibleController();
  final TextEditingController nameController = TextEditingController();

  late DexGroup selectedGroup;
  late String selectedSubDex;

  bool includeGenders = false;
  bool includeTrades = false;
  bool includeGifts = false;
  bool includeGlitch = false;
  bool includeUnderleveled = false;
  bool includeEvents = false;
  List<String> eventRegions = [];
  List<String> eventCategories = [];
  List<String> eventTypes = [];
  String eventViewMode = 'by_event';
  List<String> specialGames = [];
  bool includeRegional = false;
  bool includeMega = false;
  bool includeGMax = false;
  bool includeOther = false;
  bool isShinyDex = false;
  bool _importAfterCreate = false;
  bool _showFakeDropdown = false;

  late Map<String, bool> features;

  @override
  void initState() {
    super.initState();
    try {
      selectedGroup = DexGroupsData.groups.first;
      selectedSubDex = selectedGroup.dexKeys.first;
      features = DexGroupsData.getAvailableFeatures(selectedSubDex);
      nameController.text = (t['region_$selectedSubDex'] ?? selectedSubDex);

      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future.delayed(const Duration(milliseconds: 700), () {
          if (mounted) _showTutorialIfNeeded();
        });
      });
    } catch (e) {
      NotificationHelper.showError('${t.error} $e');
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    super.dispose();
  }

  void _showTutorialIfNeeded() {
    try {
      final tutProvider = Provider.of<TutorialProvider>(context, listen: false);
      if (!tutProvider.hasSeenFeature('create_dex_sheet')) {
        TutorialOverlay.show(
          context,
          TutorialFeature(
            id: 'create_dex_sheet',
            nameKey: 'tutorial_feature_home',
            steps: [
              TutorialStep(
                targetKey: _groupListKey,
                titleKey: 'tutorial_create_step1_title',
                textKey: 'tutorial_create_step1_text',
                requireTargetTap: false,
                hideNextButton: false,
                showHighlight: true,
                checkScroll: (pixels) => pixels >= 500,
              ),
              TutorialStep(
                targetKey: _kalosKey,
                titleKey: 'tutorial_create_step2_title',
                textKey: 'tutorial_create_step2_text',
                requireTargetTap: true,
                disableScroll: true,
                scrollAlignment: 0.5,
                onTargetTap: () {
                  final kalosGroup = DexGroupsData.groups.firstWhere(
                    (g) => g.dexKeys.first.contains('kalos'),
                  );
                  _selectGroupAndDex(kalosGroup, kalosGroup.dexKeys.first);
                },
              ),
              TutorialStep(
                targetKey: _dropdownKey,
                titleKey: 'tutorial_create_step3_title',
                textKey: 'tutorial_create_step3_text',
                requireTargetTap: true,
                preCalculateDelayMilliseconds: 400,
                onTargetTap: () => setState(() => _showFakeDropdown = true),
              ),
              TutorialStep(
                targetKey: _fakeDropdownKey,
                titleKey: 'tutorial_create_step3_5_title',
                textKey: 'tutorial_create_step3_5_text',
                requireTargetTap: true,
                preCalculateDelayMilliseconds: 300,
                onTargetTap: () {
                  final tapPos = TutorialOverlay.lastTapPosition;
                  int tappedIndex = 0;
                  if (tapPos != null && selectedGroup.dexKeys.length > 1) {
                    final renderBox =
                        _fakeDropdownKey.currentContext?.findRenderObject()
                            as RenderBox?;
                    if (renderBox != null) {
                      final localPos = renderBox.globalToLocal(tapPos);
                      final itemHeight =
                          renderBox.size.height / selectedGroup.dexKeys.length;
                      tappedIndex = (localPos.dy / itemHeight).floor().clamp(
                        0,
                        selectedGroup.dexKeys.length - 1,
                      );
                    }
                  }
                  setState(() {
                    _showFakeDropdown = false;
                    if (selectedGroup.dexKeys.length > 1) {
                      _selectSubDex(selectedGroup.dexKeys[tappedIndex]);
                    }
                  });
                },
              ),
              TutorialStep(
                id: 'swipe_back_national',
                targetKey: _groupListKey,
                titleKey: 'tutorial_create_step4_title',
                textKey: 'tutorial_create_step4_text',
                requireTargetTap: false,
                hideNextButton: false,
                showHighlight: true,
                preCalculateDelayMilliseconds: 500,
                checkScroll: (pixels) => pixels <= 5,
              ),
              TutorialStep(
                targetKey: _nationalKey,
                titleKey: 'tutorial_create_step5_title',
                textKey: 'tutorial_create_step5_text',
                requireTargetTap: true,
                disableScroll: true,
                scrollAlignment: 0.0,
                preCalculateDelayMilliseconds: 300,
                onTargetTap: () {
                  final natGroup = DexGroupsData.groups.firstWhere(
                    (g) => g.dexKeys.first.contains('national'),
                  );
                  _selectGroupAndDex(natGroup, natGroup.dexKeys.first);
                },
              ),
              TutorialStep(
                targetKey: _shinyKey,
                titleKey: 'tutorial_create_step6_title',
                textKey: 'tutorial_create_step6_text',
                requireTargetTap: true,
                onTargetTap: () => setState(() => isShinyDex = true),
              ),
              TutorialStep(
                targetKey: _genderKey,
                titleKey: 'tutorial_create_step7_title',
                textKey: 'tutorial_create_step7_text',
                requireTargetTap: true,
                onTargetTap: () => setState(() => includeGenders = true),
              ),
              TutorialStep(
                targetKey: _tradesKey,
                titleKey: 'tutorial_create_step_trades_title',
                textKey: 'tutorial_create_step_trades_text',
                requireTargetTap: true,
                onTargetTap: () => setState(() => includeTrades = true),
              ),
              TutorialStep(
                targetKey: _giftsKey,
                titleKey: 'tutorial_create_step_gifts_title',
                textKey: 'tutorial_create_step_gifts_text',
                requireTargetTap: true,
                onTargetTap: () => setState(() => includeGifts = true),
              ),
              TutorialStep(
                targetKey: _glitchKey,
                titleKey: 'tutorial_create_step7_glitch_title',
                textKey: 'tutorial_create_step7_glitch_text',
                requireTargetTap: true,
                onTargetTap: () => setState(() => includeGlitch = true),
              ),
              TutorialStep(
                targetKey: _formsExpansionKey,
                titleKey: 'tutorial_create_step8_title',
                textKey: 'tutorial_create_step8_text',
                requireTargetTap: true,
                onTargetTap: () {
                  if (!_expansionController.isExpanded) {
                    _expansionController.expand();
                  }
                },
              ),
              TutorialStep(
                targetKey: _regionalKey,
                titleKey: 'tutorial_create_step9_title',
                textKey: 'tutorial_create_step9_text',
                requireTargetTap: true,
                preCalculateDelayMilliseconds: 350,
                onTargetTap: () => setState(() => includeRegional = true),
              ),
              TutorialStep(
                targetKey: _megaKey,
                titleKey: 'tutorial_create_step10_title',
                textKey: 'tutorial_create_step10_text',
                requireTargetTap: true,
                onTargetTap: () => setState(() => includeMega = true),
              ),
              TutorialStep(
                targetKey: _gmaxKey,
                titleKey: 'tutorial_create_step11_title',
                textKey: 'tutorial_create_step11_text',
                requireTargetTap: true,
                onTargetTap: () => setState(() => includeGMax = true),
              ),
              TutorialStep(
                targetKey: _otherKey,
                titleKey: 'tutorial_create_step12_title',
                textKey: 'tutorial_create_step12_text',
                requireTargetTap: true,
                onTargetTap: () => setState(() => includeOther = true),
              ),
              TutorialStep(
                targetKey: _saveKey,
                titleKey: 'tutorial_create_step13_title',
                textKey: 'tutorial_create_step13_text',
                requireTargetTap: true,
                onTargetTap: () {
                  Future.delayed(const Duration(milliseconds: 350), () {
                    if (mounted) _createDex();
                  });
                },
              ),
            ],
          ),
          () => tutProvider.markFeatureAsSeen('create_dex_sheet'),
          initialIndex: tutProvider.getFeatureStep('create_dex_sheet'),
          onStepChanged: (step) =>
              tutProvider.updateFatureStep('create_dex_sheet', step),
        );
      }
    } catch (e) {
      NotificationHelper.showError('${t.error} $e');
    }
  }

  void _selectGroupAndDex(DexGroup group, String subDex) {
    setState(() {
      selectedGroup = group;
      _selectSubDex(subDex);
    });
  }

  void _selectSubDex(String subDex) {
    selectedSubDex = subDex;
    specialGames = [];
    nameController.text = (t['region_$selectedSubDex'] ?? selectedSubDex);
    features = DexGroupsData.getAvailableFeatures(selectedSubDex);
    includeMega = selectedSubDex == 'mega_dex';
    includeOther = selectedSubDex == 'icognito_dex';
    if (!(features['regional'] ?? false)) includeRegional = false;
    if (!(features['mega'] ?? false) && selectedSubDex != 'mega_dex') {
      includeMega = false;
    }
    if (!(features['gmax'] ?? false)) includeGMax = false;
    if (!(features['other'] ?? false) && selectedSubDex != 'icognito_dex') {
      includeOther = false;
    }
  }

  Future<void> _createDex() async {
    try {
      if (nameController.text.isNotEmpty) {
        final createdDex = widget.provider.createDex(
          nameController.text,
          selectedSubDex,
          includeGenders,
          includeRegional,
          includeMega,
          includeGMax,
          includeOther,
          isShinyDex,
          widget.currentFolderId,
          includeTrades: includeTrades,
          includeGifts: includeGifts,
          includeGlitch: includeGlitch,
          includeUnderleveled: includeUnderleveled,
          includeEvents: selectedSubDex == 'event_dex' ? true : includeEvents,
          eventRegions: eventRegions,
          eventCategories: eventCategories,
          eventTypes: eventTypes,
          eventViewMode: eventViewMode,
          specialGames: specialGames,
        );
        if (_importAfterCreate && mounted) {
          final lang = LocaleSettings.currentLocale.languageCode;
          final specialObtainables =
              await DatabaseService.instance.getSpecialObtainables();
          final events = createdDex.includeEvents ||
                  createdDex.region == 'event_dex'
              ? await DatabaseService.instance.getAllEventDistributions()
              : const [];
          final entries = await DexLogicHelper.buildEntriesInBackground(
            createdDex,
            widget.provider.allPokemon,
            lang,
            specialObtainables,
            eventDistributions: events.cast(),
          );
          if (mounted) {
            final result = await CatchListImportDialog.show(
              context,
              dex: createdDex,
              dexEntries: entries,
              provider: widget.provider,
            );
            if (result != null && result.changedCount > 0) {
              NotificationHelper.showSuccess(
                t.catch_import_done_toast(count: result.changedCount),
              );
            }
          }
        }
        if (mounted) Navigator.pop(context);
      }
    } catch (e) {
      NotificationHelper.showError('${t.error} $e');
    }
  }

  Widget _buildCollage(List<int> ids) {
    const String baseUrl =
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/';
    return Column(
      children: [
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: UniversalPokeImage(
                  imageUrl: '$baseUrl${ids[0]}.png',
                  fit: BoxFit.contain,
                ),
              ),
              Expanded(
                child: UniversalPokeImage(
                  imageUrl: '$baseUrl${ids[1]}.png',
                  fit: BoxFit.contain,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: UniversalPokeImage(
                  imageUrl: '$baseUrl${ids[2]}.png',
                  fit: BoxFit.contain,
                ),
              ),
              Expanded(
                child: UniversalPokeImage(
                  imageUrl: '$baseUrl${ids[3]}.png',
                  fit: BoxFit.contain,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGenerationSelector() {
    return SizedBox(
      height: 160,
      key: _groupListKey,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: DexGroupsData.groups.map((group) {
            final isSelected = selectedGroup == group;
            Key? itemKey;
            if (group.dexKeys.first.contains('national')) {
              itemKey = _nationalKey;
            } else if (group.dexKeys.first.contains('kalos')) {
              itemKey = _kalosKey;
            }
            return Padding(
              padding: const EdgeInsets.only(right: 12, bottom: 8),
              child: InkWell(
                key: itemKey,
                onTap: () => _selectGroupAndDex(group, group.dexKeys.first),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 140,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.15)
                        : Theme.of(context).colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected
                          ? Theme.of(context).colorScheme.primary
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Padding(
                          padding: const EdgeInsets.all(8.0),
                          child: _buildCollage(group.displayPokemonIds),
                        ),
                      ),
                      Expanded(
                        flex: 1,
                        child: Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Theme.of(context).colorScheme.primary
                                : Colors.black.withValues(alpha: 0.1),
                            borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(14),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            (t[group.nameKey] ?? group.nameKey),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isSelected
                                  ? Theme.of(context).colorScheme.onPrimary
                                  : Theme.of(
                                      context,
                                    ).textTheme.bodyMedium?.color,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildDexDropdown() {
    if (selectedGroup.dexKeys.length <= 1) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          key: _dropdownKey,
          initialValue: selectedSubDex,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: t.exact_pokedex,
            filled: true,
            fillColor: Theme.of(
              context,
            ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
          items: selectedGroup.dexKeys.map((key) {
            return DropdownMenuItem<String>(
              value: key,
              child: Text(
                (t['region_$key'] ?? key) != key
                    ? (t['region_$key'] ?? key)
                    : key,
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) setState(() => _selectSubDex(val));
          },
        ),
        if (_showFakeDropdown)
          Container(
            key: _fakeDropdownKey,
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black54,
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: selectedGroup.dexKeys.map((key) {
                final isSelected = key == selectedSubDex;
                return InkWell(
                  onTap: () => setState(() {
                    _showFakeDropdown = false;
                    _selectSubDex(key);
                  }),
                  child: Container(
                    color: isSelected
                        ? Theme.of(
                            context,
                          ).colorScheme.primary.withValues(alpha: 0.2)
                        : Colors.transparent,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Text(
                      (t['region_$key'] ?? key) != key
                          ? (t['region_$key'] ?? key)
                          : key,
                      style: TextStyle(
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildSettingsToggles() {
    bool isMoveOrAbility =
        selectedSubDex == 'moves_dex' || selectedSubDex == 'abilities_dex';
    bool isEventDex = selectedSubDex == 'event_dex';
    bool isGlitchDex = selectedSubDex == 'glitch_dex';
    bool isSpecialObtainableDex = selectedSubDex == 'trades_dex' ||
        selectedSubDex == 'gifts_dex' ||
        selectedSubDex == 'underleveled_dex';

    if (isMoveOrAbility) {
      return Material(
        color: Theme.of(
          context,
        ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.info_outline, color: Theme.of(context).hintColor),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  t.dex_no_options_hint,
                  style: TextStyle(
                    color: Theme.of(context).hintColor,
                    fontStyle: FontStyle.italic,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (isEventDex) {
      return Material(
        color: Theme.of(
          context,
        ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            SwitchListTile(
              key: _shinyKey,
              title: Text(t.tutorial_create_step6_title),
              subtitle: Text(
                t.event_dex_shiny_filter_hint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              secondary: Icon(
                Icons.star,
                color: PkScopeSemanticColors.of(context).shiny,
              ),
              value: isShinyDex,
              activeThumbColor: PkScopeSemanticColors.of(context).shiny,
              onChanged: (val) => setState(() => isShinyDex = val),
            ),
            const Divider(height: 1),
            EventFilterChipsSection(
              selectedRegions: eventRegions,
              selectedCategories: eventCategories,
              selectedTypes: eventTypes,
              viewMode: eventViewMode,
              onViewModeChanged: (m) => setState(() => eventViewMode = m),
              onRegionsChanged: (v) => setState(() => eventRegions = v),
              onCategoriesChanged: (v) => setState(() => eventCategories = v),
              onTypesChanged: (v) => setState(() => eventTypes = v),
            ),
          ],
        ),
      );
    }

    if (isGlitchDex) {
      return Material(
        color: Theme.of(
          context,
        ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            SwitchListTile(
              key: _shinyKey,
              title: Text(t.tutorial_create_step6_title),
              secondary: Icon(
                Icons.star,
                color: PkScopeSemanticColors.of(context).shiny,
              ),
              value: isShinyDex,
              activeThumbColor: PkScopeSemanticColors.of(context).shiny,
              onChanged: (val) => setState(() => isShinyDex = val),
            ),
            const Divider(height: 1),
            SwitchListTile(
              key: _genderKey,
              title: Text(t.tutorial_create_step7_title),
              secondary: const Icon(Icons.wc),
              value: includeGenders,
              activeThumbColor: Theme.of(context).colorScheme.primary,
              onChanged: (val) => setState(() => includeGenders = val),
            ),
          ],
        ),
      );
    }

    if (isSpecialObtainableDex) {
      final obtainType = selectedSubDex == 'underleveled_dex'
          ? 'underleveled'
          : (selectedSubDex == 'trades_dex' ? 'trade' : 'gift');
      final availKeys = SpecialGameHelper.availableGameKeysForObtainType(
        widget.provider.specialObtainables,
        obtainType,
      );
      return Material(
        color: Theme.of(
          context,
        ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            SwitchListTile(
              key: _shinyKey,
              title: Text(t.tutorial_create_step6_title),
              secondary: Icon(
                Icons.star,
                color: PkScopeSemanticColors.of(context).shiny,
              ),
              value: isShinyDex,
              activeThumbColor: PkScopeSemanticColors.of(context).shiny,
              onChanged: (val) => setState(() => isShinyDex = val),
            ),
            const Divider(height: 1),
            SpecialGamesFilterChipsSection(
              selectedGames: specialGames,
              availableGameKeys: availKeys.isEmpty ? null : availKeys,
              onGamesChanged: (v) => setState(() => specialGames = v),
            ),
          ],
        ),
      );
    }

    return Material(
      color: Theme.of(
        context,
      ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SwitchListTile(
            key: _shinyKey,
            title: Text(
              t.tutorial_create_step6_title,
            ),
            secondary: Icon(
              Icons.star,
              color: PkScopeSemanticColors.of(context).shiny,
            ),
            value: isShinyDex,
            activeThumbColor: PkScopeSemanticColors.of(context).shiny,
            onChanged: (val) => setState(() => isShinyDex = val),
          ),
          const Divider(height: 1),
          if (selectedGroup.nameKey != 'group_custom') ...[
            SwitchListTile(
              key: _genderKey,
              title: Text(
                t.tutorial_create_step7_title,
              ),
              secondary: const Icon(Icons.wc),
              value: includeGenders,
              activeThumbColor: Theme.of(context).colorScheme.primary,
              onChanged: (val) => setState(() => includeGenders = val),
            ),
            const Divider(height: 1),
            KeyedSubtree(
              key: _tradesKey,
              child: SwitchListTile(
                key: const Key('switch_include_trades'),
                title: Text(
                  t.include_trades,
                ),
                secondary: const Icon(Icons.swap_horiz),
                value: includeTrades,
                activeThumbColor: Theme.of(context).colorScheme.primary,
                onChanged: (val) => setState(() => includeTrades = val),
              ),
            ),
            const Divider(height: 1),
            KeyedSubtree(
              key: _giftsKey,
              child: SwitchListTile(
                key: const Key('switch_include_gifts'),
                title: Text(
                  t.include_gifts,
                ),
                secondary: const Icon(Icons.card_giftcard),
                value: includeGifts,
                activeThumbColor: Theme.of(context).colorScheme.primary,
                onChanged: (val) => setState(() => includeGifts = val),
              ),
            ),
            const Divider(height: 1),
            KeyedSubtree(
              key: _glitchKey,
              child: SwitchListTile(
                key: const Key('switch_include_glitch'),
                title: Text(
                  t.include_glitch,
                ),
                secondary: const Icon(Icons.bug_report),
                value: includeGlitch,
                activeThumbColor: Theme.of(context).colorScheme.primary,
                onChanged: (val) => setState(() => includeGlitch = val),
              ),
            ),
            const Divider(height: 1),
            SwitchListTile(
              key: const Key('switch_include_underleveled'),
              title: Text(t.include_underleveled),
              secondary: const Icon(Icons.trending_down),
              value: includeUnderleveled,
              activeThumbColor: Theme.of(context).colorScheme.primary,
              onChanged: (val) => setState(() => includeUnderleveled = val),
            ),
            const Divider(height: 1),
            if (selectedSubDex != 'event_dex')
              SwitchListTile(
                key: const Key('switch_include_events'),
                title: Text(t.event_dex_include_events),
                secondary: const Icon(Icons.event_available),
                value: includeEvents,
                activeThumbColor: Theme.of(context).colorScheme.primary,
                onChanged: (val) => setState(() => includeEvents = val),
              ),
            if (selectedSubDex == 'event_dex' || includeEvents)
              EventFilterChipsSection(
                selectedRegions: eventRegions,
                selectedCategories: eventCategories,
                selectedTypes: eventTypes,
                viewMode: selectedSubDex == 'event_dex' ? eventViewMode : null,
                onViewModeChanged: selectedSubDex == 'event_dex'
                    ? (m) => setState(() => eventViewMode = m)
                    : null,
                onRegionsChanged: (v) => setState(() => eventRegions = v),
                onCategoriesChanged: (v) => setState(() => eventCategories = v),
                onTypesChanged: (v) => setState(() => eventTypes = v),
              ),
            const Divider(height: 1),
            ExpansionTile(
              key: _formsExpansionKey,
              controller: _expansionController,
              initiallyExpanded:
                  includeMega || includeRegional || includeGMax || includeOther,
              leading: const Icon(Icons.auto_awesome),
              title: Text(t.include_forms),
              children: [
                CheckboxListTile(
                  key: _regionalKey,
                  title: Text(t.form_regional),
                  value: includeRegional,
                  activeColor: Theme.of(context).colorScheme.primary,
                  enabled: (features['regional'] ?? false),
                  onChanged: (features['regional'] ?? false)
                      ? (val) => setState(() => includeRegional = val ?? false)
                      : null,
                ),
                CheckboxListTile(
                  key: _megaKey,
                  title: Text(t.form_mega),
                  value: includeMega,
                  activeColor: Theme.of(context).colorScheme.primary,
                  enabled:
                      (features['mega'] ?? false) && selectedSubDex != 'mega_dex',
                  onChanged:
                      (features['mega'] ?? false) && selectedSubDex != 'mega_dex'
                      ? (val) => setState(() => includeMega = val ?? false)
                      : null,
                ),
                CheckboxListTile(
                  key: _gmaxKey,
                  title: Text(t.form_gmax),
                  value: includeGMax,
                  activeColor: Theme.of(context).colorScheme.primary,
                  enabled: (features['gmax'] ?? false),
                  onChanged: (features['gmax'] ?? false)
                      ? (val) => setState(() => includeGMax = val ?? false)
                      : null,
                ),
                CheckboxListTile(
                  key: _otherKey,
                  title: Text(t.form_other),
                  value: includeOther,
                  activeColor: Theme.of(context).colorScheme.primary,
                  enabled:
                      (features['other'] ?? false) &&
                      selectedSubDex != 'icognito_dex',
                  onChanged:
                      (features['other'] ?? false) &&
                          selectedSubDex != 'icognito_dex'
                      ? (val) => setState(() => includeOther = val ?? false)
                      : null,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  int _computePreviewEntryCount() {
    try {
      final previewDex = UserDex(
        id: '__preview__',
        title: nameController.text,
        region: selectedSubDex,
        includeGenders: includeGenders,
        includeRegional: includeRegional,
        includeMega: selectedSubDex == 'mega_dex' ? true : includeMega,
        includeGMax: includeGMax,
        includeOther: includeOther,
        includeTrades: includeTrades,
        includeGifts: includeGifts,
        includeGlitch: includeGlitch,
        includeUnderleveled: includeUnderleveled,
        includeEvents: selectedSubDex == 'event_dex' ? true : includeEvents,
        eventRegions: eventRegions,
        eventCategories: eventCategories,
        eventTypes: eventTypes,
        eventViewMode: eventViewMode,
        specialGames: specialGames,
        isShinyDex: isShinyDex,
      );
      return widget.provider.getPokemonListForDex(previewDex).length;
    } catch (_) {
      return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;
    final cs = Theme.of(context).colorScheme;
    final previewCount = _computePreviewEntryCount();
    final ctaLabel = previewCount > 0
        ? t.create_dex_with_count.replaceAll('{count}', '$previewCount')
        : t.create_dex_btn;

    return Padding(
      padding: EdgeInsets.only(
        bottom: bottomPadding,
        left: 16,
        right: 16,
        top: 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t.create_dex_title,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (previewCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      t.dex_entries_count.replaceAll('{count}', '$previewCount'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              t.choose_generation,
              style: TextStyle(color: Theme.of(context).hintColor),
            ),
            const SizedBox(height: 16),
            _buildGenerationSelector(),
            const SizedBox(height: 16),
            _buildDexDropdown(),
            TextField(
              controller: nameController,
              decoration: InputDecoration(
                labelText: t.create_dex_hint,
                filled: true,
                fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.3),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                prefixIcon: const Icon(Icons.edit),
              ),
            ),
            const SizedBox(height: 16),
            _buildSettingsToggles(),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              secondary: const Icon(Icons.upload_file),
              title: Text(t.create_dex_import_after_toggle),
              subtitle: Text(t.create_dex_import_after_sub),
              value: _importAfterCreate,
              onChanged: (val) => setState(() => _importAfterCreate = val),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                key: _saveKey,
                style: ElevatedButton.styleFrom(
                  backgroundColor: cs.primary,
                  foregroundColor: cs.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _createDex,
                child: Text(
                  ctaLabel,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}
