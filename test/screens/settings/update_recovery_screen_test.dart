import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/main.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/providers/dex_provider.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/providers/theme_provider.dart';
import 'package:pkscope/providers/tutorial_provider.dart';
import 'package:pkscope/screens/home/home_screen.dart';
import 'package:pkscope/screens/settings/update_recovery_screen.dart';
import 'package:pkscope/screens/settings/widgets/misc_settings_cards.dart';
import 'package:pkscope/services/database_service.dart';
import 'package:pkscope/services/dex_storage_service.dart';
import 'package:pkscope/services/startup_guard_service.dart';
import 'package:pkscope/utils/update_helper.dart';
import 'package:pkscope/widgets/dialogs/update_dialog.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDatabaseService extends Mock implements DatabaseService {}

class _MockDexProvider extends Mock implements DexProvider {}

class _MockTutorialProvider extends Mock implements TutorialProvider {}

class _MockSettingsProvider extends Mock implements SettingsProvider {}

class _MockThemeProvider extends Mock implements ThemeProvider {}

class _MockShinyHuntProvider extends Mock implements ShinyHuntProvider {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocaleSettings.setLocaleSync(AppLocale.de);
  });

  group('DexProvider initError & retryInit (TDD)', () {
    test('sets initError, stops migrating, and notifies listeners when DB init throws SQL error', () async {
      final mockDb = _MockDatabaseService();
      when(() => mockDb.getAllPokemon()).thenThrow(
        Exception('SQLITE_ERROR: no such column: form_variant'),
      );

      final provider = DexProvider(databaseService: mockDb);
      var notifyCount = 0;
      provider.addListener(() => notifyCount++);

      await provider.initialized;

      expect(provider.isInitialized, isFalse);
      expect(provider.isMigrating, isFalse);
      expect(provider.initError, isNotNull);
      expect(provider.initError, contains('SQLITE_ERROR'));
      expect(notifyCount, greaterThanOrEqualTo(1));

      provider.dispose();
    });

    test('retryInit clears initError and completes initialization when DB recovers', () async {
      final mockDb = _MockDatabaseService();
      when(() => mockDb.getAllPokemon()).thenThrow(
        Exception('SQLITE_ERROR: temporary failure'),
      );

      final provider = DexProvider(databaseService: mockDb);
      await provider.initialized;

      expect(provider.isInitialized, isFalse);
      expect(provider.initError, contains('SQLITE_ERROR'));

      when(() => mockDb.getAllPokemon()).thenAnswer((_) async => <Pokemon>[]);
      when(() => mockDb.getAllDexOrders()).thenAnswer((_) async => {});
      when(() => mockDb.getBallUrls()).thenAnswer((_) async => {});
      when(() => mockDb.getAllUserDexes()).thenAnswer((_) async => []);
      when(() => mockDb.getAllFolders()).thenAnswer((_) async => []);
      when(() => mockDb.getStructure()).thenAnswer((_) async => {'root': []});
      when(() => mockDb.getAllRibbons()).thenAnswer((_) async => []);

      await provider.retryInit();

      expect(provider.initError, isNull);
      expect(provider.isMigrating, isFalse);
      expect(provider.isInitialized, isTrue);

      provider.dispose();
    });
  });

  group('HomeScreen fallback integration', () {
    testWidgets('shows UpdateRecoveryScreen when DexProvider failed to initialize', (
      WidgetTester tester,
    ) async {
      final mockDex = _MockDexProvider();
      final mockTut = _MockTutorialProvider();
      final mockSettings = _MockSettingsProvider();

      when(() => mockDex.isInitialized).thenReturn(false);
      when(() => mockDex.isMigrating).thenReturn(false);
      when(() => mockDex.initError).thenReturn('DatabaseException: broken table');
      when(() => mockDex.retryInit()).thenAnswer((_) async {});
      when(() => mockDex.userDexes).thenReturn([]);
      when(() => mockDex.folders).thenReturn([]);

      when(() => mockTut.hasSeenFeature(any())).thenReturn(true);
      when(() => mockTut.getFeatureStep(any())).thenReturn(0);
      when(() => mockTut.shouldShowV16UpdatePrompt).thenReturn(false);
      when(() => mockTut.shouldShowScannerUpdatePrompt).thenReturn(false);
      when(() => mockTut.isDeltaTourActive).thenReturn(false);
      when(() => mockTut.isScannerDeltaTourActive).thenReturn(false);

      when(() => mockSettings.autoSyncEnabled).thenReturn(false);
      when(() => mockSettings.googleClientId).thenReturn('');
      when(() => mockSettings.googleClientSecret).thenReturn('');
      when(() => mockSettings.initialized).thenAnswer((_) async {});

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDex),
            ChangeNotifierProvider<TutorialProvider>.value(value: mockTut),
            ChangeNotifierProvider<SettingsProvider>.value(value: mockSettings),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      expect(find.byType(UpdateRecoveryScreen), findsOneWidget);
      expect(find.text(t.recovery_title), findsOneWidget);
      expect(find.text(t.check_for_updates), findsOneWidget);
      expect(find.text(t.downgrades_title), findsOneWidget);
      expect(find.text(t.scanner_mob_retry), findsOneWidget);
    });
  });

  group('UpdateRecoveryScreen UI & actions', () {
    testWidgets('opens UpdateDialog when checkForUpdate returns an UpdateInfo', (
      WidgetTester tester,
    ) async {
      final update = UpdateInfo(
        version: '1.7.1',
        title: 'Hotfix SQL',
        releaseNotes: '## 🇩🇪 Deutsch\n* SQL-Fehler behoben',
        downloadUrl: 'https://example.com/app.zip',
        extension: '.zip',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: UpdateRecoveryScreen(
            errorMessage: 'SQL error',
            checkForUpdateOverride: () async => update,
          ),
        ),
      );

      await tester.tap(find.text(t.check_for_updates));
      await tester.pumpAndSettle();

      expect(find.byType(UpdateDialog), findsOneWidget);
      expect(find.text('Hotfix SQL (1.7.1)'), findsOneWidget);
    });

    testWidgets('shows clear feedback when no update is found (null)', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: UpdateRecoveryScreen(
            errorMessage: 'SQL error',
            checkForUpdateOverride: () async => null,
          ),
        ),
      );

      await tester.tap(find.text(t.check_for_updates));
      await tester.pumpAndSettle();

      expect(find.byType(UpdateDialog), findsNothing);
      expect(find.text(t.recovery_no_update_found), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows failure message when update check throws offline exception', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: UpdateRecoveryScreen(
            errorMessage: 'SQL error',
            checkForUpdateOverride: () async => throw Exception('No network'),
          ),
        ),
      );

      await tester.tap(find.text(t.check_for_updates));
      await tester.pumpAndSettle();

      expect(find.text(t.recovery_check_failed), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('navigates to downgrade screen when downgrade button is tapped', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: UpdateRecoveryScreen(
            errorMessage: 'SQL error',
            downgradeScreenBuilder: (_) => const Scaffold(
              body: Center(child: Text('Downgrade Route Reached')),
            ),
          ),
        ),
      );

      await tester.tap(find.text(t.downgrades_title));
      await tester.pumpAndSettle();

      expect(find.text('Downgrade Route Reached'), findsOneWidget);
    });

    testWidgets('retry button visibility depends on onRetry and invokes callback', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: UpdateRecoveryScreen(errorMessage: 'Fatal error'),
        ),
      );
      expect(find.text(t.scanner_mob_retry), findsNothing);

      var retried = false;
      await tester.pumpWidget(
        MaterialApp(
          home: UpdateRecoveryScreen(
            errorMessage: 'Init error',
            onRetry: () async {
              retried = true;
            },
          ),
        ),
      );

      expect(find.text(t.scanner_mob_retry), findsOneWidget);
      await tester.ensureVisible(find.text(t.scanner_mob_retry));
      await tester.tap(find.text(t.scanner_mob_retry));
      await tester.pump();
      expect(retried, isTrue);
    });

    testWidgets('expanding details reveals error message and copy writes to clipboard', (
      WidgetTester tester,
    ) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = Map<String, dynamic>.from(call.arguments as Map);
          copiedText = args['text'] as String?;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      const err = 'SqliteException(1): no such table: user_pokemon_v99';
      await tester.pumpWidget(
        const MaterialApp(
          home: UpdateRecoveryScreen(errorMessage: err),
        ),
      );

      await tester.ensureVisible(find.text(t.recovery_error_details));
      await tester.tap(find.text(t.recovery_error_details));
      await tester.pumpAndSettle();

      expect(find.text(err), findsOneWidget);

      await tester.ensureVisible(find.text(t.recovery_copy_error));
      await tester.tap(find.text(t.recovery_copy_error));
      await tester.pumpAndSettle();

      expect(copiedText, equals(err));
      expect(find.text(t.recovery_error_copied), findsOneWidget);
    });
  });

  group('Adversarial & InitErrorApp tests', () {
    testWidgets('renders cleanly across Light/Dark, 320x480 portrait, 480x320 landscape, and long stacktrace', (
      WidgetTester tester,
    ) async {
      final longTrace = List.generate(
        20,
        (i) => '#$i DatabaseService._migrate (package:pkscope/db.dart:${100 + i}:5)',
      ).join('\n');

      for (final size in [const Size(320, 480), const Size(480, 320)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        for (final brightness in [Brightness.light, Brightness.dark]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness, useMaterial3: true),
              home: UpdateRecoveryScreen(
                errorMessage: longTrace,
                onRetry: () async {},
              ),
            ),
          );

          expect(find.text(t.recovery_title), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    testWidgets('reacts to runtime locale switch (DE <-> EN) inside TranslationProvider', (
      WidgetTester tester,
    ) async {
      LocaleSettings.setLocaleSync(AppLocale.de);

      await tester.pumpWidget(
        TranslationProvider(
          child: const MaterialApp(
            home: UpdateRecoveryScreen(errorMessage: 'SQL error'),
          ),
        ),
      );

      expect(find.text('Kritischer Fehler beim Starten'), findsOneWidget);

      LocaleSettings.setLocaleSync(AppLocale.en);
      await tester.pump();

      expect(find.text('Critical Startup Error'), findsOneWidget);
    });

    testWidgets('InitErrorApp renders UpdateRecoveryScreen without DexProvider in widget tree', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const InitErrorApp(errorMessage: 'Fatal SQL init crash'),
      );

      expect(find.byType(UpdateRecoveryScreen), findsOneWidget);
      expect(find.text(t.check_for_updates), findsOneWidget);
      expect(find.text(t.downgrades_title), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('UpdateRecoveryScreen offline DB reset triggers override and shows restart banner when onRetry is null', (
      WidgetTester tester,
    ) async {
      var resetCalled = false;
      await tester.pumpWidget(
        MaterialApp(
          home: UpdateRecoveryScreen(
            errorMessage: 'Corrupt OTA DB',
            onResetBundledDbOverride: () async {
              resetCalled = true;
            },
          ),
        ),
      );

      await tester.ensureVisible(find.text(t.recovery_reset_bundled_db));
      await tester.tap(find.text(t.recovery_reset_bundled_db));
      await tester.pumpAndSettle();

      expect(resetCalled, isTrue);
      expect(find.text(t.recovery_reset_bundled_db_done_restart), findsOneWidget);
    });

    testWidgets('UpdateRecoveryScreen shows dbResetFailed error banner on reset exception and disables Retry/Updates while resetting', (
      WidgetTester tester,
    ) async {
      final resetCompleter = Completer<void>();
      var retryCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: UpdateRecoveryScreen(
            errorMessage: 'Corrupt OTA DB',
            onRetry: () async {
              retryCount++;
            },
            onResetBundledDbOverride: () => resetCompleter.future,
          ),
        ),
      );

      await tester.ensureVisible(find.text(t.recovery_reset_bundled_db));
      await tester.tap(find.text(t.recovery_reset_bundled_db));
      await tester.pump();

      // While resetting, Retry and Check for updates buttons must be disabled
      final checkUpdatesBtn = tester.widget<ElevatedButton>(
        find.ancestor(
          of: find.text(t.check_for_updates),
          matching: find.byType(ElevatedButton),
        ),
      );
      expect(checkUpdatesBtn.onPressed, isNull);

      await tester.ensureVisible(find.text(t.scanner_mob_retry));
      await tester.tap(find.text(t.scanner_mob_retry), warnIfMissed: false);
      await tester.pump();
      expect(retryCount, 0);

      // Fail reset -> must show recovery_db_reset_failed, NOT recovery_check_failed
      resetCompleter.completeError(Exception('Disk full'));
      await tester.pumpAndSettle();

      expect(find.text(t.recovery_db_reset_failed), findsOneWidget);
      expect(find.text(t.recovery_check_failed), findsNothing);
    });
  });

  group('Issue #29: Emergency DB Export, Watchdog, ErrorWidget & Shortcuts', () {
    testWidgets('export button opens format dialog and exports JSON or SQLite with status banner', (
      WidgetTester tester,
    ) async {
      var jsonCalls = 0;
      var sqliteCalls = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: UpdateRecoveryScreen(
            errorMessage: 'Crash',
            exportJsonOverride: () async {
              jsonCalls++;
              return 'C:/backups/pokevault_backup.json';
            },
            exportSqliteOverride: () async {
              sqliteCalls++;
              return 'C:/backups/pokevault_user_data.sqlite';
            },
          ),
        ),
      );

      await tester.ensureVisible(find.text(t.recovery_export_db_button));
      await tester.tap(find.text(t.recovery_export_db_button));
      await tester.pumpAndSettle();

      expect(find.text(t.recovery_export_dialog_title), findsOneWidget);
      expect(find.text(t.recovery_export_json_title), findsOneWidget);
      expect(find.text(t.recovery_export_sqlite_title), findsOneWidget);

      await tester.tap(find.text(t.recovery_export_json_title));
      await tester.pumpAndSettle();

      expect(jsonCalls, 1);
      expect(sqliteCalls, 0);
      expect(
        find.textContaining('pokevault_backup.json'),
        findsOneWidget,
      );

      // Now test SQLite export choice
      await tester.ensureVisible(find.text(t.recovery_export_db_button));
      await tester.tap(find.text(t.recovery_export_db_button));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.recovery_export_sqlite_title));
      await tester.pumpAndSettle();

      expect(sqliteCalls, 1);
      expect(
        find.textContaining('pokevault_user_data.sqlite'),
        findsOneWidget,
      );
    });

    testWidgets('export dialog handles failure cleanly without crash', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: UpdateRecoveryScreen(
            errorMessage: 'Crash',
            exportSqliteOverride: () async => throw Exception('Permission denied'),
          ),
        ),
      );

      await tester.ensureVisible(find.text(t.recovery_export_db_button));
      await tester.tap(find.text(t.recovery_export_db_button));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.recovery_export_sqlite_title));
      await tester.pumpAndSettle();

      expect(find.textContaining(t.recovery_export_failed), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('onContinueNormally and showBackButton render and work as expected', (
      WidgetTester tester,
    ) async {
      var continued = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => UpdateRecoveryScreen(
                        errorMessage: 'Crash loop',
                        showBackButton: true,
                        onContinueNormally: () {
                          continued = true;
                        },
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.byType(BackButton), findsOneWidget);
      await tester.ensureVisible(find.text(t.recovery_continue_normally));
      await tester.tap(find.text(t.recovery_continue_normally));
      await tester.pump();
      expect(continued, isTrue);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
    });

    testWidgets('HomeScreen startup watchdog shows recovery button after delay when DB hangs', (
      WidgetTester tester,
    ) async {
      final previousDuration = HomeScreen.startupWatchdogDuration;
      HomeScreen.startupWatchdogDuration = const Duration(milliseconds: 50);
      addTearDown(() {
        HomeScreen.startupWatchdogDuration = previousDuration;
        resetRecoveryNavigatorStateForTesting();
      });

      final mockDex = _MockDexProvider();
      final mockTut = _MockTutorialProvider();
      final mockSettings = _MockSettingsProvider();

      when(() => mockDex.isInitialized).thenReturn(false);
      when(() => mockDex.isMigrating).thenReturn(true);
      when(() => mockDex.initError).thenReturn(null);
      when(() => mockDex.userDexes).thenReturn([]);
      when(() => mockDex.folders).thenReturn([]);

      when(() => mockTut.hasSeenFeature(any())).thenReturn(true);
      when(() => mockTut.getFeatureStep(any())).thenReturn(0);
      when(() => mockTut.shouldShowV16UpdatePrompt).thenReturn(false);
      when(() => mockTut.shouldShowScannerUpdatePrompt).thenReturn(false);
      when(() => mockTut.isDeltaTourActive).thenReturn(false);
      when(() => mockTut.isScannerDeltaTourActive).thenReturn(false);

      when(() => mockSettings.autoSyncEnabled).thenReturn(false);
      when(() => mockSettings.googleClientId).thenReturn('');
      when(() => mockSettings.googleClientSecret).thenReturn('');
      when(() => mockSettings.initialized).thenAnswer((_) async {});

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDex),
            ChangeNotifierProvider<TutorialProvider>.value(value: mockTut),
            ChangeNotifierProvider<SettingsProvider>.value(value: mockSettings),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );

      // Initially hidden before watchdog fires
      expect(find.byKey(const Key('startup_watchdog_recovery_btn')), findsNothing);

      // Wait past watchdog duration
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.byKey(const Key('startup_watchdog_recovery_btn')), findsOneWidget);

      await tester.tap(find.byKey(const Key('startup_watchdog_recovery_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(UpdateRecoveryScreen), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
    });

    testWidgets('RecoveryErrorWidget renders safely at 320x480 and opens UpdateRecoveryScreen', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        resetRecoveryNavigatorStateForTesting();
      });

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: appNavigatorKey,
          home: Scaffold(
            body: RecoveryErrorWidget(
              details: FlutterErrorDetails(
                exception: RangeError('Invalid index 0'),
              ),
            ),
          ),
        ),
      );

      expect(find.text(t.recovery_widget_error_title), findsOneWidget);
      expect(find.text(t.recovery_open_button), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text(t.recovery_open_button));
      await tester.pumpAndSettle();

      expect(find.byType(UpdateRecoveryScreen), findsOneWidget);
    });

    testWidgets('Global desktop shortcuts Ctrl+Shift+U and F8 open UpdateRecoveryScreen without double-stacking', (
      WidgetTester tester,
    ) async {
      StartupGuardService.instance.resetForTesting();
      addTearDown(() {
        resetRecoveryNavigatorStateForTesting();
        StartupGuardService.instance.resetForTesting();
      });

      final mockDex = _MockDexProvider();
      final mockTut = _MockTutorialProvider();
      final mockSettings = _MockSettingsProvider();
      final mockTheme = _MockThemeProvider();
      final mockShiny = _MockShinyHuntProvider();

      when(() => mockDex.isInitialized).thenReturn(false);
      when(() => mockDex.isMigrating).thenReturn(false);
      when(() => mockDex.initError).thenReturn(null);
      when(() => mockDex.userDexes).thenReturn([]);
      when(() => mockDex.folders).thenReturn([]);
      when(() => mockTut.hasSeenFeature(any())).thenReturn(true);
      when(() => mockTut.getFeatureStep(any())).thenReturn(0);
      when(() => mockTut.shouldShowV16UpdatePrompt).thenReturn(false);
      when(() => mockTut.shouldShowScannerUpdatePrompt).thenReturn(false);
      when(() => mockTut.isDeltaTourActive).thenReturn(false);
      when(() => mockTut.isScannerDeltaTourActive).thenReturn(false);
      when(() => mockSettings.autoSyncEnabled).thenReturn(false);
      when(() => mockSettings.googleClientId).thenReturn('');
      when(() => mockSettings.googleClientSecret).thenReturn('');
      when(() => mockSettings.initialized).thenAnswer((_) async {});
      when(() => mockSettings.themeMode).thenReturn(ThemeMode.system);
      when(() => mockTheme.lightPrimaryColor).thenReturn(Colors.blue);
      when(() => mockTheme.darkPrimaryColor).thenReturn(Colors.blue);
      when(() => mockTheme.lightBackgroundColor).thenReturn(Colors.white);
      when(() => mockTheme.darkBackgroundColor).thenReturn(Colors.black);
      when(() => mockTheme.buildThemeData(Brightness.light))
          .thenReturn(ThemeData.light());
      when(() => mockTheme.buildThemeData(Brightness.dark))
          .thenReturn(ThemeData.dark());
      when(() => mockTheme.exportSyncPayload(includeActiveTheme: any(named: 'includeActiveTheme')))
          .thenReturn({'custom_presets': []});

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider<ThemeProvider>.value(value: mockTheme),
              ChangeNotifierProvider<DexProvider>.value(value: mockDex),
              ChangeNotifierProvider<TutorialProvider>.value(value: mockTut),
              ChangeNotifierProvider<SettingsProvider>.value(value: mockSettings),
              ChangeNotifierProvider<ShinyHuntProvider>.value(value: mockShiny),
            ],
            child: const PokedexApp(),
          ),
        ),
      );
      await tester.pump();

      // Press F8
      await tester.sendKeyEvent(LogicalKeyboardKey.f8);
      await tester.pumpAndSettle();
      expect(find.byType(UpdateRecoveryScreen), findsOneWidget);

      // Pressing F8 again should NOT push a second UpdateRecoveryScreen
      await tester.sendKeyEvent(LogicalKeyboardKey.f8);
      await tester.pumpAndSettle();
      expect(find.byType(UpdateRecoveryScreen), findsOneWidget);

      // Pop back and test Ctrl+Shift+U
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(UpdateRecoveryScreen), findsNothing);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyU);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(find.byType(UpdateRecoveryScreen), findsOneWidget);
    });

    testWidgets('DataManagementCard exposes SQLite export tile on non-web', (
      WidgetTester tester,
    ) async {
      final mockDex = _MockDexProvider();
      when(() => mockDex.userDexes).thenReturn([]);

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<DexProvider>.value(
            value: mockDex,
            child: const Scaffold(
              body: SingleChildScrollView(child: DataManagementCard()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      if (!kIsWeb) {
        expect(find.byKey(const Key('settings_export_sqlite_tile')), findsOneWidget);
        expect(find.text(t.backup_export_sqlite_title), findsOneWidget);
        expect(find.byKey(const Key('settings_import_sqlite_tile')), findsOneWidget);
        expect(find.text(t.backup_import_sqlite_title), findsOneWidget);
      }
    });

    testWidgets('export shows localized recovery_export_db_not_found when UserDatabaseNotFoundException is thrown', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: UpdateRecoveryScreen(
            errorMessage: 'Crash',
            exportSqliteOverride: () async =>
                throw const UserDatabaseNotFoundException('C:/missing/user_data.sqlite'),
          ),
        ),
      );

      await tester.ensureVisible(find.text(t.recovery_export_db_button));
      await tester.tap(find.text(t.recovery_export_db_button));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.recovery_export_sqlite_title));
      await tester.pumpAndSettle();

      expect(find.text(t.recovery_export_db_not_found), findsOneWidget);
    });

    testWidgets('InitErrorApp provides GlobalMaterialLocalizations and active locale', (
      WidgetTester tester,
    ) async {
      LocaleSettings.setLocaleSync(AppLocale.de);
      await tester.pumpWidget(
        const InitErrorApp(errorMessage: 'Fatal error'),
      );
      await tester.pump();

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.locale?.languageCode, 'de');
      expect(app.localizationsDelegates, isNotNull);
      expect(app.supportedLocales, AppLocaleUtils.supportedLocales);
    });

    testWidgets('onContinueNormally disables actions while running and prevents double-tap', (
      WidgetTester tester,
    ) async {
      final completer = Completer<void>();
      var calls = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: UpdateRecoveryScreen(
            errorMessage: 'Crash loop',
            onContinueNormally: () {
              calls++;
              return completer.future;
            },
          ),
        ),
      );

      await tester.ensureVisible(find.text(t.recovery_continue_normally));
      await tester.tap(find.text(t.recovery_continue_normally));
      await tester.pump();
      await tester.tap(find.text(t.recovery_continue_normally), warnIfMissed: false);
      await tester.pump();

      expect(calls, 1);

      completer.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('HomeScreen watchdog button deduplicates with F8 shortcut via openRecoveryScreenFromNavigator', (
      WidgetTester tester,
    ) async {
      final previousDuration = HomeScreen.startupWatchdogDuration;
      HomeScreen.startupWatchdogDuration = const Duration(milliseconds: 50);
      addTearDown(() {
        HomeScreen.startupWatchdogDuration = previousDuration;
        resetRecoveryNavigatorStateForTesting();
      });

      final mockDex = _MockDexProvider();
      final mockTut = _MockTutorialProvider();
      final mockSettings = _MockSettingsProvider();
      final mockTheme = _MockThemeProvider();
      final mockShiny = _MockShinyHuntProvider();

      when(() => mockDex.isInitialized).thenReturn(false);
      when(() => mockDex.isMigrating).thenReturn(true);
      when(() => mockDex.initError).thenReturn(null);
      when(() => mockDex.userDexes).thenReturn([]);
      when(() => mockDex.folders).thenReturn([]);
      when(() => mockTut.hasSeenFeature(any())).thenReturn(true);
      when(() => mockTut.getFeatureStep(any())).thenReturn(0);
      when(() => mockTut.shouldShowV16UpdatePrompt).thenReturn(false);
      when(() => mockTut.shouldShowScannerUpdatePrompt).thenReturn(false);
      when(() => mockTut.isDeltaTourActive).thenReturn(false);
      when(() => mockTut.isScannerDeltaTourActive).thenReturn(false);
      when(() => mockSettings.autoSyncEnabled).thenReturn(false);
      when(() => mockSettings.googleClientId).thenReturn('');
      when(() => mockSettings.googleClientSecret).thenReturn('');
      when(() => mockSettings.initialized).thenAnswer((_) async {});
      when(() => mockSettings.themeMode).thenReturn(ThemeMode.system);
      when(() => mockTheme.lightPrimaryColor).thenReturn(Colors.blue);
      when(() => mockTheme.darkPrimaryColor).thenReturn(Colors.blue);
      when(() => mockTheme.lightBackgroundColor).thenReturn(Colors.white);
      when(() => mockTheme.darkBackgroundColor).thenReturn(Colors.black);
      when(() => mockTheme.buildThemeData(Brightness.light))
          .thenReturn(ThemeData.light());
      when(() => mockTheme.buildThemeData(Brightness.dark))
          .thenReturn(ThemeData.dark());
      when(() => mockTheme.exportSyncPayload(includeActiveTheme: any(named: 'includeActiveTheme')))
          .thenReturn({'custom_presets': []});

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider<ThemeProvider>.value(value: mockTheme),
              ChangeNotifierProvider<DexProvider>.value(value: mockDex),
              ChangeNotifierProvider<TutorialProvider>.value(value: mockTut),
              ChangeNotifierProvider<SettingsProvider>.value(value: mockSettings),
              ChangeNotifierProvider<ShinyHuntProvider>.value(value: mockShiny),
            ],
            child: const PokedexApp(),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(find.byKey(const Key('startup_watchdog_recovery_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(UpdateRecoveryScreen), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.f8);
      await tester.pumpAndSettle();
      expect(find.byType(UpdateRecoveryScreen), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(UpdateRecoveryScreen), findsNothing);
    });

    testWidgets('UpdateRecoveryScreen SQLite import button confirms and handles success, invalid file, and failure', (
      WidgetTester tester,
    ) async {
      var importCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: UpdateRecoveryScreen(
            errorMessage: 'Crash',
            importSqliteOverride: () async {
              importCalls++;
              return 'restored_backup.sqlite';
            },
          ),
        ),
      );

      await tester.ensureVisible(find.byKey(const Key('recovery_import_sqlite_btn')));
      await tester.tap(find.byKey(const Key('recovery_import_sqlite_btn')));
      await tester.pumpAndSettle();

      expect(find.text(t.recovery_import_sqlite_confirm_title), findsOneWidget);
      await tester.tap(find.text(t.backup_restore_confirm_btn));
      await tester.pumpAndSettle();

      expect(importCalls, 1);
      expect(find.textContaining(t.recovery_import_sqlite_success), findsOneWidget);

      // Invalid SQLite file error
      await tester.pumpWidget(
        MaterialApp(
          home: UpdateRecoveryScreen(
            errorMessage: 'Crash',
            importSqliteOverride: () async =>
                throw const InvalidSqliteBackupException('Bad magic header'),
          ),
        ),
      );

      await tester.ensureVisible(find.byKey(const Key('recovery_import_sqlite_btn')));
      await tester.tap(find.byKey(const Key('recovery_import_sqlite_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.backup_restore_confirm_btn));
      await tester.pumpAndSettle();

      expect(find.text(t.recovery_import_sqlite_invalid), findsOneWidget);
    });

    testWidgets('UpdateRecoveryScreen reloads DexProvider and ShinyHuntProvider after SQLite import', (
      WidgetTester tester,
    ) async {
      final mockDex = _MockDexProvider();
      final mockShiny = _MockShinyHuntProvider();
      final events = <String>[];
      when(() => mockShiny.discardPendingWrites()).thenAnswer((_) async {
        events.add('discard');
      });
      when(() => mockDex.reloadFromDatabase()).thenAnswer((_) async {
        events.add('reload_dex');
      });
      when(() => mockShiny.loadHunts(replaceInMemory: true)).thenAnswer((_) async {
        events.add('reload_shiny');
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDex),
            ChangeNotifierProvider<ShinyHuntProvider>.value(value: mockShiny),
          ],
          child: MaterialApp(
            home: UpdateRecoveryScreen(
              errorMessage: 'Manual recovery',
              showBackButton: true,
              importSqliteOverride: () async {
                events.add('import');
                return 'restored_backup.sqlite';
              },
            ),
          ),
        ),
      );

      await tester.ensureVisible(find.byKey(const Key('recovery_import_sqlite_btn')));
      await tester.tap(find.byKey(const Key('recovery_import_sqlite_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.backup_restore_confirm_btn));
      await tester.pumpAndSettle();

      verify(() => mockShiny.discardPendingWrites()).called(1);
      verify(() => mockDex.reloadFromDatabase()).called(1);
      verify(() => mockShiny.loadHunts(replaceInMemory: true)).called(1);
      expect(events, equals(['discard', 'import', 'reload_dex', 'reload_shiny']));
      expect(find.textContaining(t.recovery_import_sqlite_success), findsOneWidget);
    });

    testWidgets('Ctrl+Shift+U is ignored when a TextField is focused while F8 still opens Recovery', (
      WidgetTester tester,
    ) async {
      StartupGuardService.instance.resetForTesting();
      addTearDown(() {
        resetRecoveryNavigatorStateForTesting();
        StartupGuardService.instance.resetForTesting();
      });

      final mockDex = _MockDexProvider();
      final mockTut = _MockTutorialProvider();
      final mockSettings = _MockSettingsProvider();
      final mockTheme = _MockThemeProvider();
      final mockShiny = _MockShinyHuntProvider();

      when(() => mockDex.isInitialized).thenReturn(false);
      when(() => mockDex.isMigrating).thenReturn(false);
      when(() => mockDex.initError).thenReturn(null);
      when(() => mockDex.userDexes).thenReturn([]);
      when(() => mockDex.folders).thenReturn([]);
      when(() => mockTut.hasSeenFeature(any())).thenReturn(true);
      when(() => mockTut.getFeatureStep(any())).thenReturn(0);
      when(() => mockTut.shouldShowV16UpdatePrompt).thenReturn(false);
      when(() => mockTut.shouldShowScannerUpdatePrompt).thenReturn(false);
      when(() => mockTut.isDeltaTourActive).thenReturn(false);
      when(() => mockTut.isScannerDeltaTourActive).thenReturn(false);
      when(() => mockSettings.autoSyncEnabled).thenReturn(false);
      when(() => mockSettings.googleClientId).thenReturn('');
      when(() => mockSettings.googleClientSecret).thenReturn('');
      when(() => mockSettings.initialized).thenAnswer((_) async {});
      when(() => mockSettings.themeMode).thenReturn(ThemeMode.system);
      when(() => mockTheme.lightPrimaryColor).thenReturn(Colors.blue);
      when(() => mockTheme.darkPrimaryColor).thenReturn(Colors.blue);
      when(() => mockTheme.lightBackgroundColor).thenReturn(Colors.white);
      when(() => mockTheme.darkBackgroundColor).thenReturn(Colors.black);
      when(() => mockTheme.buildThemeData(Brightness.light))
          .thenReturn(ThemeData.light());
      when(() => mockTheme.buildThemeData(Brightness.dark))
          .thenReturn(ThemeData.dark());
      when(() => mockTheme.exportSyncPayload(includeActiveTheme: any(named: 'includeActiveTheme')))
          .thenReturn({'custom_presets': []});

      await tester.pumpWidget(
        TranslationProvider(
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider<ThemeProvider>.value(value: mockTheme),
              ChangeNotifierProvider<DexProvider>.value(value: mockDex),
              ChangeNotifierProvider<TutorialProvider>.value(value: mockTut),
              ChangeNotifierProvider<SettingsProvider>.value(value: mockSettings),
              ChangeNotifierProvider<ShinyHuntProvider>.value(value: mockShiny),
            ],
            child: const PokedexApp(),
          ),
        ),
      );
      await tester.pump();

      appNavigatorKey.currentState!.push(
        MaterialPageRoute(
          builder: (_) => const Scaffold(
            body: Center(
              child: TextField(key: Key('focus_test_field')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('focus_test_field')));
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyU);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(find.byType(UpdateRecoveryScreen), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.f8);
      await tester.pumpAndSettle();

      expect(find.byType(UpdateRecoveryScreen), findsOneWidget);
    });

    testWidgets('openRecoveryScreenFromNavigator fallback mounts InitErrorApp with onContinueNormally', (
      WidgetTester tester,
    ) async {
      StartupGuardService.instance.resetForTesting();
      resetRecoveryNavigatorStateForTesting();
      addTearDown(() {
        resetRecoveryNavigatorStateForTesting();
        StartupGuardService.instance.resetForTesting();
      });

      Widget? capturedApp;
      openRecoveryScreenFromNavigator(
        'Fatal root crash',
        runAppOverride: (app) => capturedApp = app,
        isAndroidOverride: true,
      );

      expect(capturedApp, isA<InitErrorApp>());
      final initErrorApp = capturedApp! as InitErrorApp;
      expect(initErrorApp.errorMessage, 'Fatal root crash');
      expect(initErrorApp.onContinueNormally, isNotNull);

      // Verify Android recovery listener was registered to avoid stale warm-start intents
      const codec = StandardMethodCodec();
      ByteData? reply;
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            StartupGuardService.recoveryChannel.name,
            codec.encodeMethodCall(const MethodCall('openRecovery')),
            (data) => reply = data,
          );
      expect(reply, isNotNull);
      expect(codec.decodeEnvelope(reply!), isNull);
    });

    testWidgets('InitErrorApp keeps continue-normally exit available after SQLite import', (
      WidgetTester tester,
    ) async {
      var continued = false;
      await tester.pumpWidget(
        TranslationProvider(
          child: MaterialApp(
            home: UpdateRecoveryScreen(
              errorMessage: 'Startup error',
              importSqliteOverride: () async => 'restored_backup.sqlite',
              onContinueNormally: () {
                continued = true;
              },
            ),
          ),
        ),
      );

      await tester.ensureVisible(find.byKey(const Key('recovery_import_sqlite_btn')));
      await tester.tap(find.byKey(const Key('recovery_import_sqlite_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.backup_restore_confirm_btn));
      await tester.pumpAndSettle();

      expect(find.textContaining(t.recovery_import_sqlite_success), findsOneWidget);

      await tester.ensureVisible(find.text(t.recovery_continue_normally));
      await tester.tap(find.text(t.recovery_continue_normally));
      await tester.pump();

      expect(continued, isTrue);
    });
  });
}
