import 'package:material_ui/material_ui.dart';
import 'package:pkscope_core/pkscope_core.dart' show FormOddsCategory, ShinyTargetOddsHelper;
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../../models/pokemon.dart';
import '../../../models/shiny_hunt.dart';
import '../../../providers/dex_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../providers/shiny_hunt_provider.dart';
import '../../../utils/shiny_hunt_odds_helper.dart';
import '../../../utils/shiny_hunt_sprite_helper.dart';
import '../../../utils/shiny_logic_helper.dart';
import '../../../utils/dex_logic_helper.dart';
import '../../../services/database_service.dart';
import '../../../services/shiny_lock_service.dart';
import '../../../i18n/strings.g.dart';
import '../../../widgets/shiny_hunt_sprite.dart';
import '../../../widgets/universal_poke_image.dart';
import '../../../models/tutorial_step.dart';
import '../../../widgets/tutorial/tutorial_overlay.dart';
import '../../../providers/tutorial_provider.dart';
import 'widgets/hunt_game_method_selector.dart';

class CreateEditHuntDialog extends StatefulWidget {
  final ShinyHunt? existingHunt;
  final int? initialPokemonId;
  final String? initialPokemonName;
  final int? initialFormId;
  final String? initialGame;
  final double? initialGeneration;
  final String? initialMethod;
  final double? initialBaseOdds;
  final int? initialSpawns;
  final String? initialDexId;
  final String? initialUniqueId;

  const CreateEditHuntDialog({
    super.key,
    this.existingHunt,
    this.initialPokemonId,
    this.initialPokemonName,
    this.initialFormId,
    this.initialGame,
    this.initialGeneration,
    this.initialMethod,
    this.initialBaseOdds,
    this.initialSpawns,
    this.initialDexId,
    this.initialUniqueId,
  });

  @override
  State<CreateEditHuntDialog> createState() => _CreateEditHuntDialogState();
}

class _GameOption {
  final String name;
  final double generation;
  final String label;

  const _GameOption({
    required this.name,
    required this.generation,
    required this.label,
  });
}

class _CreateEditHuntDialogState extends State<CreateEditHuntDialog> {
  final _formKey = GlobalKey<FormState>();
  final GlobalKey _pokemonSectionKey = GlobalKey();
  final GlobalKey _gameMethodSectionKey = GlobalKey();
  final GlobalKey _paramsSectionKey = GlobalKey();
  final GlobalKey _saveBtnKey = GlobalKey();

  static String _localizedGameLabel(String name) => switch (name) {
    'Rot / Blau / Gelb' => t.hunt_game_gen1,
    'Gold / Silber / Kristall' => t.hunt_game_gen2,
    'Rubin / Saphir / Smaragd' => t.hunt_game_gen3_rse,
    'Feuerrot / Blattgrün' => t.hunt_game_gen3_frlg,
    'Diamant / Perl / Platin' => t.hunt_game_gen4_dppt,
    'HeartGold / SoulSilver' => t.hunt_game_gen4_hgss,
    'Strahlender Diamant / Leuchtende Perle' => t.hunt_game_gen4_bdsp,
    'Schwarz / Weiß' => t.hunt_game_gen5_bw,
    'Schwarz 2 / Weiß 2' => t.hunt_game_gen5_bw2,
    'X / Y' => t.hunt_game_gen6_xy,
    'Omega Rubin / Alpha Saphir' => t.hunt_game_gen6_oras,
    'Sonne / Mond' => t.hunt_game_gen7_sm,
    'Ultra Sonne / Ultra Mond' => t.hunt_game_gen7_usum,
    "Let's Go, Pikachu! / Evoli!" => t.hunt_game_gen75_lgpe,
    'Schwert / Schild' => t.hunt_game_gen8_swsh,
    'Legenden: Arceus' => t.hunt_game_gen85_pla,
    'Karmesin / Purpur' => t.hunt_game_gen9_sv,
    'Legenden: Z-A' => t.hunt_game_gen95_plza,
    _ => name,
  };

  static const List<_GameOption> _allGames = [
    _GameOption(name: 'Rot / Blau / Gelb', generation: 1.0, label: 'Gen 1: Rot / Blau / Gelb'),
    _GameOption(name: 'Gold / Silber / Kristall', generation: 2.0, label: 'Gen 2: Gold / Silber / Kristall'),
    _GameOption(name: 'Rubin / Saphir / Smaragd', generation: 3.0, label: 'Gen 3: Rubin / Saphir / Smaragd'),
    _GameOption(name: 'Feuerrot / Blattgrün', generation: 3.0, label: 'Gen 3: Feuerrot / Blattgrün'),
    _GameOption(name: 'Diamant / Perl / Platin', generation: 4.0, label: 'Gen 4: Diamant / Perl / Platin'),
    _GameOption(name: 'HeartGold / SoulSilver', generation: 4.0, label: 'Gen 4: HeartGold / SoulSilver'),
    _GameOption(name: 'Strahlender Diamant / Leuchtende Perle', generation: 4.0, label: 'Gen 4 Remake: SD / LP (BDSP)'),
    _GameOption(name: 'Schwarz / Weiß', generation: 5.0, label: 'Gen 5: Schwarz / Weiß'),
    _GameOption(name: 'Schwarz 2 / Weiß 2', generation: 5.0, label: 'Gen 5: Schwarz 2 / Weiß 2'),
    _GameOption(name: 'X / Y', generation: 6.0, label: 'Gen 6: X / Y'),
    _GameOption(name: 'Omega Rubin / Alpha Saphir', generation: 6.0, label: 'Gen 6: Omega Rubin / Alpha Saphir'),
    _GameOption(name: 'Sonne / Mond', generation: 7.0, label: 'Gen 7: Sonne / Mond'),
    _GameOption(name: 'Ultra Sonne / Ultra Mond', generation: 7.0, label: 'Gen 7: Ultra Sonne / Ultra Mond'),
    _GameOption(name: "Let's Go, Pikachu! / Evoli!", generation: 7.5, label: "Gen 7.5: Let's Go"),
    _GameOption(name: 'Schwert / Schild', generation: 8.0, label: 'Gen 8: Schwert / Schild'),
    _GameOption(name: 'Legenden: Arceus', generation: 8.5, label: 'Gen 8.5: Legenden: Arceus'),
    _GameOption(name: 'Karmesin / Purpur', generation: 9.0, label: 'Gen 9: Karmesin / Purpur'),
    _GameOption(name: 'Legenden: Z-A', generation: 9.5, label: 'Gen 9.5: Legenden: Z-A'),
  ];

  static double _getMinGenForPokemon(int id) {
    if (id <= 151) return 1.0;
    if (id <= 251) return 2.0;
    if (id <= 386) return 3.0;
    if (id <= 493) return 4.0;
    if (id <= 649) return 5.0;
    if (id <= 721) return 6.0;
    if (id <= 809) return 7.0;
    if (id <= 905) return 8.0;
    return 9.0;
  }

  static bool _isGameAvailableForPokemon(_GameOption game, int? pokemonId) {
    if (pokemonId == null) return true;
    final minGen = _getMinGenForPokemon(pokemonId);
    if (game.generation < minGen) return false;
    if (game.generation == 7.5 || game.name.contains("Let's Go")) {
      return pokemonId <= 151 || pokemonId == 808 || pokemonId == 809;
    }
    if (ShinyHuntOddsHelper.isBDSP(game.name)) {
      return pokemonId <= 493;
    }
    if (game.generation == 8.5 || game.name.contains('Arceus')) {
      return pokemonId <= 905;
    }
    return true;
  }

  List<_GameOption> get _availableGames =>
      _allGames.where((g) => _isGameAvailableForPokemon(g, _pokemonId)).toList();

  late TextEditingController _titleController;
  late TextEditingController _customOddsController;
  late TextEditingController _spawnsController;
  late TextEditingController _stepController;
  late TextEditingController _customFormOddsController;

