import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pokevault/i18n/strings.g.dart';
import 'package:pokevault/models/tutorial_step.dart';
import 'package:pokevault/providers/tutorial_provider.dart';
import 'package:pokevault/widgets/tutorial/chapter_demo_dialog.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('v1.7 Tutorial Chapters (Languages & Automation)', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      LocaleSettings.setLocale(AppLocale.de);
    });

    test('TutorialChapters.all includes module_languages and module_automation with v1.7 metadata', () {
      final chapters = TutorialChapters.all;

      final langChapter = chapters.firstWhere((c) => c.id == 'module_languages');
      expect(langChapter.version, 3);
      expect(langChapter.isNewInV17, isTrue);
      expect(langChapter.mobileOnly, isNull);
      expect(langChapter.stepCount, 4);
      expect(langChapter.demoSteps.length, 4);
      expect(langChapter.requiredFeatureKeys, contains('language_settings_tour'));

      final autoChapter = chapters.firstWhere((c) => c.id == 'module_automation');
      expect(autoChapter.version, 3);
      expect(autoChapter.isNewInV17, isTrue);
      expect(autoChapter.mobileOnly, isFalse);
      expect(autoChapter.stepCount, 4);
      expect(autoChapter.demoSteps.length, 4);
      expect(autoChapter.requiredFeatureKeys, contains('local_api_automation_tour'));

      // Platform visibility checks
      expect(
        TutorialChapters.visibleForPlatform(isMobile: true)
            .any((c) => c.id == 'module_languages'),
        isTrue,
      );
      expect(
        TutorialChapters.visibleForPlatform(isMobile: true)
            .any((c) => c.id == 'module_automation'),
        isFalse,
      );
      expect(
        TutorialChapters.visibleForPlatform(isMobile: false)
            .any((c) => c.id == 'module_automation'),
        isTrue,
      );
    });

    test('All translation keys for module_languages and module_automation resolve in DE and EN', () {
      final targetIds = ['module_languages', 'module_automation'];
      final targetChapters =
          TutorialChapters.all.where((c) => targetIds.contains(c.id)).toList();
      expect(targetChapters.length, 2);

      for (final locale in [AppLocale.de, AppLocale.en]) {
        LocaleSettings.setLocale(locale);
        for (final ch in targetChapters) {
          final title = t[ch.titleKey];
          final desc = t[ch.descKey];
          expect(title, isNotNull, reason: 'Missing ${ch.titleKey} in ${locale.languageCode}');
          expect(title, isNot(equals(ch.titleKey)));
          expect(desc, isNotNull, reason: 'Missing ${ch.descKey} in ${locale.languageCode}');
          expect(desc, isNot(equals(ch.descKey)));

          for (final step in ch.demoSteps) {
            final sTitle = t[step.titleKey];
            final sText = t[step.textKey];
            expect(sTitle, isNotNull, reason: 'Missing ${step.titleKey} in ${locale.languageCode}');
            expect(sTitle, isNot(equals(step.titleKey)));
            expect(sText, isNotNull, reason: 'Missing ${step.textKey} in ${locale.languageCode}');
            expect(sText, isNot(equals(step.textKey)));
          }
        }
      }
    });

    test('TutorialProvider.resetChapter clears feature keys for both chapters', () async {
      final prefs = await SharedPreferences.getInstance();
      final provider = TutorialProvider(prefs);

      await provider.markChapterSeen('module_languages');
      await provider.markChapterSeen('module_automation');
      expect(provider.isChapterCompleted('module_languages'), isTrue);
      expect(provider.isChapterCompleted('module_automation'), isTrue);

      await provider.resetChapter('module_languages');
      await provider.resetChapter('module_automation');
      expect(provider.isChapterCompleted('module_languages'), isFalse);
      expect(provider.isChapterCompleted('module_automation'), isFalse);
    });

    for (final chapterId in ['module_languages', 'module_automation']) {
      testWidgets(
        'ChapterDemoDialog renders $chapterId across all 4 steps on 320x480 without overflow and switches DE <-> EN',
        (tester) async {
          tester.view.physicalSize = const Size(320, 480);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() => tester.view.resetPhysicalSize());

          final prefs = await SharedPreferences.getInstance();
          final tutProvider = TutorialProvider(prefs);
          final chapter = TutorialChapters.all.firstWhere((c) => c.id == chapterId);

          bool triedInScreen = false;
          LocaleSettings.setLocaleSync(AppLocale.de);

          await tester.pumpWidget(
            TranslationProvider(
              child: Builder(
                builder: (context) => ChangeNotifierProvider<TutorialProvider>.value(
                  value: tutProvider,
                  child: MaterialApp(
                    locale: TranslationProvider.of(context).flutterLocale,
                    home: Scaffold(
                      body: ChapterDemoDialog(
                        chapter: chapter,
                        onTryInScreen: () => triedInScreen = true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Step through all 4 steps
          for (var i = 0; i < 3; i++) {
            final nextBtn = find.text(t.tutorial_next);
            await tester.ensureVisible(nextBtn);
            await tester.tap(nextBtn);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }

          // Switch locale DE -> EN live
          LocaleSettings.setLocaleSync(AppLocale.en);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          final tryBtn = find.text(t.tutorial_try_now);
          expect(tryBtn, findsOneWidget);
          await tester.ensureVisible(tryBtn);
          await tester.tap(tryBtn);
          await tester.pumpAndSettle();
          expect(triedInScreen, isTrue);
        },
      );
    }
  });
}
