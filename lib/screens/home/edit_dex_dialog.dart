import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/models.dart' show SpecialGameHelper;
import '../../data/dex_groups_data.dart';
import '../../widgets/event_dex/event_filter_chips_section.dart';
import '../../widgets/special_dex/special_games_filter_chips_section.dart';
import '../../i18n/strings.g.dart';
import '../../models/user_dex.dart';
import '../../providers/dex_provider.dart';
import '../../theme/pkscope_theme_builder.dart';
import 'widgets/dex_sync_links_section.dart';

class EditDexDialog extends StatefulWidget {
  final DexProvider provider;
  final UserDex dex;

  const EditDexDialog({super.key, required this.provider, required this.dex});

  @override
  State<EditDexDialog> createState() => _EditDexDialogState();
}

class _EditDexDialogState extends State<EditDexDialog> {
  late TextEditingController nameController;
  late bool includeGenders;
  late bool includeTrades;
  late bool includeGifts;
  late bool includeGlitch;
  late bool includeUnderleveled;
  late bool includeEvents;
  late List<String> eventRegions;
  late List<String> eventCategories;
  late List<String> eventTypes;
  late String eventViewMode;
  late List<String> specialGames;
  late bool includeRegional;
  late bool includeMega;
  late bool includeGMax;
  late bool includeOther;
  late bool isShinyDex;
  late Map<String, bool> features;
  late List<DexSyncLink> syncLinks;
  late Set<String> bidirectionalTargetIds;
  late List<DexSyncLink> _initialSyncLinks;
  late Set<String> _initialBidirectionalTargetIds;

  @override
  void initState() {
    super.initState();
    nameController = TextEditingController(text: widget.dex.title);
    includeGenders = widget.dex.includeGenders;
    includeTrades = widget.dex.includeTrades;
    includeGifts = widget.dex.includeGifts;
    includeGlitch = widget.dex.includeGlitch;
    includeUnderleveled = widget.dex.includeUnderleveled;
    includeEvents = widget.dex.includeEvents;
    eventRegions = List<String>.from(widget.dex.eventRegions);
    eventCategories = List<String>.from(widget.dex.eventCategories);
    eventTypes = List<String>.from(widget.dex.eventTypes);
    eventViewMode = widget.dex.eventViewMode;
    specialGames = List<String>.from(widget.dex.specialGames);
    includeRegional = widget.dex.includeRegional;
    includeMega = widget.dex.includeMega;
    includeGMax = widget.dex.includeGMax;
    includeOther = widget.dex.includeOther;
    isShinyDex = widget.dex.isShinyDex;
    features = DexGroupsData.getAvailableFeatures(widget.dex.region);
    syncLinks = List<DexSyncLink>.from(widget.dex.syncLinks);
    List<UserDex> safeDexes = const [];
    try {
      safeDexes = widget.provider.userDexes;
    } catch (_) {}
    bidirectionalTargetIds = {
      for (final l in syncLinks)
        if (safeDexes.any(
          (peer) =>
              peer.id == l.targetDexId &&
              peer.syncLinks.any((rl) => rl.targetDexId == widget.dex.id),
        ))
          l.targetDexId,
    };
    _initialSyncLinks = List<DexSyncLink>.from(syncLinks);
    _initialBidirectionalTargetIds = Set<String>.from(bidirectionalTargetIds);
  }

  @override
  void dispose() {
    nameController.dispose();
    super.dispose();
  }

