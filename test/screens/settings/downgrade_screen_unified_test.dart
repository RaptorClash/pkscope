import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pokevault/i18n/strings.g.dart';
import 'package:pokevault/screens/settings/downgrade_screen.dart';
import 'package:pokevault/utils/update_helper.dart';
import 'package:pokevault_core/pokevault_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late DatabaseUpdateService updateService;

  setUpAll(() {
    sqfliteFfiInit();
    PackageInfo.setMockInitialValues(
      appName: 'PokeVault',
      packageName: 'com.pokevault.app',
      version: '1.7.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    LocaleSettings.setLocaleSync(AppLocale.de);
    tempDir = Directory.systemTemp.createTempSync('pv_unified_screen_');
    updateService = DatabaseUpdateService(
      databaseDirectory: tempDir.path,
      databaseFactory: databaseFactoryFfi,
    );
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  List<UpdateInfo> sampleReleases() => [
    UpdateInfo(
      version: 'v1.6.1',
      title: 'PokéVault v1.6.1',
      releaseNotes: 'Cloud-Sync Hotfix',
      downloadUrl: 'https://example.test/v1.6.1.zip',
      extension: '.zip',
      publishedAt: '2026-10-10T10:00:00Z',
      isPrerelease: false,
    ),
    UpdateInfo(
      version: 'v1.7.0-beta.1',
      title: 'PokéVault v1.7.0-beta.1',
      releaseNotes: 'TUI Pixel-Art Beta',
      downloadUrl: 'https://example.test/v1.7.0-beta.1.zip',
      extension: '.zip',
      publishedAt: '2026-11-22T10:00:00Z',
      isPrerelease: true,
    ),
  ];

  DbUpdateManifest sampleManifest() => const DbUpdateManifest(
    manifestVersion: 1,
    schemaVersion: 2,
    latestVersion: '2027.01.02',
    checkedAt: '2027-01-02T03:00:00Z',
    versions: [
      DbVersionEntry(
        version: '2027.01.02',
        publishedAt: '2027-01-02T03:00:00Z',
        schemaVersion: 2,
        assetName: 'pokedex-2027.01.02.sqlite.gz',
        downloadUrl: 'https://example.test/2027.01.02.sqlite.gz',
        sha256Gzip: 'aaa',
        sha256Sqlite: 'bbb',
        contentHash: 'ccc',
        sizeBytesGzip: 11400000,
        sizeBytesSqlite: 49000000,
        diffSummary: '+12 Pokémon · Schema v2',
      ),
      DbVersionEntry(
        version: '2026.12.05',
        publishedAt: '2026-12-05T03:00:00Z',
        schemaVersion: 1,
        assetName: 'pokedex-2026.12.05.sqlite.gz',
        downloadUrl: 'https://example.test/2026.12.05.sqlite.gz',
        sha256Gzip: 'ddd',
        sha256Sqlite: 'eee',
        contentHash: 'fff',
        sizeBytesGzip: 10800000,
        sizeBytesSqlite: 48600000,
        diffSummary: '+1 Band · +4 Z-A Geschenke',
      ),
      DbVersionEntry(
        version: '2026.11.28',
        publishedAt: '2026-11-28T03:00:00Z',
        schemaVersion: 1,
        assetName: 'pokedex-2026.11.28.sqlite.gz',
        downloadUrl: 'https://example.test/2026.11.28.sqlite.gz',
        sha256Gzip: 'ggg',
        sha256Sqlite: 'hhh',
        contentHash: 'iii',
        sizeBytesGzip: 10700000,
        sizeBytesSqlite: 48500000,
        diffSummary: '+2 Bänder · PokéAPI Sync',
      ),
    ],
  );

  Widget buildUnifiedScreen({
    int initialTab = 0,
    Future<void> Function(DbVersionEntry entry)? onActivateDbVersion,
    Future<void> Function()? onResetBundled,
    Future<void> Function()? onUnpin,
  }) {
    return TranslationProvider(
      child: MaterialApp(
        home: DowngradeScreen(
          initialTab: initialTab,
          fetchReleasesOverride: () async => sampleReleases(),
          fetchManifestOverride: () async => sampleManifest(),
          updateServiceOverride: updateService,
          initialDbStateOverride: const DbUpdateLocalState(
            activeVersion: '2026.12.05',
          ),
          onActivateDbVersionOverride: onActivateDbVersion,
          onResetBundledDbOverride: onResetBundled,
          onUnpinDbOverride: onUnpin,
        ),
      ),
    );
  }

  testWidgets('App tab supports search & Stabil/Pre-Release filters', (tester) async {
    await tester.pumpWidget(buildUnifiedScreen(initialTab: 0));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();

    expect(find.text('PokéVault v1.6.1'), findsOneWidget);
    expect(find.text('PokéVault v1.7.0-beta.1'), findsOneWidget);

    // Filter to Pre-Release only
    await tester.tap(find.widgetWithText(FilterChip, t.versions_filter_prerelease));
    await tester.pumpAndSettle();
    expect(find.text('PokéVault v1.6.1'), findsNothing);
    expect(find.text('PokéVault v1.7.0-beta.1'), findsOneWidget);

    // Reset filter to All and search
    await tester.tap(find.widgetWithText(FilterChip, t.versions_filter_all));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Hotfix');
    await tester.pumpAndSettle();
    expect(find.text('PokéVault v1.6.1'), findsOneWidget);
    expect(find.text('PokéVault v1.7.0-beta.1'), findsNothing);
  });

  testWidgets('DB tab shows diff summary, dims incompatible schema v2, filters compatible, and handles downgrade/reset', (tester) async {
    String? activatedVersion;
    var bundledResetCalled = false;

    await tester.pumpWidget(
      buildUnifiedScreen(
        initialTab: 1,
        onActivateDbVersion: (entry) async {
          activatedVersion = entry.version;
          await updateService.saveLocalState(
            DbUpdateLocalState(
              activeVersion: entry.version,
              pinnedVersion: entry.version,
            ),
          );
        },
        onResetBundled: () async {
          bundledResetCalled = true;
          await updateService.markBundledActive();
        },
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(find.text('2027.01.02'), findsOneWidget);
    expect(find.text('2026.12.05'), findsOneWidget);
    expect(find.text('2026.11.28'), findsOneWidget);
    expect(find.textContaining('+1 Band'), findsOneWidget);
    expect(find.text(t.versions_requires_app_update), findsOneWidget);

    // Filter to Compatible only -> hides Schema v2 entry
    await tester.tap(find.widgetWithText(FilterChip, t.versions_filter_compatible));
    await tester.pumpAndSettle();
    expect(find.text('2027.01.02'), findsNothing);
    expect(find.text('2026.12.05'), findsOneWidget);

    // Search for PokéAPI
    await tester.enterText(find.byType(TextField), 'PokéAPI');
    await tester.pumpAndSettle();
    expect(find.text('2026.12.05'), findsNothing);
    expect(find.text('2026.11.28'), findsOneWidget);

    // Downgrade to 2026.11.28
    await tester.runAsync(() async {
      await tester.tap(find.text(t.versions_action_downgrade));
    });
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(activatedVersion, '2026.11.28');

    // Clear search and test offline bundled DB reset
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(t.versions_action_reset));
    await tester.runAsync(() async {
      await tester.tap(find.text(t.versions_action_reset));
    });
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(bundledResetCalled, isTrue);
  });

  testWidgets('Unified DowngradeScreen has zero RenderFlex overflow on narrow 320x480 and switches DE <-> EN', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(buildUnifiedScreen(initialTab: 1));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    LocaleSettings.setLocaleSync(AppLocale.en);
    await tester.pumpAndSettle();
    expect(find.text('Database Versions'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
