import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/providers/settings_provider.dart';
import 'package:pkscope/screens/settings/widgets/cli_api_settings_card.dart';
import 'package:pkscope/services/api/local_api_lifecycle.dart';
import 'package:pkscope/utils/app_environment.dart';
import 'package:pkscope/utils/tracker_platform_helper.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockSettingsProvider extends Mock implements SettingsProvider {}

void main() {
  late _MockSettingsProvider settingsProvider;
  String? copiedClipboardText;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    settingsProvider = _MockSettingsProvider();
    when(() => settingsProvider.currentLanguage).thenReturn('en');
    TrackerPlatformHelper.debugIsDesktopOverride = () => true;
    TrackerPlatformHelper.debugIsWebOverride = () => false;
    LocaleSettings.setLocale(AppLocale.en);
    copiedClipboardText = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = call.arguments as Map<dynamic, dynamic>;
        copiedClipboardText = args['text']?.toString();
      }
      return null;
    });
  });

  tearDown(() {
    AppEnvironment.resetForTesting();
    LocalApiLifecycle.instance.resetForTesting();
    TrackerPlatformHelper.resetDebugOverrides();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Widget buildCard() {
    return TranslationProvider(
      child: ChangeNotifierProvider<SettingsProvider>.value(
        value: settingsProvider,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: CliApiSettingsCard()),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'CliApiSettingsCard uses 13-language slang, toggles token visibility, generates token, copies TUI command, and renders uninstall PATH',
    (tester) async {
      await tester.pumpWidget(buildCard());
      await tester.pumpAndSettle();

      // Localized strings across locales (checking EN + JA + FR via t.cli_api)
      expect(find.text(t.cli_api.section_title), findsOneWidget);
      expect(find.text(t.cli_api.install_button), findsOneWidget);
      expect(find.text(t.cli_api.uninstall_button), findsOneWidget);

      // Expand Network & Security tile
      await tester.tap(find.text(t.cli_api.network_title));
      await tester.pumpAndSettle();

      // Token field starts obscured
      final tokenFieldFinder = find.byKey(const Key('cli_api_token_field'));
      expect(tokenFieldFinder, findsOneWidget);
      expect(tester.widget<TextField>(tokenFieldFinder).obscureText, isTrue);

      // Toggle token visibility
      await tester.tap(find.byKey(const Key('cli_api_toggle_token_visibility')));
      await tester.pump();
      expect(tester.widget<TextField>(tokenFieldFinder).obscureText, isFalse);

      // Generate random secure token
      await tester.tap(find.byKey(const Key('cli_api_generate_token')));
      await tester.pump();
      final generated = tester.widget<TextField>(tokenFieldFinder).controller?.text ?? '';
      expect(generated.length, greaterThanOrEqualTo(43));

      // Copy TUI command on loopback: must include dev port 59124 and MUST NOT leak token
      await tester.ensureVisible(find.byKey(const Key('cli_api_copy_tui_command')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cli_api_copy_tui_command')));
      await tester.pump();
      expect(copiedClipboardText, isNotNull);
      expect(copiedClipboardText, equals('pkscope-tui --port 59124'));
      expect(copiedClipboardText, isNot(contains(generated)));
      expect(copiedClipboardText, isNot(contains('--token')));

      // Enable LAN switch -> displays HTTP security warning and copies PKSCOPE_TOKEN env-var command
      await tester.tap(find.byKey(const Key('cli_api_allow_lan_switch')));
      await tester.pumpAndSettle();
      expect(find.text(t.cli_api.lan_http_warning), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('cli_api_copy_tui_command')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cli_api_copy_tui_command')));
      await tester.pump();
      expect(copiedClipboardText, isNotNull);
      expect(copiedClipboardText, contains('PKSCOPE_TOKEN'));
      expect(copiedClipboardText, contains(generated));
      expect(copiedClipboardText, contains('pkscope-tui'));
      expect(copiedClipboardText, contains('--host'));
      expect(copiedClipboardText, contains('--port'));
      expect(copiedClipboardText, isNot(contains('--token')));

      // Verify all 13 locales provide cli_api translations including lan_http_warning
      for (final loc in AppLocale.values) {
        final tr = loc.buildSync();
        expect(tr.cli_api.section_title.trim(), isNotEmpty);
        expect(tr.cli_api.copy_tui_command.trim(), isNotEmpty);
        expect(tr.cli_api.lan_http_warning.trim(), isNotEmpty);
      }
    },
  );

  testWidgets(
    'CliApiSettingsCard syncs controllers when LocalApiLifecycle updates asynchronously while form is clean',
    (tester) async {
      await tester.pumpWidget(buildCard());
      await tester.pumpAndSettle();

      await tester.tap(find.text(t.cli_api.network_title));
      await tester.pumpAndSettle();

      // Simulate async config load completing after initial build
      LocalApiLifecycle.instance.setConfigForTesting(
        host: '192.168.1.42',
        port: 59990,
        allowLan: false,
        customToken: 'async_loaded_secret_99',
      );
      await tester.pumpAndSettle();

      final hostField = tester.widget<TextField>(find.byKey(const Key('cli_api_host_field')));
      final portField = tester.widget<TextField>(find.byKey(const Key('cli_api_port_field')));
      final tokenField = tester.widget<TextField>(find.byKey(const Key('cli_api_token_field')));
      expect(hostField.controller?.text, '192.168.1.42');
      expect(portField.controller?.text, '59990');
      expect(tokenField.controller?.text, 'async_loaded_secret_99');
      expect(find.text(t.cli_api.lan_http_warning), findsOneWidget);
    },
  );

  testWidgets(
    'CliApiSettingsCard displays LocalApiLifecycle lastError when server failed to start',
    (tester) async {
      LocalApiLifecycle.instance.setLastErrorForTesting(
        'SocketException: Address already in use (port 59123)',
      );
      addTearDown(() => LocalApiLifecycle.instance.setLastErrorForTesting(null));

      await tester.pumpWidget(buildCard());
      await tester.pumpAndSettle();

      expect(
        find.text('SocketException: Address already in use (port 59123)'),
        findsOneWidget,
      );

      LocalApiLifecycle.instance.setLastErrorForTesting(null);
      await tester.pump();
      expect(
        find.text('SocketException: Address already in use (port 59123)'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'CliApiSettingsCard copies bare pkscope-tui command on prod default port 59123',
    (tester) async {
      AppEnvironment.debugOverrideIsDebugMode = false;
      AppEnvironment.debugUseFlavorOverride = true;
      AppEnvironment.debugOverrideAppFlavor = 'prod';
      LocalApiLifecycle.instance.resetForTesting();

      await tester.pumpWidget(buildCard());
      await tester.pumpAndSettle();

      await tester.tap(find.text(t.cli_api.network_title));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('cli_api_copy_tui_command')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cli_api_copy_tui_command')));
      await tester.pump();

      expect(copiedClipboardText, equals('pkscope-tui'));
    },
  );
}
