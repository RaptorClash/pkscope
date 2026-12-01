import 'package:pokevault_core/pokevault_core.dart';

/// Holds interactive state and presets for the TUI Tools & Guides tab.
class TuiToolsState {
  int subMode = 0; // 0: Catch, 1: Odds, 2: Breed
  int? calcPokemonId;
  int calcHpPercent = 25;
  int calcBallIndex = 2;
  int calcStatusIndex = 0;
  int oddsPresetIndex = 0;
  int oddsRolls = 250;
  int? breedStartId;
  int? breedTargetId;

  static const List<(String, double)> calcBalls = [
    ('Poké Ball', 1.0),
    ('Great Ball', 1.5),
    ('Ultra Ball', 2.0),
    ('Quick Ball', 5.0),
    ('Dusk Ball', 3.0),
    ('Master Ball', 255.0),
  ];

  static const List<(String, double)> calcStatuses = [
    ('None', 1.0),
    ('Paralyzed', 1.5),
    ('Sleep', 2.5),
    ('Freeze', 2.5),
  ];

  static const List<double> oddsPresets = [4096.0, 1365.0, 512.0, 8192.0];

  (String, double) get currentBall => calcBalls[calcBallIndex % calcBalls.length];
  (String, double) get currentStatus => calcStatuses[calcStatusIndex % calcStatuses.length];
  double get currentOddsPreset => oddsPresets[oddsPresetIndex % oddsPresets.length];

  void nextSubMode() => subMode = (subMode + 1) % 3;
  void prevSubMode() => subMode = (subMode + 2) % 3;
  void cycleBall() => calcBallIndex = (calcBallIndex + 1) % calcBalls.length;
  void cycleStatus() => calcStatusIndex = (calcStatusIndex + 1) % calcStatuses.length;
  void cycleOddsPreset() => oddsPresetIndex = (oddsPresetIndex + 1) % oddsPresets.length;
  void adjustHp(int delta) => calcHpPercent = (calcHpPercent + delta).clamp(1, 100);
  void adjustRolls(int delta) => oddsRolls = (oddsRolls + delta).clamp(1, 100000);

  Pokemon resolvePokemon(
    List<Pokemon> catalog,
    int? id, {
    int fallbackIndex = 0,
  }) {
    if (id != null) {
      final match = catalog.where((p) => p.id == id).firstOrNull;
      if (match != null) return match;
    }
    if (catalog.isNotEmpty) {
      return catalog[fallbackIndex.clamp(0, catalog.length - 1)];
    }
    return Pokemon(
      id: 25,
      nameDe: 'Pikachu',
      nameEn: 'Pikachu',
      hasGenderDifferences: true,
      genderRate: 4,
      captureRate: 190,
      evolutionChainId: 10,
      eggGroups: const ['field'],
      weight: 6.0,
      speed: 90,
      forms: const [],
    );
  }
}