  int? _pokemonId;
  String _pokemonName = '';
  int? _pokemonFormId;
  String? _selectedHuntingType;
  String? _targetGender; // null = any, 'male', 'female'
  bool _useCuteCharm = false;
  List<String> _targetForms = [];
  bool _isCollectionMode = false;
  bool _didPrefillTargetFromUniqueId = false;

  String? _selectedDexId;
  String? _targetUniqueId;

  late String _selectedGame;
  late double _generation;
  bool _showGameSelector = false;

  String? _selectedMethod;
  bool _hasShinyCharm = false;
  bool _isChainPrepared = false;
  double _baseOdds = 4096.0;
  int _spawnsPerEncounter = 1;
  int _incrementStep = 1;

  List<ShinyMethodPreset> _availablePresets = [];
  bool _isInitialDexChecked = false;
  List<String> _shinyCategories = [];
  Map<String, Map<String, List<String>>>? _encounters;

  Future<void> _loadPokemonMetadata(int pokeId) async {
    try {
      final cats = await DatabaseService.instance.getShinyCategories(pokeId);
      final encs = await DatabaseService.instance.getEncounters(pokeId);
      if (mounted && _pokemonId == pokeId) {
        setState(() {
          _shinyCategories = cats;
          _encounters = encs;
          _updatePresets();
        });
      }
    } catch (_) {}
  }

