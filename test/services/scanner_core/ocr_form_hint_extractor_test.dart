import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_form_hint_extractor.dart';

void main() {
  group('OcrFormHintExtractor.extractFormHint', () {
    test('returns null for empty or whitespace input', () {
      expect(OcrFormHintExtractor.extractFormHint(''), isNull);
      expect(OcrFormHintExtractor.extractFormHint('   '), isNull);
    });

    test('matches Mega X and Mega Y before generic Mega', () {
      expect(OcrFormHintExtractor.extractFormHint('Mega-Glurak X'), 'mega-x');
      expect(OcrFormHintExtractor.extractFormHint('Mega Charizard Y'), 'mega-y');
      expect(OcrFormHintExtractor.extractFormHint('Mega-Lucario'), 'mega');
      expect(OcrFormHintExtractor.extractFormHint('メガリザードン X'), 'mega-x');
    });

    test('does not false-positive on Meganium', () {
      expect(OcrFormHintExtractor.extractFormHint('Meganium'), isNull);
    });

    test('matches Primal/Proto and Gigantamax/G-Max', () {
      expect(OcrFormHintExtractor.extractFormHint('Proto-Kyogre'), 'primal');
      expect(OcrFormHintExtractor.extractFormHint('Primal Groudon'), 'primal');
      expect(OcrFormHintExtractor.extractFormHint('Gigadynamax-Gengar'), 'gmax');
      expect(OcrFormHintExtractor.extractFormHint('G-Max Pikachu'), 'gmax');
    });

    test('matches regional forms across multiple languages', () {
      expect(OcrFormHintExtractor.extractFormHint('Alola-Vulpix'), 'alola');
      expect(OcrFormHintExtractor.extractFormHint('Alolan Raichu'), 'alola');
      expect(OcrFormHintExtractor.extractFormHint("Feunard d'Alola"), 'alola');
      expect(OcrFormHintExtractor.extractFormHint('Galar-Porenta'), 'galar');
      expect(OcrFormHintExtractor.extractFormHint('Hisui-Zorua'), 'hisui');
      expect(OcrFormHintExtractor.extractFormHint('Paldea-Felino'), 'paldea');
      expect(OcrFormHintExtractor.extractFormHint('アローラロコン'), 'alola');
      expect(OcrFormHintExtractor.extractFormHint('가라르 나옹'), 'galar');
      expect(OcrFormHintExtractor.extractFormHint('洗翠索罗亚'), 'hisui');
      expect(OcrFormHintExtractor.extractFormHint('帕底亞烏波'), 'paldea');
    });

    test('gates ambiguous form hints behind includeAmbiguous', () {
      expect(OcrFormHintExtractor.extractFormHint('Hitze-Rotom'), isNull);
      expect(
        OcrFormHintExtractor.extractFormHint(
          'Hitze-Rotom',
          includeAmbiguous: true,
        ),
        'heat',
      );
      expect(
        OcrFormHintExtractor.extractFormHint(
          'Deoxys-Initiative',
          includeAmbiguous: true,
        ),
        'speed',
      );
      expect(
        OcrFormHintExtractor.extractFormHint(
          'Wolwerock Zwielicht',
          includeAmbiguous: true,
        ),
        'dusk',
      );
    });
  });

  group('OcrFormHintExtractor.isAmbiguousBattleNoise', () {
    test('detects battle prose keywords', () {
      expect(OcrFormHintExtractor.isAmbiguousBattleNoise('Initiative steigt!'), isTrue);
      expect(OcrFormHintExtractor.isAmbiguousBattleNoise('Pikachu used Thunderbolt'), isTrue);
      expect(OcrFormHintExtractor.isAmbiguousBattleNoise('Hitze-Rotom'), isFalse);
    });
  });

  group('OcrFormHintExtractor.stripFormTokens', () {
    test('strips regional, mega, and ambiguous form prefixes/suffixes', () {
      expect(OcrFormHintExtractor.stripFormTokens('Alola-Vulpix'), 'Vulpix');
      expect(OcrFormHintExtractor.stripFormTokens('Mega-Glurak X'), 'Glurak');
      expect(OcrFormHintExtractor.stripFormTokens("Goupix d'Alola"), 'Goupix');
      expect(OcrFormHintExtractor.stripFormTokens('Hitze-Rotom'), 'Rotom');
      expect(OcrFormHintExtractor.stripFormTokens('アローラロコン'), 'ロコン');
      expect(OcrFormHintExtractor.stripFormTokens('Meganium'), 'Meganium');
    });

    test('handles stacked prefixes within multi-pass limit', () {
      expect(
        OcrFormHintExtractor.stripFormTokens('Mega Alola-Vulpix'),
        'Vulpix',
      );
    });
  });
}
