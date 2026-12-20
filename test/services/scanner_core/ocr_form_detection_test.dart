import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';

void main() {
  late OcrDetectionEngine engine;

  setUp(() {
    engine = OcrDetectionEngine();
  });

  group('OcrDetectionEngine Form-Hint Extraction TDD', () {
    test('detects multilingual regional prefixes and suffixes and strips them from pokemon name', () {
      final cases = <({String input, String expectedName, String expectedHint})>[
        (
          input: 'Ein wildes Alola-Vulpix erscheint!',
          expectedName: 'Vulpix',
          expectedHint: 'alola',
        ),
        (
          input: 'A wild Alolan Vulpix appeared!',
          expectedName: 'Vulpix',
          expectedHint: 'alola',
        ),
        (
          input: 'Ein wildes Galar-Ponita erscheint!',
          expectedName: 'Ponita',
          expectedHint: 'galar',
        ),
        (
          input: 'A wild Galarian Ponyta appeared!',
          expectedName: 'Ponyta',
          expectedHint: 'galar',
        ),
        (
          input: 'Ein wildes Hisui-Fukano erscheint!',
          expectedName: 'Fukano',
          expectedHint: 'hisui',
        ),
        (
          input: 'A wild Hisuian Growlithe appeared!',
          expectedName: 'Growlithe',
          expectedHint: 'hisui',
        ),
        (
          input: 'Ein wildes Paldea-Felino erscheint!',
          expectedName: 'Felino',
          expectedHint: 'paldea',
        ),
        (
          input: 'A wild Paldean Wooper appeared!',
          expectedName: 'Wooper',
          expectedHint: 'paldea',
        ),
        (
          input: "Un Vulpix d'Alola sauvage apparaît!",
          expectedName: 'Vulpix',
          expectedHint: 'alola',
        ),
        (
          input: '¡Un Vulpix de Alola salvaje apareció!',
          expectedName: 'Vulpix',
          expectedHint: 'alola',
        ),
        (
          input: 'Appare un Vulpix di Alola selvatico!',
          expectedName: 'Vulpix',
          expectedHint: 'alola',
        ),
        (
          input: 'やせいの アローラロコンが とびだしてきた！',
          expectedName: 'ロコン',
          expectedHint: 'alola',
        ),
        (
          input: '야생의 알로라 식스테일이 나타났다!',
          expectedName: '식스테일',
          expectedHint: 'alola',
        ),
        (
          input: '野生的 阿罗拉六尾 出现了！',
          expectedName: '六尾',
          expectedHint: 'alola',
        ),
        (
          input: '野生的 阿羅拉六尾 出現了！',
          expectedName: '六尾',
          expectedHint: 'alola',
        ),
      ];

      for (final c in cases) {
        final res = engine.parse(c.input);
        expect(res, isNotNull, reason: 'Failed to parse: ${c.input}');
        expect(res!.formHint, c.expectedHint, reason: 'Wrong formHint for: ${c.input}');
        expect(res.extractedPokemonName, c.expectedName, reason: 'Wrong extracted name for: ${c.input}');
      }
    });

    test('detects Mega, Mega X/Y, Primal/Proto, and Gigadynamax/GMax forms', () {
      final r1 = engine.parse('Mega-Glurak X Lv. 50', role: OcrScanRole.enemyHudFocusOnly);
      expect(r1, isNotNull);
      expect(r1!.formHint, 'mega-x');
      expect(r1.extractedPokemonName, contains('Glurak'));

      final r2 = engine.parse('A wild Mega Charizard Y appeared!');
      expect(r2, isNotNull);
      expect(r2!.formHint, 'mega-y');
      expect(r2.extractedPokemonName, 'Charizard');

      final r3 = engine.parse('Ein wildes Mega-Rayquaza erscheint!');
      expect(r3, isNotNull);
      expect(r3!.formHint, 'mega');
      expect(r3.extractedPokemonName, 'Rayquaza');

      final r4 = engine.parse('Ein wildes Proto-Kyogre erscheint!');
      expect(r4, isNotNull);
      expect(r4!.formHint, 'primal');
      expect(r4.extractedPokemonName, 'Kyogre');

      final r5 = engine.parse('A wild Primal Groudon appeared!');
      expect(r5, isNotNull);
      expect(r5!.formHint, 'primal');
      expect(r5.extractedPokemonName, 'Groudon');

      final r6 = engine.parse('Ein wildes Gigadynamax-Pikachu erscheint!');
      expect(r6, isNotNull);
      expect(r6!.formHint, 'gmax');
      expect(r6.extractedPokemonName, 'Pikachu');

      final r7 = engine.parse('A wild Gigantamax Eevee appeared!');
      expect(r7, isNotNull);
      expect(r7!.formHint, 'gmax');
      expect(r7.extractedPokemonName, 'Eevee');

      final r8 = engine.parse('Du hast G-Max Gengar gefangen!');
      expect(r8, isNotNull);
      expect(r8!.type, ScannerEventType.caught);
      expect(r8.formHint, 'gmax');
      expect(r8.extractedPokemonName, 'Gengar');
    });

    test('detects named forms for Rotom, Deoxys, and Lycanroc alongside gender cues', () {
      final rotom = engine.parse('Ein wildes Wasch-Rotom ♀ erscheint!');
      expect(rotom, isNotNull);
      expect(rotom!.formHint, 'wash');
      expect(rotom.gender, 'female');
      expect(rotom.extractedPokemonName, 'Rotom');

      final rotomEn = engine.parse('A wild Heat Rotom appeared!');
      expect(rotomEn, isNotNull);
      expect(rotomEn!.formHint, 'heat');
      expect(rotomEn.extractedPokemonName, 'Rotom');

      final deoxys = engine.parse('A wild Deoxys Attack appeared!');
      expect(deoxys, isNotNull);
      expect(deoxys!.formHint, 'attack');
      expect(deoxys.extractedPokemonName, 'Deoxys');

      final lycanroc = engine.parse('Ein wildes Zwielicht-Wolwerock erscheint!');
      expect(lycanroc, isNotNull);
      expect(lycanroc!.formHint, 'dusk');
      expect(lycanroc.extractedPokemonName, 'Wolwerock');
    });

    test('adversarial: normal encounters, noise, and empty text produce no false formHint', () {
      expect(engine.parse(''), isNull);
      expect(engine.parse('   \n  '), isNull);

      final normal = engine.parse('Ein wildes Glumanda erscheint!');
      expect(normal, isNotNull);
      expect(normal!.formHint, isNull);
      expect(normal.extractedPokemonName, 'Glumanda');

      // Do not match "mega" inside unrelated words like "Meganium" (Meganie)
      final meganium = engine.parse('A wild Meganium appeared!');
      expect(meganium, isNotNull);
      expect(meganium!.formHint, isNull);
      expect(meganium.extractedPokemonName, 'Meganium');

      // Do not match "alola" inside noise/UI chrome
      final chrome = engine.parse('Ziel-Pokédex Alola 10/100');
      expect(chrome, isNull);
    });

    test('adversarial: ambiguous battle/item words in surrounding text do not trigger false formHint', () {
      final speedFell = engine.parse('A wild Deoxys appeared!\nSpeed fell!');
      expect(speedFell, isNotNull);
      expect(speedFell!.extractedPokemonName, 'Deoxys');
      expect(speedFell.formHint, isNull);

      final attackRose = engine.parse('Ein wildes Deoxys erscheint!\nAngriff steigt!');
      expect(attackRose, isNotNull);
      expect(attackRose!.extractedPokemonName, 'Deoxys');
      expect(attackRose.formHint, isNull);

      final defenseRose = engine.parse('Ein wildes Deoxys erscheint!\nVerteidigung sinkt!');
      expect(defenseRose, isNotNull);
      expect(defenseRose!.extractedPokemonName, 'Deoxys');
      expect(defenseRose.formHint, isNull);

      final duskBall = engine.parse('You threw a Dusk Ball!\nGotcha! Lycanroc was caught!');
      expect(duskBall, isNotNull);
      expect(duskBall!.type, ScannerEventType.caught);
      expect(duskBall.extractedPokemonName, 'Lycanroc');
      expect(duskBall.formHint, isNull);

      final heatBattle = engine.parse('Ein wildes Rotom erscheint!\nHitze steigt!');
      expect(heatBattle, isNotNull);
      expect(heatBattle!.extractedPokemonName, 'Rotom');
      expect(heatBattle.formHint, isNull);
    });

    test('scopes per-name form hints in multi-encounter dialogue and Zone B HUD', () {
      final dialogueSingleRegional = engine.parse(
        'Ein wildes Alola-Vulpix und Mauzi erscheinen!',
      );
      expect(dialogueSingleRegional, isNotNull);
      expect(dialogueSingleRegional!.isMultiEncounter, isTrue);
      expect(dialogueSingleRegional.extractedPokemonNames, ['Vulpix', 'Mauzi']);
      expect(dialogueSingleRegional.formHint, isNull);
      expect(dialogueSingleRegional.formHintsByName['vulpix'], 'alola');
      expect(dialogueSingleRegional.formHintsByName['mauzi'], isNull);

      final hudMixed = engine.parse(
        'Alola-Vulpix Lv. 12\nMauzi Lv. 12',
        role: OcrScanRole.enemyHudFocusOnly,
      );
      expect(hudMixed, isNotNull);
      expect(hudMixed!.extractedPokemonNames, ['Vulpix', 'Mauzi']);
      expect(hudMixed.formHint, isNull);
      expect(hudMixed.formHintsByName['vulpix'], 'alola');
      expect(hudMixed.formHintsByName['mauzi'], isNull);

      final dialogueBothRegional = engine.parse(
        'Ein wildes Galar-Mauzi und Alola-Vulpix erscheinen!',
      );
      expect(dialogueBothRegional, isNotNull);
      expect(dialogueBothRegional!.isMultiEncounter, isTrue);
      expect(
        dialogueBothRegional.formHintsByName,
        equals({'mauzi': 'galar', 'vulpix': 'alola'}),
      );
      expect(dialogueBothRegional.formHint, isNull);
    });
  });
}
