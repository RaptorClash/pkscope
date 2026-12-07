import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pokevault/i18n/strings.g.dart';
import 'package:pokevault/main.dart';
import 'package:pokevault/models/pokemon.dart';
import 'package:pokevault/providers/dex_provider.dart';
import 'package:pokevault/providers/settings_provider.dart';
import 'package:pokevault/providers/tutorial_provider.dart';
import 'package:pokevault/screens/home/home_screen.dart';
import 'package:pokevault/screens/settings/update_recovery_screen.dart';
import 'package:pokevault/services/database_service.dart';
import 'package:pokevault/utils/update_helper.dart';
import 'package:pokevault/widgets/dialogs/update_dialog.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDatabaseService extends Mock implements DatabaseService {}

class _MockDexProvider extends Mock implements DexProvider {}

class _MockTutorialProvider extends Mock implements TutorialProvider {}

class _MockSettingsProvider extends Mock implements SettingsProvider {}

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
        (i) => '#$i DatabaseService._migrate (package:pokevault/db.dart:${100 + i}:5)',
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
}
