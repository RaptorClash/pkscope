import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_regex_patterns.dart';

void main() {
  group('OcrRegexPatterns.compileCustomTemplate', () {
    test('returns null for empty or whitespace-only templates', () {
      expect(OcrRegexPatterns.compileCustomTemplate(''), isNull);
      expect(OcrRegexPatterns.compileCustomTemplate('   \t\n  '), isNull);
    });

    test('returns null without placeholder unless literal allowed', () {
      expect(
        OcrRegexPatterns.compileCustomTemplate('Title Screen'),
        isNull,
      );
      final literal = OcrRegexPatterns.compileCustomTemplate(
        'Title Screen',
        allowLiteralWithoutPlaceholder: true,
      );
      expect(literal, isNotNull);
      expect(literal!.hasMatch('press title screen now'), isTrue);
      expect(literal.hasMatch('other text'), isFalse);
    });

    test('compiles single placeholder and escapes regex metacharacters', () {
      final regex = OcrRegexPatterns.compileCustomTemplate(
        'Found [wild] {pokemon} (Lv.5)!',
      );
      expect(regex, isNotNull);
      final match = regex!.firstMatch('Found [wild] Pikachu (Lv.5)!');
      expect(match, isNotNull);
      expect(match!.group(1), 'Pikachu');
      expect(regex.hasMatch('Found wild Pikachu Lv5!'), isFalse);
    });

    test('handles trailing placeholder and wildcard asterisk', () {
      final regex = OcrRegexPatterns.compileCustomTemplate(
        'Event * spawned {pokemon}',
      );
      expect(regex, isNotNull);
      final match = regex!.firstMatch('Event #42 spawned Glumanda!');
      expect(match, isNotNull);
      expect(match!.group(1), 'Glumanda');
    });
  });

  group('OcrRegexPatterns core regexes', () {
    test('detects battle prompt and battle end cues', () {
      expect(
        OcrRegexPatterns.battlePromptPattern.hasMatch('Was soll Pikachu tun?'),
        isTrue,
      );
      expect(
        OcrRegexPatterns.battleEndCuePattern.hasMatch('Erfolgreich geflohen!'),
        isTrue,
      );
      expect(
        OcrRegexPatterns.fullBattleEndCuePattern.hasMatch('Wildes Abra wurde besiegt!'),
        isFalse,
      );
      expect(
        OcrRegexPatterns.singleFaintCuePatterns.any(
          (p) => p.hasMatch('Wildes Abra wurde besiegt!'),
        ),
        isTrue,
      );
    });

    test('detects shiny, alpha, gender, and stop words', () {
      expect(OcrRegexPatterns.shinyPattern.hasMatch('✨ Pikachu'), isTrue);
      expect(OcrRegexPatterns.shinyPattern.hasMatch('色違いピカチュウ'), isTrue);
      expect(OcrRegexPatterns.alphaPattern.hasMatch('Elite-Bidiza'), isTrue);
      expect(OcrRegexPatterns.genderMalePattern.hasMatch('Nidoran ♂'), isTrue);
      expect(OcrRegexPatterns.genderFemalePattern.hasMatch('Nidoran ♀'), isTrue);
      expect(OcrRegexPatterns.stopWordCandidatePattern.hasMatch('wurde'), isTrue);
      expect(OcrRegexPatterns.stopWordCandidatePattern.hasMatch('Pikachu'), isFalse);
    });

    test('contains non-empty multilingual pattern tables', () {
      expect(OcrRegexPatterns.eggHatchPatterns, isNotEmpty);
      expect(OcrRegexPatterns.evolutionPatterns, isNotEmpty);
      expect(OcrRegexPatterns.caughtPatterns, isNotEmpty);
      expect(OcrRegexPatterns.multiTrainerSendOutPatterns, isNotEmpty);
      expect(OcrRegexPatterns.trainerSendOutPatterns, isNotEmpty);
      expect(OcrRegexPatterns.tradePatterns, isNotEmpty);
      expect(OcrRegexPatterns.giftPatterns, isNotEmpty);
      expect(OcrRegexPatterns.encounterPatterns, isNotEmpty);
      expect(OcrRegexPatterns.multiEncounterPatterns, isNotEmpty);
    });
  });
}
