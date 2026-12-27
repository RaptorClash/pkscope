import 'dart:ui';

import '../../../services/desktop_tracker/screen_region.dart';
import '../../../services/mobile_scanner/camera_scan_region.dart';
import '../../../services/scanner_core/models/scanner_settings.dart';
import '../../../services/scanner_core/models/scanner_template.dart';
import '../../../services/scanner_core/scanner_template_service.dart';

/// Deterministic resolved payload for applying a desktop [ScannerTemplate].
class DesktopTemplateApplyPayload {
  final ScreenRegion? resolvedZoneA;
  final ScreenRegion? resolvedZoneB;
  final ScannerSettings nextSettings;

  const DesktopTemplateApplyPayload({
    required this.resolvedZoneA,
    required this.resolvedZoneB,
    required this.nextSettings,
  });
}

/// Manages desktop & camera scanner templates (loading, lookup, dirty tracking,
/// building/saving/updating, and deterministic apply payload resolution) for
/// [DesktopTrackerScreen].
class DesktopTrackerTemplateController {
  final ScannerTemplateService service;

  List<ScannerTemplate> desktopTemplates = const [];
  List<ScannerTemplate> cameraTemplates = const [];
  String? activeDesktopTemplateId;
  String? activeCameraTemplateId;
  bool isDesktopTemplateDirty = false;
  bool isApplyingTemplate = false;

  DesktopTrackerTemplateController({required this.service});

  /// Loads desktop and camera templates and clears active IDs if deleted.
  Future<void> loadTemplates() async {
    final desktop =
        await service.loadTemplates(kind: ScannerTemplateKind.desktop);
    final camera =
        await service.loadTemplates(kind: ScannerTemplateKind.camera);
    desktopTemplates = desktop;
    cameraTemplates = camera;
    if (activeDesktopTemplateId != null &&
        !desktop.any((e) => e.id == activeDesktopTemplateId)) {
      activeDesktopTemplateId = null;
      isDesktopTemplateDirty = false;
    }
    if (activeCameraTemplateId != null &&
        !camera.any((e) => e.id == activeCameraTemplateId)) {
      activeCameraTemplateId = null;
    }
  }

  /// Looks up a template by [id] in [list], returning `null` if absent.
  ScannerTemplate? findTemplateById(
    List<ScannerTemplate> list,
    String? id,
  ) {
    if (id == null) return null;
    for (final tpl in list) {
      if (tpl.id == id) return tpl;
    }
    return null;
  }

  /// Marks the active desktop template dirty unless a template is currently
  /// being applied.
  void markDesktopDirty() {
    if (!isApplyingTemplate && activeDesktopTemplateId != null) {
      isDesktopTemplateDirty = true;
    }
  }

  /// Clears the currently selected desktop template and dirty flag.
  void clearActiveDesktopTemplate() {
    activeDesktopTemplateId = null;
    isDesktopTemplateDirty = false;
  }

  /// Saves a new or updates the active desktop template via [service].
  Future<ScannerTemplate> saveDesktopTemplate({
    required String name,
    required bool updateExisting,
    ScannerTemplate? active,
    required ScannerSettings settings,
    required ScanRegionPreset scanRegionPreset,
    required Rect? windowBounds,
    required ScreenRegion? customZoneA,
    required ScreenRegion? customZoneB,
    required String? selectedDexId,
  }) async {
    final zoneA = customZoneA != null
        ? AnchoredScreenRegion.capture(customZoneA, windowBounds: windowBounds)
        : null;
    final zoneB = customZoneB != null
        ? AnchoredScreenRegion.capture(customZoneB, windowBounds: windowBounds)
        : null;
    final extraFocus = settings.extraFocusRegions
        .map((r) => AnchoredScreenRegion.capture(r, windowBounds: windowBounds))
        .toList(growable: false);
    final rawSprite = settings.spriteZoneScreenRegion;
    final spriteZone = rawSprite != null
        ? AnchoredScreenRegion.capture(rawSprite, windowBounds: windowBounds)
        : null;
    final rawRoute = settings.routeCustomRegion;
    final routeZone = rawRoute != null
        ? AnchoredScreenRegion.capture(rawRoute, windowBounds: windowBounds)
        : null;
    final routeSelectedGames =
        settings.routeSelectedGamesByDex[selectedDexId ?? ''] ??
            const <String>[];
    final multiSlots = settings.multiInstanceSlots
        .map((s) =>
            AnchoredMultiInstanceSlot.capture(s, windowBounds: windowBounds))
        .toList(growable: false);

    final ScannerTemplate saved;
    if (updateExisting && active != null) {
      saved = await service.updateTemplate(
        active.copyWith(
          settings: settings,
          scanRegionPreset: scanRegionPreset,
          customZoneA: zoneA,
          clearCustomZoneA: zoneA == null,
          customZoneB: zoneB,
          clearCustomZoneB: zoneB == null,
          extraFocusRegions: extraFocus,
          spriteZoneRegion: spriteZone,
          clearSpriteZoneRegion: spriteZone == null,
          routeZonePreset: settings.routeZonePreset,
          routeZoneRegion: routeZone,
          clearRouteZoneRegion: routeZone == null,
          routeSelectedGames: routeSelectedGames,
          multiInstanceSlots: multiSlots,
        ),
      );
    } else {
      saved = await service.saveNewTemplate(
        name: name,
        kind: ScannerTemplateKind.desktop,
        settings: settings,
        scanRegionPreset: scanRegionPreset,
        customZoneA: zoneA,
        customZoneB: zoneB,
        extraFocusRegions: extraFocus,
        spriteZoneRegion: spriteZone,
        routeZonePreset: settings.routeZonePreset,
        routeZoneRegion: routeZone,
        routeSelectedGames: routeSelectedGames,
        multiInstanceSlots: multiSlots,
      );
    }
    await loadTemplates();
    activeDesktopTemplateId = saved.id;
    isDesktopTemplateDirty = false;
    return saved;
  }

