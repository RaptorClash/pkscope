import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/screens/desktop_tracker/controllers/desktop_tracker_template_controller.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/mobile_scanner/camera_scan_region.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/models/scanner_template.dart';
import 'package:pkscope/services/scanner_core/scanner_template_service.dart';

class _FakeTemplateService extends ScannerTemplateService {
  final List<ScannerTemplate> _store = [];
  int? importReturnValue = 0;

  _FakeTemplateService();

  @override
  Future<List<ScannerTemplate>> loadTemplates({
    ScannerTemplateKind? kind,
  }) async {
    if (kind == null) return List.unmodifiable(_store);
    return _store.where((t) => t.kind == kind).toList(growable: false);
  }

  @override
  Future<ScannerTemplate> saveNewTemplate({
    required String name,
    required ScannerTemplateKind kind,
    required ScannerSettings settings,
    ScanRegionPreset scanRegionPreset = ScanRegionPreset.fullWindow,
    AnchoredScreenRegion? customZoneA,
    AnchoredScreenRegion? customZoneB,
    List<AnchoredScreenRegion> extraFocusRegions = const [],
    AnchoredScreenRegion? spriteZoneRegion,
    RouteZonePreset routeZonePreset = RouteZonePreset.disabled,
    AnchoredScreenRegion? routeZoneRegion,
    List<String> routeSelectedGames = const [],
    List<AnchoredMultiInstanceSlot> multiInstanceSlots = const [],
    MobileCameraScanMode cameraScanMode = MobileCameraScanMode.autoFull,
    ScanRegionPreset cameraAutoPreset = ScanRegionPreset.fullWindow,
    List<NormalizedScanRect> cameraRegions = const [],
    List<int> cameraMultiSlotIds = const [],
  }) async {
    final tpl = ScannerTemplate(
      id: 'tpl_${_store.length + 1}',
      name: name,
      kind: kind,
      createdAt: 1000,
      updatedAt: 1000,
      settings: settings,
      scanRegionPreset: scanRegionPreset,
      customZoneA: customZoneA,
      customZoneB: customZoneB,
      extraFocusRegions: extraFocusRegions,
      spriteZoneRegion: spriteZoneRegion,
      routeZonePreset: routeZonePreset,
      routeZoneRegion: routeZoneRegion,
      routeSelectedGames: routeSelectedGames,
      multiInstanceSlots: multiInstanceSlots,
      cameraScanMode: cameraScanMode,
      cameraAutoPreset: cameraAutoPreset,
      cameraRegions: cameraRegions,
      cameraMultiSlotIds: cameraMultiSlotIds,
    );
    _store.add(tpl);
    return tpl;
  }

  @override
  Future<ScannerTemplate> updateTemplate(ScannerTemplate template) async {
    final idx = _store.indexWhere((t) => t.id == template.id);
    if (idx >= 0) {
      _store[idx] = template;
    } else {
      _store.add(template);
    }
    return template;
  }

  @override
  Future<void> deleteTemplate(String id) async {
    _store.removeWhere((t) => t.id == id);
  }

  @override
  Future<int?> importTemplatesFromFile() async => importReturnValue;
}

void main() {
  group('DesktopTrackerTemplateController', () {
    test('loads templates, tracks active IDs, and clears removed active IDs', () async {
      final service = _FakeTemplateService();
      final ctrl = DesktopTrackerTemplateController(service: service);

      final saved = await ctrl.saveDesktopTemplate(
        name: 'mGBA Emerald',
        updateExisting: false,
        settings: ScannerSettings.defaults(),
        scanRegionPreset: ScanRegionPreset.bottomDialogue,
        windowBounds: const Rect.fromLTWH(0, 0, 800, 600),
        customZoneA: ScreenRegion(x: 10, y: 400, width: 300, height: 100, isAbsoluteScreen: true),
        customZoneB: null,
        selectedDexId: 'dex_1',
      );
      expect(ctrl.activeDesktopTemplateId, saved.id);
      expect(ctrl.isDesktopTemplateDirty, isFalse);
      expect(ctrl.findTemplateById(ctrl.desktopTemplates, saved.id)?.name, 'mGBA Emerald');

      ctrl.markDesktopDirty();
      expect(ctrl.isDesktopTemplateDirty, isTrue);

      await service.deleteTemplate(saved.id);
      await ctrl.loadTemplates();
      expect(ctrl.activeDesktopTemplateId, isNull);
      expect(ctrl.isDesktopTemplateDirty, isFalse);
    });

    test('computes deterministic desktop apply payload preserving route games', () {
      final service = _FakeTemplateService();
      final ctrl = DesktopTrackerTemplateController(service: service);

      final tpl = ScannerTemplate(
        id: 't1',
        name: 'Test',
        kind: ScannerTemplateKind.desktop,
        createdAt: 1000,
        updatedAt: 1000,
        settings: ScannerSettings.defaults(),
        scanRegionPreset: ScanRegionPreset.bottomDialogue,
        customZoneA: AnchoredScreenRegion.capture(
          ScreenRegion(x: 100, y: 200, width: 300, height: 80, isAbsoluteScreen: true),
          windowBounds: const Rect.fromLTWH(100, 100, 600, 400),
        ),
        routeZonePreset: RouteZonePreset.topLeft,
        routeSelectedGames: const ['emerald'],
      );

      final payload = ctrl.buildDesktopApplyPayload(
        tpl,
        windowBounds: const Rect.fromLTWH(200, 200, 600, 400),
        selectedDexId: 'dex_abc',
      );
      expect(payload.resolvedZoneA, isNotNull);
      expect(payload.resolvedZoneA!.x, closeTo(200, 0.5));
      expect(payload.nextSettings.routeZonePreset, RouteZonePreset.topLeft);
      expect(payload.nextSettings.routeSelectedGamesByDex['dex_abc'], ['emerald']);
    });

    test('markDesktopDirty ignores changes while applying a template', () {
      final ctrl = DesktopTrackerTemplateController(service: _FakeTemplateService());
      ctrl.activeDesktopTemplateId = 't1';
      ctrl.isApplyingTemplate = true;
      ctrl.markDesktopDirty();
      expect(ctrl.isDesktopTemplateDirty, isFalse);

      ctrl.isApplyingTemplate = false;
      ctrl.markDesktopDirty();
      expect(ctrl.isDesktopTemplateDirty, isTrue);
    });
  });
}
