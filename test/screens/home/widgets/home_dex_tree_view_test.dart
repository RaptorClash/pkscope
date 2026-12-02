import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:pokevault/i18n/strings.g.dart';
import 'package:pokevault/models/pokemon.dart';
import 'package:pokevault/models/user_dex.dart';
import 'package:pokevault/providers/dex_provider.dart';
import 'package:pokevault/providers/tutorial_provider.dart';
import 'package:pokevault/screens/home/widgets/home_dex_tree_view.dart';
import 'package:pokevault/screens/home/widgets/home_ui_components.dart';

class MockDexProvider extends Mock implements DexProvider {}

class _MockTutorialProvider extends Mock implements TutorialProvider {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockDexProvider mockDexProvider;

  final kantoDex = UserDex(
    id: 'dex_kanto',
    title: 'Kanto Dex',
    region: 'kanto',
    includeGenders: false,
    includeRegional: false,
    includeMega: false,
    includeGMax: false,
    includeOther: false,
    isShinyDex: false,
    caughtIds: ['1', '4'],
  );

  final folder1 = DexFolder(id: 'folder_1', title: 'Mein Ordner');

  setUp(() {
    mockDexProvider = MockDexProvider();

    when(() => mockDexProvider.isInitialized).thenReturn(true);
    when(() => mockDexProvider.isMigrating).thenReturn(false);
    when(() => mockDexProvider.userDexes).thenReturn([kantoDex]);
    when(() => mockDexProvider.folders).thenReturn([folder1]);
    when(() => mockDexProvider.structure).thenReturn({
      'root': ['dex_kanto', 'folder_1'],
    });
    when(() => mockDexProvider.allAvailableDexes).thenReturn({
      'kanto': [1, 4, 7],
    });
    when(() => mockDexProvider.allPokemon).thenReturn(<Pokemon>[]);
  });

  Widget buildTestWidget({
    String currentFolderId = 'root',
    String searchQuery = '',
    String currentSort = 'manual',
    Set<String> selectedItemIds = const {},
    ValueChanged<UserDex>? onOpenDex,
    ValueChanged<DexFolder>? onOpenFolder,
    ValueChanged<String>? onToggleSelect,
  }) {
    return ChangeNotifierProvider<DexProvider>.value(
      value: mockDexProvider,
      child: MaterialApp(
        home: Scaffold(
          body: HomeDexTreeView(
            currentFolderId: currentFolderId,
            searchQuery: searchQuery,
            currentSort: currentSort,
            selectedItemIds: selectedItemIds,
            onOpenDex: onOpenDex ?? (_) {},
            onOpenFolder: onOpenFolder ?? (_) {},
            onToggleSelect: onToggleSelect ?? (_) {},
            onCreateDexPressed: () {},
          ),
        ),
      ),
    );
  }

  group('HomeDexTreeView TDD Tests', () {
    testWidgets('Renders empty state when no dexes exist', (tester) async {
      when(() => mockDexProvider.userDexes).thenReturn([]);
      when(() => mockDexProvider.folders).thenReturn([]);
      when(() => mockDexProvider.structure).thenReturn({'root': []});

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.textContaining('Noch kein Dex vorhanden'), findsOneWidget);
    });

    testWidgets('Renders DexCard and FolderCard items at root level', (tester) async {
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      expect(find.text('Kanto Dex'), findsOneWidget);
      expect(find.text('Mein Ordner'), findsOneWidget);
    });

    testWidgets('Tapping DexCard calls onOpenDex callback', (tester) async {
      UserDex? openedDex;
      await tester.pumpWidget(buildTestWidget(
        onOpenDex: (dex) => openedDex = dex,
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Kanto Dex'));
      expect(openedDex, isNotNull);
      expect(openedDex!.title, equals('Kanto Dex'));
    });

    testWidgets('Long-pressing DexCard calls onToggleSelect callback', (tester) async {
      String? selectedId;
      await tester.pumpWidget(buildTestWidget(
        onToggleSelect: (id) => selectedId = id,
      ));
      await tester.pumpAndSettle();

      await tester.longPress(find.text('Kanto Dex'));
      expect(selectedId, isNotNull);
    });

    testWidgets('Adversarial Viewport: Renders on 320px narrow screen without overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('DexCard and FolderCard popup menus display export options', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.de);
      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Open DexCard popup menu
      final moreButtons = find.byIcon(Icons.more_vert);
      expect(moreButtons, findsNWidgets(2));

      // First more_vert belongs to DexCard ('dex_kanto'), second to FolderCard ('folder_1')
      await tester.tap(moreButtons.first);
      await tester.pumpAndSettle();
      expect(find.text(t.menu_export_dex), findsOneWidget);

      // Dismiss menu
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.tap(moreButtons.last);
      await tester.pumpAndSettle();
      expect(find.text(t.menu_export_folder), findsOneWidget);
    });

    testWidgets('HomeBottomSheetMenu displays import Dexes option and invokes callback', (tester) async {
      LocaleSettings.setLocaleSync(AppLocale.de);
      final mockTut = _MockTutorialProvider();
      when(() => mockTut.hasSeenFeature(any())).thenReturn(true);

      bool importCalled = false;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DexProvider>.value(value: mockDexProvider),
            ChangeNotifierProvider<TutorialProvider>.value(value: mockTut),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: HomeBottomSheetMenu(
                provider: mockDexProvider,
                currentFolderId: 'root',
                onFolderCreate: () {},
                onImportDexes: () => importCalled = true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(t.home_import_dexes_title), findsOneWidget);
      await tester.tap(find.byKey(const Key('home_sheet_import_dexes')));
      await tester.pumpAndSettle();
      expect(importCalled, isTrue);
    });
  });
}