  /// Resolves anchored desktop regions & merged settings for applying [tpl].
  DesktopTemplateApplyPayload buildDesktopApplyPayload(
    ScannerTemplate tpl, {
    required Rect? windowBounds,
    required String? selectedDexId,
  }) {
    final resolvedZoneA = tpl.customZoneA?.resolve(windowBounds: windowBounds);
    final resolvedZoneB = tpl.customZoneB?.resolve(windowBounds: windowBounds);
    final resolvedExtraFocus = tpl.extraFocusRegions
        .map((r) => r.resolve(windowBounds: windowBounds))
        .toList(growable: false);
    final resolvedSprite =
        tpl.spriteZoneRegion?.resolve(windowBounds: windowBounds);
    final resolvedRoute =
        tpl.routeZoneRegion?.resolve(windowBounds: windowBounds);
    final resolvedMulti = tpl.multiInstanceSlots
        .map((s) => s.resolve(windowBounds: windowBounds))
        .toList(growable: false);

    final nextRouteGamesMap = Map<String, List<String>>.from(
      tpl.settings.routeSelectedGamesByDex,
    );
    if (tpl.routeSelectedGames.isNotEmpty && selectedDexId != null) {
      nextRouteGamesMap[selectedDexId] =
          List<String>.unmodifiable(tpl.routeSelectedGames);
    }

    final nextSettings = tpl.settings.copyWith(
      extraFocusRegions: resolvedExtraFocus,
      multiInstanceSlots: resolvedMulti,
      spriteZoneScreenRegion: resolvedSprite,
      clearSpriteZone: resolvedSprite == null,
      routeZonePreset: tpl.routeZonePreset,
      routeCustomRegion: resolvedRoute,
      clearRouteCustomRegion: resolvedRoute == null,
      routeSelectedGamesByDex: nextRouteGamesMap,
    );

    return DesktopTemplateApplyPayload(
      resolvedZoneA: resolvedZoneA,
      resolvedZoneB: resolvedZoneB,
      nextSettings: nextSettings,
    );
  }

  /// Saves a new or updates the active camera template via [service].
  Future<ScannerTemplate> saveCameraTemplate({
    required String name,
    required bool updateExisting,
    ScannerTemplate? active,
    required ScannerSettings settings,
    required MobileCameraScanMode cameraScanMode,
    required ScanRegionPreset cameraAutoPreset,
    required List<NormalizedScanRect> cameraRegions,
  }) async {
    final ScannerTemplate saved;
    if (updateExisting && active != null) {
      saved = await service.updateTemplate(
        active.copyWith(
          settings: settings,
          cameraScanMode: cameraScanMode,
          cameraAutoPreset: cameraAutoPreset,
          cameraRegions: cameraRegions,
          cameraMultiSlotIds: cameraRegions.multiSlotIds,
        ),
      );
    } else {
      saved = await service.saveNewTemplate(
        name: name,
        kind: ScannerTemplateKind.camera,
        settings: settings,
        cameraScanMode: cameraScanMode,
        cameraAutoPreset: cameraAutoPreset,
        cameraRegions: cameraRegions,
        cameraMultiSlotIds: cameraRegions.multiSlotIds,
      );
    }
    await loadTemplates();
    activeCameraTemplateId = saved.id;
    return saved;
  }

  Future<void> renameTemplate(String id, String name) async {
    await service.renameTemplate(id, name);
    await loadTemplates();
  }

  Future<void> duplicateTemplate(
    ScannerTemplate tpl, {
    required String copySuffix,
  }) async {
    await service.duplicateTemplate(tpl, copySuffix: copySuffix);
    await loadTemplates();
  }

  Future<void> deleteTemplate(String id) async {
    await service.deleteTemplate(id);
    await loadTemplates();
  }

  Future<String?> exportTemplates(List<ScannerTemplate> templates) =>
      service.exportTemplatesToFile(templates);

  Future<int?> importTemplatesFromFile() async {
    final imported = await service.importTemplatesFromFile();
    if (imported != null && imported > 0) {
      await loadTemplates();
    }
    return imported;
  }
}
