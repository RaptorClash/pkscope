import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/models/shiny_hunt.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/providers/shiny_hunt_provider.dart';
import 'package:pkscope/screens/settings/widgets/cli_api_settings_card.dart';
import 'package:pkscope/services/api/local_api_lifecycle.dart';
import 'package:pkscope/services/api/overlay/overlay_presets.dart';
import 'package:pkscope/utils/app_environment.dart';
import 'package:pkscope/utils/tracker_platform_helper.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockSettingsProvider extends Mock implements SettingsProvider {}

class _MockShinyHuntProvider extends Mock implements ShinyHuntProvider {}

void main() {
  late _MockSettingsProvider settingsProvider;
  late Directory tempDir;
  String? copiedClipboardText;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('pkscope_cli_overlay_widget_');
    settingsProvider = _MockSettingsProvider();
    when(() => settingsProvider.currentLanguage).thenReturn('en');
    TrackerPlatformHelper.debugIsDesktopOverride = () => true;
    TrackerPlatformHelper.debugIsWebOverride = () => false;
    await LocaleSettings.setLocale(AppLocale.en);
    copiedClipboardText = null;

    LocalApiLifecycle.instance.setDatabaseDirectoryForTesting(tempDir.path);
    LocalApiLifecycle.instance.setConfigForTesting(
      host: '127.0.0.1',
      port: 59124,
      allowLan: false,
      customToken: 'SUPER_SECRET_API_WRITE_TOKEN_123456',
    );
    LocalApiLifecycle.instance.setOverlayStateForTesting(
      overlayToken: 'ovl_initial_readonly_token_9876543210',
      profiles: OverlayPresets.defaults(),
    );
    LocalApiLifecycle.instance.setIsRunningForTesting(true);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = call.arguments as Map<dynamic, dynamic>;
        copiedClipboardText = args['text']?.toString();
      }
      return null;
    });
  });

  tearDown(() async {
    AppEnvironment.resetForTesting();
    LocalApiLifecycle.instance.resetForTesting();
    TrackerPlatformHelper.resetDebugOverrides();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Widget buildCard({Future<bool> Function(Uri uri)? onOpenStudio}) {
    return TranslationProvider(
      child: ChangeNotifierProvider<SettingsProvider>.value(
        value: settingsProvider,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CliApiSettingsCard(onOpenOverlayStudio: onOpenStudio),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('copies read-only overlay URL without leaking main API write token and opens Studio', (tester) async {
    Uri? openedUri;
    await tester.pumpWidget(buildCard(
      onOpenStudio: (uri) async {
        openedUri = uri;
        return true;
      },
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('cli_api_overlay_section')), findsOneWidget);
    expect(find.text(t.cli_api.overlay_title), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('cli_api_overlay_copy_url')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cli_api_overlay_copy_url')));
    await tester.pump();

    expect(copiedClipboardText, isNotNull);
    expect(
      copiedClipboardText,
      equals('http://127.0.0.1:59124/overlay/stream-16x9?token=ovl_initial_readonly_token_9876543210'),
    );
    expect(copiedClipboardText, isNot(contains('SUPER_SECRET_API_WRITE_TOKEN_123456')));

    await tester.tap(find.byKey(const Key('cli_api_overlay_open_studio')));
    await tester.pump();
    expect(openedUri, isNotNull);
    expect(openedUri!.path, equals('/overlay/studio'));
    expect(openedUri!.fragment, contains('editorToken=SUPER_SECRET_API_WRITE_TOKEN_123456'));
  });

  testWidgets('expands 3-step OBS quick setup guide and switches locale EN <-> DE dynamically', (tester) async {
    await tester.pumpWidget(buildCard());
    await tester.pumpAndSettle();

    expect(find.text(t.cli_api.overlay_guide_step1), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('cli_api_overlay_guide_tile')));
    await tester.tap(find.byKey(const Key('cli_api_overlay_guide_tile')));
    await tester.pumpAndSettle();
    expect(find.text(t.cli_api.overlay_guide_step1), findsOneWidget);
    expect(find.text(t.cli_api.overlay_guide_step3), findsOneWidget);

    await LocaleSettings.setLocale(AppLocale.de);
    await tester.pumpAndSettle();
    expect(find.text('OBS-Kurzanleitung (3 Schritte)'), findsOneWidget);
    expect(find.text('OBS-URL kopieren'), findsOneWidget);
  });

  testWidgets('rotates read-only overlay token and updates copied URL', (tester) async {
    await tester.pumpWidget(buildCard());
    await tester.pumpAndSettle();

    final oldToken = LocalApiLifecycle.instance.overlayToken;
    await tester.ensureVisible(find.byKey(const Key('cli_api_overlay_rotate_token')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('cli_api_overlay_rotate_token')));
      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while (LocalApiLifecycle.instance.overlayToken == oldToken &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
    });
    await tester.pumpAndSettle();

    final newToken = LocalApiLifecycle.instance.overlayToken;
    expect(newToken, startsWith('ovl_'));
    expect(newToken, isNot(equals(oldToken)));

    await tester.ensureVisible(find.byKey(const Key('cli_api_overlay_copy_url')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cli_api_overlay_copy_url')));
    await tester.pump();
    expect(copiedClipboardText, contains('token=$newToken'));
    expect(copiedClipboardText, isNot(contains(oldToken)));
  });

  testWidgets('renders with zero RenderFlex overflow on narrow 320x480 and landscape 800x400 viewports', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildCard());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(800, 400);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows stopped warning and disables studio/copy buttons when server is stopped', (tester) async {
    LocalApiLifecycle.instance.setIsRunningForTesting(false);
    await tester.pumpWidget(buildCard());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('cli_api_overlay_stopped_warning')), findsOneWidget);
    expect(find.text(t.cli_api.overlay_server_stopped_warning), findsOneWidget);

    final openBtn = tester.widget<FilledButton>(
      find.byKey(const Key('cli_api_overlay_open_studio')),
    );
    final copyBtn = tester.widget<OutlinedButton>(
      find.byKey(const Key('cli_api_overlay_copy_url')),
    );
    expect(openBtn.onPressed, isNull);
    expect(copyBtn.onPressed, isNull);
  });

  testWidgets('all 13 locales provide non-empty overlay strings', (tester) async {
    for (final loc in AppLocale.values) {
      final tr = loc.buildSync();
      expect(tr.cli_api.overlay_title.trim(), isNotEmpty);
      expect(tr.cli_api.overlay_copy_url.trim(), isNotEmpty);
      expect(tr.cli_api.overlay_open_studio.trim(), isNotEmpty);
      expect(tr.cli_api.overlay_server_stopped_warning.trim(), isNotEmpty);
      expect(tr.cli_api.overlay_lan_url_hint.trim(), isNotEmpty);
      expect(tr.cli_api.overlay_hunt_label.trim(), isNotEmpty);
      expect(tr.cli_api.overlay_hunt_auto.trim(), isNotEmpty);
    }
  });

  testWidgets('quick Overlay Hunt dropdown appends huntId query param when a specific hunt is selected', (tester) async {
    final huntProvider = _MockShinyHuntProvider();
    final now = DateTime.utc(2026, 12, 30);
    when(() => huntProvider.hunts).thenReturn([
      ShinyHunt(
        id: 'hunt-abc',
        title: 'Umbreon SR',
        pokemonId: 197,
        pokemonName: 'Umbreon',
        game: 'HeartGold',
        generation: 4.0,
        method: 'Soft Reset',
        baseOdds: 8192,
        currentEncounters: 415,
        status: 'active',
        createdAt: now,
        updatedAt: now,
      ),
    ]);

    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
            ChangeNotifierProvider<ShinyHuntProvider>.value(value: huntProvider),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: CliApiSettingsCard()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final huntDropdown = find.byKey(const Key('cli_api_overlay_hunt_dropdown'));
    expect(huntDropdown, findsOneWidget);

    await tester.ensureVisible(huntDropdown);
    await tester.pumpAndSettle();
    await tester.tap(huntDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Umbreon (415)').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('cli_api_overlay_copy_url')));
    await tester.tap(find.byKey(const Key('cli_api_overlay_copy_url')));
    await tester.pump();
    expect(copiedClipboardText, contains('huntId=hunt-abc'));
  });

  testWidgets('passes selected profile ID in Studio URL fragment', (tester) async {
    Uri? openedUri;
    await tester.pumpWidget(buildCard(
      onOpenStudio: (uri) async {
        openedUri = uri;
        return true;
      },
    ));
    await tester.pumpAndSettle();

    final profileDropdown = find.byKey(const Key('cli_api_overlay_profile_dropdown'));
    await tester.ensureVisible(profileDropdown);
    await tester.pumpAndSettle();
    await tester.tap(profileDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('DS / 3DS Dual-Screen (1920×1080)').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('cli_api_overlay_open_studio')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cli_api_overlay_open_studio')));
    await tester.pump();

    expect(openedUri, isNotNull);
    expect(openedUri!.path, equals('/overlay/studio'));
    expect(openedUri!.fragment, contains('profile=ds-dual-screen'));
  });

  testWidgets('falls back cleanly without exception when selected overlay profile is deleted externally', (tester) async {
    final customProfile = OverlayPresets.defaults().first.copyWith(
      id: 'custom-temp',
      name: 'Temp Custom',
    );
    LocalApiLifecycle.instance.setOverlayStateForTesting(
      profiles: [...OverlayPresets.defaults(), customProfile],
    );

    await tester.pumpWidget(buildCard());
    await tester.pumpAndSettle();

    final profileDropdown = find.byKey(const Key('cli_api_overlay_profile_dropdown'));
    await tester.ensureVisible(profileDropdown);
    await tester.pumpAndSettle();
    await tester.tap(profileDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Temp Custom (1920×1080)').last);
    await tester.pumpAndSettle();

    // Remove the currently selected profile while Settings stays mounted.
    LocalApiLifecycle.instance.setOverlayStateForTesting(
      profiles: OverlayPresets.defaults(),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.byKey(const Key('cli_api_overlay_copy_url')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cli_api_overlay_copy_url')));
    await tester.pump();
    expect(copiedClipboardText, contains('/overlay/stream-16x9'));
  });

  testWidgets('falls back cleanly without exception when selected hunt is removed or completed externally', (tester) async {
    final huntProvider = _MockShinyHuntProvider();
    final listeners = <VoidCallback>[];
    when(() => huntProvider.addListener(any())).thenAnswer((inv) {
      listeners.add(inv.positionalArguments.first as VoidCallback);
    });
    when(() => huntProvider.removeListener(any())).thenAnswer((inv) {
      listeners.remove(inv.positionalArguments.first as VoidCallback);
    });
    final now = DateTime.utc(2026, 12, 30);
    var currentHunts = [
      ShinyHunt(
        id: 'hunt-abc',
        title: 'Umbreon SR',
        pokemonId: 197,
        pokemonName: 'Umbreon',
        game: 'HeartGold',
        generation: 4.0,
        method: 'Soft Reset',
        baseOdds: 8192,
        currentEncounters: 415,
        status: 'active',
        createdAt: now,
        updatedAt: now,
      ),
      ShinyHunt(
        id: 'hunt-xyz',
        title: 'Lugias SR',
        pokemonId: 249,
        pokemonName: 'Lugia',
        game: 'SoulSilver',
        generation: 4.0,
        method: 'Soft Reset',
        baseOdds: 8192,
        currentEncounters: 12,
        status: 'active',
        createdAt: now,
        updatedAt: now,
      ),
    ];
    when(() => huntProvider.hunts).thenAnswer((_) => currentHunts);

    await tester.pumpWidget(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsProvider>.value(value: settingsProvider),
            ChangeNotifierProvider<ShinyHuntProvider>.value(value: huntProvider),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(child: CliApiSettingsCard()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final huntDropdown = find.byKey(const Key('cli_api_overlay_hunt_dropdown'));
    await tester.ensureVisible(huntDropdown);
    await tester.pumpAndSettle();
    await tester.tap(huntDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Umbreon (415)').last);
    await tester.pumpAndSettle();

    // Remove the selected hunt while another hunt keeps the dropdown mounted.
    currentHunts = [currentHunts.last];
    for (final listener in List<VoidCallback>.from(listeners)) {
      listener();
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.byKey(const Key('cli_api_overlay_copy_url')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cli_api_overlay_copy_url')));
    await tester.pump();
    expect(copiedClipboardText, isNot(contains('huntId=hunt-abc')));
  });
}
