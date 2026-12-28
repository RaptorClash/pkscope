import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/utils/shiny_hunt_sprite_helper.dart';
import 'package:pkscope/widgets/shiny_hunt_sprite.dart';

class _MockHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _MockHttpClient();
}

class _MockHttpClient extends Fake implements HttpClient {
  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _MockHttpClientRequest();
}

class _MockHttpClientRequest extends Fake implements HttpClientRequest {
  @override
  final HttpHeaders headers = _MockHttpHeaders();

  @override
  Future<HttpClientResponse> close() async => _MockHttpClientResponse();
}

class _MockHttpHeaders extends Fake implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
}

class _MockHttpClientResponse extends Fake implements HttpClientResponse {
  @override
  int get statusCode => 200;

  @override
  int get contentLength => _kTransparentPng.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable([_kTransparentPng]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}

final Uint8List _kTransparentPng = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49,
  0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06,
  0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44,
  0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01, 0x0D,
  0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42,
  0x60, 0x82,
]);

Pokemon _makePokemon({
  required int id,
  required String name,
  bool hasGenderDifferences = false,
  int genderRate = 4,
  List<PokemonForm> forms = const [],
}) {
  return Pokemon(
    id: id,
    nameDe: name,
    nameEn: name,
    hasGenderDifferences: hasGenderDifferences,
    genderRate: genderRate,
    captureRate: 45,
    evolutionChainId: 1,
    eggGroups: const ['field'],
    weight: 10.0,
    speed: 50,
    forms: forms,
  );
}