  int _computeCountFor(UserDex dex) {
    try {
      return widget.provider.getPokemonListForDex(dex).length;
    } catch (_) {
      return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sem = PkScopeSemanticColors.of(context);
    bool isMegaDex = widget.dex.region == 'mega_dex';
    bool isEventDex = widget.dex.region == 'event_dex';
    bool isGlitchDex = widget.dex.region == 'glitch_dex';
    bool isSpecialObtainableDex = widget.dex.region == 'trades_dex' ||
        widget.dex.region == 'gifts_dex' ||
        widget.dex.region == 'underleveled_dex';
    final originalCount = _computeCountFor(widget.dex);
    final previewCount = _computeCountFor(
      widget.dex.copyWith(
        includeGenders: includeGenders,
        includeTrades: includeTrades,
        includeGifts: includeGifts,
        includeGlitch: includeGlitch,
        includeUnderleveled: includeUnderleveled,
        includeEvents: isEventDex ? true : includeEvents,
        eventRegions: eventRegions,
        eventCategories: eventCategories,
        eventTypes: eventTypes,
        eventViewMode: eventViewMode,
        specialGames: specialGames,
        includeRegional: includeRegional,
        includeMega: isMegaDex ? true : includeMega,
        includeGMax: includeGMax,
        includeOther: includeOther,
        isShinyDex: isShinyDex,
      ),
    );
    final countBadgeText = (originalCount > 0 || previewCount > 0)
        ? (originalCount != previewCount
              ? t.dex_entries_count_diff
                    .replaceAll('{oldCount}', '$originalCount')
                    .replaceAll('{newCount}', '$previewCount')
              : t.dex_entries_count.replaceAll('{count}', '$previewCount'))
        : null;
    final saveLabel = previewCount > 0
        ? t.save_dex_with_count.replaceAll('{count}', '$previewCount')
        : t.save;

    return AlertDialog(
      title: Row(
        children: [
          Expanded(child: Text(t.edit)),
          if (countBadgeText != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                countBadgeText,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: cs.onPrimaryContainer,
                ),
              ),
            ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: InputDecoration(
                labelText: t.create_dex_hint,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                prefixIcon: const Icon(Icons.edit),
              ),
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              title: Text(t.shiny_dex),
              subtitle: isEventDex
                  ? Text(
                      t.event_dex_shiny_filter_hint,
                      style: Theme.of(context).textTheme.bodySmall,
                    )
                  : null,
              secondary: Icon(Icons.star, color: sem.shiny),
              value: isShinyDex,
              activeThumbColor: sem.shiny,
              onChanged: (val) => setState(() => isShinyDex = val),
            ),
            const Divider(height: 1),
            if (isEventDex)
              EventFilterChipsSection(
                selectedRegions: eventRegions,
                selectedCategories: eventCategories,
                selectedTypes: eventTypes,
                viewMode: eventViewMode,
                onViewModeChanged: (m) => setState(() => eventViewMode = m),
                onRegionsChanged: (v) => setState(() => eventRegions = v),
                onCategoriesChanged: (v) => setState(() => eventCategories = v),
                onTypesChanged: (v) => setState(() => eventTypes = v),
              )
            else if (isSpecialObtainableDex)
              Builder(
                builder: (context) {
                  final obtainType = widget.dex.region == 'underleveled_dex'
                      ? 'underleveled'
                      : (widget.dex.region == 'trades_dex' ? 'trade' : 'gift');
                  final availKeys =
                      SpecialGameHelper.availableGameKeysForObtainType(
                    widget.provider.specialObtainables,
                    obtainType,
                  );
                  return SpecialGamesFilterChipsSection(
                    selectedGames: specialGames,
                    availableGameKeys: availKeys.isEmpty ? null : availKeys,
                    onGamesChanged: (v) => setState(() => specialGames = v),
                  );
                },
              )
            else if (isGlitchDex)
              SwitchListTile(
                title: Text(t.include_genders),
                secondary: const Icon(Icons.wc),
                value: includeGenders,
                activeThumbColor: cs.primary,
                onChanged: (val) => setState(() => includeGenders = val),
              )
            else ...[
            SwitchListTile(
              title: Text(t.include_genders),
              secondary: const Icon(Icons.wc),
              value: includeGenders,
              activeThumbColor: cs.primary,
              onChanged: (val) => setState(() => includeGenders = val),
            ),
            const Divider(height: 1),
            SwitchListTile(
              key: const Key('edit_switch_include_trades'),
              title: Text(t.include_trades),
              secondary: const Icon(Icons.swap_horiz),
              value: includeTrades,
              activeThumbColor: cs.primary,
              onChanged: (val) => setState(() => includeTrades = val),
            ),
            const Divider(height: 1),
            KeyedSubtree(
              child: SwitchListTile(
                key: const Key('edit_switch_include_gifts'),
                title: Text(t.include_gifts),
                secondary: const Icon(Icons.card_giftcard),
                value: includeGifts,
                activeThumbColor: cs.primary,
                onChanged: (val) => setState(() => includeGifts = val),
              ),
            ),
            const Divider(height: 1),
            SwitchListTile(
              key: const Key('edit_switch_include_glitch'),
              title: Text(t.include_glitch),
              secondary: const Icon(Icons.bug_report),
              value: includeGlitch,
              activeThumbColor: cs.primary,
              onChanged: (val) => setState(() => includeGlitch = val),
            ),
            const Divider(height: 1),
            SwitchListTile(
              key: const Key('edit_switch_include_underleveled'),
              title: Text(t.include_underleveled),
              secondary: const Icon(Icons.trending_down),
              value: includeUnderleveled,
              activeThumbColor: cs.primary,
              onChanged: (val) => setState(() => includeUnderleveled = val),
            ),
            const Divider(height: 1),
            if (widget.dex.region != 'event_dex')
              SwitchListTile(
                key: const Key('edit_switch_include_events'),
                title: Text(t.event_dex_include_events),
                secondary: const Icon(Icons.event_available),
                value: includeEvents,
                activeThumbColor: cs.primary,
                onChanged: (val) => setState(() => includeEvents = val),
              ),
            if (widget.dex.region == 'event_dex' || includeEvents)
              EventFilterChipsSection(
                selectedRegions: eventRegions,
                selectedCategories: eventCategories,
                selectedTypes: eventTypes,
                viewMode: widget.dex.region == 'event_dex' ? eventViewMode : null,
                onViewModeChanged: widget.dex.region == 'event_dex'
                    ? (m) => setState(() => eventViewMode = m)
                    : null,
                onRegionsChanged: (v) => setState(() => eventRegions = v),
                onCategoriesChanged: (v) => setState(() => eventCategories = v),
                onTypesChanged: (v) => setState(() => eventTypes = v),
              ),
            const Divider(height: 1),
            ExpansionTile(
              leading: const Icon(Icons.auto_awesome),
              title: Text(t.include_forms),
              children: [
                CheckboxListTile(
                  title: Text(t.form_regional_short),
                  value: includeRegional,
                  activeColor: cs.primary,
                  enabled: (features['regional'] ?? false),
                  onChanged: (features['regional'] ?? false)
                      ? (val) => setState(() => includeRegional = val ?? false)
                      : null,
                ),
                CheckboxListTile(
                  title: Text(t.form_mega),
                  value: isMegaDex ? true : includeMega,
                  activeColor: cs.primary,
                  enabled: !isMegaDex && (features['mega'] ?? false),
                  onChanged: (!isMegaDex && (features['mega'] ?? false))
                      ? (val) => setState(() => includeMega = val ?? false)
                      : null,
                ),
                CheckboxListTile(
                  title: Text(t.form_gmax),
                  value: includeGMax,
                  activeColor: cs.primary,
                  enabled: (features['gmax'] ?? false),
                  onChanged: (features['gmax'] ?? false)
                      ? (val) => setState(() => includeGMax = val ?? false)
                      : null,
                ),
                CheckboxListTile(
                  title: Text(t.form_other_short),
                  value: includeOther,
                  activeColor: cs.primary,
                  enabled: (features['other'] ?? false),
                  onChanged: (features['other'] ?? false)
                      ? (val) => setState(() => includeOther = val ?? false)
                      : null,
                ),
              ],
            ),
            ],
            const Divider(height: 1),
            DexSyncLinksSection(
              dex: widget.dex,
              provider: widget.provider,
              links: syncLinks,
              bidirectionalTargetIds: bidirectionalTargetIds,
              onLinksChanged: (next) => setState(() => syncLinks = next),
              onBidirectionalChanged: (next) =>
                  setState(() => bidirectionalTargetIds = next),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        ElevatedButton(
          onPressed: () {
            if (nameController.text.isNotEmpty) {
              final title = nameController.text;
              final linksChanged = syncLinks.length != _initialSyncLinks.length ||
                  !List.generate(
                    syncLinks.length,
                    (i) => syncLinks[i] == _initialSyncLinks[i],
                  ).every((e) => e);
              final bidirChanged = bidirectionalTargetIds.length !=
                      _initialBidirectionalTargetIds.length ||
                  !bidirectionalTargetIds.containsAll(
                    _initialBidirectionalTargetIds,
                  );
              final shouldUpdateLinks = linksChanged || bidirChanged;
              final linksToSave = List<DexSyncLink>.from(syncLinks);
              final bidirToSave = Set<String>.from(bidirectionalTargetIds);

              Future<void> saveChanges() async {
                await widget.provider.updateDex(
                  widget.dex.id,
                  title,
                  includeGenders,
                  includeRegional,
                  includeMega,
                  includeGMax,
                  includeOther,
                  isShinyDex,
                  includeTrades: includeTrades,
                  includeGifts: includeGifts,
                  includeGlitch: includeGlitch,
                  includeUnderleveled: includeUnderleveled,
                  includeEvents:
                      widget.dex.region == 'event_dex' ? true : includeEvents,
                  eventRegions: eventRegions,
                  eventCategories: eventCategories,
                  eventTypes: eventTypes,
                  eventViewMode: eventViewMode,
                  specialGames: specialGames,
                );
                if (shouldUpdateLinks) {
                  await widget.provider.updateDexSyncLinks(
                    widget.dex.id,
                    linksToSave,
                    bidirectionalTargetIds: bidirToSave,
                  );
                }
              }

              unawaited(saveChanges());
              Navigator.pop(context);
            }
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: cs.primary,
            foregroundColor: cs.onPrimary,
          ),
          child: Text(saveLabel),
        ),
      ],
    );
  }
}
