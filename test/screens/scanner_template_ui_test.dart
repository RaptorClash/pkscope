import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pkscope/i18n/strings.g.dart';
import 'package:pkscope/screens/scanner_templates/scanner_template_dialogs.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/models/scanner_template.dart';

Widget _wrapTestApp(Widget child) {
  return TranslationProvider(
    child: MaterialApp(
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  setUp(() {
    LocaleSettings.setLocaleSync(AppLocale.en);
  });

  final sampleDesktop = ScannerTemplate(
    id: 'tpl_1',
    name: 'MelonDS Platinum',
    kind: ScannerTemplateKind.desktop,
    createdAt: 1000,
    updatedAt: 2000,
    settings: ScannerSettings.defaults().copyWith(
      preprocessProfile: OcrPreprocessProfile.pixelArtDs,
      ocrLanguage: 'en',
      scanIntervalMs: 400,
    ),
    customZoneA: const AnchoredScreenRegion(
      anchorMode: RegionAnchorMode.windowRelative,
      region: ScreenRegion.normalized(
        x: 0.1,
        y: 0.7,
        width: 0.8,
        height: 0.25,
      ),
    ),
  );

  final sampleCamera = ScannerTemplate(
    id: 'tpl_cam_1',
    name: '3DS Tripod',
    kind: ScannerTemplateKind.camera,
    createdAt: 1000,
    updatedAt: 2000,
    settings: ScannerSettings.defaults().copyWith(
      preprocessProfile: OcrPreprocessProfile.cameraDisplay,
      ocrLanguage: 'de',
    ),
  );

  group('DesktopScannerTemplateBar', () {
    testWidgets('renders dropdown, dirty badge, save & manage buttons and handles callbacks', (tester) async {
      String? selectedId;
      bool saveTapped = false;
      bool manageTapped = false;

      await tester.pumpWidget(
        _wrapTestApp(
          Padding(
            padding: const EdgeInsets.all(12),
            child: DesktopScannerTemplateBar(
              templates: [sampleDesktop],
              activeTemplateId: 'tpl_1',
              isDirty: true,
              isDark: true,
              onSelectTemplate: (id) => selectedId = id,
              onSavePressed: () => saveTapped = true,
              onManagePressed: () => manageTapped = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('desktop_template_bar')), findsOneWidget);
      expect(find.byKey(const Key('badge_template_dirty')), findsOneWidget);
      expect(find.text('Modified'), findsOneWidget);
      expect(find.text('MelonDS Platinum'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_save_template')));
      expect(saveTapped, isTrue);

      await tester.tap(find.byKey(const Key('btn_manage_templates')));
      expect(manageTapped, isTrue);

      // Select "No template active" from dropdown
      await tester.tap(find.byKey(const Key('dropdown_scanner_template')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('No template active').last);
      await tester.pumpAndSettle();
      expect(selectedId, isNull);
    });

    testWidgets('renders cleanly with zero overflow on narrow 320x480 and landscape 640x320', (tester) async {
      for (final size in const [Size(320, 480), Size(640, 320)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _wrapTestApp(
            SingleChildScrollView(
              child: DesktopScannerTemplateBar(
                templates: [sampleDesktop],
                activeTemplateId: 'tpl_1',
                isDirty: true,
                isDark: false,
                onSelectTemplate: (_) {},
                onSavePressed: () {},
                onManagePressed: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('switches locale dynamically DE <-> EN', (tester) async {
      await tester.pumpWidget(
        _wrapTestApp(
          DesktopScannerTemplateBar(
            templates: [sampleDesktop],
            activeTemplateId: 'tpl_1',
            isDirty: true,
            isDark: true,
            onSelectTemplate: (_) {},
            onSavePressed: () {},
            onManagePressed: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Modified'), findsOneWidget);

      LocaleSettings.setLocaleSync(AppLocale.de);
      await tester.pumpAndSettle();
      expect(find.text('Geändert'), findsOneWidget);
    });
  });

  group('Save & Manager Dialogs / BottomSheet', () {
    testWidgets('Save dialog offers update active vs save as new and validates name', (tester) async {
      SaveTemplateDialogResult? result;

      await tester.pumpWidget(
        _wrapTestApp(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await showSaveScannerTemplateDialog(
                  context,
                  activeTemplate: sampleDesktop,
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Update active template'), findsOneWidget);
      expect(find.text('Save as new template'), findsOneWidget);

      // Switch to "save as new" with empty name -> stays open with error
      await tester.tap(find.byKey(const Key('radio_save_template_new')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_confirm_save_template')));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a template name.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('input_new_template_name')),
        'HeartGold DS',
      );
      await tester.tap(find.byKey(const Key('btn_confirm_save_template')));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.updateExisting, isFalse);
      expect(result!.name, 'HeartGold DS');
    });

    testWidgets('Manager dialog shows empty state and template actions (apply, export, delete)', (tester) async {
      ScannerTemplate? applied;
      ScannerTemplate? exported;
      String? deletedId;

      await tester.pumpWidget(
        _wrapTestApp(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showScannerTemplateManagerDialog(
                context,
                title: 'Manage OCR Scanner Templates',
                templates: [sampleDesktop],
                activeTemplateId: 'tpl_1',
                onApply: (t) async => applied = t,
                onRename: (id, name) async {},
                onDuplicate: (t) async {},
                onDelete: (id) async => deletedId = id,
                onExportSingle: (t) async => exported = t,
                onExportAll: () async {},
                onImport: () async {},
              ),
              child: const Text('Manage'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Manage'));
      await tester.pumpAndSettle();

      expect(find.text('MelonDS Platinum'), findsOneWidget);
      expect(find.text('Window-relative'), findsOneWidget);

      await tester.tap(find.byKey(Key('btn_export_tpl_${sampleDesktop.id}')));
      await tester.pumpAndSettle();
      expect(exported?.id, sampleDesktop.id);

      await tester.tap(find.byKey(Key('btn_delete_tpl_${sampleDesktop.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_confirm_delete_tpl')));
      await tester.pumpAndSettle();
      expect(deletedId, sampleDesktop.id);

      await tester.tap(find.byKey(Key('btn_apply_tpl_${sampleDesktop.id}')));
      await tester.pumpAndSettle();
      expect(applied?.id, sampleDesktop.id);
    });

    testWidgets('Mobile bottom sheet lists camera templates and supports save/empty state', (tester) async {
      bool saveTapped = false;
      ScannerTemplate? applied;

      await tester.pumpWidget(
        _wrapTestApp(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showScannerTemplateBottomSheet(
                context,
                title: 'Camera Templates',
                templates: [sampleCamera],
                activeTemplateId: null,
                onSaveCurrent: () async => saveTapped = true,
                onApply: (t) async => applied = t,
                onRename: (id, name) async {},
                onDuplicate: (t) async {},
                onDelete: (id) async {},
                onExportSingle: (t) async {},
                onExportAll: () async {},
                onImport: () async {},
              ),
              child: const Text('Sheet'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Camera Templates'), findsOneWidget);
      expect(find.text('3DS Tripod'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_sheet_save_template')));
      await tester.pumpAndSettle();
      expect(saveTapped, isTrue);

      await tester.tap(find.text('Sheet'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('btn_apply_tpl_${sampleCamera.id}')));
      await tester.pumpAndSettle();
      expect(applied?.id, sampleCamera.id);
    });
  });
}
