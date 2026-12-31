import 'dart:math';
import 'package:material_ui/material_ui.dart';
import '../../../i18n/strings.g.dart';
import '../../../models/pokemon.dart';
import '../../../utils/notification_helper.dart';
import '../../../utils/catch_rate/models.dart';
import '../../../utils/catch_rate/strategy_base.dart';
import '../../../services/database_service.dart';
import '../../../widgets/universal_poke_image.dart';
import 'catch_rate_ui_components.dart';

class CatchRateCalculator extends StatefulWidget {
  final Pokemon pokemon;
  final PokemonForm? currentForm;
  const CatchRateCalculator({
    super.key,
    required this.pokemon,
    this.currentForm,
  });
  @override
  State<CatchRateCalculator> createState() => _CatchRateCalculatorState();
}

class _CatchRateCalculatorState extends State<CatchRateCalculator> {
  late double _minGen;
  List<double> _availableGens = [];
  double _selectedGen = 9.0;
  bool _isLoadingGens = true;

  double _hpPercent = 100.0;
  String _selectedBallId = 'poke';
  int _statusType = 0;
  int _turnCount = 1;
  int _enemyLevel = 50;
  int _ownLevel = 100;
  bool _isFishing = false;
  bool _isSurfingOrDiving = false;
  bool _isNightOrCave = false;
  bool _isLoveConditionMet = false;
  bool _isAlreadyCaught = false;
  bool _isDarkGrass = false;
  int _hisuiCatchStatus = 0;
  bool _isFlying = false;
  double _powerBonus = 1.0;
  double _dexMultiplier = 0.0;
  bool _hasCatchingCharm = false;
  bool _isMaxRaid = false;
  bool _isGigantamax = false;
  bool _isGuest = false;
  bool _isBackstrike = false;
  bool _isCatchWindow = false;
  bool _isAlpha = false;
  bool _isUnnoticed = false;
  int _zaRank = 10;
  int _plushLevel = 0;
  int _donutPenalty = 0;
  int _missingBadges = 0;
  bool _isTargetShiny = false;
  late CatchRateResult _currentResult;
  late CatchRateStrategy _currentStrategy;

  Map<double, String> get _genNames => {
    1.0: t.calc_gen_1,
    2.0: t.calc_gen_2,
    3.0: t.calc_gen_3_4,
    5.0: t.calc_gen_5,
    6.0: t.calc_gen_6,
    7.0: t.calc_gen_7,
    7.5: t.calc_gen_7_5,
    8.0: t.calc_gen_8,
    8.5: t.calc_gen_8_5,
    9.0: t.calc_gen_9,
    9.5: t.calc_gen_9_5,
  };

  Map<double, String> get _dexMultipliers => {
    0.0: t.calc_mult_under_30,
    0.5: t.calc_mult_30_plus,
    1.0: t.calc_mult_150_plus,
    1.5: t.calc_mult_300_plus,
    2.0: t.calc_mult_450_plus,
    2.5: t.calc_mult_600_plus,
  };

  @override
  void initState() {
    super.initState();
    _minGen = _getMinGenForPokemon(widget.pokemon.id);

    _availableGens = _genNames.keys
        .where((g) => _canShowGen(g, widget.pokemon.id))
        .toList();
    if (_availableGens.isEmpty) {
      _availableGens.add(max(_minGen, 9.0));
    }
    _selectedGen = _availableGens.last;
    _initStrategyAndCalculate();

    _fetchValidGens();
  }