void main() {
  setUpAll(() {
    HttpOverrides.global = _MockHttpOverrides();
  });

  group('ShinyHuntSpriteHelper', () {
    final frillish = _makePokemon(
      id: 592,
      name: 'Frillish',
      hasGenderDifferences: true,
      forms: [
        PokemonForm(name: 'male', formType: 'other', minGen: 5, imageId: 592, types: const ['water', 'ghost'], exclusiveRegions: const []),
        PokemonForm(name: 'female', formType: 'other', minGen: 5, imageId: 592, types: const ['water', 'ghost'], exclusiveRegions: const []),
      ],
    );

    final unfezant = _makePokemon(
      id: 521,
      name: 'Unfezant',
      hasGenderDifferences: true,
      forms: [
        PokemonForm(name: 'normal', formType: 'normal', minGen: 5, imageId: 521, types: const ['normal', 'flying'], exclusiveRegions: const []),
      ],
    );

    final meowstic = _makePokemon(
      id: 678,
      name: 'Meowstic',
      hasGenderDifferences: true,
      forms: [
        PokemonForm(name: 'male', formType: 'other', minGen: 6, imageId: 678, types: const ['psychic'], exclusiveRegions: const []),
        PokemonForm(name: 'female', formType: 'other', minGen: 6, imageId: 10025, types: const ['psychic'], exclusiveRegions: const []),
      ],
    );

    final venusaur = _makePokemon(
      id: 3,
      name: 'Venusaur',
      hasGenderDifferences: true,
      genderRate: 1,
      forms: [
        PokemonForm(name: 'normal', formType: 'normal', minGen: 1, imageId: 3, types: const ['grass', 'poison'], exclusiveRegions: const []),
      ],
    );

    final unown = _makePokemon(
      id: 201,
      name: 'Unown',
      hasGenderDifferences: false,
      genderRate: -1,
      forms: [
        for (final f in ['a', 'e', 'exclamation', 'question'])
          PokemonForm(name: f, formType: 'other', minGen: 2, imageId: 201, types: const ['psychic'], exclusiveRegions: const []),
      ],
    );

    final charizard = _makePokemon(
      id: 6,
      name: 'Charizard',
      hasGenderDifferences: false,
      genderRate: 1,
      forms: [
        PokemonForm(name: 'normal', formType: 'normal', minGen: 1, imageId: 6, types: const ['fire', 'flying'], exclusiveRegions: const []),
      ],
    );

    test('Frillish (#592): resolves male, female, and both sprites for any', () {
      final male = ShinyHuntSpriteHelper.resolveSprites(pokemonId: 592, pokemon: frillish, targetGender: 'male');
      expect(male, hasLength(1));
      expect(male.first.primaryUrl, 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/shiny/592.png');

      final female = ShinyHuntSpriteHelper.resolveSprites(pokemonId: 592, pokemon: frillish, targetGender: 'female');
      expect(female, hasLength(1));
      expect(female.first.primaryUrl, 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/shiny/female/592.png');
      expect(female.first.fallbackUrl, 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/shiny/female/592.png');

      final any = ShinyHuntSpriteHelper.resolveSprites(pokemonId: 592, pokemon: frillish, targetGender: null);
      expect(any, hasLength(2));
      expect(any[0].primaryUrl, contains('/shiny/592.png'));
      expect(any[1].primaryUrl, contains('/shiny/female/592.png'));
    });

    test('Unfezant (#521) and Venusaur (#3): resolves both sprites when targetGender is any', () {
      final unfezantAny = ShinyHuntSpriteHelper.resolveSprites(pokemonId: 521, pokemon: unfezant, targetGender: null);
      expect(unfezantAny, hasLength(2));
      expect(unfezantAny[0].primaryUrl, endsWith('/shiny/521.png'));
      expect(unfezantAny[1].primaryUrl, endsWith('/shiny/female/521.png'));

      final venusaurFemale = ShinyHuntSpriteHelper.resolveSprites(pokemonId: 3, pokemon: venusaur, targetGender: 'female', useArtwork: true);
      expect(venusaurFemale, hasLength(1));
      expect(venusaurFemale.first.primaryUrl, 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/shiny/female/3.png');
    });

    test('Meowstic (#678): uses separate female imageId 10025', () {
      final female = ShinyHuntSpriteHelper.resolveSprites(pokemonId: 678, pokemon: meowstic, targetGender: 'female');
      expect(female, hasLength(1));
      expect(female.first.primaryUrl, 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/shiny/10025.png');

      final any = ShinyHuntSpriteHelper.resolveSprites(pokemonId: 678, pokemon: meowstic, targetGender: null);
      expect(any, hasLength(2));
      expect(any[0].primaryUrl, endsWith('/shiny/678.png'));
      expect(any[1].primaryUrl, endsWith('/shiny/10025.png'));
    });

    test('Unown (#201): resolves home form sprites for single and collection hunts', () {
      final single = ShinyHuntSpriteHelper.resolveSprites(pokemonId: 201, pokemon: unown, targetForms: const ['e']);
      expect(single, hasLength(1));
      expect(single.first.primaryUrl, 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/shiny/201-e.png');

      final collection = ShinyHuntSpriteHelper.resolveSprites(pokemonId: 201, pokemon: unown, targetForms: const ['a', 'e', 'exclamation']);
      expect(collection, hasLength(3));
      expect(collection[0].primaryUrl, 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/shiny/201.png');
      expect(collection[1].primaryUrl, 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/shiny/201-e.png');
      expect(collection[2].primaryUrl, 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/shiny/201-exclamation.png');
    });

    test('Non-gender-diff species returns single sprite even when targetGender is any', () {
      final res = ShinyHuntSpriteHelper.resolveSprites(pokemonId: 6, pokemon: charizard, targetGender: null);
      expect(res, hasLength(1));
      expect(res.first.primaryUrl, 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/shiny/6.png');
    });
  });

  group('ShinyHuntSprite widget', () {
    testWidgets('renders 1, 2, and 5 sprites (with +2 badge) without overflow on 320x480', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final descriptors = [
        for (int i = 1; i <= 5; i++)
          ShinyHuntSpriteDescriptor(primaryUrl: 'https://example.com/$i.png'),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ShinyHuntSprite(sprites: descriptors.take(1).toList(), size: 48),
                ShinyHuntSprite(sprites: descriptors.take(2).toList(), size: 48),
                ShinyHuntSprite(sprites: descriptors, size: 48, maxVisible: 3),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('+2'), findsOneWidget);
    });
  });
}
