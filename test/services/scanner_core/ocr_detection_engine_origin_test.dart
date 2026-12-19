import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';

void main() {
  group('OcrDetectionEngine Pokémon Origin Detection (TDD)', () {
    late OcrDetectionEngine engine;

    setUp(() {
      engine = OcrDetectionEngine();
    });

    group('detectTrainerChallengeCue (9 languages)', () {
      test('detects trainer challenge dialogues across all 9 languages', () {
        const samples = <String>[
          'Teenager Joey möchte kämpfen!',
          'Ass-Trainer Felix fordert dich zum Kampf heraus!',
          'Youngster Joey wants to battle!',
          'Ace Trainer Felix challenges you!',
          'Gamin Joey veut se battre !',
          'Top-Dresseur Félix vous défie !',
          'Joven Chano quiere luchar!',
          '¡Entrenador Guay te desafía!',
          'Bullo Joey vuole lottare!',
          'Fantallenatore ti sfida!',
          'たんぱんこぞうの タロウが 勝負をしかけてきた！',
          '반바지 꼬마 철수가 승부를 걸어왔다!',
          '短裤小子 小明发起了挑战！',
          '短褲小子 小明發起了挑戰！',
        ];
        for (final text in samples) {
          expect(
            engine.detectTrainerChallengeCue(text),
            isTrue,
            reason: 'Expected trainer challenge cue for: "$text"',
          );
        }
      });

      test('does not misclassify wild encounters, battle menus, or empty text', () {
        const nonTrainerSamples = <String>[
          '',
          '   ',
          'Ein wildes Rattfratz erscheint!',
          'Wild Rattata appeared!',
          'Was soll Glumanda tun?',
          'What will Charmander do?',
          'Du hast Teenager Joey besiegt!',
        ];
        for (final text in nonTrainerSamples) {
          expect(
            engine.detectTrainerChallengeCue(text),
            isFalse,
            reason: 'Should NOT detect trainer challenge for: "$text"',
          );
        }
      });
    });

    group('Trainer Battle send-out patterns (9 languages + adversarial)', () {
      test('parses single trainer send-out across all 9 languages', () {
        final cases = <({String text, String expectedName, String lang})>[
          (
            text: 'Teenager Joey schickt Rattfratz in den Kampf!',
            expectedName: 'Rattfratz',
            lang: 'de',
          ),
          (
            text: 'Teenager Joey möchte Rattfratz einsetzen.',
            expectedName: 'Rattfratz',
            lang: 'de',
          ),
          (
            text: 'Youngster Joey sent out Rattata!',
            expectedName: 'Rattata',
            lang: 'en',
          ),
          (
            text: 'Youngster Joey is about to send in Rattata.',
            expectedName: 'Rattata',
            lang: 'en',
          ),
          (
            text: 'Gamin Joey envoie Rattata !',
            expectedName: 'Rattata',
            lang: 'fr',
          ),
          (
            text: 'Joven Chano sacó a Rattata!',
            expectedName: 'Rattata',
            lang: 'es',
          ),
          (
            text: 'Bullo Joey manda in campo Rattata!',
            expectedName: 'Rattata',
            lang: 'it',
          ),
          (
            text: 'たんぱんこぞうの タロウは コラッタを くりだした！',
            expectedName: 'コラッタ',
            lang: 'ja',
          ),
          (
            text: '반바지 꼬마 철수는 꼬렛을 내보냈다!',
            expectedName: '꼬렛',
            lang: 'ko',
          ),
          (
            text: '短裤小子 小明派出了 小拉达！',
            expectedName: '小拉达',
            lang: 'zh-Hans',
          ),
          (
            text: '短褲小子 小明派出了 小拉達！',
            expectedName: '小拉達',
            lang: 'zh-Hans',
          ),
          (
            text: '短褲小子 小明即將派出 小拉達！',
            expectedName: '小拉達',
            lang: 'zh-Hant',
          ),
        ];

        for (final c in cases) {
          final result = engine.parse(c.text);
          expect(result, isNotNull, reason: 'Failed to parse "${c.text}"');
          expect(
            result!.type,
            ScannerEventType.trainerBattle,
            reason: 'Wrong type for "${c.text}"',
          );
          expect(
            result.extractedPokemonName,
            c.expectedName,
            reason: 'Wrong name for "${c.text}"',
          );
          expect(result.detectedLanguage, c.lang);
        }
      });

      test('parses double trainer send-out with multiple Pokémon', () {
        final deDouble = engine.parse(
          'Zwillinge Pia & Uta schicken Rattfratz und Taubsi in den Kampf!',
        );
        expect(deDouble, isNotNull);
        expect(deDouble!.type, ScannerEventType.trainerBattle);
        expect(deDouble.isMultiEncounter, isTrue);
        expect(deDouble.extractedPokemonNames, ['Rattfratz', 'Taubsi']);

        final enDouble = engine.parse(
          'Twins Amy & Liv sent out Rattata and Pidgey!',
        );
        expect(enDouble, isNotNull);
        expect(enDouble!.type, ScannerEventType.trainerBattle);
        expect(enDouble.isMultiEncounter, isTrue);
        expect(enDouble.extractedPokemonNames, ['Rattata', 'Pidgey']);
      });

      test('adversarial: player send-out and attack moves NEVER trigger trainerBattle', () {
        const falsePositives = <String>[
          'Los! Pikachu!',
          'Go! Pikachu!',
          'Du bist dran, Glumanda!',
          'Gegnerisches Rattfratz setzt Tackle ein!',
          "Foe's Rattata used Tackle!",
          'Pikachu setzt Donnerblitz ein!',
          'Du schickst Pikachu in den Kampf!',
          'You sent out Pikachu!',
        ];
        for (final text in falsePositives) {
          final result = engine.parse(text);
          expect(
            result?.type,
            isNot(ScannerEventType.trainerBattle),
            reason: 'Adversarial false positive for "$text"',
          );
        }
      });
    });

    group('Gift / Received patterns (9 languages)', () {
      test('parses gift dialogues across all 9 languages', () {
        final cases = <({String text, String expectedName, String lang})>[
          (
            text: 'Du hast Evoli erhalten!',
            expectedName: 'Evoli',
            lang: 'de',
          ),
          (
            text: 'Marvin erhält ein Glumanda!',
            expectedName: 'Glumanda',
            lang: 'de',
          ),
          (
            text: 'You received Eevee!',
            expectedName: 'Eevee',
            lang: 'en',
          ),
          (
            text: 'Vous avez reçu Évoli !',
            expectedName: 'Évoli',
            lang: 'fr',
          ),
          (
            text: '¡Has recibido a Eevee!',
            expectedName: 'Eevee',
            lang: 'es',
          ),
          (
            text: 'Hai ricevuto Eevee!',
            expectedName: 'Eevee',
            lang: 'it',
          ),
          (
            text: 'イーブイを もらった！',
            expectedName: 'イーブイ',
            lang: 'ja',
          ),
          (
            text: '이브이를 받았다!',
            expectedName: '이브이',
            lang: 'ko',
          ),
          (
            text: '获得了 伊布！',
            expectedName: '伊布',
            lang: 'zh-Hans',
          ),
          (
            text: '獲得了 伊布！',
            expectedName: '伊布',
            lang: 'zh-Hant',
          ),
        ];

        for (final c in cases) {
          final result = engine.parse(c.text);
          expect(result, isNotNull, reason: 'Failed to parse "${c.text}"');
          expect(
            result!.type,
            ScannerEventType.gift,
            reason: 'Wrong type for "${c.text}"',
          );
          expect(
            result.extractedPokemonName,
            c.expectedName,
            reason: 'Wrong name for "${c.text}"',
          );
          expect(result.detectedLanguage, c.lang);
        }
      });
    });

    group('Trade patterns (9 languages + priority over gift)', () {
      test('parses trade dialogues across all 9 languages', () {
        final cases = <({String text, String expectedName, String lang})>[
          (
            text: 'Kümmere dich gut um Alpollo!',
            expectedName: 'Alpollo',
            lang: 'de',
          ),
          (
            text: 'Alpollo wurde getauscht!',
            expectedName: 'Alpollo',
            lang: 'de',
          ),
          (
            text: 'Take good care of Haunter!',
            expectedName: 'Haunter',
            lang: 'en',
          ),
          (
            text: 'Prends bien soin de Spectrum !',
            expectedName: 'Spectrum',
            lang: 'fr',
          ),
          (
            text: '¡Cuida bien de Haunter!',
            expectedName: 'Haunter',
            lang: 'es',
          ),
          (
            text: 'Prenditi cura di Haunter!',
            expectedName: 'Haunter',
            lang: 'it',
          ),
          (
            text: 'ゴーストを かわいがってあげてね！',
            expectedName: 'ゴースト',
            lang: 'ja',
          ),
          (
            text: '고우스트를 잘 부탁해!',
            expectedName: '고우스트',
            lang: 'ko',
          ),
          (
            text: '请好好照顾 鬼斯通！',
            expectedName: '鬼斯通',
            lang: 'zh-Hans',
          ),
          (
            text: '請好好照顧 鬼斯通！',
            expectedName: '鬼斯通',
            lang: 'zh-Hant',
          ),
        ];

        for (final c in cases) {
          final result = engine.parse(c.text);
          expect(result, isNotNull, reason: 'Failed to parse "${c.text}"');
          expect(
            result!.type,
            ScannerEventType.trade,
            reason: 'Wrong type for "${c.text}"',
          );
          expect(
            result.extractedPokemonName,
            c.expectedName,
            reason: 'Wrong name for "${c.text}"',
          );
          expect(result.detectedLanguage, c.lang);
        }
      });

      test('trade priority wins over gift when trade and receive words appear together', () {
        final deTrade = engine.parse('Im Tausch gegen Traumato erhältst du Alpollo!');
        expect(deTrade, isNotNull);
        expect(deTrade!.type, ScannerEventType.trade);
        expect(deTrade.extractedPokemonName, 'Alpollo');

        final enTrade = engine.parse('Received Haunter in a trade!');
        expect(enTrade, isNotNull);
        expect(enTrade!.type, ScannerEventType.trade);
        expect(enTrade.extractedPokemonName, 'Haunter');
      });
    });
  });
}
