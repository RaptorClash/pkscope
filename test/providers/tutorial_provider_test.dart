import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pkscope/widgets/tutorial/tutorial_painters.dart';
import 'package:pkscope/providers/tutorial_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TutorialPainters Tests', () {
    testWidgets('HolePainter rendert ohne Exception (mit und ohne Loch)', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomPaint(
              size: const Size(400, 800),
              painter: HolePainter(rect: null),
            ),
          ),
        ),
      );

      expect(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is HolePainter,
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomPaint(
              size: const Size(400, 800),
              painter: HolePainter(
                rect: const Rect.fromLTWH(100, 100, 200, 200),
              ),
            ),
          ),
        ),
      );

      expect(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is HolePainter,
        ),
        findsOneWidget,
      );
    });

    testWidgets('LightningPainter rendert ohne Exception', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomPaint(
              size: const Size(400, 800),
              painter: LightningPainter(
                start: const Offset(0, 0),
                end: const Offset(100, 100),
                progress: 0.5,
              ),
            ),
          ),
        ),
      );

      expect(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is LightningPainter,
        ),
        findsOneWidget,
      );
    });
  });

  group('TutorialProvider Tests', () {
    late SharedPreferences prefs;
    late TutorialProvider tutorialProvider;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      tutorialProvider = TutorialProvider(prefs);
    });

    test('hasSeenFeature liefert false fuer ungesehene Features', () {
      expect(tutorialProvider.hasSeenFeature('feature_1'), isFalse);
    });

    test('markFeatureAsSeen speichert Feature als gesehen', () async {
      bool notified = false;
      tutorialProvider.addListener(() => notified = true);

      await tutorialProvider.markFeatureAsSeen('feature_1');

      expect(tutorialProvider.hasSeenFeature('feature_1'), isTrue);
      expect(prefs.getBool('feature_1'), isTrue);
      expect(notified, isTrue);
    });

    test('resetTutorial entfernt ein einzelnes Tutorial', () async {
      await tutorialProvider.markFeatureAsSeen('feature_1');
      expect(tutorialProvider.hasSeenFeature('feature_1'), isTrue);

      bool notified = false;
      tutorialProvider.addListener(() => notified = true);

      await tutorialProvider.resetTutorial('feature_1');
      expect(tutorialProvider.hasSeenFeature('feature_1'), isFalse);
      expect(notified, isTrue);
    });

    test('getFeatureStep und updateFatureStep verwalten Schritte', () async {
      expect(tutorialProvider.getFeatureStep('feature_steps'), equals(0));

      bool notified = false;
      tutorialProvider.addListener(() => notified = true);

      await tutorialProvider.updateFatureStep('feature_steps', 2);
      expect(tutorialProvider.getFeatureStep('feature_steps'), equals(2));
      expect(prefs.getInt('feature_steps'), equals(2));
      expect(notified, isTrue);
    });

    test('skipAllTutorials ueberspringt alle Tutorials', () async {
      expect(tutorialProvider.hasSeenFeature('any_feature'), isFalse);

      bool notified = false;
      tutorialProvider.addListener(() => notified = true);

      await tutorialProvider.skipAllTutorials();

      expect(tutorialProvider.hasSeenFeature('any_feature'), isTrue);
      expect(prefs.getBool('skip_all_tutorials'), isTrue);
      expect(notified, isTrue);
    });

    test('resetAllTutorials loescht nur Tutorial-Keys und behaelt System-Keys', () async {
      await prefs.setString('themeMode', 'dark');
      await prefs.setString('language', 'de');
      await prefs.setString('google_client_id', 'id_123');
      await prefs.setBool('migrated_to_sqlite_v2', true);
      await prefs.setBool('tutorial_home', true);
      await prefs.setBool('tutorial_dex', true);

      bool notified = false;
      tutorialProvider.addListener(() => notified = true);

      await tutorialProvider.resetAllTutorials();

      // Tutorial keys should be removed
      expect(prefs.getBool('tutorial_home'), isNull);
      expect(prefs.getBool('tutorial_dex'), isNull);

      // System keys should be preserved
      expect(prefs.getString('themeMode'), equals('dark'));
      expect(prefs.getString('language'), equals('de'));
      expect(prefs.getString('google_client_id'), equals('id_123'));
      expect(prefs.getBool('migrated_to_sqlite_v2'), isTrue);
      expect(notified, isTrue);
    });

    test('shouldShowV16UpdatePrompt returns false for fresh users', () {
      expect(tutorialProvider.shouldShowV16UpdatePrompt, isFalse);
    });

    test('shouldShowV16UpdatePrompt returns true for existing users with completed base tutorial', () async {
      final existingPrefs = await SharedPreferences.getInstance();
      await existingPrefs.clear();
      await existingPrefs.setBool('home_screen', true);
      final existingTut = TutorialProvider(existingPrefs);
      expect(existingTut.shouldShowV16UpdatePrompt, isTrue);
    });

    test('shouldShowV16UpdatePrompt returns false if skipped or already announced', () async {
      final existingPrefs = await SharedPreferences.getInstance();
      await existingPrefs.clear();
      await existingPrefs.setBool('home_screen', true);
      final existingTut = TutorialProvider(existingPrefs);
      expect(existingTut.shouldShowV16UpdatePrompt, isTrue);

      await existingTut.dismissV16UpdatePrompt();
      expect(existingTut.shouldShowV16UpdatePrompt, isFalse);
    });

    test('dismissV16UpdatePrompt marks prompt as seen and notifies', () async {
      bool notified = false;
      tutorialProvider.addListener(() => notified = true);

      await tutorialProvider.dismissV16UpdatePrompt();
      expect(tutorialProvider.isV16UpdateAnnounced, isTrue);
      expect(notified, isTrue);
    });

    test('completeV16Tutorial updates completedTutorialVersion to 2', () async {
      await tutorialProvider.completeV16Tutorial();
      expect(tutorialProvider.completedTutorialVersion, equals(2));
      expect(tutorialProvider.isV16UpdateAnnounced, isTrue);
      expect(tutorialProvider.shouldShowV16UpdatePrompt, isFalse);
    });

    test('isChapterCompleted and resetChapter manage chapter feature keys', () async {
      // module_box_management has keys: box_management, box_drag_shift
      expect(tutorialProvider.isChapterCompleted('module_box_management'), isFalse);

      await tutorialProvider.markFeatureAsSeen('box_management');
      expect(tutorialProvider.isChapterCompleted('module_box_management'), isFalse);

      await tutorialProvider.markFeatureAsSeen('box_drag_shift');
      expect(tutorialProvider.isChapterCompleted('module_box_management'), isTrue);

      bool notified = false;
      tutorialProvider.addListener(() => notified = true);
      await tutorialProvider.resetChapter('module_box_management');

      expect(tutorialProvider.isChapterCompleted('module_box_management'), isFalse);
      expect(tutorialProvider.hasSeenFeature('box_management'), isFalse);
      expect(tutorialProvider.hasSeenFeature('box_drag_shift'), isFalse);
      expect(notified, isTrue);
    });

    test('markChapterSeen marks all feature keys of a chapter', () async {
      await tutorialProvider.markChapterSeen('module_box_management');
      expect(tutorialProvider.hasSeenFeature('box_management'), isTrue);
      expect(tutorialProvider.hasSeenFeature('box_drag_shift'), isTrue);
      expect(tutorialProvider.isChapterCompleted('module_box_management'), isTrue);
    });

    test('startV16DeltaTour marks announcement and activates delta tour', () async {
      await tutorialProvider.markChapterSeen('module_box_management');
      await tutorialProvider.markChapterSeen('module_shiny_hunt');

      await tutorialProvider.startV16DeltaTour();

      expect(tutorialProvider.isV16UpdateAnnounced, isTrue);
      expect(tutorialProvider.isDeltaTourActive, isTrue);
      // Reset new feature keys for guided experience
      expect(tutorialProvider.hasSeenFeature('box_management'), isFalse);
      expect(tutorialProvider.hasSeenFeature('shiny_hunt_hub'), isFalse);
    });

    test('endDeltaTour deactivates the delta tour mode', () async {
      await tutorialProvider.startV16DeltaTour();
      expect(tutorialProvider.isDeltaTourActive, isTrue);

      tutorialProvider.endDeltaTour();
      expect(tutorialProvider.isDeltaTourActive, isFalse);
    });

    test('startV17DeltaTour resets scanner, shiny delta & auto-counter keys and clears skip_all_tutorials', () async {
      await tutorialProvider.skipAllTutorials();
      await tutorialProvider.markFeatureAsSeen('mobile_scanner_tour');
      await tutorialProvider.markFeatureAsSeen('desktop_scanner_tour');
      await tutorialProvider.markFeatureAsSeen('shiny_hunt_hub_v17_delta');
      await tutorialProvider.markFeatureAsSeen('shiny_hunt_counter_v17_delta');
      await tutorialProvider.markFeatureAsSeen('multi_hunt_dashboard');
      await tutorialProvider.markFeatureAsSeen('shiny_auto_counter_setup');
      await tutorialProvider.markFeatureAsSeen('shiny_auto_counter_bar');

      await tutorialProvider.startV17DeltaTour();

      expect(tutorialProvider.isScannerDeltaTourActive, isTrue);
      expect(tutorialProvider.isScannerUpdateAnnounced, isTrue);
      expect(prefs.getBool('skip_all_tutorials'), isNull);
      expect(tutorialProvider.hasSeenFeature('mobile_scanner_tour'), isFalse);
      expect(tutorialProvider.hasSeenFeature('desktop_scanner_tour'), isFalse);
      expect(tutorialProvider.hasSeenFeature('shiny_hunt_hub_v17_delta'), isFalse);
      expect(tutorialProvider.hasSeenFeature('shiny_hunt_counter_v17_delta'), isFalse);
      expect(tutorialProvider.hasSeenFeature('multi_hunt_dashboard'), isFalse);
      expect(tutorialProvider.hasSeenFeature('shiny_auto_counter_setup'), isFalse);
      expect(tutorialProvider.hasSeenFeature('shiny_auto_counter_bar'), isFalse);
    });

    test('prepareChapterForLiveReplay clears skip_all_tutorials and resets chapter + companion keys', () async {
      await tutorialProvider.skipAllTutorials();
      await tutorialProvider.markFeatureAsSeen('settings_screen');
      await tutorialProvider.markFeatureAsSeen('cloud_sync');
      await tutorialProvider.markFeatureAsSeen('data_backup');
      await tutorialProvider.markFeatureAsSeen('shiny_hunt_hub');
      await tutorialProvider.markFeatureAsSeen('shiny_hunt_counter');
      await tutorialProvider.markFeatureAsSeen('create_hunt_dialog');
      await tutorialProvider.markFeatureAsSeen('multi_hunt_dashboard');

      await tutorialProvider.prepareChapterForLiveReplay('module_backup_sync');
      expect(prefs.getBool('skip_all_tutorials'), isNull);
      expect(tutorialProvider.hasSeenFeature('settings_screen'), isFalse);
      expect(tutorialProvider.hasSeenFeature('cloud_sync'), isFalse);
      expect(tutorialProvider.hasSeenFeature('data_backup'), isFalse);

      await tutorialProvider.prepareChapterForLiveReplay('module_shiny_hunt');
      expect(tutorialProvider.hasSeenFeature('shiny_hunt_hub'), isFalse);
      expect(tutorialProvider.hasSeenFeature('shiny_hunt_counter'), isFalse);
      expect(tutorialProvider.hasSeenFeature('create_hunt_dialog'), isFalse);

      await tutorialProvider.prepareChapterForLiveReplay('module_shiny_auto_counter');
      expect(tutorialProvider.hasSeenFeature('multi_hunt_dashboard'), isFalse);
      expect(tutorialProvider.hasSeenFeature('shiny_auto_counter_setup'), isFalse);
      expect(tutorialProvider.hasSeenFeature('shiny_auto_counter_bar'), isFalse);
    });

    test(
      'resetAllTutorials preserves all SettingsProvider, ThemeProvider, DB, StartupGuard, and unknown keys (#131)',
      () async {
        // SettingsProvider camelCase & legacy keys
        await prefs.setString('googleClientId', 'client-id-123');
        await prefs.setString('googleClientSecret', 'secret-456');
        await prefs.setBool('autoSyncEnabled', true);
        await prefs.setBool('allowShinyLockOverride', true);
        await prefs.setBool('wifiOnlyImageDownloads', false);
        await prefs.setBool('offlineImagesOnly', true);
        await prefs.setString('pokemonLanguage', 'ja');
        await prefs.setBool('showEventsGalleryLinks', false);
        await prefs.setBool('autoRefreshEventFeed', false);
        await prefs.setBool('syncProofVideosWifiOnly', false);
        await prefs.setBool('syncActiveTheme', false);
        await prefs.setString('language', 'de');
        await prefs.setString('themeMode', 'dark');

        // ThemeProvider keys
        await prefs.setInt('lightPrimary', 0xFF112233);
        await prefs.setInt('darkPrimary', 0xFF445566);
        await prefs.setInt('lightBg', 0xFFEEEEEE);
        await prefs.setInt('darkBg', 0xFF121212);
        await prefs.setStringList('customColors', ['#FF0000']);
        await prefs.setString('themeLightOverrides', '{"primary":123}');
        await prefs.setString('themeDarkOverrides', '{"primary":456}');
        await prefs.setString('themeSemanticOverrides', '{}');
        await prefs.setString('themeSchemeVariant', 'vibrant');
        await prefs.setDouble('themeContrastLevel', 0.5);
        await prefs.setString('themeActivePresetId', 'preset-1');
        await prefs.setString(
          'themeActiveUpdatedAt',
          '2026-01-01T00:00:00.000Z',
        );
        await prefs.setString('themeCustomPresets', '[]');
        await prefs.setStringList('customAccentColors', ['0xFF00FF00']);
        await prefs.setStringList('customBackgroundColors', ['0xFF0000FF']);

        // DatabaseService & StartupGuardService keys
        await prefs.setInt('app_db_version', 17);
        await prefs.setInt('startup_consecutive_failures', 1);
        await prefs.setBool('migrated_to_sqlite_v2', true);

        // Arbitrary unknown future app key
        await prefs.setString('custom_unprefixed_user_setting', 'keep_me');

        // Tutorial keys that must be removed
        await prefs.setBool('home_screen', true);
        await prefs.setBool('dex_screen', true);
        await prefs.setBool('create_dex_sheet', true);
        await prefs.setBool('box_management', true);
        await prefs.setBool('shiny_hunt_hub', true);
        await prefs.setBool('mobile_scanner_tour', true);
        await prefs.setBool('desktop_scanner_tour', true);
        await prefs.setBool('collector_metadata', true);
        await prefs.setBool('ignore_confirm', true);
        await prefs.setBool('create_folder_dialog', true);
        await prefs.setInt('create_folder_step', 2);
        await prefs.setBool('skip_all_tutorials', true);
        await prefs.setBool('tutorial_home', true);
        await prefs.setBool('tutorial_custom_hint', true);

        await tutorialProvider.resetAllTutorials();

        // SettingsProvider keys preserved
        expect(prefs.getString('googleClientId'), 'client-id-123');
        expect(prefs.getString('googleClientSecret'), 'secret-456');
        expect(prefs.getBool('autoSyncEnabled'), isTrue);
        expect(prefs.getBool('allowShinyLockOverride'), isTrue);
        expect(prefs.getBool('wifiOnlyImageDownloads'), isFalse);
        expect(prefs.getBool('offlineImagesOnly'), isTrue);
        expect(prefs.getString('pokemonLanguage'), 'ja');
        expect(prefs.getBool('showEventsGalleryLinks'), isFalse);
        expect(prefs.getBool('autoRefreshEventFeed'), isFalse);
        expect(prefs.getBool('syncProofVideosWifiOnly'), isFalse);
        expect(prefs.getBool('syncActiveTheme'), isFalse);
        expect(prefs.getString('language'), 'de');
        expect(prefs.getString('themeMode'), 'dark');

        // ThemeProvider keys preserved
        expect(prefs.getInt('lightPrimary'), 0xFF112233);
        expect(prefs.getInt('darkPrimary'), 0xFF445566);
        expect(prefs.getInt('lightBg'), 0xFFEEEEEE);
        expect(prefs.getInt('darkBg'), 0xFF121212);
        expect(prefs.getStringList('customColors'), ['#FF0000']);
        expect(prefs.getString('themeLightOverrides'), '{"primary":123}');
        expect(prefs.getString('themeDarkOverrides'), '{"primary":456}');
        expect(prefs.getString('themeSemanticOverrides'), '{}');
        expect(prefs.getString('themeSchemeVariant'), 'vibrant');
        expect(prefs.getDouble('themeContrastLevel'), 0.5);
        expect(prefs.getString('themeActivePresetId'), 'preset-1');
        expect(
          prefs.getString('themeActiveUpdatedAt'),
          '2026-01-01T00:00:00.000Z',
        );
        expect(prefs.getString('themeCustomPresets'), '[]');
        expect(prefs.getStringList('customAccentColors'), ['0xFF00FF00']);
        expect(prefs.getStringList('customBackgroundColors'), ['0xFF0000FF']);

        // DB & StartupGuard keys preserved
        expect(prefs.getInt('app_db_version'), 17);
        expect(prefs.getInt('startup_consecutive_failures'), 1);
        expect(prefs.getBool('migrated_to_sqlite_v2'), isTrue);

        // Unknown future app key preserved
        expect(prefs.getString('custom_unprefixed_user_setting'), 'keep_me');

        // Tutorial keys removed
        expect(prefs.get('home_screen'), isNull);
        expect(prefs.get('dex_screen'), isNull);
        expect(prefs.get('create_dex_sheet'), isNull);
        expect(prefs.get('box_management'), isNull);
        expect(prefs.get('shiny_hunt_hub'), isNull);
        expect(prefs.get('mobile_scanner_tour'), isNull);
        expect(prefs.get('desktop_scanner_tour'), isNull);
        expect(prefs.get('collector_metadata'), isNull);
        expect(prefs.get('ignore_confirm'), isNull);
        expect(prefs.get('create_folder_dialog'), isNull);
        expect(prefs.get('create_folder_step'), isNull);
        expect(prefs.get('skip_all_tutorials'), isNull);
        expect(prefs.get('tutorial_home'), isNull);
        expect(prefs.get('tutorial_custom_hint'), isNull);

        // Post-reset meta state
        expect(prefs.getBool('v1_6_update_announced'), isTrue);
        expect(prefs.getBool('scanner_update_announced'), isTrue);
        expect(prefs.getInt('completed_tutorial_version'), 0);
      },
    );

    test(
      'resetAllTutorials tracks and removes dynamically written future unprefixed tutorial keys',
      () async {
        await tutorialProvider.markFeatureAsSeen('brand_new_future_feature');
        await tutorialProvider.updateFatureStep('brand_new_step_feature', 3);

        expect(prefs.getBool('brand_new_future_feature'), isTrue);
        expect(prefs.getInt('brand_new_step_feature'), 3);
        expect(
          prefs.getStringList('tutorial_tracked_keys'),
          containsAll(['brand_new_future_feature', 'brand_new_step_feature']),
        );

        await tutorialProvider.resetAllTutorials();

        expect(prefs.get('brand_new_future_feature'), isNull);
        expect(prefs.get('brand_new_step_feature'), isNull);
        expect(prefs.get('tutorial_tracked_keys'), isNull);
      },
    );

    test(
      'resetAllTutorials does not create migrated_to_sqlite_v2 when absent',
      () async {
        expect(prefs.containsKey('migrated_to_sqlite_v2'), isFalse);

        await tutorialProvider.resetAllTutorials();

        expect(prefs.containsKey('migrated_to_sqlite_v2'), isFalse);
      },
    );

    test(
      'corrupted tutorial_tracked_keys does not throw on mark, step update, or resetAllTutorials',
      () async {
        await prefs.setString('googleClientId', 'keep-client-id');
        await prefs.setBool('home_screen', true);
        await prefs.setString('tutorial_tracked_keys', 'not-a-list');

        await tutorialProvider.markFeatureAsSeen('new_key_after_string_corrupt');
        await tutorialProvider.updateFatureStep('new_step_after_string_corrupt', 1);
        await tutorialProvider.resetAllTutorials();

        expect(prefs.get('tutorial_tracked_keys'), isNull);
        expect(prefs.get('new_key_after_string_corrupt'), isNull);
        expect(prefs.get('new_step_after_string_corrupt'), isNull);
        expect(prefs.get('home_screen'), isNull);
        expect(prefs.getString('googleClientId'), 'keep-client-id');

        await prefs.setInt('tutorial_tracked_keys', 42);

        await tutorialProvider.markFeatureAsSeen('new_key_after_int_corrupt');
        await tutorialProvider.updateFatureStep('new_step_after_int_corrupt', 2);
        await tutorialProvider.resetAllTutorials();

        expect(prefs.get('tutorial_tracked_keys'), isNull);
        expect(prefs.get('new_key_after_int_corrupt'), isNull);
        expect(prefs.get('new_step_after_int_corrupt'), isNull);
        expect(prefs.getString('googleClientId'), 'keep-client-id');
      },
    );

    test(
      'repeated resetAllTutorials calls are idempotent and preserve non-tutorial keys',
      () async {
        await prefs.setString('googleClientId', 'id-persist');
        await prefs.setInt('app_db_version', 17);
        await prefs.setBool('home_screen', true);
        await prefs.setBool('dex_screen', true);

        await tutorialProvider.resetAllTutorials();
        await tutorialProvider.resetAllTutorials();
        await tutorialProvider.resetAllTutorials();

        expect(prefs.get('home_screen'), isNull);
        expect(prefs.get('dex_screen'), isNull);
        expect(prefs.getString('googleClientId'), 'id-persist');
        expect(prefs.getInt('app_db_version'), 17);
        expect(prefs.getBool('v1_6_update_announced'), isTrue);
        expect(prefs.getBool('scanner_update_announced'), isTrue);
        expect(prefs.getInt('completed_tutorial_version'), 0);
      },
    );

    test(
      'markFeatureAsSeen updates SharedPreferences cache synchronously even for unawaited callers',
      () async {
        final future = tutorialProvider.markFeatureAsSeen('pokemon_details');
        expect(prefs.getBool('pokemon_details'), isTrue);
        await future;

        final unknownFuture = tutorialProvider.markFeatureAsSeen(
          'sync_unawaited_unknown_key',
        );
        expect(prefs.getBool('sync_unawaited_unknown_key'), isTrue);
        expect(
          prefs.getStringList('tutorial_tracked_keys'),
          contains('sync_unawaited_unknown_key'),
        );
        await unknownFuture;
      },
    );
  });
}

