import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pokevault/i18n/strings.g.dart';
import 'package:pokevault/widgets/dialogs/release_notes_markdown.dart';

void main() {
  group('ReleaseNotesMarkdown Tests', () {
    testWidgets('Renders filtered Markdown in light and dark themes without errors', (
      WidgetTester tester,
    ) async {
      LocaleSettings.setLocaleSync(AppLocale.de);

      const notes = '''
# Title
## 🇬🇧 English
- English item

## 🇩🇪 Deutsch
- **Deutsches Feature** mit `code`
> Zitat
''';

      for (final brightness in [Brightness.light, Brightness.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: const Scaffold(
              body: ReleaseNotesMarkdown(releaseNotes: notes),
            ),
          ),
        );

        expect(find.byType(MarkdownBody), findsOneWidget);
        expect(find.textContaining('Deutsches Feature'), findsOneWidget);
        expect(find.textContaining('English item'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('Handles empty release notes gracefully', (
      WidgetTester tester,
    ) async {
      LocaleSettings.setLocaleSync(AppLocale.en);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ReleaseNotesMarkdown(releaseNotes: ''),
          ),
        ),
      );

      expect(find.byType(MarkdownBody), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Selects Simplified and Traditional Chinese sections for zhHans and zhHant locales', (
      WidgetTester tester,
    ) async {
      const multiLangNotes = '''
# PokéVault v1.7.0

<details>
<summary>🇬🇧 <b>English</b></summary>

* English notes

</details>

<details>
<summary>🇨🇳 <b>简体中文</b></summary>

* **简体中文功能**

</details>

<details>
<summary>🇹🇼 <b>繁體中文</b></summary>

* **繁體中文功能**

</details>
''';

      LocaleSettings.setLocaleSync(AppLocale.zhHans);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ReleaseNotesMarkdown(releaseNotes: multiLangNotes),
          ),
        ),
      );
      expect(find.textContaining('简体中文功能'), findsOneWidget);
      expect(find.textContaining('English notes'), findsNothing);
      expect(find.textContaining('繁體中文功能'), findsNothing);

      LocaleSettings.setLocaleSync(AppLocale.zhHant);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ReleaseNotesMarkdown(releaseNotes: multiLangNotes),
          ),
        ),
      );
      expect(find.textContaining('繁體中文功能'), findsOneWidget);
      expect(find.textContaining('English notes'), findsNothing);
      expect(find.textContaining('简体中文功能'), findsNothing);
    });

    testWidgets('Reacts immediately to runtime locale switches inside TranslationProvider', (
      WidgetTester tester,
    ) async {
      LocaleSettings.setLocaleSync(AppLocale.de);

      const bilingualNotes = '''
## 🇬🇧 English
* English runtime item

## 🇩🇪 Deutsch
* Deutsches Laufzeit-Item
''';

      await tester.pumpWidget(
        TranslationProvider(
          child: const MaterialApp(
            home: Scaffold(
              body: ReleaseNotesMarkdown(releaseNotes: bilingualNotes),
            ),
          ),
        ),
      );

      expect(find.textContaining('Deutsches Laufzeit-Item'), findsOneWidget);
      expect(find.textContaining('English runtime item'), findsNothing);

      LocaleSettings.setLocaleSync(AppLocale.en);
      await tester.pump();

      expect(find.textContaining('English runtime item'), findsOneWidget);
      expect(find.textContaining('Deutsches Laufzeit-Item'), findsNothing);
    });

    testWidgets('Renders h1-h6, horizontal rules, tables, inline HTML, and lists on 320x480 without overflow', (
      WidgetTester tester,
    ) async {
      LocaleSettings.setLocaleSync(AppLocale.de);
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const richMarkdown = '''
## 🇩🇪 Deutsch

# Überschrift 1
#### Überschrift 4
##### Überschrift 5
###### Überschrift 6

<b>Wichtig:</b> Zeile 1<br>Zeile 2 mit <i>Hinweis</i> und <code>flutter test</code>

---

| Plattform | Status |
| :--- | :--- |
| Windows | Bereit |
| Android | Bereit |

- Punkt 1
- Punkt 2
''';

      for (final brightness in [Brightness.light, Brightness.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: const Scaffold(
              body: SingleChildScrollView(
                child: ReleaseNotesMarkdown(releaseNotes: richMarkdown),
              ),
            ),
          ),
        );

        expect(find.byType(MarkdownBody), findsOneWidget);
        expect(find.textContaining('Überschrift 4'), findsOneWidget);
        expect(find.textContaining('Überschrift 6'), findsOneWidget);
        expect(find.textContaining('Windows'), findsOneWidget);
        expect(find.textContaining('Bereit'), findsWidgets);
        expect(find.textContaining('Wichtig:'), findsOneWidget);
        expect(find.textContaining('<b>'), findsNothing);
        expect(find.textContaining('<br>'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
