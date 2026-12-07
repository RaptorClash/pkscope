import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pokevault/i18n/strings.g.dart';
import 'package:pokevault/screens/settings/downgrade_screen.dart';
import 'package:pokevault/screens/settings/widgets/misc_settings_cards.dart';
import 'package:pokevault/services/database_service.dart';
import 'package:pokevault/utils/notification_helper.dart';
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
    Future<bool> Function()? onApplyPendingDb,
  }) {
    return TranslationProvider(
      child: MaterialApp(
        scaffoldMessengerKey: NotificationHelper.scaffoldMessengerKey,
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
          onApplyPendingDbOverride: onApplyPendingDb,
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

    Future<void> waitForProgressDone() async {
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump();
        if (find.byType(LinearProgressIndicator).evaluate().isEmpty) break;
      }
      await tester.pumpAndSettle();
    }

    // Downgrade to 2026.11.28 (requires confirmation dialog)
    await tester.tap(find.text(t.versions_action_downgrade));
    await tester.pumpAndSettle();
    expect(find.text(t.versions_confirm_downgrade_title), findsOneWidget);
    expect(
      find.text(t.versions_confirm_downgrade_body.replaceAll('{version}', '2026.11.28')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(t.versions_action_downgrade),
      ),
    );
    await tester.pump();
    await waitForProgressDone();
    expect(activatedVersion, '2026.11.28');

    // Clear search and test offline bundled DB reset (requires confirmation dialog)
    NotificationHelper.scaffoldMessengerKey.currentState?.hideCurrentSnackBar();
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(t.versions_action_reset));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.versions_action_reset));
    await tester.pumpAndSettle();
    expect(find.text(t.versions_confirm_reset_title), findsOneWidget);
    expect(find.text(t.versions_confirm_reset_body), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(t.versions_action_reset),
      ),
    );
    await tester.pump();
    await waitForProgressDone();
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

  testWidgets('DB tab formats diffCounts and diffKind localized in DE <-> EN with legacy fallback', (tester) async {
    const structuredManifest = DbUpdateManifest(
      manifestVersion: 1,
      schemaVersion: 1,
      latestVersion: '2026.12.12',
      checkedAt: '2026-12-12T03:00:00Z',
      versions: [
        DbVersionEntry(
          version: '2026.12.12',
          publishedAt: '2026-12-12T03:00:00Z',
          schemaVersion: 1,
          assetName: 'a.gz',
          downloadUrl: 'https://example.test/a.gz',
          sha256Gzip: 'a',
          sha256Sqlite: 'b',
          contentHash: 'c',
          sizeBytesGzip: 1000000,
          sizeBytesSqlite: 2000000,
          diffSummary: 'Initial OTA snapshot',
          diffKind: 'initial',
          diffCounts: {},
        ),
        DbVersionEntry(
          version: '2026.12.05',
          publishedAt: '2026-12-05T03:00:00Z',
          schemaVersion: 1,
          assetName: 'b.gz',
          downloadUrl: 'https://example.test/b.gz',
          sha256Gzip: 'a',
          sha256Sqlite: 'b',
          contentHash: 'c',
          sizeBytesGzip: 1000000,
          sizeBytesSqlite: 2000000,
          diffSummary: '+3 Forms · +2 Ribbons/Marks',
          diffKind: 'changes',
          diffCounts: {'forms': 3, 'ribbons': 2},
        ),
        DbVersionEntry(
          version: '2026.11.28',
          publishedAt: '2026-11-28T03:00:00Z',
          schemaVersion: 1,
          assetName: 'c.gz',
          downloadUrl: 'https://example.test/c.gz',
          sha256Gzip: 'a',
          sha256Sqlite: 'b',
          contentHash: 'c',
          sizeBytesGzip: 1000000,
          sizeBytesSqlite: 2000000,
          diffSummary: 'Data corrections (row counts unchanged)',
          diffKind: 'corrections',
          diffCounts: {},
        ),
        DbVersionEntry(
          version: '2026.11.21',
          publishedAt: '2026-11-21T03:00:00Z',
          schemaVersion: 1,
          assetName: 'd.gz',
          downloadUrl: 'https://example.test/d.gz',
          sha256Gzip: 'a',
          sha256Sqlite: 'b',
          contentHash: 'c',
          sizeBytesGzip: 1000000,
          sizeBytesSqlite: 2000000,
          diffSummary: 'Legacy Manual Note',
        ),
      ],
    );

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: DowngradeScreen(
            initialTab: 1,
            fetchReleasesOverride: () async => const [],
            fetchManifestOverride: () async => structuredManifest,
            updateServiceOverride: updateService,
            initialDbStateOverride: const DbUpdateLocalState(
              activeVersion: '2026.12.05',
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    // German localized strings
    expect(find.text('Initialer OTA-Snapshot'), findsOneWidget);
    expect(find.text('+3 Formen · +2 Bänder/Zeichen'), findsOneWidget);
    expect(find.text('Daten-Korrekturen (Zeilenanzahl unverändert)'), findsOneWidget);
    expect(find.text('Legacy Manual Note'), findsOneWidget);

    // Switch to English -> updates dynamically
    LocaleSettings.setLocaleSync(AppLocale.en);
    await tester.pumpAndSettle();
    expect(find.text('Initial OTA snapshot'), findsOneWidget);
    expect(find.text('+3 Forms · +2 Ribbons/Marks'), findsOneWidget);
    expect(find.text('Data corrections (row counts unchanged)'), findsOneWidget);
    expect(find.text('Legacy Manual Note'), findsOneWidget);
  });

  testWidgets('UpdatesCard shows pinned notice on manual check and deferred-lock notice when reloadAppDatabase fails to swap', (tester) async {
    final mockClient = MockClient((req) async {
      return http.Response(
        jsonEncode({
          'manifest_version': 1,
          'schema_version': 1,
          'latest_version': '2026.12.12',
          'checked_at': '2026-12-12T03:00:00Z',
          'versions': [
            {
              'version': '2026.12.12',
              'published_at': '2026-12-12T03:00:00Z',
              'schema_version': 1,
              'asset_name': 'new.gz',
              'download_url': 'https://example.test/new.gz',
              'sha256_gzip': 'g1',
              'sha256_sqlite': 's1',
              'content_hash': 'h1',
              'size_bytes_gzip': 100,
              'size_bytes_sqlite': 200,
            },
            {
              'version': '2026.12.01',
              'published_at': '2026-12-01T03:00:00Z',
              'schema_version': 1,
              'asset_name': 'old.gz',
              'download_url': 'https://example.test/old.gz',
              'sha256_gzip': 'g0',
              'sha256_sqlite': 's0',
              'content_hash': 'h0',
              'size_bytes_gzip': 100,
              'size_bytes_sqlite': 200,
            },
          ],
        }),
        200,
      );
    });

    final cardService = DatabaseUpdateService(
      databaseDirectory: tempDir.path,
      httpClient: mockClient,
      databaseFactory: databaseFactoryFfi,
      manifestUrl: 'https://example.test/manifest.json',
    );
    await tester.runAsync(
      () => cardService.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.01',
          activeSha256: 's0',
          pinnedVersion: '2026.12.01',
          pendingVersion: '2026.12.12',
        ),
      ),
    );

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          scaffoldMessengerKey: NotificationHelper.scaffoldMessengerKey,
          home: Scaffold(
            body: SingleChildScrollView(
              child: UpdatesCard(
                updateServiceOverride: cardService,
                reloadAppDatabaseOverride: () async => false,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    Future<void> waitForAsyncUi() async {
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump();
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
      }
      await tester.pumpAndSettle();
    }

    // Tap manual check -> must show pinned notice instead of "up to date"
    await tester.ensureVisible(find.text(t.db_update_check_now));
    await tester.tap(find.text(t.db_update_check_now));
    await tester.pump();
    await waitForAsyncUi();

    expect(
      find.text(t.db_update_pinned_notice.replaceAll('{version}', '2026.12.01')),
      findsOneWidget,
    );
    expect(find.text(t.db_update_up_to_date), findsNothing);

    // Tap "Apply now" when reloadAppDatabaseOverride returns false -> must show deferred-lock notice
    await tester.ensureVisible(find.text(t.db_update_apply_now));
    await tester.tap(find.text(t.db_update_apply_now));
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
      if (find.text(t.db_update_apply_deferred_lock).evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();

    expect(find.text(t.db_update_apply_deferred_lock), findsOneWidget);
    expect(find.textContaining('erfolgreich auf'), findsNothing);
  });

  testWidgets('DowngradeScreen unpin skips download when already on latestCompat and preserves pin on download failure', (tester) async {
    var downloadRequests = 0;

    final mockClient = MockClient((req) async {
      if (req.url.path.endsWith('/manifest.json')) {
        return http.Response(
          jsonEncode({
            'manifest_version': 1,
            'schema_version': 1,
            'latest_version': '2026.12.12',
            'checked_at': '2026-12-12T03:00:00Z',
            'versions': [
              {
                'version': '2026.12.12',
                'published_at': '2026-12-12T03:00:00Z',
                'schema_version': 1,
                'asset_name': 'new.gz',
                'download_url': 'https://example.test/new.gz',
                'sha256_gzip': 'g1',
                'sha256_sqlite': 's1',
                'content_hash': 'h1',
                'size_bytes_gzip': 100,
                'size_bytes_sqlite': 200,
              },
              {
                'version': '2026.12.01',
                'published_at': '2026-12-01T03:00:00Z',
                'schema_version': 1,
                'asset_name': 'old.gz',
                'download_url': 'https://example.test/old.gz',
                'sha256_gzip': 'g0',
                'sha256_sqlite': 's0',
                'content_hash': 'h0',
                'size_bytes_gzip': 100,
                'size_bytes_sqlite': 200,
              },
            ],
          }),
          200,
        );
      }
      downloadRequests++;
      return http.Response('Network failure', 503);
    });

    final svc = DatabaseUpdateService(
      databaseDirectory: tempDir.path,
      httpClient: mockClient,
      databaseFactory: databaseFactoryFfi,
      manifestUrl: 'https://example.test/manifest.json',
    );

    // Case 1: Pinned to older 2026.12.01, download fails -> pin MUST remain intact!
    await tester.runAsync(
      () => svc.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.01',
          activeSha256: 's0',
          pinnedVersion: '2026.12.01',
        ),
      ),
    );

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          scaffoldMessengerKey: NotificationHelper.scaffoldMessengerKey,
          home: DowngradeScreen(
            initialTab: 1,
            updateServiceOverride: svc,
            fetchReleasesOverride: () async => [],
          ),
        ),
      ),
    );

    Future<void> waitForInitialLoad() async {
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump();
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
            find.text(t.versions_action_unpin).evaluate().isNotEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();
    }

    await waitForInitialLoad();

    await tester.tap(find.text(t.versions_action_unpin));
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
      if (find.byType(LinearProgressIndicator).evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();

    expect(downloadRequests, 1);
    final afterFailState = await tester.runAsync(() => svc.loadLocalState());
    expect(afterFailState?.pinnedVersion, '2026.12.01');

    // Case 2: Pinned to 2026.12.12 (already on latestCompat) -> skips download & clears pin
    await tester.runAsync(
      () => svc.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.12',
          activeSha256: 's1',
          pinnedVersion: '2026.12.12',
        ),
      ),
    );

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          scaffoldMessengerKey: NotificationHelper.scaffoldMessengerKey,
          home: DowngradeScreen(
            key: UniqueKey(),
            initialTab: 1,
            updateServiceOverride: svc,
            fetchReleasesOverride: () async => [],
          ),
        ),
      ),
    );
    await waitForInitialLoad();

    final downloadsBefore = downloadRequests;
    await tester.tap(find.text(t.versions_action_unpin));
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
      if (find.byType(LinearProgressIndicator).evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();

    expect(downloadRequests, downloadsBefore);
    final afterSkipState = await tester.runAsync(() => svc.loadLocalState());
    expect(afterSkipState?.pinnedVersion, isNull);
  });

  testWidgets('UpdatesCard displays activeSchemaVersion and shows Apply banner for pendingResetToBundled', (tester) async {
    final cardService = DatabaseUpdateService(
      databaseDirectory: tempDir.path,
      databaseFactory: databaseFactoryFfi,
    );
    await tester.runAsync(
      () => cardService.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.01',
          activeSchemaVersion: 2,
          pendingResetToBundled: true,
        ),
      ),
    );

    var reloadCalled = false;
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          scaffoldMessengerKey: NotificationHelper.scaffoldMessengerKey,
          home: Scaffold(
            body: SingleChildScrollView(
              child: UpdatesCard(
                updateServiceOverride: cardService,
                reloadAppDatabaseOverride: () async {
                  reloadCalled = true;
                  await cardService.markBundledActive(clearPending: true);
                  return true;
                },
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
      if (find.textContaining('Schema v2').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();

    // Must show activeSchemaVersion (Schema v2), not supportedSchemaVersion (v1)
    expect(find.textContaining('Schema v2'), findsOneWidget);
    // Must show Apply now banner even though pendingVersion is null (pendingResetToBundled is true)
    expect(find.text(t.db_update_apply_now), findsOneWidget);

    await tester.ensureVisible(find.text(t.db_update_apply_now));
    await tester.tap(find.text(t.db_update_apply_now));
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
      if (reloadCalled && find.text(t.db_update_apply_now).evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();

    expect(reloadCalled, isTrue);
    expect(find.text(t.db_update_apply_now), findsNothing);
    expect(find.textContaining('erfolgreich auf'), findsOneWidget);
  });

  testWidgets('DowngradeScreen shows pending badge after lock deferral, hides Unpin when no latestCompat, and avoids 320x480 overflow at 1.3x scale', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final svc = DatabaseUpdateService(
      databaseDirectory: tempDir.path,
      databaseFactory: databaseFactoryFfi,
    );
    await tester.runAsync(
      () => svc.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.11.28',
          pendingVersion: '2026.12.12',
          pinnedVersion: '2026.11.28',
        ),
      ),
    );

    const compatManifest = DbUpdateManifest(
      manifestVersion: 1,
      schemaVersion: 1,
      latestVersion: '2026.12.12',
      checkedAt: '2026-12-12T00:00:00Z',
      versions: [
        DbVersionEntry(
          version: '2026.12.12',
          publishedAt: '2026-12-12T00:00:00Z',
          schemaVersion: 1,
          assetName: 'a.sqlite.gz',
          downloadUrl: 'https://example.test/a.sqlite.gz',
          sha256Gzip: 'aa',
          sha256Sqlite: 'bb',
          contentHash: 'cc',
          sizeBytesGzip: 1000000,
          sizeBytesSqlite: 2000000,
          diffSummary: 'Initial OTA snapshot',
        ),
        DbVersionEntry(
          version: '2026.11.28',
          publishedAt: '2026-11-28T00:00:00Z',
          schemaVersion: 1,
          assetName: 'b.sqlite.gz',
          downloadUrl: 'https://example.test/b.sqlite.gz',
          sha256Gzip: 'aa2',
          sha256Sqlite: 'bb2',
          contentHash: 'cc2',
          sizeBytesGzip: 1000000,
          sizeBytesSqlite: 2000000,
          diffSummary: 'Initial OTA snapshot',
        ),
      ],
    );

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: DowngradeScreen(
              initialTab: 1,
              updateServiceOverride: svc,
              fetchReleasesOverride: () async => [],
              fetchManifestOverride: () async => compatManifest,
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
          find.text(t.versions_db_pending_badge).evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle();

    expect(find.text(t.versions_db_pending_badge), findsOneWidget);
    expect(find.text(t.db_update_apply_now), findsOneWidget);
    expect(tester.takeException(), isNull);

    // When manifest has NO compatible versions, AppBar Unpin button must not be shown
    const incompatibleManifest = DbUpdateManifest(
      manifestVersion: 1,
      schemaVersion: 99,
      latestVersion: '2027.01.01',
      checkedAt: '2027-01-01T00:00:00Z',
      versions: [
        DbVersionEntry(
          version: '2027.01.01',
          publishedAt: '2027-01-01T00:00:00Z',
          schemaVersion: 99,
          assetName: 'future.sqlite.gz',
          downloadUrl: 'https://example.test/future.sqlite.gz',
          sha256Gzip: 'aa',
          sha256Sqlite: 'bb',
          contentHash: 'cc',
          sizeBytesGzip: 1000000,
          sizeBytesSqlite: 2000000,
          diffSummary: 'Future schema',
        ),
      ],
    );

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: DowngradeScreen(
              key: UniqueKey(),
              initialTab: 1,
              updateServiceOverride: svc,
              fetchReleasesOverride: () async => [],
              fetchManifestOverride: () async => incompatibleManifest,
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
          find.text('2027.01.01').evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle();

    expect(find.text(t.versions_action_unpin), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('UpdatesCard prevents concurrent Check + Apply and avoids 320x480 overflow at 1.3x scale', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final cardService = DatabaseUpdateService(
      databaseDirectory: tempDir.path,
      databaseFactory: databaseFactoryFfi,
      httpClient: MockClient((_) async => http.Response('unexpected', 500)),
    );
    await tester.runAsync(
      () => cardService.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.01',
          pendingVersion: '2026.12.05',
        ),
      ),
    );

    final applyCompleter = Completer<bool>();
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          scaffoldMessengerKey: NotificationHelper.scaffoldMessengerKey,
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: UpdatesCard(
                  updateServiceOverride: cardService,
                  reloadAppDatabaseOverride: () => applyCompleter.future,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
      if (find.text(t.db_update_apply_now).evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Start Apply now -> Check for DB update tile must be disabled while applying
    await tester.ensureVisible(find.text(t.db_update_apply_now));
    await tester.tap(find.text(t.db_update_apply_now));
    await tester.pump();

    await tester.ensureVisible(find.text(t.db_update_check_now));
    await tester.tap(find.text(t.db_update_check_now), warnIfMissed: false);
    await tester.pump();
    // Should NOT trigger check_failed error snackbar because check is disabled while applying
    expect(find.textContaining('500'), findsNothing);

    applyCompleter.complete(true);
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();
  });

  testWidgets('DowngradeScreen confirmation dialogs abort downgrade and bundled reset on cancel', (tester) async {
    var activateCalled = false;
    var resetCalled = false;

    await tester.pumpWidget(
      buildUnifiedScreen(
        initialTab: 1,
        onActivateDbVersion: (_) async {
          activateCalled = true;
        },
        onResetBundled: () async {
          resetCalled = true;
        },
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    // Tap Downgrade -> Cancel -> callback must NOT run
    await tester.tap(find.text(t.versions_action_downgrade));
    await tester.pumpAndSettle();
    expect(find.text(t.versions_confirm_downgrade_title), findsOneWidget);
    await tester.tap(find.text(t.cancel));
    await tester.pumpAndSettle();
    expect(activateCalled, isFalse);

    // Tap Reset -> Cancel -> callback must NOT run
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(t.versions_action_reset));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.versions_action_reset));
    await tester.pumpAndSettle();
    expect(find.text(t.versions_confirm_reset_title), findsOneWidget);
    await tester.tap(find.text(t.cancel));
    await tester.pumpAndSettle();
    expect(resetCalled, isFalse);
  });

  testWidgets('DowngradeScreen shows friendly 404/offline errors and Retry reloads manifest', (tester) async {
    var attempt = 0;
    Future<DbUpdateManifest?> fetchManifest() async {
      attempt++;
      if (attempt == 1) {
        throw DbUpdateException('Manifest download failed with HTTP 404', statusCode: 404);
      }
      if (attempt == 2) {
        throw DbUpdateException('SocketException: offline', isNetworkError: true);
      }
      return sampleManifest();
    }

    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          home: DowngradeScreen(
            initialTab: 1,
            fetchReleasesOverride: () async => const [],
            fetchManifestOverride: fetchManifest,
            updateServiceOverride: updateService,
            initialDbStateOverride: const DbUpdateLocalState(
              activeVersion: '2026.12.05',
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    // Attempt 1: 404 -> friendly "no snapshots published" + Retry button
    expect(find.text(t.db_update_no_snapshots_published), findsOneWidget);
    expect(find.text(t.versions_retry_load), findsOneWidget);

    // Retry -> Attempt 2: Network error -> friendly offline message + Retry button
    await tester.tap(find.text(t.versions_retry_load));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text(t.db_update_offline_error), findsOneWidget);
    expect(find.text(t.versions_retry_load), findsOneWidget);

    // Retry -> Attempt 3: Success -> renders manifest entries
    await tester.tap(find.text(t.versions_retry_load));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('2026.12.05'), findsOneWidget);
    expect(find.text('2026.11.28'), findsOneWidget);
  });

  testWidgets('DowngradeScreen pending entry offers Apply now button and handles lock deferral', (tester) async {
    final svc = DatabaseUpdateService(
      databaseDirectory: tempDir.path,
      databaseFactory: databaseFactoryFfi,
    );
    await tester.runAsync(
      () => svc.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.11.28',
          pendingVersion: '2026.12.05',
        ),
      ),
    );

    var applyCalls = 0;
    var applyResult = false;
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          scaffoldMessengerKey: NotificationHelper.scaffoldMessengerKey,
          home: DowngradeScreen(
            initialTab: 1,
            fetchReleasesOverride: () async => const [],
            fetchManifestOverride: () async => sampleManifest(),
            updateServiceOverride: svc,
            onApplyPendingDbOverride: () async {
              applyCalls++;
              if (applyResult) {
                await svc.saveLocalState(
                  const DbUpdateLocalState(activeVersion: '2026.12.05'),
                );
              }
              return applyResult;
            },
          ),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
      if (find.text(t.db_update_apply_now).evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();

    // Pending entry shows enabled "Apply now" button
    expect(find.text(t.db_update_apply_now), findsOneWidget);
    await tester.tap(find.text(t.db_update_apply_now));
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
      if (find.text(t.db_update_apply_deferred_lock).evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(applyCalls, 1);
    expect(find.text(t.db_update_apply_deferred_lock), findsOneWidget);

    // Now simulate successful apply on second tap
    applyResult = true;
    await tester.tap(find.text(t.db_update_apply_now));
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
      if (find.textContaining('2026.12.05').evaluate().isNotEmpty &&
          find.text(t.db_update_apply_now).evaluate().isEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle();
    expect(applyCalls, 2);
    expect(find.text(t.db_update_apply_now), findsNothing);
  });

  testWidgets('UpdatesCard shows localized friendly messages for 404 and offline network errors', (tester) async {
    Future<void> pumpCardAndCheck(MockClient client) async {
      final svc = DatabaseUpdateService(
        databaseDirectory: tempDir.path,
        httpClient: client,
        databaseFactory: databaseFactoryFfi,
        manifestUrl: 'https://example.test/manifest.json',
      );
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            key: UniqueKey(),
            scaffoldMessengerKey: NotificationHelper.scaffoldMessengerKey,
            home: Scaffold(
              body: SingleChildScrollView(
                child: UpdatesCard(updateServiceOverride: svc),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(t.db_update_check_now));
      await tester.tap(find.text(t.db_update_check_now));
      await tester.pump();
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump();
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
      }
      await tester.pumpAndSettle();
    }

    await pumpCardAndCheck(MockClient((_) async => http.Response('Not Found', 404)));
    expect(find.text(t.db_update_no_snapshots_published), findsOneWidget);
    expect(find.textContaining('HTTP 404'), findsNothing);

    await pumpCardAndCheck(
      MockClient((_) => throw const SocketException('Network unreachable')),
    );
    expect(find.text(t.db_update_offline_error), findsOneWidget);
    expect(find.textContaining('SocketException'), findsNothing);
  });

  testWidgets('DowngradeScreen shows Unpin offline/404, filter empty message, pendingReset badge, and no overflow at 360px 1.4x scale', (tester) async {
    await tester.runAsync(
      () => updateService.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: '2026.12.05',
          pinnedVersion: 'bundled',
          pendingResetToBundled: true,
        ),
      ),
    );

    Future<void> waitForLoaded() async {
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
            find.byType(LinearProgressIndicator).evaluate().isEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();
    }

    // 1. Offline / 404 manifest fetch still exposes Unpin button and unpins locally
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          scaffoldMessengerKey: NotificationHelper.scaffoldMessengerKey,
          home: DowngradeScreen(
            initialTab: 1,
            fetchReleasesOverride: () async => const [],
            fetchManifestOverride: () async =>
                throw DbUpdateException('Not found', statusCode: 404),
            updateServiceOverride: updateService,
          ),
        ),
      ),
    );
    await waitForLoaded();

    expect(find.text(t.versions_action_unpin), findsOneWidget);
    expect(find.text(t.db_update_pending_reset_badge), findsOneWidget);
    expect(find.text(t.db_update_apply_now), findsOneWidget);

    await tester.tap(find.text(t.versions_action_unpin));
    await waitForLoaded();
    final afterUnpin = (await tester.runAsync(() => updateService.loadLocalState()))!;
    expect(afterUnpin.pinnedVersion, isNull);
    expect(afterUnpin.pendingResetToBundled, isFalse);

    // 2. Empty filter with empty search query shows versions_no_filter_results (never "")
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          scaffoldMessengerKey: NotificationHelper.scaffoldMessengerKey,
          home: DowngradeScreen(
            key: UniqueKey(),
            initialTab: 0,
            fetchReleasesOverride: () async => [
              UpdateInfo(
                version: 'v1.6.1',
                title: 'v1.6.1',
                releaseNotes: 'Stable only',
                downloadUrl: 'https://example.test/v1.6.1.zip',
                extension: '.zip',
                isPrerelease: false,
              ),
            ],
            fetchManifestOverride: () async => sampleManifest(),
            updateServiceOverride: updateService,
          ),
        ),
      ),
    );
    await waitForLoaded();

    await tester.tap(find.text(t.versions_filter_prerelease));
    await tester.pumpAndSettle();
    expect(find.text(t.versions_no_filter_results), findsOneWidget);
    expect(find.textContaining('""'), findsNothing);

    // 3. Narrow 360px viewport with 1.4x font scaling must have zero RenderFlex overflows
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      TranslationProvider(
        child: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 720),
            textScaler: TextScaler.linear(1.4),
          ),
          child: MaterialApp(
            home: DowngradeScreen(
              key: UniqueKey(),
              initialTab: 1,
              fetchReleasesOverride: () async => const [],
              fetchManifestOverride: () async => sampleManifest(),
              updateServiceOverride: updateService,
            ),
          ),
        ),
      ),
    );
    await waitForLoaded();
    expect(tester.takeException(), isNull);
  });

  testWidgets('const UpdatesCard reacts to live DE<->EN locale switch', (tester) async {
    LocaleSettings.setLocaleSync(AppLocale.de);
    await tester.pumpWidget(
      TranslationProvider(
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: UpdatesCard(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nach Updates suchen'), findsOneWidget);

    LocaleSettings.setLocaleSync(AppLocale.en);
    await tester.pumpAndSettle();
    expect(find.text('Check for Updates'), findsOneWidget);
  });

  testWidgets('UpdatesCard localizes bundled pin notice, refreshes on dbUpdateStateRevision, and shows download progress', (tester) async {
    await tester.runAsync(
      () => updateService.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: 'bundled',
          pinnedVersion: 'bundled',
        ),
      ),
    );

    final chunkGate = Completer<void>();
    final chunkStreamController = StreamController<List<int>>();
    final httpClient = MockClient.streaming((req, _) async {
      if (req.url.path == '/manifest.json') {
        return http.StreamedResponse(
          Stream.value(
            utf8.encode(
              jsonEncode({
                'manifest_version': 1,
                'schema_version': 1,
                'latest_version': '2026.12.20',
                'checked_at': '2026-12-20T00:00:00Z',
                'versions': [
                  {
                    'version': '2026.12.20',
                    'published_at': '2026-12-20T00:00:00Z',
                    'schema_version': 1,
                    'asset_name': 'db.sqlite.gz',
                    'download_url': 'https://example.test/db.sqlite.gz',
                    'sha256_gzip': 'aa',
                    'sha256_sqlite': 'bb',
                    'content_hash': 'cc',
                    'size_bytes_gzip': 100,
                    'size_bytes_sqlite': 200,
                  },
                ],
              }),
            ),
          ),
          200,
        );
      }
      if (!chunkGate.isCompleted) chunkGate.complete();
      return http.StreamedResponse(
        chunkStreamController.stream,
        200,
        contentLength: 100,
      );
    });

    final svcWithNet = DatabaseUpdateService(
      databaseDirectory: tempDir.path,
      httpClient: httpClient,
      databaseFactory: databaseFactoryFfi,
      manifestUrl: 'https://example.test/manifest.json',
    );
    addTearDown(() {
      if (!chunkStreamController.isClosed) {
        unawaited(chunkStreamController.close());
      }
      svcWithNet.dispose();
    });

    Future<void> waitForCardDone() async {
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
            find.byType(LinearProgressIndicator).evaluate().isEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();
    }

    LocaleSettings.setLocaleSync(AppLocale.de);
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          scaffoldMessengerKey: NotificationHelper.scaffoldMessengerKey,
          home: Scaffold(
            body: SingleChildScrollView(
              child: UpdatesCard(updateServiceOverride: svcWithNet),
            ),
          ),
        ),
      ),
    );
    await waitForCardDone();

    // 1. Live DE <-> EN switch on UpdatesCard
    expect(find.text('Nach Updates suchen'), findsOneWidget);
    LocaleSettings.setLocaleSync(AppLocale.en);
    await tester.pumpAndSettle();
    expect(find.text('Check for Updates'), findsOneWidget);

    // 2. Pinned to 'bundled' shows localized bundled label, never raw 'bundled'
    await tester.ensureVisible(find.text(t.db_update_check_now));
    await tester.tap(find.text(t.db_update_check_now));
    await waitForCardDone();
    final expectedBundled = t.db_update_bundled_label.replaceAll(
      '{version}',
      DatabaseService.currentAppDbVersion.toString(),
    );
    expect(find.textContaining(expectedBundled), findsWidgets);
    expect(find.textContaining('pinned to bundled'), findsNothing);

    // 3. dbUpdateStateRevision refreshes banner live when background staging completes
    await tester.runAsync(
      () => svcWithNet.saveLocalState(
        const DbUpdateLocalState(
          activeVersion: 'bundled',
          pendingVersion: '2026.12.20',
        ),
      ),
    );
    DatabaseService.instance.notifyDbUpdateStateChanged();
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
      if (find.text(t.db_update_apply_now).evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();
    expect(find.text(t.db_update_apply_now), findsOneWidget);

    // 4. Download progress shows LinearProgressIndicator
    await tester.runAsync(
      () => svcWithNet.saveLocalState(
        const DbUpdateLocalState(activeVersion: 'bundled'),
      ),
    );
    DatabaseService.instance.notifyDbUpdateStateChanged();
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
      if (find.text(t.db_update_apply_now).evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();

    NotificationHelper.scaffoldMessengerKey.currentState?.clearSnackBars();
    await tester.pumpAndSettle();

    try {
      await tester.ensureVisible(find.text(t.db_update_check_now));
      await tester.tap(find.text(t.db_update_check_now));
      await tester.pump();
      for (var i = 0; i < 60 && !chunkGate.isCompleted; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
      }
      expect(chunkGate.isCompleted, isTrue);
      chunkStreamController.add(List<int>.filled(50, 1));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
    } finally {
      if (!chunkStreamController.isClosed) {
        unawaited(chunkStreamController.close());
      }
      await waitForCardDone();
    }
  });
}
