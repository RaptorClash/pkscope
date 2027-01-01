import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/utils/location_translator.dart';

void main() {
  group('LocationTranslator word-boundary & locale tests', () {
    tearDown(() {
      LocaleSettings.setLocaleSync(AppLocale.de);
    });

    test('does not corrupt partial English words in German mode', () {
      expect(
        LocationTranslator.translate('Daycare', language: 'de'),
        equals('Daycare'),
      );
      expect(
        LocationTranslator.translate('Pokemon Daycare', language: 'de'),
        equals('Pokemon Daycare'),
      );
      expect(
        LocationTranslator.translate('Defense', language: 'de'),
        equals('Defense'),
      );
      expect(
        LocationTranslator.translate('Defense Curl', language: 'de'),
        equals('Defense Curl'),
      );
      expect(
        LocationTranslator.translate('Nightmare', language: 'de'),
        equals('Nightmare'),
      );
      expect(
        LocationTranslator.translate('Midnight', language: 'de'),
        equals('Midnight'),
      );
      expect(
        LocationTranslator.translate('Backlot', language: 'de'),
        equals('Backlot'),
      );
      expect(
        LocationTranslator.translate('Backyard', language: 'de'),
        equals('Backyard'),
      );
      expect(
        LocationTranslator.translate('Trader', language: 'de'),
        equals('Trader'),
      );
      expect(
        LocationTranslator.translate('Atkinson', language: 'de'),
        equals('Atkinson'),
      );
    });

    test('translates standalone tokens and parenthesized methods in German', () {
      expect(
        LocationTranslator.translate('Level up (Day)', language: 'de'),
        equals('Level up (Tag)'),
      );
      expect(
        LocationTranslator.translate('Level up (Night)', language: 'de'),
        equals('Level up (Nacht)'),
      );
      expect(
        LocationTranslator.translate('High Friendship', language: 'de'),
        equals('High Zuneigung'),
      );
      expect(
        LocationTranslator.translate('Trade w/ Metal Coat', language: 'de'),
        equals('Tausch mit Metal Coat'),
      );
      expect(
        LocationTranslator.translate('Atk > Def', language: 'de'),
        equals('Angriff > Vert.'),
      );
      expect(
        LocationTranslator.translate('Route 1 (Gift)', language: 'de'),
        equals('Route 1 (Geschenk)'),
      );
      expect(
        LocationTranslator.translate('Max Den 12', language: 'de'),
        equals('Dyna-Nest 12'),
      );
    });

    test('applies longest-match-first so specific locations beat prefixes', () {
      expect(
        LocationTranslator.translate('Safari Zone Peak', language: 'de'),
        equals('Safari-Zone (Felslandschaft)'),
      );
      expect(
        LocationTranslator.translate('Safari Zone', language: 'de'),
        equals('Safari-Zone'),
      );
      expect(
        LocationTranslator.translate('Friend Safari (Grass)', language: 'de'),
        equals('Kontaktsafari (Pflanze)'),
      );
    });

    test('translates floor tokens with word boundaries', () {
      expect(
        LocationTranslator.translate('Mt Moon 1f', language: 'de'),
        equals('Mondberg EG'),
      );
      expect(
        LocationTranslator.translate('Mt Moon 2f', language: 'de'),
        equals('Mondberg 1. OG'),
      );
      expect(
        LocationTranslator.translate('Mt Moon B1f', language: 'de'),
        equals('Mondberg U1'),
      );
    });

    test('strips loc_ prefix for DE and non-DE locales', () {
      expect(
        LocationTranslator.translate('loc_Pallet Town', language: 'de'),
        equals('Alabastia'),
      );
      for (final lang in ['en', 'fr', 'ja', 'es']) {
        expect(
          LocationTranslator.translate('loc_Pallet Town', language: lang),
          equals('Pallet Town'),
        );
        expect(
          LocationTranslator.translate('Daycare', language: lang),
          equals('Daycare'),
        );
      }
    });

    test('uses currentLocale.languageCode when language param is omitted', () {
      LocaleSettings.setLocaleSync(AppLocale.fr);
      expect(
        LocationTranslator.translate('loc_Pallet Town'),
        equals('Pallet Town'),
      );
      LocaleSettings.setLocaleSync(AppLocale.de);
      expect(
        LocationTranslator.translate('loc_Pallet Town'),
        equals('Alabastia'),
      );
    });
  });
}