  Future<void> _fetchValidGens() async {
    try {
      final encounters = await DatabaseService.instance.getEncounters(
        widget.pokemon.id,
      );
      Set<double> validGens = {};
      if (encounters != null && encounters.isNotEmpty) {
        encounters.forEach((genStr, versionsMap) {
          if (genStr == 'gen_1') validGens.add(1.0);
          if (genStr == 'gen_2') validGens.add(2.0);
          if (genStr == 'gen_3' || genStr == 'gen_4') validGens.add(3.0);
          if (genStr == 'gen_5') validGens.add(5.0);
          if (genStr == 'gen_6') validGens.add(6.0);
          if (genStr == 'gen_7') {
            if (versionsMap.keys.any((v) => v.contains('lets-go'))) {
              validGens.add(7.5);
            }
            if (versionsMap.keys.any((v) => !v.contains('lets-go'))) {
              validGens.add(7.0);
            }
          }
          if (genStr == 'gen_8') {
            if (versionsMap.keys.any((v) => v.contains('legends-arceus'))) {
              validGens.add(8.5);
            }
            if (versionsMap.keys.any((v) => !v.contains('legends-arceus'))) {
              validGens.add(8.0);
            }
          }
          if (genStr == 'gen_9') {
            if (versionsMap.keys.any((v) => v.contains('legends-z-a'))) {
              validGens.add(9.5);
            }
            if (versionsMap.keys.any((v) => !v.contains('legends-z-a'))) {
              validGens.add(9.0);
            }
          }
        });
      } else {
        validGens.addAll(
          _genNames.keys.where((g) => _canShowGen(g, widget.pokemon.id)),
        );
      }

      final db = await DatabaseService.instance.appDatabase;

      final zaCheck = await db.query(
        'dex_orders',
        columns: ['pokemon_id'],
        where: 'pokemon_id = ? AND (dex_name = ? OR dex_name = ?)',
        whereArgs: [
          widget.pokemon.id,
          'lumiose_regional',
          'lumiose_dimensions_regional',
        ],
        limit: 1,
      );
      if (zaCheck.isNotEmpty) {
        validGens.add(9.5);
      } else {
        validGens.remove(9.5);
      }

      final hisuiCheck = await db.query(
        'dex_orders',
        columns: ['pokemon_id'],
        where: 'pokemon_id = ? AND dex_name = ?',
        whereArgs: [widget.pokemon.id, 'hisui_regional'],
        limit: 1,
      );
      if (hisuiCheck.isNotEmpty) {
        validGens.add(8.5);
        validGens.add(8.0);
      }

      final swshCheck = await db.query(
        'dex_orders',
        columns: ['pokemon_id'],
        where: 'pokemon_id = ? AND dex_name IN (?, ?, ?)',
        whereArgs: [
          widget.pokemon.id,
          'galar_regional',
          'isle_of_armor_regional',
          'crown_tundra_regional',
        ],
        limit: 1,
      );
      if (swshCheck.isNotEmpty) {
        validGens.add(8.0);
      }

      if (widget.pokemon.id <= 493) {
        validGens.add(8.0);
      }

      if (mounted) {
        setState(() {
          if (validGens.isNotEmpty) {
            _availableGens = validGens.toList()..sort();
          } else {
            _availableGens = [max(_minGen, 9.0)];
          }
          if (!_availableGens.contains(_selectedGen)) {
            _selectedGen = _availableGens.last;
            _powerBonus = 1.0;
          }
          _isLoadingGens = false;
          _initStrategyAndCalculate();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingGens = false;
        });
      }
    }
  }

  void _initStrategyAndCalculate() {
    try {
      _currentStrategy = CatchRateStrategyFactory.getStrategy(_selectedGen);
      _updateResult();
    } catch (e) {
      NotificationHelper.showError(
        "${t.error_calc_catch_rate} $e",
      );
    }
  }

  void _updateResult() {
    try {
      final params = CatchRateParams(
        pokemon: widget.pokemon,
        selectedForm: widget.currentForm,
        ballId: _selectedBallId,
        hpPercent: _hpPercent,
        statusType: _statusType,
        turnCount: _turnCount,
        enemyLevel: _enemyLevel,
        ownLevel: _ownLevel,
        isFishing: _isFishing,
        isSurfingOrDiving: _isSurfingOrDiving,
        isNightOrCave: _isNightOrCave,
        isLoveConditionMet: _isLoveConditionMet,
        isAlreadyCaught: _isAlreadyCaught,
        isDarkGrass: _isDarkGrass,
        hisuiCatchStatus: _hisuiCatchStatus,
        isFlying: _isFlying,
        powerBonus: _powerBonus,
        dexMultiplier: _dexMultiplier,
        hasCatchingCharm: _hasCatchingCharm,
        isMaxRaid: _isMaxRaid,
        isGigantamax: _isGigantamax,
        isGuest: _isGuest,
        isBackstrike: _isBackstrike,
        isCatchWindow: _isCatchWindow,
        isAlpha: _isAlpha,
        isUnnoticed: _isUnnoticed,
        zaRank: _zaRank,
        plushLevel: _plushLevel,
        donutPenalty: _donutPenalty,
        missingBadges: _missingBadges,
        isTargetShiny: _isTargetShiny,
      );
      setState(() {
        _currentResult = _currentStrategy.calculate(params);
      });
    } catch (e) {
      NotificationHelper.showError(
        "${t.error_calc_catch_rate} $e",
      );
    }
  }

