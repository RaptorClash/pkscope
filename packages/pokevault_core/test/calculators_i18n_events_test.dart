import 'package:pokevault_core/pokevault_core.dart';
import 'package:test/test.dart';

void main() {
  group('CoreI18n', () {
    test('resolves effective Pokemon language identically to app rules', () {
      expect(CoreI18n.resolveEffectivePokemonLanguage('de', 'auto'), 'de');
      expect(CoreI18n.resolveEffectivePokemonLanguage('ja', 'auto'), 'ja');
      // Polish is a UI language, not an official Pokemon franchise DB column -> falls back to en
      expect(CoreI18n.resolveEffectivePokemonLanguage('pl', 'auto'), 'en');
      // Explicit override wins
      expect(CoreI18n.resolveEffectivePokemonLanguage('de', 'ja'), 'ja');
    });

    test('translates core keys in DE and EN with English fallback for unknown locales', () {
      expect(CoreI18n.tr('de', 'mode_live'), contains('Live'));
      expect(CoreI18n.tr('en', 'mode_live'), contains('Live'));
      expect(CoreI18n.tr('xx', 'nav_home'), CoreI18n.tr('en', 'nav_home'));
    });
  });

  group('CoreCalculators', () {
    test('calculates binomial shiny probability accurately and safely at boundaries', () {
      expect(CoreCalculators.shinyProbability(4096, 0), 0.0);
      expect(CoreCalculators.shinyProbability(0, 100), 0.0);
      final atOdds = CoreCalculators.shinyProbability(4096, 4096);
      expect(atOdds, closeTo(0.6321, 0.001));
    });

    test('calculates Gen 9 catch probability in [0, 100] range', () {
      final poke = Pokemon(
        id: 25,
        nameDe: 'Pikachu',
        nameEn: 'Pikachu',
        hasGenderDifferences: true,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 10,
        eggGroups: ['field'],
        weight: 6.0,
        speed: 90,
        forms: [],
      );
      final ultraFullHp = CoreCalculators.estimateCatchChancePercent(
        pokemon: poke,
        ballMultiplier: 2.0,
        hpPercent: 100.0,
        statusMultiplier: 1.0,
      );
      final ultraLowHpSleep = CoreCalculators.estimateCatchChancePercent(
        pokemon: poke,
        ballMultiplier: 2.0,
        hpPercent: 1.0,
        statusMultiplier: 2.5,
      );
      expect(ultraFullHp, inInclusiveRange(0.0, 100.0));
      expect(ultraLowHpSleep, greaterThan(ultraFullHp));
      expect(
        CoreCalculators.estimateCatchChancePercent(
          pokemon: poke,
          ballMultiplier: 255.0,
          hpPercent: 100.0,
          statusMultiplier: 1.0,
        ),
        100.0,
      );
    });

    test('evaluates breeding path between compatible egg groups and via Ditto', () {
      final ditto = Pokemon(
        id: 132,
        nameDe: 'Ditto',
        nameEn: 'Ditto',
        hasGenderDifferences: false,
        genderRate: -1,
        captureRate: 35,
        evolutionChainId: 66,
        eggGroups: ['ditto'],
        weight: 4.0,
        speed: 48,
        forms: [],
      );
      final pikachu = Pokemon(
        id: 25,
        nameDe: 'Pikachu',
        nameEn: 'Pikachu',
        hasGenderDifferences: true,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 10,
        eggGroups: ['field', 'fairy'],
        weight: 6.0,
        speed: 90,
        forms: [],
      );
      final eevee = Pokemon(
        id: 133,
        nameDe: 'Evoli',
        nameEn: 'Eevee',
        hasGenderDifferences: true,
        genderRate: 1,
        captureRate: 45,
        evolutionChainId: 67,
        eggGroups: ['field'],
        weight: 6.5,
        speed: 55,
        forms: [],
      );

      final dittoPaths = CoreCalculators.findBreedingPaths(
        startId: 132,
        targetId: 25,
        allPokemon: [ditto, pikachu, eevee],
      );
      expect(dittoPaths, [[132, 25]]);

      final directPaths = CoreCalculators.findBreedingPaths(
        startId: 133,
        targetId: 25,
        allPokemon: [ditto, pikachu, eevee],
      );
      expect(directPaths, isNotEmpty);
      expect(directPaths.first, [133, 25]);
    });
  });

  group('ApiEvents', () {
    test('serializes and parses typed WebSocket events', () {
      final evt = ApiEvent(
        type: ApiEventType.pokemonMarked,
        timestamp: DateTime.utc(2026, 11, 27, 12, 0),
        payload: {'dexId': 'dex_1', 'uniqueId': '25', 'isCaught': true},
      );
      final decoded = ApiEvent.fromJsonString(evt.toJsonString());
      expect(decoded.type, ApiEventType.pokemonMarked);
      expect(decoded.payload['dexId'], 'dex_1');
      expect(decoded.payload['isCaught'], isTrue);
    });
  });
}
