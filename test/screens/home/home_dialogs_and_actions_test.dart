import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/screens/home/widgets/home_dialogs.dart';
import 'package:pkscope/screens/home/edit_dex_dialog.dart';
import 'package:pkscope/i18n/strings.g.dart';
import '../../e2e/helpers/e2e_test_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockDexProvider mockDexProvider;

  setUp(() {
    LocaleSettings.setLocaleSync(AppLocale.de);
    mockDexProvider = MockDexProvider();
  });

  group('HomeDialogs Tests', () {
    testWidgets('showCreateFolderDialog creates folder on OK with text', (
      WidgetTester tester,
    ) async {
      when(() => mockDexProvider.createFolder(any(), any())).thenReturn(null);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => HomeDialogs.showCreateFolderDialog(
                  context,
                  mockDexProvider,
                  'root',
                ),
                child: const Text('Open Dialog'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('Neuer Ordner'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Mein Ordner');
      await tester.pumpAndSettle();

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      verify(() => mockDexProvider.createFolder('Mein Ordner', 'root')).called(1);
    });

    testWidgets('showRenameFolderDialog renames folder on OK', (
      WidgetTester tester,
    ) async {
      when(() => mockDexProvider.renameFolder(any(), any())).thenReturn(null);
      final folder = DexFolder(id: 'folder_123', title: 'Alter Name');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => HomeDialogs.showRenameFolderDialog(
                  context,
                  mockDexProvider,
                  folder,
                ),
                child: const Text('Rename'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();

      expect(find.text('Ordner umbenennen'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Neuer Name');
      await tester.pumpAndSettle();

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      verify(() => mockDexProvider.renameFolder('folder_123', 'Neuer Name')).called(1);
    });

    testWidgets('confirmDeleteFolder calls non-recursive deleteFolder when unchecked', (
      WidgetTester tester,
    ) async {
      when(() => mockDexProvider.deleteFolder(any(), any())).thenAnswer((_) async {});
      final folder = DexFolder(id: 'folder_123', title: 'Ordner');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => HomeDialogs.confirmDeleteFolder(
                  context,
                  mockDexProvider,
                  folder,
                ),
                child: const Text('Delete'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Inhalt rekursiv löschen'), findsOneWidget);

      await tester.tap(find.text(t.delete));
      await tester.pumpAndSettle();

      verify(() => mockDexProvider.deleteFolder('folder_123', false)).called(1);
    });

    testWidgets('confirmDeleteFolder calls recursive delete when checkbox is checked', (
      WidgetTester tester,
    ) async {
      when(() => mockDexProvider.structure).thenReturn({
        'root': ['folder_123'],
        'folder_123': ['dex_1', 'folder_sub'],
        'folder_sub': ['dex_2'],
      });
      when(() => mockDexProvider.deleteFolder(any(), any())).thenAnswer((_) async {});
      final folder = DexFolder(id: 'folder_123', title: 'Ordner');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => HomeDialogs.confirmDeleteFolder(
                  context,
                  mockDexProvider,
                  folder,
                ),
                child: const Text('Delete'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      // Check recursive delete checkbox
      await tester.tap(find.text('Inhalt rekursiv löschen'));
      await tester.pumpAndSettle();

      await tester.tap(find.text(t.delete));
      await tester.pumpAndSettle();

      verify(() => mockDexProvider.deleteFolder('folder_123', true)).called(1);
      verifyNever(() => mockDexProvider.deleteDex(any()));
    });

    testWidgets('confirmDeleteFolder catches async exception from deleteFolder cleanly', (
      WidgetTester tester,
    ) async {
      when(() => mockDexProvider.deleteFolder('folder_err', false))
          .thenAnswer((_) async => throw Exception('boom'));
      final folder = DexFolder(id: 'folder_err', title: 'Fehler');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => HomeDialogs.confirmDeleteFolder(
                  context,
                  mockDexProvider,
                  folder,
                ),
                child: const Text('Delete Err'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Delete Err'));
      await tester.pumpAndSettle();

      await tester.tap(find.text(t.delete));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      verify(() => mockDexProvider.deleteFolder('folder_err', false)).called(1);
    });

    testWidgets('confirmDeleteDex calls deleteDex on provider', (
      WidgetTester tester,
    ) async {
      when(() => mockDexProvider.deleteDex(any())).thenAnswer((_) async {});
      final dex = createTestUserDex(id: 'dex_del_1', title: 'Lösch Dex');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => HomeDialogs.confirmDeleteDex(
                  context,
                  mockDexProvider,
                  dex,
                ),
                child: const Text('Delete Dex'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Delete Dex'));
      await tester.pumpAndSettle();

      await tester.tap(find.text(t.delete));
      await tester.pumpAndSettle();

      verify(() => mockDexProvider.deleteDex('dex_del_1')).called(1);
    });

    testWidgets('confirmDeleteDex awaits deleteDex and catches async exception cleanly', (
      WidgetTester tester,
    ) async {
      when(() => mockDexProvider.deleteDex('dex_err'))
          .thenAnswer((_) async => throw Exception('db fail'));
      final dex = createTestUserDex(id: 'dex_err', title: 'Fehler Dex');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => HomeDialogs.confirmDeleteDex(
                  context,
                  mockDexProvider,
                  dex,
                ),
                child: const Text('Delete Dex Err'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Delete Dex Err'));
      await tester.pumpAndSettle();

      await tester.tap(find.text(t.delete));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text(t.dex_delete_title), findsNothing);
      verify(() => mockDexProvider.deleteDex('dex_err')).called(1);
    });

    testWidgets('showCreateFolderDialog preserves input across rebuild and closes cleanly', (
      WidgetTester tester,
    ) async {
      when(() => mockDexProvider.createFolder(any(), any())).thenReturn(null);
      final rebuildNotifier = ValueNotifier<int>(0);
      addTearDown(rebuildNotifier.dispose);

      await tester.pumpWidget(
        ValueListenableBuilder<int>(
          valueListenable: rebuildNotifier,
          builder: (_, _, _) => MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => HomeDialogs.showCreateFolderDialog(
                    context,
                    mockDexProvider,
                    'root',
                  ),
                  child: const Text('Open Create'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Create'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Ordner Persist');
      await tester.pump();

      rebuildNotifier.value++;
      await tester.pump();
      await tester.pump();

      expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, 'Ordner Persist');

      await tester.tap(find.text('OK'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      verify(() => mockDexProvider.createFolder('Ordner Persist', 'root')).called(1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('showRenameFolderDialog preserves input across rebuild and closes cleanly', (
      WidgetTester tester,
    ) async {
      when(() => mockDexProvider.renameFolder(any(), any())).thenReturn(null);
      final folder = DexFolder(id: 'folder_42', title: 'Alt');
      final rebuildNotifier = ValueNotifier<int>(0);
      addTearDown(rebuildNotifier.dispose);

      await tester.pumpWidget(
        ValueListenableBuilder<int>(
          valueListenable: rebuildNotifier,
          builder: (_, _, _) => MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => HomeDialogs.showRenameFolderDialog(
                    context,
                    mockDexProvider,
                    folder,
                  ),
                  child: const Text('Open Rename'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Rename'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Neu Persist');
      await tester.pump();

      rebuildNotifier.value++;
      await tester.pump();
      await tester.pump();

      expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, 'Neu Persist');

      await tester.tap(find.text('OK'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      verify(() => mockDexProvider.renameFolder('folder_42', 'Neu Persist')).called(1);
      expect(tester.takeException(), isNull);
    });
  });

  group('EditDexDialog Tests', () {
    testWidgets('Renders EditDexDialog and calls updateDex on save', (
      WidgetTester tester,
    ) async {
      when(() => mockDexProvider.updateDex(
            any(),
            any(),
            any(),
            any(),
            any(),
            any(),
            any(),
            any(),
            includeTrades: any(named: 'includeTrades'),
            includeGifts: any(named: 'includeGifts'),
            includeGlitch: any(named: 'includeGlitch'),
            includeUnderleveled: any(named: 'includeUnderleveled'),
            includeEvents: any(named: 'includeEvents'),
            eventRegions: any(named: 'eventRegions'),
            eventCategories: any(named: 'eventCategories'),
            eventTypes: any(named: 'eventTypes'),
            eventViewMode: any(named: 'eventViewMode'),
            specialGames: any(named: 'specialGames'),
          )).thenAnswer((_) async {});

      final dex = createTestUserDex(
        id: 'dex_edit_1',
        title: 'Mein Kanto Dex',
        region: 'kanto',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EditDexDialog(provider: mockDexProvider, dex: dex),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text(t.edit), findsOneWidget);
      expect(find.text('Mein Kanto Dex'), findsOneWidget);

      // Change title
      final titleField = find.byType(TextField);
      await tester.enterText(titleField, 'Neuer Titel');
      await tester.pumpAndSettle();

      // Tap save
      final saveBtn = find.text(t.save);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      verify(() => mockDexProvider.updateDex(
            'dex_edit_1',
            'Neuer Titel',
            any(),
            any(),
            any(),
            any(),
            any(),
            any(),
            includeTrades: any(named: 'includeTrades'),
            includeGifts: any(named: 'includeGifts'),
            includeGlitch: any(named: 'includeGlitch'),
            includeUnderleveled: any(named: 'includeUnderleveled'),
            includeEvents: any(named: 'includeEvents'),
            eventRegions: any(named: 'eventRegions'),
            eventCategories: any(named: 'eventCategories'),
            eventTypes: any(named: 'eventTypes'),
            eventViewMode: any(named: 'eventViewMode'),
            specialGames: any(named: 'specialGames'),
          )).called(1);
    });
  });
}