  double _getMinGenForPokemon(int id) {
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

  bool _canShowGen(double gen, int pokeId) {
    if (gen == 7.5) {
      return pokeId <= 151 || pokeId == 808 || pokeId == 809;
    }

    if (gen == 9.5) return false;

    return gen >= _minGen;
  }

  Widget _buildSwitch(String title, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      value: value,
      onChanged: (val) {
        onChanged(val);
        _updateResult();
      },
    );
  }

  Widget _buildSlider(
    String titleKey,
    int value,
    int min,
    int max,
    Color color,
    ValueChanged<int> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (titleKey.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text((t[titleKey] ?? titleKey).replaceAll('{0}', '$value')),
        ],
        Slider(
          value: value.toDouble(),
          min: min.toDouble(),
          max: max.toDouble(),
          divisions: max - min,
          activeColor: color,
          label: '$value',
          onChanged: (val) {
            onChanged(val.toInt());
            _updateResult();
          },
        ),
      ],
    );
  }

  Widget _buildDropdown<T>(
    String label,
    T value,
    List<DropdownMenuItem<T>> items,
    ValueChanged<T> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: DropdownButtonFormField<T>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          filled: true,
        ),
        items: items,
        onChanged: (val) {
          if (val != null) {
            onChanged(val);
            _updateResult();
          }
        },
      ),
    );
  }

  String _getBallName(BallOption ball) {
    return ball.nameKey != 'ball_${ball.id}'
        ? ball.nameKey
        : ball.nameKey.replaceAll('ball_', '').toUpperCase();
  }

  Widget _buildHeader(List<BallOption> currentBalls) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.analytics, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${t.calc_base_rate}: ${_currentResult.baseRate}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        if (_currentResult.baseRate != widget.pokemon.captureRate)
          Padding(
            padding: const EdgeInsets.only(top: 4.0, left: 32.0),
            child: Text(
              t.calc_modified_rate.replaceAll('{0}', widget.pokemon.captureRate.toString()),
              style: const TextStyle(
                fontSize: 12,
                color: Colors.grey,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        const SizedBox(height: 16),

        _isLoadingGens
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 12.0),
                child: Center(child: CircularProgressIndicator()),
              )
            : DropdownButtonFormField<double>(
                initialValue: _selectedGen,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: t.generation,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: Theme.of(
                    context,
                  ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
                ),
                items: _availableGens.map((gen) {
                  return DropdownMenuItem<double>(
                    value: gen,
                    child: Text(
                      _genNames[gen] ?? 'Gen $gen',
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (val) {
                  try {
                    if (val != null) {
                      _selectedGen = val;
                      _powerBonus = 1.0;
                      _currentStrategy = CatchRateStrategyFactory.getStrategy(
                        _selectedGen,
                      );
                      final newBalls = _currentStrategy.getAvailableBalls();
                      if (!newBalls.any((b) => b.id == _selectedBallId)) {
                        _selectedBallId = newBalls.first.id;
                      }
                      _updateResult();
                    }
                  } catch (e) {
                    NotificationHelper.showError(
                      "${t.error_calc_catch_rate_ui} $e",
                    );
                  }
                },
              ),

        const SizedBox(height: 16),

        LayoutBuilder(
          builder: (context, constraints) {
            if (currentBalls.isEmpty) {
              return const SizedBox.shrink();
            }
            BallOption selectedBallOption = currentBalls.firstWhere(
              (b) => b.id == _selectedBallId,
              orElse: () => currentBalls.first,
            );

            return Autocomplete<BallOption>(
              key: ValueKey('ball_auto_${_selectedGen}_$_selectedBallId'),
              initialValue: TextEditingValue(
                text: _getBallName(selectedBallOption),
              ),
              displayStringForOption: _getBallName,
              optionsBuilder: (TextEditingValue textEditingValue) {
                if (textEditingValue.text.isEmpty) {
                  return currentBalls;
                }
                final query = textEditingValue.text.toLowerCase();
                return currentBalls.where((ball) {
                  return _getBallName(ball).toLowerCase().contains(query);
                });
              },
              onSelected: (BallOption val) {
                setState(() {
                  _selectedBallId = val.id;
                  _updateResult();
                });
              },
              fieldViewBuilder: (context, controller, focusNode, onEditingComplete) {
                return TextField(
                  controller: controller,
                  focusNode: focusNode,
                  decoration: InputDecoration(
                    labelText:
                        t.pokeball_bonus +
                        (_selectedBallId != 'master' &&
                                _selectedBallId != 'origin' &&
                                _selectedBallId != 'heavy' &&
                                _selectedBallId != 'safari' &&
                                _selectedBallId != 'cherish'
                            ? ' (Bonus: ${_currentResult.bonus.toStringAsFixed(2)}x)'
                            : ''),
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 22,
                      horizontal: 16,
                    ),
                    prefixIcon: Padding(
                      padding: const EdgeInsets.only(left: 16.0, right: 12.0),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.catching_pokemon,
                            size: 26,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          UniversalPokeImage(
                            imageUrl:
                                'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/items/${selectedBallOption.spriteId}.png',
                            width: 36,
                            height: 36,
                            cacheWidth: 72,
                            cacheHeight: 72,
                            errorIconSize: 24,
                          ),
                        ],
                      ),
                    ),
                    suffixIcon: controller.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              controller.clear();
                              focusNode.requestFocus();
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest
                        .withValues(alpha: 0.3),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: Theme.of(
                          context,
                        ).colorScheme.primary.withValues(alpha: 0.3),
                      ),
                    ),
                  ),
                );
              },
              optionsViewBuilder: (context, onSelected, options) {
                return Align(
                  alignment: Alignment.topLeft,
                  child: Material(
                    elevation: 4.0,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(
                        bottom: Radius.circular(12),
                      ),
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: 250,
                        maxWidth: constraints.maxWidth,
                      ),
                      child: ListView.builder(
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        itemCount: options.length,
                        itemBuilder: (BuildContext context, int index) {
                          final BallOption option = options.elementAt(index);
                          return ListTile(
                            leading: UniversalPokeImage(
                              imageUrl:
                                  'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/items/${option.spriteId}.png',
                              width: 40,
                              height: 40,
                              cacheWidth: 80,
                              cacheHeight: 80,
                              errorIconSize: 24,
                            ),
                            title: Text(_getBallName(option)),
                            onTap: () {
                              onSelected(option);
                            },
                          );
                        },
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildBattleConditions() {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(12),
      ),
      color: Theme.of(context).colorScheme.surface,
      child: ExpansionTile(
        initiallyExpanded: true,
        leading: const Icon(Icons.sports_martial_arts),
        title: Text(
          t.calc_battle_conditions,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_currentStrategy.showPowerOptions)
                  _buildDropdown<double>(
                    _selectedGen == 7.5
                        ? t.calc_berry_let_go
                        : t.calc_bonus_power,
                    _powerBonus,
                    _currentStrategy.getPowerOptions(),
                    (v) => _powerBonus = v,
                  ),
                if (_currentStrategy.showMaxRaid) ...[
                  _buildSwitch(
                    t.calc_max_raid,
                    _isMaxRaid,
                    (v) => _isMaxRaid = v,
                  ),
                  if (_isMaxRaid) ...[
                    _buildSwitch(
                      t.calc_max_raid_guest,
                      _isGuest,
                      (v) => _isGuest = v,
                    ),
                    _buildSwitch(
                      t.calc_max_raid_gmax,
                      _isGigantamax,
                      (v) => _isGigantamax = v,
                    ),
                  ],
                ],
                if (_currentStrategy.isArceus)
                  _buildDropdown<int>(
                    t.calc_hisui_status,
                    _hisuiCatchStatus,
                    [
                      DropdownMenuItem(
                        value: 0,
                        child: Text(t.hisui_status_0),
                      ),
                      DropdownMenuItem(
                        value: 1,
                        child: Text(t.hisui_status_1),
                      ),
                      DropdownMenuItem(
                        value: 2,
                        child: Text(t.hisui_status_2),
                      ),
                      DropdownMenuItem(
                        value: 3,
                        child: Text(t.hisui_status_3),
                      ),
                    ],
                    (v) => _hisuiCatchStatus = v,
                  ),
                if (_currentStrategy.showFlying)
                  _buildSwitch(
                    t.calc_flying,
                    _isFlying,
                    (v) => _isFlying = v,
                  ),
                if (_currentStrategy.showUnnoticed)
                  _buildSwitch(
                    t.calc_unnoticed,
                    _isUnnoticed,
                    (v) => _isUnnoticed = v,
                  ),
                if (_currentStrategy.showBackstrike)
                  _buildSwitch(
                    t.calc_backstrike,
                    _isBackstrike,
                    (v) => _isBackstrike = v,
                  ),
                if (_currentStrategy.showTargetShiny)
                  _buildSwitch(
                    t.calc_target_shiny,
                    _isTargetShiny,
                    (v) => _isTargetShiny = v,
                  ),
                if (_currentStrategy.showCatchWindow)
                  _buildSwitch(
                    t.calc_catch_window,
                    _isCatchWindow,
                    (v) => _isCatchWindow = v,
                  ),
                if (_currentStrategy.showAlpha)
                  _buildSwitch(
                    t.calc_alpha,
                    _isAlpha,
                    (v) => _isAlpha = v,
                  ),
                if (_currentStrategy.showDarkGrass)
                  _buildSwitch(
                    t.calc_dark_grass,
                    _isDarkGrass,
                    (v) => _isDarkGrass = v,
                  ),
                if (_currentStrategy.showEnemyLevel)
                  _buildSlider(
                    'calc_enemy_level',
                    _enemyLevel,
                    1,
                    100,
                    Colors.redAccent,
                    (v) => _enemyLevel = v,
                  ),
                if (_currentStrategy.showOwnLevel)
                  _buildSlider(
                    'calc_own_level',
                    _ownLevel,
                    1,
                    100,
                    Colors.blueAccent,
                    (v) => _ownLevel = v,
                  ),
                if (_currentStrategy.showTurnCount)
                  _buildSlider(
                    'calc_turn_count',
                    _turnCount,
                    1,
                    30,
                    Theme.of(context).colorScheme.primary,
                    (v) => _turnCount = v,
                  ),
                if (_currentStrategy.showMissingBadges)
                  _buildDropdown<int>(
                    t.calc_missing_badges,
                    _missingBadges,
                    List.generate(
                      9,
                      (i) => DropdownMenuItem(value: i, child: Text('$i')),
                    ),
                    (v) => _missingBadges = v,
                  ),
                if (_currentStrategy.showZaRank)
                  _buildDropdown<int>(
                    t.calc_za_rank,
                    _zaRank,
                    [
                      const DropdownMenuItem(value: 0, child: Text('Z')),
                      const DropdownMenuItem(value: 1, child: Text('Y')),
                      const DropdownMenuItem(value: 2, child: Text('X')),
                      const DropdownMenuItem(value: 3, child: Text('W')),
                      const DropdownMenuItem(value: 4, child: Text('V')),
                      const DropdownMenuItem(value: 5, child: Text('F')),
                      const DropdownMenuItem(value: 6, child: Text('E')),
                      const DropdownMenuItem(value: 7, child: Text('D')),
                      const DropdownMenuItem(value: 8, child: Text('C')),
                      const DropdownMenuItem(value: 9, child: Text('B')),
                      const DropdownMenuItem(value: 10, child: Text('A')),
                    ],
                    (v) => _zaRank = v,
                  ),
                if (_currentStrategy.showPlushLevel)
                  _buildDropdown<int>(
                    t.calc_plush_level,
                    _plushLevel,
                    [
                      DropdownMenuItem(
                        value: 0,
                        child: Text(t.calc_plush_none),
                      ),
                      const DropdownMenuItem(
                        value: 1,
                        child: Text('Level 1 (+10%)'),
                      ),
                      const DropdownMenuItem(
                        value: 2,
                        child: Text('Level 2 (+20%)'),
                      ),
                      const DropdownMenuItem(
                        value: 3,
                        child: Text('Level 3 (+35%)'),
                      ),
                    ],
                    (v) => _plushLevel = v,
                  ),
                if (_currentStrategy.showDonutPenalty)
                  _buildDropdown<int>(
                    t.calc_donut_penalty,
                    _donutPenalty,
                    [
                      DropdownMenuItem(
                        value: 0,
                        child: Text(t.calc_donut_none),
                      ),
                      DropdownMenuItem(
                        value: 1,
                        child: Text(t.calc_donut_minus1),
                      ),
                      DropdownMenuItem(
                        value: 2,
                        child: Text(t.calc_donut_minus2),
                      ),
                    ],
                    (v) => _donutPenalty = v,
                  ),
                if (_currentStrategy.showFishing)
                  _buildSwitch(
                    t.calc_fishing,
                    _isFishing,
                    (v) => _isFishing = v,
                  ),
                if (_currentStrategy.showSurfing)
                  _buildSwitch(
                    t.calc_surfing,
                    _isSurfingOrDiving,
                    (v) => _isSurfingOrDiving = v,
                  ),
                if (_currentStrategy.showNightEncounter)
                  _buildSwitch(
                    t.calc_night_cave,
                    _isNightOrCave,
                    (v) => _isNightOrCave = v,
                  ),
                if (_currentStrategy.showLoveCondition)
                  _buildSwitch(
                    t.calc_love_condition,
                    _isLoveConditionMet,
                    (v) => _isLoveConditionMet = v,
                  ),
                if (_currentStrategy.showRepeatCondition)
                  _buildSwitch(
                    t.calc_already_caught,
                    _isAlreadyCaught,
                    (v) => _isAlreadyCaught = v,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    bool hasBattleConditions =
        _currentStrategy.showPowerOptions ||
        _currentStrategy.showEnemyLevel ||
        _currentStrategy.showOwnLevel ||
        _currentStrategy.showTurnCount ||
        _currentStrategy.showFishing ||
        _currentStrategy.showSurfing ||
        _currentStrategy.showNightEncounter ||
        _currentStrategy.showLoveCondition ||
        _currentStrategy.showRepeatCondition ||
        _currentStrategy.showDarkGrass ||
        _currentStrategy.isArceus ||
        _currentStrategy.showFlying ||
        _currentStrategy.showMaxRaid ||
        _currentStrategy.showBackstrike ||
        _currentStrategy.showCatchWindow ||
        _currentStrategy.showAlpha ||
        _currentStrategy.showZaRank ||
        _currentStrategy.showPlushLevel ||
        _currentStrategy.showDonutPenalty ||
        _currentStrategy.showMissingBadges ||
        _currentStrategy.showTargetShiny ||
        _currentStrategy.showUnnoticed;
    final currentBalls = _currentStrategy.getAvailableBalls();
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(currentBalls),
          if (hasBattleConditions) ...[
            const SizedBox(height: 12),
            _buildBattleConditions(),
          ],
          if (_currentStrategy.showHpAndStatus && !_isMaxRaid) ...[
            const SizedBox(height: 12),
            CatchRateHpStatusWidget(
              statusType: _statusType,
              hpPercent: _hpPercent,
              onStatusChanged: (val) {
                _statusType = val;
                _updateResult();
              },
              onHpChanged: (val) {
                _hpPercent = val;
                _updateResult();
              },
            ),
          ],
          if (_currentStrategy.showCritSettings) ...[
            const SizedBox(height: 8),
            CatchRateCritSettingsWidget(
              dexMultiplier: _dexMultiplier,
              hasCatchingCharm: _hasCatchingCharm,
              selectedGen: _selectedGen,
              dexMultipliers: _dexMultipliers,
              onDexMultiplierChanged: (val) {
                _dexMultiplier = val;
                _updateResult();
              },
              onCatchingCharmChanged: (val) {
                _hasCatchingCharm = val;
                _updateResult();
              },
            ),
          ],
          const SizedBox(height: 24),
          CatchRateResultCard(
            result: _currentResult,
            strategy: _currentStrategy,
          ),
        ],
      ),
    );
  }
}
