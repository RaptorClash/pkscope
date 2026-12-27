import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/services/api/provider_local_api_backend.dart';

class _MockDexProvider extends Mock implements DexProvider {}

class _MockShinyHuntProvider extends Mock implements ShinyHuntProvider {}

class _MockSettingsProvider extends Mock implements SettingsProvider {}

void main() {
  late _MockDexProvider dexProvider;
  late _MockShinyHuntProvider shinyHuntProvider;
  late _MockSettingsProvider settingsProvider;
  late ProviderLocalApiBackend backend;
  late ShinyHunt hunt;
  late List<Pokemon> pokemonList;

  setUp(() {
    dexProvider = _MockDexProvider();
    shinyHuntProvider = _MockShinyHuntProvider();
    settingsProvider = _MockSettingsProvider();

    hunt = ShinyHunt(
      id: 'hunt_mewtwo',
      title: 'Mewtwo SR',
      pokemonId: 150,
      pokemonName: 'Mewtwo',
      game: 'FireRed',
      generation: 3.0,
      method: 'Soft Reset',
      baseOdds: 8192.0,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );

    pokemonList = [
      Pokemon(
        id: 92,
        nameDe: 'Nebulak',
        nameEn: 'Gastly',
        names: const {'de': 'Nebulak', 'en': 'Gastly'},
        hasGenderDifferences: false,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 40,
        eggGroups: const ['indeterminate'],
        weight: 0.1,
        speed: 80,
        forms: const [],
      ),
    ];

    when(() => dexProvider.initialized).thenAnswer((_) async {});
    when(() => dexProvider.allPokemon).thenReturn(pokemonList);
    when(() => shinyHuntProvider.initialized).thenAnswer((_) async {});
    when(() => shinyHuntProvider.getHuntById('hunt_mewtwo')).thenReturn(hunt);
    when(
      () => shinyHuntProvider.recordPhaseShiny(
        any(),
        caughtPokemonId: any(named: 'caughtPokemonId'),
        caughtPokemonName: any(named: 'caughtPokemonName'),
      ),
    ).thenAnswer((_) async {});
    when(() => settingsProvider.effectivePokemonLanguage).thenReturn('de');

    backend = ProviderLocalApiBackend(
      dexProvider: dexProvider,
      shinyHuntProvider: shinyHuntProvider,
      settingsProvider: settingsProvider,
    );
  });

  tearDown(() {
    backend.dispose();
  });

  test('resolves missing or blank caughtPokemonName using active pokemon language (DE <-> EN)', () async {
    when(() => settingsProvider.effectivePokemonLanguage).thenReturn('de');
    await backend.addShinyPhase(
      huntId: 'hunt_mewtwo',
      caughtPokemonId: 92,
      caught: false,
    );
    verify(
      () => shinyHuntProvider.recordPhaseShiny(
        'hunt_mewtwo',
        caughtPokemonId: 92,
        caughtPokemonName: 'Nebulak',
      ),
    ).called(1);

    // Dynamic runtime locale switch to EN + whitespace-only name
    when(() => settingsProvider.effectivePokemonLanguage).thenReturn('en');
    await backend.addShinyPhase(
      huntId: 'hunt_mewtwo',
      caughtPokemonId: 92,
      caughtPokemonName: '   ',
      caught: false,
    );
    verify(
      () => shinyHuntProvider.recordPhaseShiny(
        'hunt_mewtwo',
        caughtPokemonId: 92,
        caughtPokemonName: 'Gastly',
      ),
    ).called(1);
  });

  test('preserves explicit caughtPokemonName without overriding', () async {
    await backend.addShinyPhase(
      huntId: 'hunt_mewtwo',
      caughtPokemonId: 92,
      caughtPokemonName: 'Spooky Boy',
      caught: false,
    );
    verify(
      () => shinyHuntProvider.recordPhaseShiny(
        'hunt_mewtwo',
        caughtPokemonId: 92,
        caughtPokemonName: 'Spooky Boy',
      ),
    ).called(1);
  });

  test('falls back to Phase Shiny when caughtPokemonId is null or unknown', () async {
    await backend.addShinyPhase(
      huntId: 'hunt_mewtwo',
      caughtPokemonId: null,
      caught: false,
    );
    verify(
      () => shinyHuntProvider.recordPhaseShiny(
        'hunt_mewtwo',
        caughtPokemonId: null,
        caughtPokemonName: 'Phase Shiny',
      ),
    ).called(1);

    await backend.addShinyPhase(
      huntId: 'hunt_mewtwo',
      caughtPokemonId: 99999,
      caught: false,
    );
    verify(
      () => shinyHuntProvider.recordPhaseShiny(
        'hunt_mewtwo',
        caughtPokemonId: 99999,
        caughtPokemonName: 'Phase Shiny',
      ),
    ).called(1);
  });
}
