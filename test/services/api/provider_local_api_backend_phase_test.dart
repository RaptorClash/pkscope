import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/services/api/local_api_server.dart';
import 'package:pkscope/services/api/provider_local_api_backend.dart';
import 'package:pkscope/services/desktop_tracker/desktop_tracker_service.dart';
import 'package:universal_io/io.dart';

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
        encounters: any(named: 'encounters'),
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

  test('forwards explicit encounters value to recordPhaseShiny', () async {
    await backend.addShinyPhase(
      huntId: 'hunt_mewtwo',
      caughtPokemonId: 92,
      caughtPokemonName: 'Gastly',
      encounters: 42,
      caught: false,
    );
    verify(
      () => shinyHuntProvider.recordPhaseShiny(
        'hunt_mewtwo',
        caughtPokemonId: 92,
        caughtPokemonName: 'Gastly',
        encounters: 42,
      ),
    ).called(1);
  });

  test('searchPokemon returns full metadata fields for pokemon info parity', () async {
    final results = await backend.searchPokemon('Gastly');
    expect(results, hasLength(1));
    final entry = results.single;
    expect(entry['weight'], 0.1);
    expect(entry['speed'], 80);
    expect(entry['genderRate'], 4);
    expect(entry['hasGenderDifferences'], isFalse);
    expect(entry['evolutionChainId'], 40);
  });

  test('markPokemon omits _normal suffix by default to match offline CLI uniqueId format', () async {
    final dex = UserDex(
      id: 'dex_1',
      title: 'Kanto',
      region: 'kanto_regional',
      includeGenders: false,
      includeRegional: false,
      includeMega: false,
      includeGMax: false,
      includeOther: false,
      isShinyDex: false,
    );
    when(() => dexProvider.userDexes).thenReturn([dex]);
    when(() => dexProvider.lastSyncedDexIds).thenReturn(const []);
    when(
      () => dexProvider.togglePokemon(
        any(),
        any(),
        targetState: any(named: 'targetState'),
        propagateSync: any(named: 'propagateSync'),
      ),
    ).thenAnswer((inv) {
      dex.caughtIds.add(inv.positionalArguments[1] as String);
    });
    when(
      () => dexProvider.toggleShiny(
        any(),
        any(),
        targetState: any(named: 'targetState'),
        propagateSync: any(named: 'propagateSync'),
      ),
    ).thenAnswer((inv) {
      dex.shinyIds.add(inv.positionalArguments[1] as String);
    });

    final resNormal = await backend.markPokemon({
      'dexId': 'dex_1',
      'pokemonId': 25,
      'caught': true,
    });
    expect(resNormal?['uniqueId'], '25');
    verify(
      () => dexProvider.togglePokemon(
        'dex_1',
        '25',
        targetState: true,
        propagateSync: true,
      ),
    ).called(1);

    final resAlola = await backend.markPokemon({
      'dexId': 'dex_1',
      'pokemonId': 25,
      'form': 'alola',
      'caught': true,
    });
    expect(resAlola?['uniqueId'], '25_alola');

    final resGender = await backend.markPokemon({
      'dexId': 'dex_1',
      'pokemonId': 25,
      'gender': 'f',
      'caught': true,
    });
    expect(resGender?['uniqueId'], '25_normal_f');
  });

  test('incrementShinyHunt routes multi-instance instanceId deterministically and echoes it', () async {
    final huntA = ShinyHunt(
      id: 'hunt_a',
      title: 'Alpha Hunt',
      pokemonId: 4,
      pokemonName: 'Charmander',
      game: 'FireRed',
      generation: 3.0,
      method: 'Soft Reset',
      baseOdds: 8192.0,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    final huntB = ShinyHunt(
      id: 'hunt_b',
      title: 'Beta Hunt',
      pokemonId: 25,
      pokemonName: 'Pikachu',
      game: 'Emerald',
      generation: 3.0,
      method: 'Wild',
      baseOdds: 8192.0,
      createdAt: DateTime.utc(2026, 1, 2),
      updatedAt: DateTime.utc(2026, 1, 2),
    );

    when(() => shinyHuntProvider.getHuntById('hunt_a')).thenReturn(huntA);
    when(() => shinyHuntProvider.getHuntById('hunt_b')).thenReturn(huntB);
    when(
      () => shinyHuntProvider.incrementAuto(
        any(),
        delta: any(named: 'delta'),
        resumeIfPaused: any(named: 'resumeIfPaused'),
      ),
    ).thenReturn(null);

    // Single active hunt + instanceId echoes instanceId
    when(() => shinyHuntProvider.activeHunts).thenReturn([huntA]);
    final singleRes = await backend.incrementShinyHunt(instanceId: 'emu_1', step: 1);
    expect(singleRes?['id'], 'hunt_a');
    expect(singleRes?['instanceId'], 'emu_1');

    // Multiple active hunts (pass reversed order to verify createdAt sorting)
    when(() => shinyHuntProvider.activeHunts).thenReturn([huntB, huntA]);
    final emu1 = await backend.incrementShinyHunt(instanceId: 'emu_1', step: 1);
    expect(emu1?['id'], 'hunt_a');
    expect(emu1?['instanceId'], 'emu_1');

    final emu2 = await backend.incrementShinyHunt(instanceId: 'emu_2', step: 1);
    expect(emu2?['id'], 'hunt_b');
    expect(emu2?['instanceId'], 'emu_2');

    final gen3Emu2 = await backend.incrementShinyHunt(
      instanceId: 'gen3-emu-2',
      step: 1,
    );
    expect(gen3Emu2?['id'], 'hunt_b');
    expect(gen3Emu2?['instanceId'], 'gen3-emu-2');

    // Out-of-bounds instanceId fails clearly
    await expectLater(
      backend.incrementShinyHunt(instanceId: 'emu_9', step: 1),
      throwsA(isA<StateError>()),
    );

    // Missing instanceId and huntId fails clearly
    await expectLater(
      backend.incrementShinyHunt(step: 1),
      throwsA(isA<StateError>()),
    );
  });

  test('addShinyPhase(caught: true) skips dex sync when targetDexId is blank or whitespace', () async {
    final blankTargetHunt = ShinyHunt(
      id: 'hunt_blank_dex',
      title: 'Blank Dex Hunt',
      pokemonId: 92,
      pokemonName: 'Gastly',
      targetDexId: '   ',
      game: 'FireRed',
      generation: 3.0,
      method: 'Wild',
      baseOdds: 8192.0,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );
    when(
      () => shinyHuntProvider.getHuntById('hunt_blank_dex'),
    ).thenReturn(blankTargetHunt);

    await backend.addShinyPhase(
      huntId: 'hunt_blank_dex',
      caughtPokemonId: 92,
      caughtPokemonName: 'Gastly',
      caught: true,
    );

    verifyNever(() => dexProvider.markPokemonCaughtAndShiny(any(), any()));
  });

  test('startTracker throws ApiHttpException(501) when no tracker session is active', () async {
    await DesktopTrackerService.instance.stopTracking();
    await expectLater(
      backend.startTracker({'window': 'mGBA'}),
      throwsA(
        isA<ApiHttpException>().having((e) => e.statusCode, 'statusCode', HttpStatus.notImplemented),
      ),
    );
  });
}