  void _onPokemonSelected(int pokeId, String name) {
    setState(() {
      _pokemonId = pokeId;
      _pokemonName = name;
      DexProvider? dexProvider;
      try {
        dexProvider = Provider.of<DexProvider>(context, listen: false);
      } catch (_) {}
      final forms = dexProvider?.allPokemon.where((p) => p.id == pokeId).firstOrNull?.forms ?? [];
      _pokemonFormId = forms.isNotEmpty
          ? (forms.first.imageId > 0 ? forms.first.imageId : pokeId)
          : pokeId;

      final form = forms.firstOrNull;
      if (form != null) {
        _targetUniqueId = '${pokeId}_${form.name}';
      } else {
        _targetUniqueId = '${pokeId}_normal';
      }
      _targetGender = null;
      _useCuteCharm = false;
      _targetForms = [];
      _isCollectionMode = false;
      _customFormOddsController.clear();
      _didPrefillTargetFromUniqueId = true;

      final games = _availableGames;
      if (!games.any((g) => g.name == _selectedGame)) {
        final fallbackGame = games.isNotEmpty ? games.first : _allGames.last;
        _selectedGame = fallbackGame.name;
        _generation = fallbackGame.generation;
      }
      _updatePresets();
      _titleController.text = _generateSuggestedTitle(forms: forms);
    });
    _loadPokemonMetadata(pokeId);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialDexChecked) {
      _isInitialDexChecked = true;
      if (_selectedDexId == null && widget.existingHunt == null && widget.initialDexId == null) {
        final dexProvider = Provider.of<DexProvider>(context, listen: false);
        if (dexProvider.userDexes.isNotEmpty) {
          final shinyDex = dexProvider.userDexes.where((d) => d.isShinyDex).firstOrNull;
          _selectedDexId = (shinyDex ?? dexProvider.userDexes.first).id;
        }
      }
      if (_selectedDexId != null &&
          widget.existingHunt == null &&
          widget.initialGame == null &&
          widget.initialGeneration == null) {
        final dexProvider = Provider.of<DexProvider>(context, listen: false);
        final dex = dexProvider.userDexes.where((d) => d.id == _selectedDexId).firstOrNull;
        if (dex != null) {
          final ctx = ShinyHuntOddsHelper.getDexGameContext(dex.region);
          if (ctx.isRegional) {
            _selectedGame = ctx.defaultGame;
            _generation = ctx.defaultGeneration;
            _showGameSelector = false;
          } else {
            _showGameSelector = true;
          }
        }
      }
      if (!ShinyHuntOddsHelper.gameHasShinyCharm(_selectedGame, _generation)) {
        _hasShinyCharm = false;
      }

      // Ensure _selectedGame is available for _pokemonId
      final games = _availableGames;
      if (games.isNotEmpty && !games.any((g) => g.name == _selectedGame)) {
        final fallback = games.first;
        _selectedGame = fallback.name;
        _generation = fallback.generation;
      }

      if (_pokemonId != null && (_pokemonFormId == null || _pokemonFormId == 0)) {
        final dexProvider = Provider.of<DexProvider>(context, listen: false);
        final forms = dexProvider.allPokemon.where((p) => p.id == _pokemonId).firstOrNull?.forms ?? [];
        if (forms.isNotEmpty) {
          _pokemonFormId = forms.first.imageId > 0 ? forms.first.imageId : _pokemonId;
        }
      }

      if (_pokemonId != null && (_targetUniqueId == null || _targetUniqueId!.isEmpty)) {
        final dexProvider = Provider.of<DexProvider>(context, listen: false);
        final forms = dexProvider.allPokemon.where((p) => p.id == _pokemonId).firstOrNull?.forms ?? [];
        final matched = forms.where((f) => (f.imageId > 0 ? f.imageId : _pokemonId!) == _pokemonFormId).firstOrNull ?? forms.firstOrNull;
        if (matched != null) {
          _targetUniqueId = '${_pokemonId}_${matched.name}';
        } else {
          _targetUniqueId = '${_pokemonId}_normal';
        }
      }

      if (!_didPrefillTargetFromUniqueId && widget.existingHunt == null && _pokemonId != null) {
        _didPrefillTargetFromUniqueId = true;
        _prefillTargetFromUniqueId(Provider.of<DexProvider>(context, listen: false));
      }

      _updatePresets();

      if (_availablePresets.isNotEmpty && widget.initialMethod == null && widget.existingHunt == null) {
        _selectedMethod = _availablePresets.first.name;
        _baseOdds = _availablePresets.first.effectiveOdds(_hasShinyCharm);
        _spawnsPerEncounter = _availablePresets.first.defaultSpawns;
        _customOddsController.text = _formatOddsNumber(_baseOdds);
        _spawnsController.text = _spawnsPerEncounter.toString();
        _titleController.text = _generateSuggestedTitle();
      }
    }
  }

  @override
  void initState() {
    super.initState();

    _titleController = TextEditingController();
    _customOddsController = TextEditingController();
    _spawnsController = TextEditingController();
    _stepController = TextEditingController();
    _customFormOddsController = TextEditingController();

    final hunt = widget.existingHunt;
    if (hunt != null) {
      _pokemonId = hunt.pokemonId;
      _pokemonName = hunt.pokemonName;
      _pokemonFormId = hunt.pokemonFormId;
      _selectedHuntingType = hunt.huntingType;
      _selectedDexId = hunt.targetDexId;
      _targetUniqueId = hunt.targetUniqueId;
      _selectedGame = hunt.game;
      _generation = hunt.generation;
      _selectedMethod = hunt.method;
      _hasShinyCharm = hunt.hasShinyCharm;
      _isChainPrepared = hunt.isChainPrepared;
      _baseOdds = hunt.baseOdds;
      _spawnsPerEncounter = hunt.spawnsPerEncounter;
      _incrementStep = hunt.incrementStep;
      _targetGender = hunt.targetGender;
      _useCuteCharm = hunt.useCuteCharm;
      _targetForms = List<String>.from(hunt.targetForms);
      _isCollectionMode = hunt.targetForms.length > 1;
      if (hunt.customFormProbability != null) {
        final pct = hunt.customFormProbability! * 100.0;
        _customFormOddsController.text = pct == pct.roundToDouble()
            ? pct.toInt().toString()
            : pct.toStringAsFixed(2);
      }
      _didPrefillTargetFromUniqueId = true;
      _showGameSelector = true;
      _loadPokemonMetadata(_pokemonId!);
    } else {
      _pokemonId = widget.initialPokemonId;
      _pokemonName = widget.initialPokemonName ?? '';
      _pokemonFormId = widget.initialFormId;
      _selectedHuntingType = null;
      _selectedDexId = widget.initialDexId;
      _targetUniqueId = widget.initialUniqueId;

      if (widget.initialGame != null) {
        _selectedGame = widget.initialGame!;
        _generation = widget.initialGeneration ?? 9.0;
        _showGameSelector = false;
      } else if (widget.initialGeneration != null) {
        _generation = widget.initialGeneration!;
        _selectedGame = _defaultGameForGen(_generation);
        _showGameSelector = false;
      } else if (_selectedDexId != null) {
        // Smart Regionaldex Erkennung (falls Dex-Key direkt übergeben wurde)
        final ctx = ShinyHuntOddsHelper.getDexGameContext(_selectedDexId!);
        if (ctx.isRegional) {
          _selectedGame = ctx.defaultGame;
          _generation = ctx.defaultGeneration;
          _showGameSelector = false;
        } else {
          _selectedGame = 'Karmesin / Purpur';
          _generation = 9.0;
          _showGameSelector = true;
        }
      } else {
        _selectedGame = 'Karmesin / Purpur';
        _generation = 9.0;
        _showGameSelector = true;
      }

      // Check if _selectedGame is valid for _pokemonId
      if (_pokemonId != null) {
        final games = _availableGames;
        if (games.isNotEmpty && !games.any((g) => g.name == _selectedGame)) {
          _selectedGame = games.first.name;
          _generation = games.first.generation;
        }
        _loadPokemonMetadata(_pokemonId!);
      }

      _hasShinyCharm = false;
      _incrementStep = 1;
      _updatePresets();

      if (widget.initialMethod != null) {
        _selectedMethod = widget.initialMethod!;
        final matchPreset = _availablePresets
            .where((p) => p.name.toLowerCase() == widget.initialMethod!.toLowerCase())
            .firstOrNull;
        if (matchPreset != null) {
          _baseOdds = widget.initialBaseOdds ?? matchPreset.effectiveOdds(_hasShinyCharm);
          _spawnsPerEncounter = widget.initialSpawns ?? matchPreset.defaultSpawns;
        } else {
          _baseOdds = widget.initialBaseOdds ?? 4096.0;
          _spawnsPerEncounter = widget.initialSpawns ?? 1;
        }
      } else if (_availablePresets.isNotEmpty) {
        _selectedMethod = _availablePresets.first.name;
        _baseOdds = _availablePresets.first.effectiveOdds(_hasShinyCharm);
        _spawnsPerEncounter = _availablePresets.first.defaultSpawns;
      } else {
        _selectedMethod = 'Standard Wild';
        _baseOdds = 4096.0;
        _spawnsPerEncounter = 1;
      }
    }

    _titleController.text = hunt?.title ?? _generateSuggestedTitle();
    _customOddsController.text = _formatOddsNumber(_baseOdds);
    _spawnsController.text = _spawnsPerEncounter.toString();
    _stepController.text = _incrementStep.toString();

    _updatePresets();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      TutorialProvider? tut;
      try {
        tut = Provider.of<TutorialProvider>(context, listen: false);
      } catch (_) {}
      if (tut != null && !tut.hasSeenFeature('create_hunt_dialog')) {
        TutorialOverlay.show(
          context,
          TutorialFeature(
            id: 'create_hunt_dialog',
            nameKey: 'tutorial_hunt_pokemon_title',
            steps: [
              TutorialStep(
                targetKey: _pokemonSectionKey,
                titleKey: 'tutorial_hunt_pokemon_title',
                textKey: 'tutorial_hunt_pokemon_text',
              ),
              TutorialStep(
                targetKey: _gameMethodSectionKey,
                titleKey: 'tutorial_hunt_game_method_title',
                textKey: 'tutorial_hunt_game_method_text',
              ),
              TutorialStep(
                targetKey: _paramsSectionKey,
                titleKey: 'tutorial_hunt_params_title',
                textKey: 'tutorial_hunt_params_text',
              ),
              TutorialStep(
                targetKey: _saveBtnKey,
                titleKey: 'tutorial_hunt_save_title',
                textKey: 'tutorial_hunt_save_text',
              ),
            ],
          ),
          () => tut?.markFeatureAsSeen('create_hunt_dialog'),
        );
      }
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _customOddsController.dispose();
    _spawnsController.dispose();
    _stepController.dispose();
    _customFormOddsController.dispose();
    super.dispose();
  }

  String _effectiveHuntingTypeForCalc() {
    return (_selectedHuntingType == null || _selectedHuntingType == 'auto')
        ? ShinyHuntOddsHelper.inferHuntingTypeFromMethod(_selectedMethod ?? '')
        : _selectedHuntingType!;
  }

  double? _parsedCustomFormProbability() {
    final raw = _customFormOddsController.text.trim().replaceAll(',', '.');
    if (raw.isEmpty) return null;
    final pct = double.tryParse(raw);
    if (pct == null || !pct.isFinite || pct <= 0.0 || pct > 100.0) return null;
    return pct / 100.0;
  }

  void _prefillTargetFromUniqueId(DexProvider dexProvider) {
    final uid = widget.initialUniqueId?.trim();
    if (uid == null || uid.isEmpty || _pokemonId == null) return;
    final pokemon = dexProvider.allPokemon.where((p) => p.id == _pokemonId).firstOrNull;
    if (pokemon == null) return;
    final prefix = '${_pokemonId}_';
    if (!uid.startsWith(prefix)) return;
    final suffix = uid.substring(prefix.length).toLowerCase();

    if (suffix == 'f' || suffix == 'female') {
      if (pokemon.genderRate >= 1 && pokemon.genderRate <= 7) {
        _targetGender = 'female';
      }
      return;
    }
    if (suffix == 'm' || suffix == 'male') {
      if (pokemon.genderRate >= 1 && pokemon.genderRate <= 7) {
        _targetGender = 'male';
      }
      return;
    }
    if (suffix == 'normal') {
      final linkedDex = _selectedDexId != null
          ? dexProvider.userDexes.where((d) => d.id == _selectedDexId).firstOrNull
          : null;
      if (linkedDex != null &&
          linkedDex.includeGenders &&
          pokemon.hasGenderDifferences &&
          pokemon.genderRate >= 1 &&
          pokemon.genderRate <= 7) {
        _targetGender = 'male';
      }
      return;
    }
    final matchingForm = pokemon.forms
        .where((f) => f.name.toLowerCase() == suffix)
        .firstOrNull;
    if (matchingForm != null && matchingForm.name.toLowerCase() != 'normal') {
      _targetForms = [matchingForm.name];
      _isCollectionMode = false;
    }
  }

  void _syncCuteCharmEligibility(Pokemon? pokemon) {
    if (pokemon == null) {
      _useCuteCharm = false;
      return;
    }
    final applicable = ShinyTargetOddsHelper.isCuteCharmApplicable(
      genderRate: pokemon.genderRate,
      targetGender: _targetGender,
      generation: _generation,
      huntingType: _effectiveHuntingTypeForCalc(),
    );
    if (!applicable) {
      _useCuteCharm = false;
    }
  }

  String _formatOddsNumber(double odds) {
    if (odds == odds.roundToDouble()) {
      return odds.toInt().toString();
    }
    return odds.toStringAsFixed(2);
  }

  static String _defaultGameForGen(double gen) {
    if (gen == 1.0) return 'Rot / Blau / Gelb';
    if (gen == 2.0) return 'Gold / Silber / Kristall';
    if (gen == 3.0) return 'Rubin / Saphir / Smaragd';
    if (gen == 4.0) return 'Diamant / Perl / Platin';
    if (gen == 5.0) return 'Schwarz / Weiß';
    if (gen == 6.0) return 'X / Y';
    if (gen == 7.0) return 'Ultra Sonne / Ultra Mond';
    if (gen == 7.5) return "Let's Go, Pikachu! / Evoli!";
    if (gen == 8.0) return 'Schwert / Schild';
    if (gen == 8.5) return 'Legenden: Arceus';
    if (gen == 9.0) return 'Karmesin / Purpur';
    if (gen == 9.5) return 'Legenden: Z-A';
    return 'Karmesin / Purpur';
  }

  String _generateSuggestedTitle({List<PokemonForm>? forms}) {
    if (_pokemonName.isEmpty) return 'Shiny Hunt';
    String formSuffix = '';
    if (_pokemonFormId != null && _pokemonFormId != _pokemonId) {
      List<PokemonForm> formList = forms ?? [];
      if (formList.isEmpty && _pokemonId != null) {
        try {
          final dexProvider = Provider.of<DexProvider>(context, listen: false);
          formList = dexProvider.allPokemon.where((p) => p.id == _pokemonId).firstOrNull?.forms ?? [];
        } catch (_) {}
      }
      final matchedForm = formList.where((f) => (f.imageId > 0 ? f.imageId : _pokemonId) == _pokemonFormId).firstOrNull;
      if (matchedForm != null && matchedForm.name != 'normal') {
        formSuffix = ' (${DexLogicHelper.getFormDisplayName(matchedForm.name)})';
      }
    }
    return '$_pokemonName$formSuffix ($_selectedGame)';
  }

  void _updatePresets() {
    final rawPresets = ShinyHuntOddsHelper.getPresetsForGameAndGen(_selectedGame, _generation);
    if (_pokemonId == null) {
      _availablePresets = rawPresets;
      return;
    }

    DexProvider? dexProvider;
    try {
      dexProvider = Provider.of<DexProvider>(context, listen: false);
    } catch (_) {}

    final pokemon = dexProvider?.allPokemon.where((p) => p.id == _pokemonId).firstOrNull;

    final isLegendary = ShinyHuntOddsHelper.isLegendaryOrMythicalId(_pokemonId!) ||
        _shinyCategories.contains('legendary_mythical');

    final isBreedable = ShinyHuntOddsHelper.isBreedablePokemon(pokemon, _pokemonId);

    final isGenderless = pokemon != null ? pokemon.genderRate == -1 : false;

    bool hasRadarEncounter = false;
    bool hasFishingEncounter = false;
    if (_encounters != null) {
      final genKey = _generation == 4.0 ? 'gen_4' : (_generation == 6.0 ? 'gen_6' : null);
      if (genKey != null && _encounters!.containsKey(genKey)) {
        final genData = _encounters![genKey]!;
        for (var ver in genData.keys) {
          for (var loc in genData[ver]!) {
            final l = loc.toLowerCase();
            if (l.contains('radar') ||
                l.contains('grass') ||
                l.contains('walk') ||
                l.contains('gras')) {
              hasRadarEncounter = true;
            }
            if (l.contains('fish') ||
                l.contains('angel') ||
                l.contains('rod') ||
                l.contains('surfen') ||
                l.contains('surf')) {
              hasFishingEncounter = true;
            }
          }
        }
      }
    }

    _availablePresets = rawPresets.where((preset) {
      final nameLower = preset.name.toLowerCase();

      // Custom preset is always available
      if (nameLower.contains('benutzerdefiniert') || nameLower.contains('custom')) {
        return true;
      }

      // If legendary / mythical: ONLY Soft Reset / Wild and Dynamax Adventures are valid
      // (except breedable Mythicals like Phione #489, which may use Masuda/breeding).
      if (isLegendary) {
        if (isBreedable &&
            (nameLower.contains('masuda') ||
                nameLower.contains('zucht') ||
                nameLower.contains('breeding'))) {
          return true;
        }
        if (nameLower.contains('dynamax')) return true;
        if (nameLower.contains('soft reset') ||
            nameLower.contains('wild') ||
            nameLower.contains('standard')) {
          if (nameLower.contains('starter') ||
              nameLower.contains('ausbruch') ||
              nameLower.contains('outbreak') ||
              nameLower.contains('sandwich') ||
              nameLower.contains('radar') ||
              nameLower.contains('schillerkraft') ||
              nameLower.contains('doppelgras') ||
              nameLower.contains('safari') ||
              nameLower.contains('untergrund') ||
              nameLower.contains('fishing') ||
              nameLower.contains('surfen') ||
              nameLower.contains('dexnav') ||
              nameLower.contains('sos') ||
              nameLower.contains('fangserie') ||
              nameLower.contains('ko-methode')) {
            return false;
          }
          return true;
        }
        return false;
      }

      // 1. Zucht / Masuda: Pokémon must be breedable
      if (nameLower.contains('masuda') ||
          nameLower.contains('zucht') ||
          nameLower.contains('breeding') ||
          nameLower.contains('ditto-glitch')) {
        if (!isBreedable) return false;
      }

      // 2. Odd Egg: only baby Pokémon in Gen 2
      if (nameLower.contains('odd egg') || nameLower.contains('kurioses ei')) {
        if (!ShinyLogicHelper.isBaby(_pokemonId!)) return false;
      }

      // 3. Cute Charm Glitch: only works if Pokémon has gender, is breedable, and not legendary
      if (nameLower.contains('cute charm')) {
        if (isGenderless || isLegendary || !isBreedable) return false;
      }

      // 4. HGSS Starter Soft Reset: only #152, #155, #158
      if (nameLower.contains('hgss starter')) {
        if (_pokemonId != 152 && _pokemonId != 155 && _pokemonId != 158) {
          return false;
        }
      }

      // 5. Poké-Radar: only if not legendary and has radar encounter
      if (nameLower.contains('radar')) {
        if (isLegendary) return false;
        if (_encounters != null && !hasRadarEncounter) {
          return false;
        }
      }

      // 6. Chain Fishing / Kettensurfen: only if fishing encounter exists
      if (nameLower.contains('fishing') || nameLower.contains('kettensurf')) {
        if (_encounters != null && !hasFishingEncounter) {
          return false;
        }
      }

      // 7. Silph Scope / Pokémon-Turm: only for #92, #93, #104, #105
      if (nameLower.contains('silph scope') || nameLower.contains('pokémon-turm')) {
        if (![92, 93, 104, 105].contains(_pokemonId)) {
          return false;
        }
      }

      return true;
    }).toList();

    if (_generation == 1.0 && [92, 93, 104, 105].contains(_pokemonId)) {
      _availablePresets.sort((a, b) {
        final aIsSilph = a.name.toLowerCase().contains('silph scope') || a.name.toLowerCase().contains('pokémon-turm');
        final bIsSilph = b.name.toLowerCase().contains('silph scope') || b.name.toLowerCase().contains('pokémon-turm');
        if (aIsSilph && !bIsSilph) return -1;
        if (!aIsSilph && bIsSilph) return 1;
        return 0;
      });
    }

    final currentMethod = _selectedMethod;
    if (currentMethod == null || !_availablePresets.any((p) => p.name == currentMethod)) {
      if (_availablePresets.isNotEmpty) {
        _selectedMethod = _availablePresets.first.name;
        if (!_availablePresets.first.isChainMethod) {
          _isChainPrepared = false;
        }
        _baseOdds = _availablePresets.first.effectiveOdds(_hasShinyCharm);
        _spawnsPerEncounter = _availablePresets.first.defaultSpawns;
        if (mounted) {
          _customOddsController.text = _formatOddsNumber(_baseOdds);
          _spawnsController.text = _spawnsPerEncounter.toString();
        }
      }
    }
  }

  void _onGameChanged(String newGame, double newGen) {
    setState(() {
      _selectedGame = newGame;
      _generation = newGen;
      if (!ShinyHuntOddsHelper.gameHasShinyCharm(newGame, newGen)) {
        _hasShinyCharm = false;
      }
      _updatePresets();
      if (_availablePresets.isNotEmpty) {
        _selectedMethod = _availablePresets.first.name;
        _onPresetSelected(_availablePresets.first);
      }
      _titleController.text = _generateSuggestedTitle();
    });
  }

  void _onPresetSelected(ShinyMethodPreset preset) {
    setState(() {
      _selectedMethod = preset.name;
      if (!preset.isChainMethod) {
        _isChainPrepared = false;
      }
      final charmApplies = ShinyHuntOddsHelper.isShinyCharmApplicable(_selectedGame, preset.name, _generation);
      if (preset.isChainMethod && !_isChainPrepared) {
        _baseOdds = (_generation <= 4.0 && !ShinyHuntOddsHelper.isBDSP(_selectedGame)) ? 8192.0 : 4096.0;
      } else {
        _baseOdds = preset.effectiveOdds(_hasShinyCharm && charmApplies);
      }
      _spawnsPerEncounter = preset.defaultSpawns;
      _customOddsController.text = _formatOddsNumber(_baseOdds);
      _spawnsController.text = _spawnsPerEncounter.toString();
    });
  }

  void _onCharmToggled(bool value) {
    setState(() {
      _hasShinyCharm = value;
      final charmApplies = ShinyHuntOddsHelper.isShinyCharmApplicable(_selectedGame, _selectedMethod ?? '', _generation);
      final currentPreset = _availablePresets.firstWhere(
        (p) => p.name == _selectedMethod,
        orElse: () => _availablePresets.first,
      );
      if (currentPreset.isChainMethod && !_isChainPrepared) {
        _baseOdds = (_generation <= 4.0 && !ShinyHuntOddsHelper.isBDSP(_selectedGame)) ? 8192.0 : 4096.0;
      } else {
        _baseOdds = currentPreset.effectiveOdds(value && charmApplies);
      }
      _customOddsController.text = _formatOddsNumber(_baseOdds);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dexProvider = Provider.of<DexProvider>(context);
    final allPokemon = dexProvider.allPokemon;
    final currentPokemon = allPokemon.where((p) => p.id == _pokemonId).firstOrNull;
    final availableForms = currentPokemon?.forms ?? [];
    String pokeLang = LocaleSettings.currentLocale.languageCode;
    try {
      final sp = Provider.of<SettingsProvider?>(context);
      if (sp != null) {
        final l = sp.effectivePokemonLanguage;
        if (l.isNotEmpty) pokeLang = l;
      }
    } catch (_) {}
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final specialNote = ShinyHuntOddsHelper.getSpecialNote(
      game: _selectedGame,
      method: _selectedMethod ?? '',
      generation: _generation,
      hasShinyCharm: _hasShinyCharm,
    );

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.track_changes, color: Colors.amber, size: 28),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.existingHunt != null
                            ? t.shiny_hunt_dialog_edit_title
                            : t.shiny_hunt_dialog_create_title,
                        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [

                  KeyedSubtree(
                    key: _pokemonSectionKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Pokémon Auswahl
                        if (_pokemonId == null) ...[
                    Autocomplete<Pokemon>(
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
                        _onPokemonSelected(selection.id, selection.getName(pokeLang));
                      },
                      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                        return TextFormField(
                          controller: controller,
                          focusNode: focusNode,
                          decoration: InputDecoration(
                            labelText: t.shiny_hunt_target_pokemon,
                            hintText: 'Pokémon suchen...',
                            border: const OutlineInputBorder(),
                            prefixIcon: const Icon(Icons.search),
                          ),
                          validator: (v) => _pokemonId == null ? 'Bitte ein Pokémon auswählen' : null,
                        );
                      },
                    ),
                  ] else ...[
                    // Ausgewähltes Pokémon Card
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.grey.shade800 : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              ShinyHuntSprite(
                                sprites: _pokemonId != null
                                    ? ShinyHuntSpriteHelper.resolveSprites(
                                        pokemonId: _pokemonId!,
                                        pokemon: currentPokemon,
                                        targetGender: _targetGender,
                                        targetForms: _targetForms,
                                        pokemonFormId: _pokemonFormId,
                                        isShiny: true,
                                      )
                                    : const [],
                                size: 50,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _pokemonName,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                    ),
                                    Text(
                                      '#$_pokemonId',
                                      style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                                    ),
                                  ],
                                ),
                              ),
                              if (widget.existingHunt == null)
                                IconButton(
                                  icon: const Icon(Icons.edit, size: 20),
                                  tooltip: 'Anderes Pokémon wählen',
                                  onPressed: () {
                                    setState(() {
                                      _pokemonId = null;
                                      _pokemonFormId = null;
                                      _targetUniqueId = null;
                                      _shinyCategories = [];
                                      _encounters = null;
                                      _updatePresets();
                                    });
                                  },
                                ),
                            ],
                          ),
                          Builder(
                            builder: (context) {
                              // Fix: deduplicate forms by name (not imageId) so forms sharing a base sprite
                              // (Unown 28, Deerling 4, Sinistea 2, Vivillon 20, etc.) are all selectable,
                              // and hide shiny-locked forms unless allowShinyLockOverride is enabled.
                              bool allowShinyLockOverride = ShinyLockService.allowOverride;
                              try {
                                allowShinyLockOverride = Provider.of<SettingsProvider>(context).allowShinyLockOverride;
                              } catch (_) {}
                              final seenFormNames = <String>{};
                              final uniqueForms = availableForms.where((f) {
                                final key = f.name.trim().toLowerCase();
                                if (key.isEmpty || !seenFormNames.add(key)) return false;
                                if (!allowShinyLockOverride && _pokemonId != null) {
                                  final isLocked = ShinyLockService.isUniqueIdShinyLocked('${_pokemonId}_${f.name}');
                                  if (isLocked && !_targetForms.contains(f.name)) {
                                    return false;
                                  }
                                }
                                return true;
                              }).toList();

                              final isOnlyGenderForms = uniqueForms.isNotEmpty &&
                                  uniqueForms.every((f) {
                                    final n = f.name.toLowerCase();
                                    return n == 'male' || n == 'female';
                                  });

                              final genderRate = currentPokemon?.genderRate ?? -1;
                              final hasSelectableGender = genderRate >= 1 && genderRate <= 7;
                              final canShowCuteCharm = hasSelectableGender &&
                                  ShinyTargetOddsHelper.isCuteCharmApplicable(
                                    genderRate: genderRate,
                                    targetGender: _targetGender,
                                    generation: _generation,
                                    huntingType: _effectiveHuntingTypeForCalc(),
                                  );

                              final supportsCollection = _pokemonId != null &&
                                  ShinyTargetOddsHelper.supportsCollectionHunt(_pokemonId!);

                              final selectedFormName = _targetForms.length == 1 ? _targetForms.first : null;
                              final selectedFormObj = selectedFormName != null
                                  ? uniqueForms.where((f) => f.name == selectedFormName).firstOrNull
                                  : null;
                              final formCat = (_pokemonId != null && selectedFormName != null)
                                  ? ShinyTargetOddsHelper.formCategory(
                                      _pokemonId!,
                                      form: selectedFormObj,
                                      formName: selectedFormName,
                                    )
                                  : null;

                              final customFormProb = _parsedCustomFormProbability();
                              final effectiveGenderProb = hasSelectableGender
                                  ? ShinyTargetOddsHelper.genderProbability(
                                      genderRate,
                                      _targetGender,
                                      useCuteCharm: _useCuteCharm && canShowCuteCharm,
                                      generation: _generation,
                                      huntingType: _effectiveHuntingTypeForCalc(),
                                    )
                                  : 1.0;
                              final effectiveFormProb = _pokemonId != null
                                  ? ShinyTargetOddsHelper.formProbability(
                                      _pokemonId!,
                                      _targetForms,
                                      customFormProbability: customFormProb,
                                    )
                                  : 1.0;
                              final combinedFactor = (effectiveGenderProb * effectiveFormProb).clamp(0.000001, 1.0);
                              final hasTargetMod = combinedFactor < 0.9999;
                              final targetOdds = _baseOdds / combinedFactor;

                              final femalePct = hasSelectableGender ? (genderRate / 8.0) * 100.0 : 0.0;
                              final malePct = hasSelectableGender ? 100.0 - femalePct : 0.0;

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Gender Target Selector
                                  if (hasSelectableGender) ...[
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Text(
                                          t.shiny_hunt_target_gender,
                                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                                        ),
                                        if (currentPokemon?.hasGenderDifferences == true) ...[
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              '· ${t.shiny_hunt_gender_diff_hint}',
                                              style: TextStyle(fontSize: 11, color: Colors.amber.shade700),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        ChoiceChip(
                                          label: Text(t.shiny_hunt_gender_any),
                                          selected: _targetGender == null,
                                          onSelected: (_) => setState(() {
                                            _targetGender = null;
                                            _useCuteCharm = false;
                                          }),
                                        ),
                                        ChoiceChip(
                                          label: Text('♂ ${t.shiny_hunt_gender_male} (${malePct.toStringAsFixed(1)}%)'),
                                          selected: _targetGender == 'male',
                                          onSelected: (_) => setState(() {
                                            _targetGender = 'male';
                                            _syncCuteCharmEligibility(currentPokemon);
                                          }),
                                        ),
                                        ChoiceChip(
                                          label: Text('♀ ${t.shiny_hunt_gender_female} (${femalePct.toStringAsFixed(1)}%)'),
                                          selected: _targetGender == 'female',
                                          onSelected: (_) => setState(() {
                                            _targetGender = 'female';
                                            _syncCuteCharmEligibility(currentPokemon);
                                          }),
                                        ),
                                      ],
                                    ),
                                  ],

                                  // Cute Charm toggle (Wild Gen 4-8 with specific gender)
                                  if (canShowCuteCharm) ...[
                                    const SizedBox(height: 8),
                                    Material(
                                      color: Colors.transparent,
                                      child: SwitchListTile.adaptive(
                                        contentPadding: EdgeInsets.zero,
                                        dense: true,
                                        title: Text(
                                          t.shiny_hunt_cute_charm_label,
                                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                        ),
                                        subtitle: Text(
                                          t.shiny_hunt_cute_charm_sub,
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        value: _useCuteCharm,
                                        onChanged: (v) => setState(() => _useCuteCharm = v),
                                      ),
                                    ),
                                  ],

                                  // Form Selector (hidden if forms are solely male/female which are linked to gender)
                                  if (uniqueForms.length > 1 && !isOnlyGenderForms) ...[
                                    const SizedBox(height: 10),
                                    if (supportsCollection) ...[
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [
                                          ChoiceChip(
                                            label: Text(t.shiny_hunt_form_mode_single),
                                            selected: !_isCollectionMode,
                                            onSelected: (_) => setState(() {
                                              _isCollectionMode = false;
                                              if (_targetForms.length > 1) {
                                                _targetForms = [_targetForms.first];
                                              }
                                            }),
                                          ),
                                          ChoiceChip(
                                            label: Text(t.shiny_hunt_form_mode_collection),
                                            selected: _isCollectionMode,
                                            onSelected: (_) => setState(() {
                                              _isCollectionMode = true;
                                              if (_targetForms.isEmpty) {
                                                _targetForms = uniqueForms.map((f) => f.name).toList();
                                              }
                                            }),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                    ],
                                    if (!_isCollectionMode)
                                      DropdownButtonFormField<String>(
                                        isExpanded: true,
                                        initialValue: (selectedFormName != null &&
                                                uniqueForms.any((f) => f.name == selectedFormName))
                                            ? selectedFormName
                                            : '__any__',
                                        decoration: InputDecoration(
                                          labelText: t.shiny_hunt_form_label,
                                          border: const OutlineInputBorder(),
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                        ),
                                        items: [
                                          DropdownMenuItem<String>(
                                            value: '__any__',
                                            child: Text(t.shiny_hunt_form_any),
                                          ),
                                          ...uniqueForms.map((form) {
                                            final formSprite = ShinyHuntSpriteHelper.resolveFormSprite(
                                              _pokemonId!,
                                              form.name,
                                              pokemon: currentPokemon,
                                              isShiny: true,
                                            );
                                            final formTitle = DexLogicHelper.getFormDisplayName(form.name);
                                            final defProb = _pokemonId != null
                                                ? ShinyTargetOddsHelper.defaultSingleFormProbability(_pokemonId!, form.name)
                                                : null;
                                            final pctLabel = defProb != null && defProb < 0.9999
                                                ? ' (${(defProb * 100.0).toStringAsFixed(defProb < 0.05 ? 1 : 0)}%)'
                                                : '';
                                            return DropdownMenuItem<String>(
                                              value: form.name,
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  UniversalPokeImage(
                                                    imageUrl: formSprite.primaryUrl,
                                                    fallbackUrl: formSprite.fallbackUrl,
                                                    width: 24,
                                                    height: 24,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Flexible(
                                                    child: Text(
                                                      '$formTitle$pctLabel',
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          }),
                                        ],
                                        onChanged: (val) {
                                          setState(() {
                                            if (val == null || val == '__any__') {
                                              _targetForms = [];
                                              _pokemonFormId = uniqueForms.first.imageId > 0
                                                  ? uniqueForms.first.imageId
                                                  : _pokemonId;
                                              if (_pokemonId != null) {
                                                _targetUniqueId = '${_pokemonId}_${uniqueForms.first.name}';
                                              }
                                            } else {
                                              _targetForms = [val];
                                              final matchedForm = uniqueForms.where((f) => f.name == val).firstOrNull;
                                              if (matchedForm != null) {
                                                _pokemonFormId = matchedForm.imageId > 0
                                                    ? matchedForm.imageId
                                                    : _pokemonId;
                                                _targetUniqueId = '${_pokemonId}_${matchedForm.name}';
                                              }
                                            }
                                            _titleController.text = _generateSuggestedTitle(forms: uniqueForms);
                                          });
                                        },
                                      )
                                    else ...[
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              t.shiny_hunt_form_remaining
                                                  .replaceAll('{remaining}', '${_targetForms.length}')
                                                  .replaceAll('{total}', '${uniqueForms.length}'),
                                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                            ),
                                          ),
                                          TextButton(
                                            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                            onPressed: () => setState(() {
                                              _targetForms = uniqueForms.map((f) => f.name).toList();
                                            }),
                                            child: Text(t.shiny_hunt_form_select_all),
                                          ),
                                          TextButton(
                                            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                            onPressed: () => setState(() => _targetForms = []),
                                            child: Text(t.shiny_hunt_form_select_none),
                                          ),
                                        ],
                                      ),
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(maxHeight: 130),
                                        child: SingleChildScrollView(
                                          child: Wrap(
                                            spacing: 4,
                                            runSpacing: 4,
                                            children: uniqueForms.map((f) {
                                              final selected = _targetForms.contains(f.name);
                                              return FilterChip(
                                                visualDensity: VisualDensity.compact,
                                                label: Text(
                                                  DexLogicHelper.getFormDisplayName(f.name),
                                                  style: const TextStyle(fontSize: 11),
                                                ),
                                                selected: selected,
                                                onSelected: (on) => setState(() {
                                                  if (on) {
                                                    if (!_targetForms.contains(f.name)) {
                                                      _targetForms = [..._targetForms, f.name];
                                                    }
                                                  } else {
                                                    _targetForms = _targetForms.where((x) => x != f.name).toList();
                                                  }
                                                }),
                                              );
                                            }).toList(),
                                          ),
                                        ),
                                      ),
                                    ],

                                    // Info banner for switchable / controlled forms
                                    if (!_isCollectionMode &&
                                        (formCat == FormOddsCategory.switchableOrTemporary ||
                                            formCat == FormOddsCategory.regionalOrControlled)) ...[
                                      const SizedBox(height: 8),
                                      Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Colors.blue.withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: Colors.blue.withValues(alpha: 0.35)),
                                        ),
                                        child: Text(
                                          formCat == FormOddsCategory.switchableOrTemporary
                                              ? t.shiny_hunt_form_switchable_info
                                              : t.shiny_hunt_form_controlled_info,
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      ),
                                    ],

                                    // Optional custom form probability override
                                    if (_targetForms.isNotEmpty || _isCollectionMode) ...[
                                      const SizedBox(height: 8),
                                      TextFormField(
                                        controller: _customFormOddsController,
                                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                        decoration: InputDecoration(
                                          labelText: t.shiny_hunt_custom_form_prob_label,
                                          hintText: t.shiny_hunt_custom_form_prob_hint,
                                          suffixText: '%',
                                          border: const OutlineInputBorder(),
                                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                        ),
                                        onChanged: (_) => setState(() {}),
                                      ),
                                    ],
                                  ],

                                  // Live Dual Odds Preview Box
                                  if (hasSelectableGender || (uniqueForms.length > 1 && !isOnlyGenderForms)) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: isDark ? Colors.grey.shade900 : Colors.amber.shade50,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: Colors.amber.withValues(alpha: 0.6)),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${t.shiny_hunt_target_odds_label}: 1:${targetOdds.round()} (${(combinedFactor * 100.0).toStringAsFixed(combinedFactor < 0.05 ? 2 : 1)}%)',
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                          ),
                                          Text(
                                            hasTargetMod
                                                ? '${t.shiny_hunt_any_shiny_label}: 1:${_baseOdds.round()}'
                                                : t.shiny_hunt_no_target_modifier,
                                            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),

                  // Titel / Notiz
                  TextFormField(
                    controller: _titleController,
                    decoration: InputDecoration(
                      labelText: t.shiny_hunt_title_field,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Ziel-Dex Auswahl (Smart Defaults)
                  if (dexProvider.userDexes.isNotEmpty) ...[
                    DropdownButtonFormField<String?>(
                      isExpanded: true,
                      initialValue: dexProvider.userDexes.any((d) => d.id == _selectedDexId)
                          ? _selectedDexId
                          : null,
                      decoration: InputDecoration(
                        labelText: t.shiny_hunt_target_dex,
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text(t.shiny_hunt_target_dex_none),
                        ),
                        ...dexProvider.userDexes.map((d) => DropdownMenuItem<String?>(
                          value: d.id,
                          child: Text(d.title),
                        )),
                      ],
                      onChanged: (newDexId) {
                        setState(() {
                          _selectedDexId = newDexId;
                          if (newDexId != null) {
                            final dex = dexProvider.userDexes.firstWhere((d) => d.id == newDexId);
                            final ctx = ShinyHuntOddsHelper.getDexGameContext(dex.region);
                            if (ctx.isRegional) {
                              _selectedGame = ctx.defaultGame;
                              _generation = ctx.defaultGeneration;
                              _showGameSelector = false;
                              if (!ShinyHuntOddsHelper.gameHasShinyCharm(_selectedGame, _generation)) {
                                _hasShinyCharm = false;
                              }
                              _updatePresets();
                              if (_availablePresets.isNotEmpty) {
                                _onPresetSelected(_availablePresets.first);
                              }
                            } else {
                              _showGameSelector = true;
                            }
                          } else {
                            _showGameSelector = true;
                          }
                          _titleController.text = _generateSuggestedTitle();
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                  ],

                  HuntGameMethodSelector(
                    sectionKey: _gameMethodSectionKey,
                    selectedGame: _selectedGame,
                    generation: _generation,
                    availableGames: _availableGames.map((g) => g.name).toList(),
                    gameLabels: {
            for (final g in _availableGames) g.name: _localizedGameLabel(g.name),
          },
                    showGameSelector: _showGameSelector,
                    onToggleGameSelector: () => setState(() => _showGameSelector = true),
                    selectedMethod: _selectedMethod,
                    availablePresets: _availablePresets,
                    hasShinyCharm: _hasShinyCharm,
                    specialNote: specialNote,
                    onGameChanged: (val) {
                      if (val == null) return;
                      final match = _availableGames.firstWhere((g) => g.name == val);
                      _onGameChanged(match.name, match.generation);
                    },
                    onMethodChanged: (methodName) {
                      if (methodName == null) return;
                      final preset = _availablePresets.firstWhere((p) => p.name == methodName);
                      _onPresetSelected(preset);
                    },
                    onShinyCharmChanged: _onCharmToggled,
                  ),
                  const SizedBox(height: 12),

                  // 3b. Jagdart / Herkunft
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _selectedHuntingType ?? 'auto',
                    decoration: InputDecoration(
                      labelText: t.shiny_hunt_hunting_type,
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem<String>(
                        value: 'auto',
                        child: Text(t.shiny_hunt_type_auto),
                      ),
                      DropdownMenuItem<String>(
                        value: 'wild',
                        child: Text(t.shiny_hunt_type_wild),
                      ),
                      DropdownMenuItem<String>(
                        value: 'breeding',
                        child: Text(t.shiny_hunt_type_breeding),
                      ),
                      DropdownMenuItem<String>(
                        value: 'trade',
                        child: Text(t.shiny_hunt_type_trade),
                      ),
                      DropdownMenuItem<String>(
                        value: 'soft_reset',
                        child: Text(t.shiny_hunt_type_soft_reset),
                      ),
                      DropdownMenuItem<String>(
                        value: 'raid',
                        child: Text(t.shiny_hunt_type_raid),
                      ),
                      DropdownMenuItem<String>(
                        value: 'fossil',
                        child: Text(t.shiny_hunt_type_fossil),
                      ),
                      DropdownMenuItem<String>(
                        value: 'gift',
                        child: Text(t.shiny_hunt_type_gift),
                      ),
                      DropdownMenuItem<String>(
                        value: 'other',
                        child: Text(t.shiny_hunt_type_other),
                      ),
                    ],
                    onChanged: (val) {
                      setState(() {
                        _selectedHuntingType = val;
                      });
                    },
                  ),
                  const SizedBox(height: 12),



                  // Checkbox Kette vorbereitet (für Kettenmethoden)
                  if (_availablePresets.any((p) => p.name == _selectedMethod && p.isChainMethod)) ...[
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(t.shiny_hunt_chain_prepared),
                      value: _isChainPrepared,
                      onChanged: (val) {
                        setState(() {
                          _isChainPrepared = val ?? false;
                          final preset = _availablePresets.firstWhere((p) => p.name == _selectedMethod);
                          final charmApplies = ShinyHuntOddsHelper.isShinyCharmApplicable(_selectedGame, preset.name, _generation);
                          if (_isChainPrepared) {
                            _baseOdds = preset.effectiveOdds(_hasShinyCharm && charmApplies);
                          } else {
                            _baseOdds = (_generation <= 4.0 && !ShinyHuntOddsHelper.isBDSP(_selectedGame)) ? 8192.0 : 4096.0;
                          }
                          _customOddsController.text = _formatOddsNumber(_baseOdds);
                        });
                      },
                    ),
                  ],

                  // Feineinstellung: Basis-Quote (1/D) und Multi-Spawns (k)
                  KeyedSubtree(
                    key: _paramsSectionKey,
                    child: Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            controller: _customOddsController,
                            decoration: InputDecoration(
                              labelText: t.shiny_hunt_base_odds,
                              hintText: '4096.0',
                              border: const OutlineInputBorder(),
                              prefixText: '1 / ',
                            ),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            onChanged: (v) {
                              final parsed = double.tryParse(v);
                              if (parsed != null && parsed > 0) {
                                _baseOdds = parsed;
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 1,
                          child: TextFormField(
                            controller: _spawnsController,
                            decoration: InputDecoration(
                              labelText: t.shiny_hunt_spawns_per_step,
                              hintText: '1',
                              border: const OutlineInputBorder(),
                              prefixText: 'k = ',
                            ),
                            keyboardType: TextInputType.number,
                            onChanged: (v) {
                              final parsed = int.tryParse(v);
                              if (parsed != null && parsed > 0) {
                                _spawnsPerEncounter = parsed;
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Schrittweite Pill / Field
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Text('${t.shiny_hunt_step_label}:', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ...[1, 5, 10].map((step) {
                        final isSel = _incrementStep == step;
                        return ChoiceChip(
                          label: Text('+$step'),
                          selected: isSel,
                          onSelected: (_) => setState(() {
                            _incrementStep = step;
                            _stepController.text = step.toString();
                          }),
                        );
                      }),
                      if (![1, 5, 10].contains(_incrementStep))
                        ChoiceChip(
                          label: Text('+$_incrementStep'),
                          selected: true,
                          onSelected: (_) {},
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.edit, size: 14),
                        label: Text(t.shiny_hunt_step_custom),
                        onPressed: () {
                            final c = TextEditingController(text: _incrementStep.toString());
                            showDialog(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(t.shiny_hunt_step_custom_title),
                                content: TextField(
                                  controller: c,
                                  keyboardType: TextInputType.number,
                                  autofocus: true,
                                  decoration: InputDecoration(
                                    labelText: t.shiny_hunt_step_custom_hint,
                                    border: const OutlineInputBorder(),
                                  ),
                                  onSubmitted: (val) {
                                    final p = int.tryParse(val.trim());
                                    if (p != null && p > 0 && p <= 99999) {
                                      setState(() {
                                        _incrementStep = p;
                                        _stepController.text = p.toString();
                                      });
                                    }
                                    Navigator.of(ctx).pop();
                                  },
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.of(ctx).pop(),
                                    child: Text(t.cancel),
                                  ),
                                  ElevatedButton(
                                    onPressed: () {
                                      final p = int.tryParse(c.text.trim());
                                      if (p != null && p > 0 && p <= 99999) {
                                        setState(() {
                                          _incrementStep = p;
                                          _stepController.text = p.toString();
                                        });
                                      }
                                      Navigator.of(ctx).pop();
                                    },
                                    child: Text(t.save),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Actions
                Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(t.cancel),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        key: _saveBtnKey,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.amber.shade700,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () async {
                          if (_pokemonId == null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(t.select_pokemon_warning)),
                            );
                            return;
                          }

                          final huntProvider = Provider.of<ShinyHuntProvider>(context, listen: false);
                          final now = DateTime.now();

                          final effectiveHuntingType = (_selectedHuntingType == null || _selectedHuntingType == 'auto')
                              ? ShinyHuntOddsHelper.inferHuntingTypeFromMethod(_selectedMethod ?? '')
                              : _selectedHuntingType;

                          DexProvider? dp;
                          try {
                            dp = Provider.of<DexProvider>(context, listen: false);
                          } catch (_) {}
                          final targetPoke = dp?.allPokemon.where((p) => p.id == _pokemonId).firstOrNull;
                          final pokeForms = targetPoke?.forms ?? const <PokemonForm>[];
                          final linkedDex = _selectedDexId != null
                              ? dp?.userDexes.where((d) => d.id == _selectedDexId).firstOrNull
                              : null;

                          final hasExplicitGenderForms = pokeForms.any((f) => f.name == 'male' || f.name == 'female');
                          final effectiveCuteCharm = _useCuteCharm &&
                              targetPoke != null &&
                              ShinyTargetOddsHelper.isCuteCharmApplicable(
                                genderRate: targetPoke.genderRate,
                                targetGender: _targetGender,
                                generation: _generation,
                                huntingType: effectiveHuntingType,
                              );
                          final customFormProb = _parsedCustomFormProbability();

                          String? resolvedUid = _targetUniqueId;
                          if (_pokemonId != null) {
                            if (_targetForms.length == 1) {
                              resolvedUid = '${_pokemonId}_${_targetForms.first}';
                            } else if (_targetGender == 'female' && hasExplicitGenderForms) {
                              resolvedUid = '${_pokemonId}_female';
                            } else if (_targetGender == 'male' && hasExplicitGenderForms) {
                              resolvedUid = '${_pokemonId}_male';
                            } else if (_targetGender == 'female' &&
                                targetPoke != null &&
                                targetPoke.hasGenderDifferences &&
                                (linkedDex == null || linkedDex.includeGenders)) {
                              resolvedUid = '${_pokemonId}_f';
                            } else if (_targetGender == 'male' &&
                                targetPoke != null &&
                                targetPoke.hasGenderDifferences &&
                                (linkedDex == null || linkedDex.includeGenders)) {
                              resolvedUid = '${_pokemonId}_m';
                            } else {
                              final currentLower = (resolvedUid ?? '').toLowerCase();
                              final isStaleGenderUid = _targetGender == null &&
                                  (currentLower == '${_pokemonId}_f' ||
                                      currentLower == '${_pokemonId}_m' ||
                                      currentLower == '${_pokemonId}_female' ||
                                      currentLower == '${_pokemonId}_male');
                              if (resolvedUid == null || resolvedUid.isEmpty || isStaleGenderUid) {
                                final matched = pokeForms
                                        .where((f) => (f.imageId > 0 ? f.imageId : _pokemonId!) == _pokemonFormId)
                                        .firstOrNull ??
                                    pokeForms.firstOrNull;
                                resolvedUid = matched != null
                                    ? '${_pokemonId}_${matched.name}'
                                    : '${_pokemonId}_normal';
                              }
                            }
                          }

                          if (widget.existingHunt != null) {
                            final updated = widget.existingHunt!.copyWith(
                              title: _titleController.text.trim().isNotEmpty
                                  ? _titleController.text.trim()
                                  : _pokemonName,
                              pokemonFormId: (_pokemonFormId != null && _pokemonFormId! > 0)
                                  ? _pokemonFormId
                                  : _pokemonId,
                              huntingType: effectiveHuntingType,
                              game: _selectedGame,
                              generation: _generation,
                              method: _selectedMethod ?? widget.existingHunt!.method,
                              hasShinyCharm: _hasShinyCharm,
                              isChainPrepared: _isChainPrepared &&
                                  ShinyHuntOddsHelper.isChainMethod(
                                    _selectedMethod ?? widget.existingHunt!.method,
                                    generation: _generation,
                                    game: _selectedGame,
                                  ),
                              baseOdds: _baseOdds,
                              spawnsPerEncounter: _spawnsPerEncounter,
                              incrementStep: _incrementStep,
                              targetDexId: _selectedDexId,
                              targetUniqueId: resolvedUid,
                              targetGender: _targetGender,
                              clearTargetGender: _targetGender == null,
                              useCuteCharm: effectiveCuteCharm,
                              targetForms: _targetForms,
                              customFormProbability: customFormProb,
                              clearCustomFormProbability: customFormProb == null,
                              updatedAt: now,
                            );
                            await huntProvider.updateHunt(updated);
                            if (context.mounted) {
                              Navigator.of(context).pop(updated);
                            }
                          } else {
                            final newHunt = ShinyHunt(
                              id: const Uuid().v4(),
                              title: _titleController.text.trim().isNotEmpty
                                  ? _titleController.text.trim()
                                  : _pokemonName,
                              pokemonId: _pokemonId!,
                              pokemonName: _pokemonName,
                              pokemonFormId: (_pokemonFormId != null && _pokemonFormId! > 0)
                                  ? _pokemonFormId
                                  : _pokemonId,
                              huntingType: effectiveHuntingType,
                              game: _selectedGame,
                              generation: _generation,
                              method: _selectedMethod ?? (_availablePresets.isNotEmpty ? _availablePresets.first.name : 'Standard Wild'),
                              hasShinyCharm: _hasShinyCharm,
                              isChainPrepared: _isChainPrepared &&
                                  ShinyHuntOddsHelper.isChainMethod(
                                    _selectedMethod ??
                                        (_availablePresets.isNotEmpty
                                            ? _availablePresets.first.name
                                            : 'Standard Wild'),
                                    generation: _generation,
                                    game: _selectedGame,
                                  ),
                              baseOdds: _baseOdds,
                              spawnsPerEncounter: _spawnsPerEncounter,
                              incrementStep: _incrementStep,
                              targetDexId: _selectedDexId,
                              targetUniqueId: resolvedUid,
                              targetGender: _targetGender,
                              useCuteCharm: effectiveCuteCharm,
                              targetForms: _targetForms,
                              customFormProbability: customFormProb,
                              createdAt: now,
                              updatedAt: now,
                              timerStartedAt: now,
                              lastInteractionAt: now,
                            );
                            await huntProvider.createHunt(newHunt);
                            if (context.mounted) {
                              Navigator.of(context).pop(newHunt);
                            }
                          }
                        },
                        child: Text(
                          widget.existingHunt != null
                              ? t.save
                              : t.start,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
  }
}
