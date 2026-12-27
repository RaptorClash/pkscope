import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/screens/settings/widgets/misc_settings_cards.dart';

Widget _wrapCreditsCard() {
  return TranslationProvider(
    child: const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: CreditsCard(),
        ),
      ),
    ),
  );
}

void main() {
  tearDown(() async {
    await LocaleSettings.setLocale(AppLocale.de);
  });

  testWidgets('CreditsCard displays license attributions and opens LicensePage', (
    tester,
  ) async {
    await LocaleSettings.setLocale(AppLocale.de);
    await tester.pumpWidget(_wrapCreditsCard());
    await tester.pumpAndSettle();

    expect(find.textContaining('CC BY-NC-SA 3.0'), findsOneWidget);
    expect(find.textContaining('CC BY-NC-SA 2.5'), findsOneWidget);
    expect(find.textContaining('GPL-3.0'), findsAtLeastNWidgets(2));
    expect(find.text('PKHeX.Core'), findsOneWidget);
    expect(find.text('Open-Source-Lizenzen'), findsOneWidget);

    await tester.ensureVisible(find.text('Open-Source-Lizenzen'));
    await tester.tap(find.text('Open-Source-Lizenzen'));
    await tester.pumpAndSettle();

    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text('PKScope'), findsWidgets);
  });

  testWidgets('CreditsCard renders without overflow on narrow 320x480 viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await LocaleSettings.setLocale(AppLocale.de);
    await tester.pumpWidget(_wrapCreditsCard());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('CreditsCard updates labels dynamically on DE <-> EN locale switch', (
    tester,
  ) async {
    await LocaleSettings.setLocale(AppLocale.de);
    await tester.pumpWidget(_wrapCreditsCard());
    await tester.pumpAndSettle();

    expect(find.text('Open-Source-Lizenzen'), findsOneWidget);
    expect(find.text('Open-Source Licenses'), findsNothing);

    await LocaleSettings.setLocale(AppLocale.en);
    await tester.pumpAndSettle();

    expect(find.text('Open-Source Licenses'), findsOneWidget);
    expect(find.text('Open-Source-Lizenzen'), findsNothing);
    expect(find.textContaining('CC BY-NC-SA 3.0'), findsOneWidget);
    expect(find.textContaining('CC BY-NC-SA 2.5'), findsOneWidget);
    expect(find.textContaining('GPL-3.0'), findsAtLeastNWidgets(2));
  });
}
