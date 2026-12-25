import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/services/oauth_callback_page.dart';

void main() {
  group('OAuthCallbackPage', () {
    test('renders valid UTF-8 HTML5 with dark mode media query and branding', () {
      final html = OAuthCallbackPage.render(
        isSuccess: true,
        title: 'Login erfolgreich!',
        message: 'Dein Google Drive-Konto wurde verbunden.',
        closeHint: 'Du kannst dieses Fenster schließen.',
        langCode: 'de',
      );

      expect(html, contains('<!DOCTYPE html>'));
      expect(html, contains('<html lang="de">'));
      expect(html, contains('<meta charset="utf-8"'));
      expect(html, contains('prefers-color-scheme: dark'));
      expect(html, contains('PKScope'));
      expect(html, contains('badge success'));
      expect(html, contains('Login erfolgreich!'));
      expect(html, contains('Dein Google Drive-Konto wurde verbunden.'));
      expect(html, contains('Du kannst dieses Fenster schließen.'));
      expect(html, isNot(contains('http://')));
      expect(html, isNot(contains('https://')));
    });

    test('renders error badge class when isSuccess is false', () {
      final html = OAuthCallbackPage.render(
        isSuccess: false,
        title: 'Login failed',
        message: 'Invalid state parameter.',
        closeHint: 'You can close this window.',
        langCode: 'en',
      );

      expect(html, contains('<html lang="en">'));
      expect(html, contains('badge error'));
      expect(html, contains('Login failed'));
      expect(html, contains('Invalid state parameter.'));
    });

    test('escapes XSS payloads in all dynamic fields', () {
      final html = OAuthCallbackPage.render(
        isSuccess: false,
        title: '<script>alert("xss")</script>',
        message: 'Error & "quoted" <b>bold</b>',
        closeHint: 'Close <img src=x onerror=alert(1)>',
        langCode: 'en" onclick="alert(1)',
      );

      expect(html, isNot(contains('<script>')));
      expect(html, isNot(contains('<img')));
      expect(html, isNot(contains('onclick="alert(1)')));
      expect(html, contains('&lt;script&gt;'));
      expect(html, contains('&amp;'));
      expect(html, contains('&quot;'));
    });

    test('supports runtime locale switching (DE <-> EN)', () {
      LocaleSettings.setLocaleSync(AppLocale.de);
      final deHtml = OAuthCallbackPage.render(
        isSuccess: true,
        title: t.oauth_callback_success_title,
        message: t.oauth_callback_success_message,
        closeHint: t.oauth_callback_success_hint,
        langCode: LocaleSettings.currentLocale.languageCode,
      );
      expect(deHtml, contains('<html lang="de">'));
      expect(deHtml, contains(AppLocale.de.translations.oauth_callback_success_title));

      LocaleSettings.setLocaleSync(AppLocale.en);
      final enHtml = OAuthCallbackPage.render(
        isSuccess: true,
        title: t.oauth_callback_success_title,
        message: t.oauth_callback_success_message,
        closeHint: t.oauth_callback_success_hint,
        langCode: LocaleSettings.currentLocale.languageCode,
      );
      expect(enHtml, contains('<html lang="en">'));
      expect(enHtml, contains(AppLocale.en.translations.oauth_callback_success_title));
      expect(deHtml, isNot(equals(enHtml)));
    });
  });
}
