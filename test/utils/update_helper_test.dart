import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:pkscope/utils/update_helper.dart';

class _FakePathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  final String tempPath;
  _FakePathProviderPlatform(this.tempPath);

  @override
  Future<String?> getTemporaryPath() async => tempPath;
}

class _TrackingHttpClient implements HttpClient {
  int closeCalls = 0;
  bool? lastCloseForce;
  final Future<HttpClientResponse> Function() responseBuilder;

  _TrackingHttpClient(this.responseBuilder);

  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _TrackingHttpClientRequest(responseBuilder);

  @override
  void close({bool force = false}) {
    closeCalls++;
    lastCloseForce = force;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _TrackingHttpClientRequest implements HttpClientRequest {
  final Future<HttpClientResponse> Function() responseBuilder;
  _TrackingHttpClientRequest(this.responseBuilder);

  @override
  Future<HttpClientResponse> close() => responseBuilder();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _TrackingHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  @override
  final int statusCode;
  @override
  final int contentLength;
  final Stream<List<int>> _stream;

  _TrackingHttpClientResponse({
    required this.statusCode,
    required this.contentLength,
    required this._stream,
  });

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) =>
      _stream.listen(
        onData,
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  group('UpdateHelper & UpdateInfo Tests', () {
    test('UpdateInfo Model speichert und mappt Daten korrekt', () {
      final info = UpdateInfo(
        version: 'v1.2.3',
        title: 'Neues Update',
        releaseNotes: 'Viele Fixes',
        downloadUrl: 'https://github.com/test.zip',
        extension: '.zip',
      );

      expect(info.version, equals('v1.2.3'));
      expect(info.title, equals('Neues Update'));
      expect(info.extension, equals('.zip'));
      expect(info.downloadUrl, equals('https://github.com/test.zip'));
    });
  });

  group('UpdateHelper.filterReleaseNotes Tests', () {
    const rawMultiLangNotes = '''
# PokéVault v1.5 Release Notes

## 🇬🇧 English

**New Features**
* **Catch Rate Calculator:** Great feature!
* **Route Tracker:** Directly in dex.

### Bug Fixes
* Fixed crash on start.

## 🇩🇪 Deutsch

**Neue Funktionen**
* **Fangraten-Rechner:** Tolles Feature!
* **Routen-Tracker:** Direkt im Pokédex.

### Fehlerbehebungen
* Absturz beim Start behoben.

**Full Changelog**: https://github.com/RaptorClash/pokevault/compare/v1.4.1...v1.5.0
''';

    test('gibt Originaltext zurück, wenn keine Sprach-Überschriften vorhanden sind', () {
      const plainNotes = 'Einfache Release Notes ohne Sprachsektionen.\n- Fix 1\n- Fix 2';
      expect(UpdateHelper.filterReleaseNotes(plainNotes, 'de'), equals(plainNotes));
      expect(UpdateHelper.filterReleaseNotes(plainNotes, 'en'), equals(plainNotes));
    });

    test('normalisiert CRLF (\\r\\n) zu LF (\\n), wenn keine Sprach-Überschriften vorhanden sind', () {
      const crlfPlainNotes = "Zeile 1\r\nZeile 2\r\nZeile 3";
      expect(UpdateHelper.filterReleaseNotes(crlfPlainNotes, 'de'), equals("Zeile 1\nZeile 2\nZeile 3"));
    });

    test('gibt leeren String zurück bei leerem Input', () {
      expect(UpdateHelper.filterReleaseNotes('', 'de'), equals(''));
      expect(UpdateHelper.filterReleaseNotes('   \n  ', 'de'), equals('   \n  '));
    });

    test('filtert deutsche Sektion heraus, wenn Sprache de ist', () {
      final filtered = UpdateHelper.filterReleaseNotes(rawMultiLangNotes, 'de');

      expect(filtered, contains('# PokéVault v1.5 Release Notes'));
      expect(filtered, contains('## 🇩🇪 Deutsch'));
      expect(filtered, contains('Fangraten-Rechner'));
      expect(filtered, contains('Fehlerbehebungen'));
      expect(filtered, contains('**Full Changelog**:'));

      // Darf keinen englischen Inhalt enthalten
      expect(filtered.contains('## 🇬🇧 English'), isFalse);
      expect(filtered.contains('Catch Rate Calculator'), isFalse);
    });

    test('filtert englische Sektion heraus, wenn Sprache en ist', () {
      final filtered = UpdateHelper.filterReleaseNotes(rawMultiLangNotes, 'en');

      expect(filtered, contains('# PokéVault v1.5 Release Notes'));
      expect(filtered, contains('## 🇬🇧 English'));
      expect(filtered, contains('Catch Rate Calculator'));
      expect(filtered, contains('Bug Fixes'));
      expect(filtered, contains('**Full Changelog**:'));

      // Darf keinen deutschen Inhalt enthalten
      expect(filtered.contains('## 🇩🇪 Deutsch'), isFalse);
      expect(filtered.contains('Fangraten-Rechner'), isFalse);
    });

    test('fällt auf Englisch zurück, wenn Zielsprache nicht in den Notes existiert (z. B. fr)', () {
      final filtered = UpdateHelper.filterReleaseNotes(rawMultiLangNotes, 'fr');

      expect(filtered, contains('## 🇬🇧 English'));
      expect(filtered, contains('Catch Rate Calculator'));
      expect(filtered.contains('## 🇩🇪 Deutsch'), isFalse);
    });

    test('fällt auf erste verfügbare Sektion zurück, wenn weder Ziel noch Englisch vorhanden ist', () {
      const germanOnlyNotes = '''
## 🇩🇪 Deutsch
Nur deutsche Notizen.
''';
      final filtered = UpdateHelper.filterReleaseNotes(germanOnlyNotes, 'es');
      expect(filtered, contains('## 🇩🇪 Deutsch'));
      expect(filtered, contains('Nur deutsche Notizen.'));
    });

    test('erkennt verschiedene Heading-Formate (German, Deutsch, [DE], [EN], Flaggen)', () {
      const altNotes = '''
# Info
## German
Deutscher Text.

## English
English text.
''';
      expect(UpdateHelper.filterReleaseNotes(altNotes, 'de'), contains('Deutscher Text.'));
      expect(UpdateHelper.filterReleaseNotes(altNotes, 'de').contains('English text.'), isFalse);
      expect(UpdateHelper.filterReleaseNotes(altNotes, 'en'), contains('English text.'));
      expect(UpdateHelper.filterReleaseNotes(altNotes, 'en').contains('Deutscher Text.'), isFalse);
    });

    test('funktioniert mit h1 Sprach-Headings (# 🇬🇧 English / # 🇩🇪 Deutsch)', () {
      const h1Notes = '''
# 🇬🇧 English
English details.

# 🇩🇪 Deutsch
Deutsche Details.
''';
      expect(UpdateHelper.filterReleaseNotes(h1Notes, 'de'), contains('Deutsche Details.'));
      expect(UpdateHelper.filterReleaseNotes(h1Notes, 'de').contains('English details.'), isFalse);
    });

    test('normalisiert Locale-Codes wie de_DE oder de-AT auf de', () {
      expect(UpdateHelper.filterReleaseNotes(rawMultiLangNotes, 'de_DE'), contains('Fangraten-Rechner'));
      expect(UpdateHelper.filterReleaseNotes(rawMultiLangNotes, 'de-AT'), contains('Fangraten-Rechner'));
      expect(UpdateHelper.filterReleaseNotes(rawMultiLangNotes, 'en_US'), contains('Catch Rate Calculator'));
    });

    test('entfernt Trennlinien (---) zwischen Sektionen am Ende der Sprachnotiz', () {
      const notesWithDivider = '''
# Notes
## 🇬🇧 English
English line.

---

## 🇩🇪 Deutsch
Deutsche Zeile.
''';
      final filteredEn = UpdateHelper.filterReleaseNotes(notesWithDivider, 'en');
      expect(filteredEn.trim().endsWith('---'), isFalse);
      expect(filteredEn, contains('English line.'));
    });

    test('erkennt spanische/französische Titel mit Präposition "de" nicht fälschlich als Deutsch', () {
      const multiLangWithSpanish = '''
# Notes
## 🇪🇸 Notas de la versión
Contenido en español.

## 🇩🇪 Deutsch
Deutscher Inhalt.
''';
      // Spanisch darf nicht als de geparst werden
      final filteredEs = UpdateHelper.filterReleaseNotes(multiLangWithSpanish, 'es');
      expect(filteredEs, contains('Contenido en español.'));

      final filteredDe = UpdateHelper.filterReleaseNotes(multiLangWithSpanish, 'de');
      expect(filteredDe, contains('Deutscher Inhalt.'));
      expect(filteredDe.contains('Contenido en español.'), isFalse);
    });

    test('funktioniert mit Windows CRLF (\\r\\n) Zeilenumbrüchen', () {
      const crlfNotes = "# Notes\r\n\r\n## 🇬🇧 English\r\nLine 1\r\n\r\n## 🇩🇪 Deutsch\r\nZeile 1\r\n";
      final filtered = UpdateHelper.filterReleaseNotes(crlfNotes, 'de');
      expect(filtered, contains('Zeile 1'));
      expect(filtered.contains('Line 1'), isFalse);
    });

    test('erkennt und filtert alle 13 Sprachen in aufklappbaren <details><summary>-Blöcken', () {
      const collapsibleNotes = '''
# PokéVault v1.7.0 Release Notes — "The Language Expansion"

<details>
<summary>🇬🇧 <b>English</b></summary>

**New Features**
* Great English feature.

</details>

<details>
<summary>🇩🇪 <b>Deutsch</b></summary>

**Neue Funktionen**
* Tolles deutsches Feature.

</details>

<details>
<summary>🇫🇷 <b>Français</b></summary>

**Nouvelles fonctionnalités**
* Fonctionnalité française.

</details>

<details>
<summary>🇯🇵 <b>日本語</b></summary>

**新機能**
* 日本語の機能。

</details>

<details>
<summary>🇰🇷 <b>한국어</b></summary>

**새로운 기능**
* 한국어 기능.

</details>

<details>
<summary>🇨🇳 <b>简体中文</b></summary>

**新功能**
* 简体中文功能。

</details>

<details>
<summary>🇹🇼 <b>繁體中文</b></summary>

**新功能**
* 繁體中文功能。

</details>

<details>
<summary>🇵🇹 <b>Português</b></summary>

**Novos Recursos**
* Recurso em português.

</details>

<details>
<summary>🇳🇱 <b>Nederlands</b></summary>

**Nieuwe functies**
* Nederlandse functie.

</details>

<details>
<summary>🇵🇱 <b>Polski</b></summary>

**Nowe funkcje**
* Polska funkcja.

</details>

<details>
<summary>🇷🇺 <b>Русский</b></summary>

**Новые возможности**
* Русская функция.

</details>
''';

      // Test German
      final filteredDe = UpdateHelper.filterReleaseNotes(collapsibleNotes, 'de');
      expect(filteredDe, contains('Tolles deutsches Feature.'));
      expect(filteredDe.contains('Great English feature.'), isFalse);
      expect(filteredDe.contains('<details>'), isFalse);
      expect(filteredDe.contains('</details>'), isFalse);
      expect(filteredDe.contains('<summary>'), isFalse);

      // Test Korean
      final filteredKo = UpdateHelper.filterReleaseNotes(collapsibleNotes, 'ko');
      expect(filteredKo, contains('한국어 기능.'));
      expect(filteredKo.contains('Tolles deutsches Feature.'), isFalse);
      expect(filteredKo.contains('<details>'), isFalse);

      // Test Russian
      final filteredRu = UpdateHelper.filterReleaseNotes(collapsibleNotes, 'ru');
      expect(filteredRu, contains('Русская функция.'));

      // Test Simplified Chinese
      final filteredZhHans = UpdateHelper.filterReleaseNotes(collapsibleNotes, 'zh-Hans');
      expect(filteredZhHans, contains('简体中文功能。'));

      // Test Traditional Chinese
      final filteredZhHant = UpdateHelper.filterReleaseNotes(collapsibleNotes, 'zh-Hant');
      expect(filteredZhHant, contains('繁體中文功能。'));

      // Test Portuguese
      final filteredPt = UpdateHelper.filterReleaseNotes(collapsibleNotes, 'pt');
      expect(filteredPt, contains('Recurso em português.'));

      // Test Dutch
      final filteredNl = UpdateHelper.filterReleaseNotes(collapsibleNotes, 'nl');
      expect(filteredNl, contains('Nederlandse functie.'));

      // Test Polish
      final filteredPl = UpdateHelper.filterReleaseNotes(collapsibleNotes, 'pl');
      expect(filteredPl, contains('Polska funkcja.'));
    });

    test('behandelt ## Unterüberschriften im letzten <details>-Block nicht als commonFooter', () {
      const detailsWithSubheadings = '''
# PokéVault v1.8.0

<details>
<summary>🇬🇧 <b>English</b></summary>

## New Features
* Cool English feature

</details>

<details>
<summary>🇩🇪 <b>Deutsch</b></summary>

## Neue Funktionen
* Tolles deutsches Feature

## Fehlerbehebungen
* Wichtiges deutsches Bugfix

</details>

**Full Changelog**: https://github.com/RaptorClash/pokevault/compare/v1.7.0...v1.8.0
''';

      final filteredEn = UpdateHelper.filterReleaseNotes(detailsWithSubheadings, 'en');
      expect(filteredEn, contains('## New Features'));
      expect(filteredEn, contains('Cool English feature'));
      expect(filteredEn, contains('**Full Changelog**:'));
      expect(filteredEn.contains('## Neue Funktionen'), isFalse);
      expect(filteredEn.contains('## Fehlerbehebungen'), isFalse);
      expect(filteredEn.contains('Tolles deutsches Feature'), isFalse);

      final filteredDe = UpdateHelper.filterReleaseNotes(detailsWithSubheadings, 'de');
      expect(filteredDe, contains('## Neue Funktionen'));
      expect(filteredDe, contains('## Fehlerbehebungen'));
      expect(filteredDe, contains('Wichtiges deutsches Bugfix'));
      expect(filteredDe, contains('**Full Changelog**:'));
      expect(filteredDe.contains('<details>'), isFalse);
      expect(filteredDe.contains('</details>'), isFalse);
      expect(filteredDe.contains('<summary>'), isFalse);
    });

    test('erkennt mehrzeilige <summary>-Tags und eingerückte Sprach-Überschriften', () {
      const multilineAndIndented = '''
# Release Notes

<details>
<summary>
  🇬🇧 <b>English</b>
</summary>

* English bullet

</details>

<details>
<summary>
  🇩🇪 <b>Deutsch</b>
</summary>

* Deutscher Punkt

</details>
''';
      final filteredDe = UpdateHelper.filterReleaseNotes(multilineAndIndented, 'de');
      expect(filteredDe, contains('Deutscher Punkt'));
      expect(filteredDe.contains('English bullet'), isFalse);

      const indentedHeadings = '''
  ## 🇬🇧 English
* English item

  ## 🇩🇪 Deutsch
* Deutsches Item
''';
      final filteredIndented = UpdateHelper.filterReleaseNotes(indentedHeadings, 'de');
      expect(filteredIndented, contains('Deutsches Item'));
      expect(filteredIndented.contains('English item'), isFalse);
    });

    test('normalisiert zh_Hans, zh_Hant und fällt bei reinem zh auf zh-hans zurück', () {
      const zhNotes = '''
<details>
<summary>🇬🇧 <b>English</b></summary>

* English fallback

</details>

<details>
<summary>🇨🇳 <b>简体中文</b></summary>

* 简体中文更新内容

</details>

<details>
<summary>🇹🇼 <b>繁體中文</b></summary>

* 繁體中文更新內容

</details>
''';

      final hans = UpdateHelper.filterReleaseNotes(zhNotes, 'zh_Hans');
      expect(hans, contains('简体中文更新内容'));
      expect(hans.contains('English fallback'), isFalse);

      final hant = UpdateHelper.filterReleaseNotes(zhNotes, 'zh_Hant');
      expect(hant, contains('繁體中文更新內容'));
      expect(hant.contains('English fallback'), isFalse);

      final bareZh = UpdateHelper.filterReleaseNotes(zhNotes, 'zh');
      expect(bareZh, contains('简体中文更新内容'));
      expect(bareZh.contains('English fallback'), isFalse);
    });

    test('normalisiert Inline-HTML (<br>, <b>, <strong>, <i>, <em>, <code>) zu sauberem Markdown', () {
      const singleLangHtml = '<b>Wichtig:</b> Zeile 1<br>Zeile 2<br/>Mit <i>Kursiv</i>, <strong>Fett</strong>, <em>Betont</em> und <code>flutter test</code>';
      final normalizedSingle = UpdateHelper.filterReleaseNotes(singleLangHtml, 'de');
      expect(normalizedSingle, contains('**Wichtig:**'));
      expect(normalizedSingle, contains('Zeile 1\nZeile 2'));
      expect(normalizedSingle, contains('*Kursiv*'));
      expect(normalizedSingle, contains('**Fett**'));
      expect(normalizedSingle, contains('*Betont*'));
      expect(normalizedSingle, contains('`flutter test`'));
      expect(normalizedSingle.contains('<br'), isFalse);
      expect(normalizedSingle.contains('<b>'), isFalse);
      expect(normalizedSingle.contains('<code>'), isFalse);

      const multiLangHtml = '''
## 🇬🇧 English
<b>New:</b> English<br/>Line

## 🇩🇪 Deutsch
<b>Neu:</b> Deutsch<br>Zeile mit <i>Info</i>
''';
      final normalizedDe = UpdateHelper.filterReleaseNotes(multiLangHtml, 'de');
      expect(normalizedDe, contains('**Neu:** Deutsch\nZeile mit *Info*'));
      expect(normalizedDe.contains('<br>'), isFalse);
      expect(normalizedDe.contains('<b>'), isFalse);
    });
  });

  group('UpdateHelper.isIgnoredReleaseTag Tests', () {
    test('ignoriert data-latest (case-insensitive & mit Whitespace)', () {
      expect(UpdateHelper.isIgnoredReleaseTag('data-latest'), isTrue);
      expect(UpdateHelper.isIgnoredReleaseTag('DATA-LATEST'), isTrue);
      expect(UpdateHelper.isIgnoredReleaseTag('  data-latest  '), isTrue);
    });

    test('akzeptiert normale App-Release-Tags und leere Strings', () {
      expect(UpdateHelper.isIgnoredReleaseTag('v1.7.0'), isFalse);
      expect(UpdateHelper.isIgnoredReleaseTag('v1.7.0-beta.1'), isFalse);
      expect(UpdateHelper.isIgnoredReleaseTag('1.6.1'), isFalse);
      expect(UpdateHelper.isIgnoredReleaseTag(''), isFalse);
    });
  });

  group('UpdateHelper.selectReleaseAsset Tests', () {
    test('Windows: bevorzugt GUI-ZIP gegenüber CLI/TUI-ZIP trotz alphabetischer Reihenfolge', () {
      final assets = [
        {
          'name': 'PKScope_CLI_TUI_V1.7.0_Windows.zip',
          'browser_download_url': 'https://example.com/PKScope_CLI_TUI_V1.7.0_Windows.zip',
        },
        {
          'name': 'PKScope_V1.7.0_Windows.zip',
          'browser_download_url': 'https://example.com/PKScope_V1.7.0_Windows.zip',
        },
        {
          'name': 'PKScope_V1.7.0.apk',
          'browser_download_url': 'https://example.com/PKScope_V1.7.0.apk',
        },
      ];

      final selected = UpdateHelper.selectReleaseAsset(assets, platformOverride: 'windows');
      expect(selected, isNotNull);
      expect(selected!.downloadUrl, equals('https://example.com/PKScope_V1.7.0_Windows.zip'));
      expect(selected.extension, equals('.zip'));
    });

    test('Windows: unterstützt Legacy-Asset-Namen (z. B. PokeVault_V1.6.1_Windows.zip) für Downgrades', () {
      final assets = [
        {
          'name': 'PokeVault_V1.6.1.apk',
          'browser_download_url': 'https://example.com/PokeVault_V1.6.1.apk',
        },
        {
          'name': 'PokeVault_V1.6.1_Windows.zip',
          'browser_download_url': 'https://example.com/PokeVault_V1.6.1_Windows.zip',
        },
      ];

      final selected = UpdateHelper.selectReleaseAsset(assets, platformOverride: 'windows');
      expect(selected, isNotNull);
      expect(selected!.downloadUrl, equals('https://example.com/PokeVault_V1.6.1_Windows.zip'));
      expect(selected.extension, equals('.zip'));
    });

    test('Linux: ignoriert CLI/TUI & Windows-ZIPs und priorisiert .AppImage vor .tar.gz', () {
      final assets = [
        {
          'name': 'PKScope_CLI_TUI_V1.7.0_Linux.tar.gz',
          'browser_download_url': 'https://example.com/PKScope_CLI_TUI_V1.7.0_Linux.tar.gz',
        },
        {
          'name': 'PKScope_CLI_TUI_V1.7.0_Windows.zip',
          'browser_download_url': 'https://example.com/PKScope_CLI_TUI_V1.7.0_Windows.zip',
        },
        {
          'name': 'PKScope_V1.7.0.AppImage',
          'browser_download_url': 'https://example.com/PKScope_V1.7.0.AppImage',
        },
        {
          'name': 'PKScope_V1.7.0.tar.gz',
          'browser_download_url': 'https://example.com/PKScope_V1.7.0.tar.gz',
        },
        {
          'name': 'PKScope_V1.7.0_Windows.zip',
          'browser_download_url': 'https://example.com/PKScope_V1.7.0_Windows.zip',
        },
      ];

      final selected = UpdateHelper.selectReleaseAsset(assets, platformOverride: 'linux');
      expect(selected, isNotNull);
      expect(selected!.downloadUrl, equals('https://example.com/PKScope_V1.7.0.AppImage'));
      expect(selected.extension, equals('.appimage'));
    });

    test('Linux: fällt auf GUI .tar.gz zurück (mit vollständiger .tar.gz Extension), wenn kein AppImage vorhanden ist', () {
      final assets = [
        {
          'name': 'PKScope_CLI_TUI_V1.7.0_Linux.tar.gz',
          'browser_download_url': 'https://example.com/PKScope_CLI_TUI_V1.7.0_Linux.tar.gz',
        },
        {
          'name': 'PKScope_V1.7.0.tar.gz',
          'browser_download_url': 'https://example.com/PKScope_V1.7.0.tar.gz',
        },
        {
          'name': 'PKScope_V1.7.0_Windows.zip',
          'browser_download_url': 'https://example.com/PKScope_V1.7.0_Windows.zip',
        },
      ];

      final selected = UpdateHelper.selectReleaseAsset(assets, platformOverride: 'linux');
      expect(selected, isNotNull);
      expect(selected!.downloadUrl, equals('https://example.com/PKScope_V1.7.0.tar.gz'));
      expect(selected.extension, equals('.tar.gz'));
    });

    test('Android: wählt .apk und ignoriert andere Plattform-Assets', () {
      final assets = [
        {
          'name': 'PKScope_CLI_TUI_V1.7.0_Linux.tar.gz',
          'browser_download_url': 'https://example.com/PKScope_CLI_TUI_V1.7.0_Linux.tar.gz',
        },
        {
          'name': 'PKScope_V1.7.0_Windows.zip',
          'browser_download_url': 'https://example.com/PKScope_V1.7.0_Windows.zip',
        },
        {
          'name': 'PKScope_V1.7.0.APK',
          'browser_download_url': 'https://example.com/PKScope_V1.7.0.APK',
        },
      ];

      final selected = UpdateHelper.selectReleaseAsset(assets, platformOverride: 'android');
      expect(selected, isNotNull);
      expect(selected!.downloadUrl, equals('https://example.com/PKScope_V1.7.0.APK'));
      expect(selected.extension, equals('.apk'));
    });

    test('Adversarial: leere Liste, nur CLI/TUI-Assets, fehlende Felder und gemischte Groß-/Kleinschreibung', () {
      expect(UpdateHelper.selectReleaseAsset([], platformOverride: 'windows'), isNull);
      expect(UpdateHelper.selectReleaseAsset([], platformOverride: 'linux'), isNull);
      expect(UpdateHelper.selectReleaseAsset([], platformOverride: 'android'), isNull);

      final onlyCliAssets = [
        {'name': 'PKScope_CLI_TUI_V1.7.0_Windows.zip', 'browser_download_url': 'https://example.com/cli.zip'},
        {'name': 'PKScope_CLI_TUI_V1.7.0_Linux.tar.gz', 'browser_download_url': 'https://example.com/cli.tar.gz'},
        {'name': 'PKScope_headless_V1.7.0.zip', 'browser_download_url': 'https://example.com/headless.zip'},
        {'name': null, 'browser_download_url': 'https://example.com/broken1'},
        {'name': 'PKScope_V1.7.0_Windows.zip', 'browser_download_url': null},
        'not-a-map',
      ];
      expect(UpdateHelper.selectReleaseAsset(onlyCliAssets, platformOverride: 'windows'), isNull);
      expect(UpdateHelper.selectReleaseAsset(onlyCliAssets, platformOverride: 'linux'), isNull);

      final mixedCaseLinux = [
        {'name': 'PKScope_V1.7.0.TAR.GZ', 'browser_download_url': 'https://example.com/app.TAR.GZ'},
      ];
      final res = UpdateHelper.selectReleaseAsset(mixedCaseLinux, platformOverride: 'linux');
      expect(res, isNotNull);
      expect(res!.extension, equals('.tar.gz'));
    });
  });

  group('UpdateHelper.buildWindowsUpdateBatchScript Tests (TDD)', () {
    test('inspects ZIP root executables via ZipFile::OpenRead, cleans up stale binary, and launches TARGET_EXE', () {
      final script = UpdateHelper.buildWindowsUpdateBatchScript(
        zipPath: r'C:\Temp\PKScope_1.6.1.zip',
        appDir: r'C:\Apps\PKScope',
        currentExePath: r'C:\Apps\PKScope\PKScope.exe',
        vbsPath: r'C:\Temp\run_hidden.vbs',
        targetExeFilePath: r'C:\Temp\update_pkscope_target.txt',
      );

      expect(script, contains('System.IO.Compression.ZipFile'));
      expect(script, contains('OpenRead('));
      expect(script, contains('Expand-Archive'));
      expect(script, contains('PKScope.exe'));
      expect(script, contains('PokeVault.exe'));
      expect(script, contains('Remove-Item'));
      expect(script, contains('update_pkscope_target.txt'));
      expect(script, contains('for /f "usebackq delims=" %%I in'));
      expect(script, contains('start "" "%TARGET_EXE%"'));
      expect(script, contains('del "%~f0"'));
    });

    test('falls back to currentExePath and cleans up temp files even if extraction fails or target file is missing', () {
      final script = UpdateHelper.buildWindowsUpdateBatchScript(
        zipPath: 'C:/Temp/PKScope_1.7.0.zip',
        appDir: 'C:/Apps/PKScope',
        currentExePath: 'C:/Apps/PKScope/PKScope.exe',
        vbsPath: 'C:/Temp/run_hidden.vbs',
      );

      expect(script, contains(r'set "TARGET_EXE=C:\Apps\PKScope\PKScope.exe"'));
      expect(script, contains(r'C:\Temp\update_pkscope_target.txt'));
      expect(script, contains(r'del "C:\Temp\PKScope_1.7.0.zip"'));
      expect(script, contains(r'del "C:\Temp\run_hidden.vbs"'));
      expect(script, contains(r'del "C:\Temp\update_pkscope_target.txt"'));
    });

    test('adversarial: escapes apostrophes and spaces safely for PowerShell single-quoted literals', () {
      final script = UpdateHelper.buildWindowsUpdateBatchScript(
        zipPath: r"C:\Users\O'Connor\Temp Dir\PKScope_1.7.0.zip",
        appDir: r"C:\Users\O'Connor\PKScope App",
        currentExePath: r"C:\Users\O'Connor\PKScope App\PKScope.exe",
        vbsPath: r"C:\Users\O'Connor\Temp Dir\run_hidden.vbs",
        targetExeFilePath: r"C:\Users\O'Connor\Temp Dir\target.txt",
      );

      expect(script, contains(r"'C:\Users\O''Connor\Temp Dir\PKScope_1.7.0.zip'"));
      expect(script, contains(r"'C:\Users\O''Connor\PKScope App'"));
      expect(script, contains(r"'C:\Users\O''Connor\PKScope App\PKScope.exe'"));
      expect(script, contains(r"'C:\Users\O''Connor\Temp Dir\target.txt'"));
    });
  });

  group('UpdateHelper.downloadOnly resource cleanup Tests (#113)', () {
    late Directory tempDir;
    late PathProviderPlatform prevPathProvider;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('pkscope_update_dl_test_');
      prevPathProvider = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir.path);
      UpdateHelper.retryDelayForTesting = Duration.zero;
    });

    tearDown(() async {
      UpdateHelper.resetForTesting();
      PathProviderPlatform.instance = prevPathProvider;
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('closes HttpClient & sink, deletes partial file on stream error, and succeeds on retry', () async {
      final clients = <_TrackingHttpClient>[];
      int attempt = 0;

      final savedPath = await HttpOverrides.runZoned(
        () => UpdateHelper.downloadOnly(
          'https://example.com/PKScope_1.7.1.zip',
          '1.7.1',
          '.zip',
          (_) {},
        ),
        createHttpClient: (_) {
          attempt++;
          final currentAttempt = attempt;
          final client = _TrackingHttpClient(() async {
            if (currentAttempt == 1) {
              final controller = StreamController<List<int>>();
              Future.microtask(() {
                controller.add([1, 2, 3, 4]);
                controller.addError(const SocketException('connection reset'));
                controller.close();
              });
              return _TrackingHttpClientResponse(
                statusCode: 200,
                contentLength: 10,
                stream: controller.stream,
              );
            }
            return _TrackingHttpClientResponse(
              statusCode: 200,
              contentLength: 6,
              stream: Stream.value([10, 20, 30, 40, 50, 60]),
            );
          });
          clients.add(client);
          return client;
        },
      );

      expect(clients.length, 2);
      expect(clients[0].closeCalls, 1);
      expect(clients[0].lastCloseForce, isTrue);
      expect(clients[1].closeCalls, 1);
      expect(File(savedPath).readAsBytesSync(), [10, 20, 30, 40, 50, 60]);
    });

    test('closes HttpClient on every non-200 HTTP response attempt', () async {
      final clients = <_TrackingHttpClient>[];

      await expectLater(
        () => HttpOverrides.runZoned(
          () => UpdateHelper.downloadOnly(
            'https://example.com/missing.zip',
            '1.7.1',
            '.zip',
            (_) {},
          ),
          createHttpClient: (_) {
            final client = _TrackingHttpClient(
              () async => _TrackingHttpClientResponse(
                statusCode: 500,
                contentLength: 0,
                stream: const Stream.empty(),
              ),
            );
            clients.add(client);
            return client;
          },
        ),
        throwsException,
      );

      expect(clients.length, 3);
      for (final client in clients) {
        expect(client.closeCalls, 1);
      }
      expect(tempDir.listSync(), isEmpty);
    });

    test('closes HttpClient and deletes partial file before retry delay elapses', () async {
      UpdateHelper.retryDelayForTesting = const Duration(milliseconds: 120);
      final clients = <_TrackingHttpClient>[];
      final firstAttemptFailed = Completer<void>();
      int attempt = 0;

      final dlFuture = HttpOverrides.runZoned(
        () => UpdateHelper.downloadOnly(
          'https://example.com/PKScope_1.7.1.zip',
          '1.7.1',
          '.zip',
          (_) {},
        ),
        createHttpClient: (_) {
          attempt++;
          final currentAttempt = attempt;
          final client = _TrackingHttpClient(() async {
            if (currentAttempt == 1) {
              final controller = StreamController<List<int>>();
              Future.microtask(() {
                controller.add([1, 2, 3, 4]);
                controller.addError(const SocketException('connection reset'));
                controller.close();
                if (!firstAttemptFailed.isCompleted) {
                  firstAttemptFailed.complete();
                }
              });
              return _TrackingHttpClientResponse(
                statusCode: 200,
                contentLength: 10,
                stream: controller.stream,
              );
            }
            return _TrackingHttpClientResponse(
              statusCode: 200,
              contentLength: 4,
              stream: Stream.value([10, 20, 30, 40]),
            );
          });
          clients.add(client);
          return client;
        },
      );

      late String savedPath;
      try {
        await firstAttemptFailed.future;
        await Future<void>.delayed(const Duration(milliseconds: 25));

        expect(clients.length, 1);
        expect(clients[0].closeCalls, 1);
        expect(clients[0].lastCloseForce, isTrue);
        expect(tempDir.listSync(), isEmpty);
      } finally {
        savedPath = await dlFuture;
      }

      expect(clients.length, 2);
      expect(File(savedPath).readAsBytesSync(), [10, 20, 30, 40]);
    });
  });
}
