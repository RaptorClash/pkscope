import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope/services/api/overlay/overlay_i18n.dart';
import 'package:pkscope/services/api/overlay/overlay_models.dart';
import 'package:pkscope/services/api/overlay/overlay_presets.dart';
import 'package:pkscope/services/api/overlay/overlay_profile_store.dart';

void main() {
  late Directory tempDir;
  late OverlayProfileStore store;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pkscope_overlay_store_test_');
    store = OverlayProfileStore(databaseDirectory: tempDir.path);
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('OverlayModels validation & serialization', () {
    test('validates profile IDs strictly and rejects traversal', () {
      expect(OverlayProfile.isValidProfileId('stream-16x9'), isTrue);
      expect(OverlayProfile.isValidProfileId('vertical_9x16'), isTrue);
      expect(OverlayProfile.isValidProfileId('a1'), isTrue);

      expect(OverlayProfile.isValidProfileId(''), isFalse);
      expect(OverlayProfile.isValidProfileId('../evil'), isFalse);
      expect(OverlayProfile.isValidProfileId('a/b'), isFalse);
      expect(OverlayProfile.isValidProfileId(r'a\b'), isFalse);
      expect(OverlayProfile.isValidProfileId('UPPER'), isFalse);
      expect(OverlayProfile.isValidProfileId('has space'), isFalse);
      expect(OverlayProfile.isValidProfileId('a' * 49), isFalse);
    });

    test('roundtrips OverlayProfile with all nested configs', () {
      final profile = OverlayProfile(
        id: 'custom-test',
        name: 'Custom Test',
        canvasWidth: 1920,
        canvasHeight: 1080,
        canvasMode: OverlayCanvasMode.stream16x9,
        theme: const OverlayThemeConfig(
          preset: 'neonCyber',
          accentColor: '#22d3ee',
          textColor: '#ecfeff',
          mutedColor: '#94a3b8',
          cardBgColor: '#090c1a',
          cardOpacity: 0.88,
          blurPx: 12,
          borderColor: 'rgba(34,211,238,0.55)',
          borderRadius: 16,
          fontFamily: 'monospace',
          spriteStyle: OverlaySpriteStyle.artwork,
          enableAnimations: true,
          autoHideOnPause: true,
        ),
        alerts: const OverlayAlertConfig(
          enableCounterBump: true,
          enablePhaseAlert: false,
          enableCaughtAlert: true,
          alertDurationMs: 4000,
        ),
        widgets: const [
          OverlayWidgetConfig(
            id: 'w1',
            type: OverlayWidgetType.counter,
            label: 'Encounters',
            x: 100,
            y: 200,
            width: 300,
            height: 120,
            zIndex: 3,
            visible: true,
            huntBinding: 'hunt-123',
            dexBinding: 'dex-456',
            options: {'showTotalEncounters': true, 'fontSize': 42},
          ),
        ],
        customCss: '.ov-card { border-width: 2px; }',
        updatedAt: DateTime.utc(2026, 12, 30, 12, 0),
      );

      final roundtripped = OverlayProfile.fromJson(profile.toJson());
      expect(roundtripped.id, 'custom-test');
      expect(roundtripped.name, 'Custom Test');
      expect(roundtripped.canvasWidth, 1920);
      expect(roundtripped.canvasHeight, 1080);
      expect(roundtripped.canvasMode, OverlayCanvasMode.stream16x9);
      expect(roundtripped.theme.preset, 'neonCyber');
      expect(roundtripped.theme.accentColor, '#22d3ee');
      expect(roundtripped.theme.cardOpacity, closeTo(0.88, 0.0001));
      expect(roundtripped.theme.blurPx, 12);
      expect(roundtripped.theme.spriteStyle, OverlaySpriteStyle.artwork);
      expect(roundtripped.theme.autoHideOnPause, isTrue);
      expect(roundtripped.alerts.enablePhaseAlert, isFalse);
      expect(roundtripped.alerts.alertDurationMs, 4000);
      expect(roundtripped.widgets, hasLength(1));
      expect(roundtripped.widgets.first.type, OverlayWidgetType.counter);
      expect(roundtripped.widgets.first.huntBinding, 'hunt-123');
      expect(roundtripped.widgets.first.dexBinding, 'dex-456');
      expect(roundtripped.widgets.first.options['fontSize'], 42);
      expect(roundtripped.customCss, '.ov-card { border-width: 2px; }');
    });

    test('sanitizes fontFamily and supports canvasBackdrop, overOddsColor, sound, confetti', () {
      final parsed = OverlayProfile.fromJson({
        'id': 'sanitized-theme',
        'name': 'Sanitized',
        'theme': {
          'fontFamily': "Inter; }\n<script>alert(1)</script> 'sans-serif'",
          'canvasBackdrop': 'linear-gradient(135deg, #0f172a, #1e1b4b)',
          'overOddsColor': '#ef4444',
          'enableSoundAlerts': true,
        },
        'alerts': {
          'enableConfetti': false,
        },
        'widgets': [
          {'id': 'le1', 'type': 'liveEncounter', 'label': 'Live', 'x': 0, 'y': 0, 'width': 200, 'height': 100},
          {'id': 'g1', 'type': 'goal', 'label': 'Goal', 'x': 0, 'y': 110, 'width': 200, 'height': 80},
        ],
      });
      expect(parsed.theme.fontFamily, isNot(contains('<')));
      expect(parsed.theme.fontFamily, isNot(contains('>')));
      expect(parsed.theme.fontFamily, isNot(contains(';')));
      expect(parsed.theme.fontFamily, isNot(contains('\n')));
      expect(parsed.theme.fontFamily, isNot(contains('{')));
      expect(parsed.theme.fontFamily, isNot(contains('}')));
      expect(parsed.theme.canvasBackdrop, 'linear-gradient(135deg, #0f172a, #1e1b4b)');
      expect(parsed.theme.overOddsColor, '#ef4444');
      expect(parsed.theme.enableSoundAlerts, isTrue);
      expect(parsed.alerts.enableConfetti, isFalse);
      expect(parsed.widgets[0].type, OverlayWidgetType.liveEncounter);
      expect(parsed.widgets[1].type, OverlayWidgetType.goal);
    });

    test('roundtrips defaultHuntSlots (max 4), defaultDexId, and language', () {
      final profile = OverlayProfile(
        id: 'multi-lang',
        name: 'Multi Lang',
        canvasWidth: 1920,
        canvasHeight: 1080,
        canvasMode: OverlayCanvasMode.stream16x9,
        defaultHuntSlots: const ['hunt-1', 'hunt-2', 'hunt-3', 'hunt-4', 'hunt-5'],
        defaultDexId: 'dex-living',
        language: 'de',
      );
      final roundtripped = OverlayProfile.fromJson(profile.toJson());
      expect(roundtripped.defaultHuntSlots, equals(['hunt-1', 'hunt-2', 'hunt-3', 'hunt-4']));
      expect(roundtripped.defaultDexId, 'dex-living');
      expect(roundtripped.language, 'de');

      final legacy = OverlayProfile.fromJson({'id': 'legacy', 'name': 'Legacy'});
      expect(legacy.defaultHuntSlots, equals(['auto']));
      expect(legacy.defaultDexId, 'auto');
      expect(legacy.language, 'auto');
    });

    test('clamps out-of-bounds dimensions, opacity, blur, radius, and max widgets', () {
      final manyWidgets = List.generate(
        80,
        (i) => {
          'id': 'w$i',
          'type': 'text',
          'label': 'W$i',
          'x': 0,
          'y': 0,
          'width': 100,
          'height': 50,
        },
      );
      final parsed = OverlayProfile.fromJson({
        'id': 'clamped',
        'name': 'Clamped',
        'canvasWidth': 99999,
        'canvasHeight': 10,
        'theme': {
          'cardOpacity': 5.0,
          'blurPx': -10,
          'borderRadius': 500,
        },
        'widgets': manyWidgets,
      });

      expect(parsed.canvasWidth, 3840);
      expect(parsed.canvasHeight, 100);
      expect(parsed.theme.cardOpacity, 1.0);
      expect(parsed.theme.blurPx, 0);
      expect(parsed.theme.borderRadius, 48);
      expect(parsed.widgets.length, OverlayProfile.maxWidgets);
    });
  });

  group('OverlayProfileStore persistence & token security', () {
    test('seeds all 7 default presets on first load and writes overlay_profiles.json', () async {
      final profiles = await store.loadProfiles();
      expect(
        profiles.map((p) => p.id).toSet(),
        equals({
          'stream-16x9',
          'vertical-9x16',
          'ds-dual-screen',
          'compact-hunt',
          'dex-bar',
          'dual-hunt',
          'ocr-hud',
        }),
      );
      final file = File(p.join(tempDir.path, 'overlay_profiles.json'));
      expect(file.existsSync(), isTrue);

      final decoded = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      expect((decoded['profiles'] as List), hasLength(7));
    });

    test('auto-merges new built-in presets into existing JSON without overwriting user edits or deleted builtins', () async {
      final legacyProfiles = OverlayPresets.defaults()
          .where((p) => p.id != 'dual-hunt' && p.id != 'ocr-hud')
          .map((p) => p.id == 'stream-16x9' ? p.copyWith(name: 'My Custom Stream') : p)
          .toList();
      final file = File(p.join(tempDir.path, 'overlay_profiles.json'));
      await file.writeAsString(jsonEncode({
        'schemaVersion': 1,
        'profiles': legacyProfiles.map((p) => p.toJson()).toList(),
      }));

      final loaded = await store.loadProfiles();
      expect(loaded.map((p) => p.id).toSet(), containsAll(['dual-hunt', 'ocr-hud']));
      expect(loaded.firstWhere((p) => p.id == 'stream-16x9').name, 'My Custom Stream');

      // Explicitly delete dual-hunt -> must NOT reappear on next loadProfiles()
      expect(await store.deleteProfile('dual-hunt'), isTrue);
      final afterDelete = await store.loadProfiles();
      expect(afterDelete.any((p) => p.id == 'dual-hunt'), isFalse);

      // Re-saving dual-hunt clears it from deletedBuiltinIds
      await store.saveProfile(OverlayPresets.defaults().firstWhere((p) => p.id == 'dual-hunt'));
      final afterRestore = await store.loadProfiles();
      expect(afterRestore.any((p) => p.id == 'dual-hunt'), isTrue);
    });

    test('saveProfile persists atomically and getProfile retrieves updates', () async {
      await store.loadProfiles();
      final custom = OverlayPresets.defaults().first.copyWith(
        id: 'my-scene',
        name: 'My Scene',
        customCss: '.ov-card { opacity: 0.9; }',
      );
      await store.saveProfile(custom);

      final reloaded = await store.getProfile('my-scene');
      expect(reloaded, isNotNull);
      expect(reloaded!.name, 'My Scene');
      expect(reloaded.customCss, '.ov-card { opacity: 0.9; }');

      final tmpFile = File(p.join(tempDir.path, 'overlay_profiles.json.tmp'));
      expect(tmpFile.existsSync(), isFalse);
    });

    test('deleteProfile removes profile and re-seeds defaults if last profile removed', () async {
      final defaults = await store.loadProfiles();
      for (final profile in defaults) {
        final ok = await store.deleteProfile(profile.id);
        expect(ok, isTrue);
      }
      final after = await store.loadProfiles();
      expect(after, hasLength(7));

      expect(await store.deleteProfile('does-not-exist'), isFalse);
    });

    test('rejects invalid or path-traversal profile IDs', () async {
      final base = OverlayPresets.defaults().first;
      expect(
        () => store.saveProfile(base.copyWith(id: '../escape')),
        throwsArgumentError,
      );
      expect(
        () => store.saveProfile(base.copyWith(id: 'sub/dir')),
        throwsArgumentError,
      );
      expect(
        () => store.saveProfile(base.copyWith(id: '')),
        throwsArgumentError,
      );
      expect(
        () => store.getProfile('../escape'),
        throwsArgumentError,
      );
      expect(
        () => store.deleteProfile('../escape'),
        throwsArgumentError,
      );
    });

    test('recovers gracefully from corrupt overlay_profiles.json', () async {
      final file = File(p.join(tempDir.path, 'overlay_profiles.json'));
      await file.writeAsString('{ not valid json !!!');

      final profiles = await store.loadProfiles();
      expect(profiles, hasLength(7));
    });

    test('serializes concurrent saveProfile calls without leaving temp files', () async {
      await store.loadProfiles();
      final base = OverlayPresets.defaults().first;
      await Future.wait(
        List.generate(
          8,
          (i) => store.saveProfile(base.copyWith(id: 'concurrent-$i', name: 'C$i')),
        ),
      );
      final all = await store.loadProfiles();
      for (var i = 0; i < 8; i++) {
        expect(all.any((p) => p.id == 'concurrent-$i'), isTrue);
      }
      final leftoverTmps = tempDir
          .listSync()
          .where((e) => e.path.endsWith('.tmp'))
          .toList();
      expect(leftoverTmps, isEmpty);
    });

    test('applies OS ACL restrictions via ProcessRunner when writing overlay_token', () async {
      final commands = <String>[];
      final aclStore = OverlayProfileStore(
        databaseDirectory: tempDir.path,
        isPosixOverride: true,
        isWindowsOverride: false,
        processRunner: (exe, args) async {
          commands.add('$exe ${args.join(' ')}');
          return ProcessResult(0, 0, '', '');
        },
      );
      final token = await aclStore.rotateOverlayToken();
      expect(token, startsWith('ovl_'));
      expect(commands.any((c) => c.startsWith('chmod 700 ')), isTrue);
      expect(commands.any((c) => c.startsWith('chmod 600 ')), isTrue);
    });

    test('loadOrCreateOverlayToken persists ovl_ token and rotateOverlayToken replaces it', () async {
      final t1 = await store.loadOrCreateOverlayToken();
      expect(t1, startsWith('ovl_'));
      expect(t1.length, greaterThanOrEqualTo(32));

      final tokenFile = File(p.join(tempDir.path, '.runtime', 'overlay_token'));
      expect(tokenFile.existsSync(), isTrue);

      final t2 = await store.loadOrCreateOverlayToken();
      expect(t2, equals(t1));

      final t3 = await store.rotateOverlayToken();
      expect(t3, startsWith('ovl_'));
      expect(t3, isNot(equals(t1)));
      expect(await store.loadOrCreateOverlayToken(), equals(t3));
    });

    test('exportProfilesJson and importProfilesJson roundtrip and reject malformed JSON', () async {
      await store.loadProfiles();
      final exported = await store.exportProfilesJson();

      final otherDir = await Directory.systemTemp.createTemp('pkscope_overlay_import_');
      try {
        final otherStore = OverlayProfileStore(databaseDirectory: otherDir.path);
        final imported = await otherStore.importProfilesJson(exported);
        expect(imported, hasLength(7));

        expect(
          () => otherStore.importProfilesJson('not json'),
          throwsFormatException,
        );
        expect(
          () => otherStore.importProfilesJson('{"profiles": []}'),
          throwsFormatException,
        );
      } finally {
        if (otherDir.existsSync()) {
          await otherDir.delete(recursive: true);
        }
      }
    });

    test('fromJson and copyWith sanitize dangerous directives from customCss', () {
      const dangerousCss = '''
@import url("https://evil.example/leak.css");
@IMPORT "https://evil.example/other.css";
.ov-card {
  border-width: 2px;
  background-image: url(https://evil.example/pixel.png);
  background: image-set(url("a.png") 1x, url("b.png") 2x);
  width: expression(alert(1));
  behavior: url(#default#VML);
  -moz-binding: url("https://evil.example/xbl.xml#x");
}
''';
      final fromJson = OverlayProfile.fromJson({
        ...OverlayPresets.defaults().first.toJson(),
        'customCss': dangerousCss,
      });
      for (final css in [
        fromJson.customCss,
        OverlayPresets.defaults().first.copyWith(customCss: dangerousCss).customCss,
      ]) {
        expect(css.toLowerCase(), isNot(contains('@import')));
        expect(css.toLowerCase(), isNot(contains('url(')));
        expect(css.toLowerCase(), isNot(contains('image-set(')));
        expect(css.toLowerCase(), isNot(contains('expression(')));
        expect(css.toLowerCase(), isNot(contains('behavior:')));
        expect(css.toLowerCase(), isNot(contains('-moz-binding:')));
        expect(css, contains('.ov-card {'));
        expect(css, contains('border-width: 2px;'));
      }
    });

    test('sanitizeCustomCss strips comment-obfuscated directives and quoted parentheses inside url()', () {
      const input = '''
.ov-card {
  background: u/**/rl("https://evil.example/a)b.png");
  /* comment */ @import "https://evil.example/x.css";
  border-width: 2px;
}
''';
      final css = OverlayProfile.sanitizeCustomCss(input);
      final lower = css.toLowerCase();
      expect(lower, isNot(contains('evil.example')));
      expect(lower, isNot(contains('b.png')));
      expect(lower, isNot(contains('url(')));
      expect(lower, isNot(contains('@import')));
      expect(css, contains('.ov-card {'));
      expect(css, contains('border-width: 2px;'));
    });

    test('concurrent loadProfiles and saveProfile on empty dir complete cleanly and preserve save', () async {
      final freshDir = await Directory.systemTemp.createTemp('pkscope_overlay_race_');
      try {
        final freshStore = OverlayProfileStore(databaseDirectory: freshDir.path);
        final custom = OverlayPresets.defaults().first.copyWith(
          id: 'race-test',
          name: 'Race Safe Profile',
        );
        final results = await Future.wait([
          freshStore.loadProfiles(),
          freshStore.loadProfiles(),
          freshStore.saveProfile(custom),
        ]);
        expect(results[0], isA<List<OverlayProfile>>());
        expect(results[1], isA<List<OverlayProfile>>());
        final loaded = await freshStore.loadProfiles();
        expect(loaded.any((p) => p.id == 'race-test'), isTrue);
      } finally {
        if (freshDir.existsSync()) {
          await freshDir.delete(recursive: true);
        }
      }
    });
  });

  group('OverlayI18n 13-language parity', () {
    test('contains all 13 PKScope locales with 100% key parity and no empty values', () {
      const expectedLocales = {
        'de', 'en', 'fr', 'es', 'it', 'ja', 'ko', 'zh-Hans', 'zh-Hant', 'pt', 'nl', 'pl', 'ru',
      };
      expect(OverlayI18n.supportedLocales.toSet(), equals(expectedLocales));
      final enKeys = OverlayI18n.forLocale('en').keys.toSet();
      expect(enKeys, isNotEmpty);

      for (final loc in expectedLocales) {
        final map = OverlayI18n.forLocale(loc);
        expect(
          map.keys.toSet(),
          equals(enKeys),
          reason: 'Key parity mismatch in OverlayI18n for locale $loc',
        );
        for (final entry in map.entries) {
          expect(
            entry.value.trim(),
            isNotEmpty,
            reason: 'Empty OverlayI18n value for $loc.${entry.key}',
          );
        }
      }
    });
  });
}
