import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pokevault/i18n/strings.g.dart';
import 'package:pokevault/models/dex_import_export_models.dart';
import 'package:pokevault/models/user_dex.dart';
import 'package:pokevault/screens/home/widgets/import_dex_preview_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final dex1 = UserDex(
    id: 'src_1',
    title: 'Kanto Living Dex',
    region: 'kanto',
    includeGenders: false,
    includeRegional: false,
    includeMega: false,
    includeGMax: false,
    includeOther: false,
    isShinyDex: false,
    caughtIds: ['1_normal', '4_normal', '7_normal'],
    customBoxes: [
      CustomBoxState(title: 'Box 1', pokemonIds: ['1_normal']),
    ],
  );

  final dex2 = UserDex(
    id: 'src_2',
    title: 'Johto Shiny Hunt',
    region: 'johto',
    includeGenders: false,
    includeRegional: false,
    includeMega: false,
    includeGMax: false,
    includeOther: false,
    isShinyDex: true,
    caughtIds: ['152_normal'],
    shinyIds: ['152_normal'],
  );

  final folder = DexFolder(id: 'folder_src', title: 'Gen 2 Projekt');

  final sampleBundle = ParsedDexImportBundle(
    dexes: [dex1, dex2],
    folders: [folder],
    structure: {
      'root': ['src_1', 'folder_src'],
      'folder_src': ['src_2'],
    },
    exportType: 'dex_bundle',
    hasShinyHunts: false,
    sourceFileName: 'freunde_dexes.json',
  );

  setUp(() {
    LocaleSettings.setLocaleSync(AppLocale.de);
  });

  Widget buildLauncher({
    required ParsedDexImportBundle bundle,
    Set<String> existingTitles = const {'kanto living dex'},
    String targetFolderLabel = 'Hauptverzeichnis',
    ValueChanged<ImportDexPreviewSelection?>? onResult,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () async {
                final res = await ImportDexPreviewDialog.show(
                  context,
                  bundle: bundle,
                  existingTitlesLowerInTarget: existingTitles,
                  targetFolderLabel: targetFolderLabel,
                );
                onResult?.call(res);
              },
              child: const Text('Open Import Dialog'),
            ),
          ),
        ),
      ),
    );
  }

  group('ImportDexPreviewDialog Widget & Adversarial Tests', () {
    testWidgets('renders all Dexes pre-selected with metadata and collision badge', (tester) async {
      await tester.pumpWidget(buildLauncher(bundle: sampleBundle));
      await tester.tap(find.text('Open Import Dialog'));
      await tester.pumpAndSettle();

      expect(find.textContaining('freunde_dexes.json'), findsOneWidget);
      expect(find.text('Kanto Living Dex'), findsOneWidget);
      expect(find.text('Johto Shiny Hunt'), findsOneWidget);
      expect(find.text('Gen 2 Projekt'), findsOneWidget);
      expect(find.textContaining(t.import_dexes_collision_suffix), findsOneWidget);
      expect(find.textContaining('2'), findsWidgets);
    });

    testWidgets('select all / none toggles confirm button enabled state', (tester) async {
      ImportDexPreviewSelection? captured;
      await tester.pumpWidget(buildLauncher(
        bundle: sampleBundle,
        onResult: (r) => captured = r,
      ));
      await tester.tap(find.text('Open Import Dialog'));
      await tester.pumpAndSettle();

      await tester.tap(find.text(t.import_dexes_select_none));
      await tester.pumpAndSettle();

      final confirmFinder = find.byKey(const Key('import_confirm_button'));
      final ElevatedButton btnDisabled = tester.widget(confirmFinder);
      expect(btnDisabled.onPressed, isNull);

      await tester.tap(find.text(t.import_dexes_select_all));
      await tester.pumpAndSettle();

      final ElevatedButton btnEnabled = tester.widget(confirmFinder);
      expect(btnEnabled.onPressed, isNotNull);

      await tester.tap(confirmFinder);
      await tester.pumpAndSettle();

      expect(captured, isNotNull);
      expect(captured!.selectedDexIds, equals({'src_1', 'src_2'}));
      expect(captured!.wrapInNewFolder, isFalse);
    });

    testWidgets('toggling bundle-in-folder reveals editable folder name and returns it', (tester) async {
      ImportDexPreviewSelection? captured;
      await tester.pumpWidget(buildLauncher(
        bundle: sampleBundle,
        onResult: (r) => captured = r,
      ));
      await tester.tap(find.text('Open Import Dialog'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('import_bundle_folder_switch')));
      await tester.pumpAndSettle();

      final folderField = find.byKey(const Key('import_bundle_folder_field'));
      expect(folderField, findsOneWidget);
      await tester.enterText(folderField, 'Mein Prüf-Ordner');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('import_confirm_button')));
      await tester.pumpAndSettle();

      expect(captured, isNotNull);
      expect(captured!.wrapInNewFolder, isTrue);
      expect(captured!.wrapperFolderTitle, equals('Mein Prüf-Ordner'));
    });

    testWidgets('Adversarial Viewport: 320x480 renders without RenderFlex overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildLauncher(bundle: sampleBundle));
      await tester.tap(find.text('Open Import Dialog'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('does not show collision badge for Dex inside an exported subfolder', (tester) async {
      await tester.pumpWidget(
        buildLauncher(
          bundle: sampleBundle,
          existingTitles: const {'johto shiny hunt'},
        ),
      );
      await tester.tap(find.text('Open Import Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('Johto Shiny Hunt'), findsOneWidget);
      expect(find.textContaining(t.import_dexes_collision_suffix), findsNothing);
    });

    testWidgets('switches between DE and EN cleanly at runtime', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.en);
      await tester.pumpWidget(buildLauncher(bundle: sampleBundle));
      await tester.tap(find.text('Open Import Dialog'));
      await tester.pumpAndSettle();

      expect(find.text(t.import_dexes_title), findsOneWidget);
      expect(find.text(t.import_dexes_select_all), findsOneWidget);
    });
  });
}
