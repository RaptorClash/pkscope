import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../models/pokemon.dart';
import '../../../models/shiny_hunt.dart';
import '../../../providers/dex_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/shiny_hunt_provider.dart';
import '../../../utils/dex_logic_helper.dart';
import '../../../i18n/strings.g.dart';
import '../../../widgets/universal_poke_image.dart';

class RecordPhaseDialog extends StatefulWidget {
  final ShinyHunt hunt;

  const RecordPhaseDialog({super.key, required this.hunt});

  @override
  State<RecordPhaseDialog> createState() => _RecordPhaseDialogState();
}

class _RecordPhaseDialogState extends State<RecordPhaseDialog> {
  final TextEditingController _pokemonNameController = TextEditingController();
  int? _selectedPokemonId;
  String? _selectedPokemonName;

  String? _selectedTargetForm;
  bool _removeFromTargetForms = true;

  bool _syncToDex = false;
  String? _selectedDexId;
  bool _isSubmitting = false;

  Future<void> _handleSubmit(
    DexProvider dexProvider,
    String? effectiveDexId,
    bool effectiveSyncToDex,
  ) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final huntProvider = Provider.of<ShinyHuntProvider>(context, listen: false);
      final bool isTargetSpecies = _selectedPokemonId == null ||
          _selectedPokemonId == widget.hunt.pokemonId;
      final String? effectiveForm =
          isTargetSpecies ? _selectedTargetForm : null;
      await huntProvider.recordPhaseShiny(
        widget.hunt.id,
        caughtPokemonId: _selectedPokemonId,
        caughtPokemonName:
            _selectedPokemonName ?? _pokemonNameController.text.trim(),
        caughtFormName: effectiveForm,
        removeFromTargetForms:
            effectiveForm != null && _removeFromTargetForms,
        phaseUniqueId: effectiveForm != null
            ? '${widget.hunt.pokemonId}_$effectiveForm'
            : null,
        syncToDex: effectiveSyncToDex,
        targetDexId: effectiveSyncToDex ? effectiveDexId : null,
        dexProvider: dexProvider,
      );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      debugPrint('RecordPhaseDialog submit error: $e');
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _selectedDexId = widget.hunt.targetDexId;
    if (widget.hunt.targetForms.length > 1) {
      _selectedTargetForm = widget.hunt.targetForms.first;
      _selectedPokemonId = widget.hunt.pokemonId;
      _selectedPokemonName = widget.hunt.pokemonName;
      _pokemonNameController.text = widget.hunt.pokemonName;
    }
  }

  @override
  void dispose() {
    _pokemonNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Translations tr = t;
    try {
      tr = Translations.of(context);
    } catch (_) {}
    final dexProvider = Provider.of<DexProvider>(context);
    final userDexes = dexProvider.userDexes;
    final allPokemon = dexProvider.allPokemon;
    String pokeLang = LocaleSettings.currentLocale.languageCode;
    try {
      final sp = Provider.of<SettingsProvider?>(context);
      if (sp != null) {
        final l = sp.effectivePokemonLanguage;
        if (l.isNotEmpty) pokeLang = l;
      }
    } catch (_) {}
    final effectiveDexId = userDexes.any((d) => d.id == _selectedDexId)
        ? _selectedDexId
        : (userDexes.isNotEmpty ? userDexes.first.id : null);
    final bool hasValidPokemon = _selectedPokemonId != null;
    final bool effectiveSyncToDex = hasValidPokemon && _syncToDex;

    final theme = Theme.of(context);

    return PopScope(
      canPop: !_isSubmitting,
      child: Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 600),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.history_toggle_off, color: Colors.blueAccent, size: 28),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr.shiny_hunt_phase_dialog_title,
                        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  tr.shiny_hunt_phase_summary_hint
                      .replaceAll('{phase}', '${widget.hunt.phase}')
                      .replaceAll('{encounters}', '${widget.hunt.currentEncounters}'),
                  style: theme.textTheme.bodyMedium?.copyWith(color: Colors.grey.shade600),
                ),
                const SizedBox(height: 16),

                // Pokémon-Suche / Autocomplete
                Autocomplete<Pokemon>(
                  initialValue: TextEditingValue(text: _pokemonNameController.text),
                  displayStringForOption: (option) => option.getName(pokeLang),
                  optionsBuilder: (textEditingValue) {
                    final query = textEditingValue.text.trim().toLowerCase();
                    if (query.isEmpty) return const Iterable<Pokemon>.empty();
                    return allPokemon.where((p) {
                      final de = p.nameDe.toLowerCase();
                      final en = p.nameEn.toLowerCase();
                      final id = p.id.toString();
                      final matchMulti = p.names.values.any((n) => n.toLowerCase().contains(query));
                      return matchMulti || de.contains(query) || en.contains(query) || id == query;
                    }).take(10);
                  },
                  onSelected: (selection) {
                    setState(() {
                      _selectedPokemonId = selection.id;
                      _selectedPokemonName = selection.getName(pokeLang);
                      _pokemonNameController.text = _selectedPokemonName!;
                      if (selection.id != widget.hunt.pokemonId) {
                        _selectedTargetForm = null;
                      }
                    });
                  },
                  fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                    return TextField(
                      controller: controller,
                      focusNode: focusNode,
                      decoration: InputDecoration(
                        labelText: tr.shiny_hunt_phase_pokemon_name,
                        hintText: tr.shiny_hunt_phase_pokemon_hint,
                        border: const OutlineInputBorder(),
                        prefixIcon: _selectedPokemonId != null
                            ? Padding(
                                padding: const EdgeInsets.all(6.0),
                                child: UniversalPokeImage(
                                  imageUrl: 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/shiny/$_selectedPokemonId.png',
                                  width: 32,
                                  height: 32,
                                ),
                              )
                            : const Icon(Icons.search),
                      ),
                      onChanged: (val) {
                        if (val.trim() != (_selectedPokemonName?.trim() ?? '')) {
                          setState(() {
                            _selectedPokemonId = null;
                            _syncToDex = false;
                            _selectedPokemonName = val;
                          });
                        } else {
                          _selectedPokemonName = val;
                        }
                      },
                    );
                  },
                ),
                const SizedBox(height: 16),

                // Sammel-Hunt: gefangene Ziel-Form abhaken
                if (widget.hunt.targetForms.length > 1 &&
                    (_selectedPokemonId == null || _selectedPokemonId == widget.hunt.pokemonId)) ...[
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _selectedTargetForm != null &&
                            widget.hunt.targetForms.contains(_selectedTargetForm)
                        ? _selectedTargetForm
                        : null,
                    decoration: InputDecoration(
                      labelText: tr.shiny_hunt_phase_form_label,
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(tr.shiny_hunt_gender_any),
                      ),
                      ...widget.hunt.targetForms.map((formName) {
                        return DropdownMenuItem<String?>(
                          value: formName,
                          child: Text(DexLogicHelper.getFormDisplayName(formName)),
                        );
                      }),
                    ],
                    onChanged: (val) => setState(() => _selectedTargetForm = val),
                  ),
                  if (_selectedTargetForm != null)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _removeFromTargetForms,
                      onChanged: (val) => setState(() => _removeFromTargetForms = val ?? true),
                      title: Text(
                        tr.shiny_hunt_phase_form_remove,
                        style: const TextStyle(fontSize: 13),
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                  const SizedBox(height: 8),
                ],

                // Dex-Sync Checkbox & Dropdown
                if (userDexes.isNotEmpty) ...[
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: effectiveSyncToDex,
                    onChanged: (!hasValidPokemon || _isSubmitting)
                        ? null
                        : (val) => setState(() => _syncToDex = val ?? false),
                    title: Text(tr.shiny_hunt_save_phase_to_dex),
                    subtitle: !hasValidPokemon
                        ? Text(
                            tr.shiny_hunt_phase_select_pokemon_for_dex,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          )
                        : null,
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                  if (effectiveSyncToDex) ...[
                    DropdownButtonFormField<String>(
                      initialValue: effectiveDexId,
                      decoration: InputDecoration(
                        labelText: tr.shiny_hunt_target_dex,
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      items: userDexes.map((d) {
                        return DropdownMenuItem<String>(
                          value: d.id,
                          child: Text(d.title),
                        );
                      }).toList(),
                      onChanged: _isSubmitting
                          ? null
                          : (val) => setState(() => _selectedDexId = val),
                    ),
                    const SizedBox(height: 16),
                  ],
                ],

                // Aktionen
                Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: _isSubmitting
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: Text(tr.cancel),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blueAccent,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _isSubmitting
                          ? null
                          : () => _handleSubmit(
                                dexProvider,
                                effectiveDexId,
                                effectiveSyncToDex,
                              ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(tr.confirm),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}
