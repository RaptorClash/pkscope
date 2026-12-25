import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import '../../desktop_tracker/screen_region.dart';
import '../../mobile_scanner/camera_scan_region.dart';
import 'scanner_settings.dart';

/// Supported OCR-Scanner template modes.
enum ScannerTemplateKind {
  desktop,
  camera,
}

/// Coordinate anchoring strategy for desktop screen regions saved inside a template.
enum RegionAnchorMode {
  /// Stored in absolute screen pixels (used for Monitor mode or zones outside a window).
  absoluteScreen,

  /// Stored normalized (`0.0 .. 1.0`) relative to the bound window's bounds.
  windowRelative,
}

/// A desktop [ScreenRegion] paired with smart window-relative or absolute anchoring.
class AnchoredScreenRegion {
  final RegionAnchorMode anchorMode;
  final ScreenRegion region;
  final ScreenRegion? fallbackAbsolute;

  const AnchoredScreenRegion({
    required this.anchorMode,
    required this.region,
    this.fallbackAbsolute,
  });

  /// Captures [raw] anchored relative to [windowBounds] when at least 50% of
  /// the region overlaps a valid window rect; otherwise stores absolute pixels.
  factory AnchoredScreenRegion.capture(
    ScreenRegion raw, {
    Rect? windowBounds,
  }) {
    final hasValidWindow = windowBounds != null &&
        windowBounds.width.isFinite &&
        windowBounds.height.isFinite &&
        windowBounds.width >= 10 &&
        windowBounds.height >= 10;

    if (raw.isAbsoluteScreen && hasValidWindow) {
      final rawRect = raw.toRect();
      final rawArea = rawRect.width * rawRect.height;
      final intersection = rawRect.intersect(windowBounds);
      final overlapArea =
          intersection.isEmpty ? 0.0 : intersection.width * intersection.height;

      if (rawArea > 0 && overlapArea / rawArea >= 0.5) {
        final normW = (rawRect.width / windowBounds.width).clamp(0.01, 1.0);
        final normH = (rawRect.height / windowBounds.height).clamp(0.01, 1.0);
        final normX = ((rawRect.left - windowBounds.left) / windowBounds.width)
            .clamp(0.0, 1.0 - normW);
        final normY = ((rawRect.top - windowBounds.top) / windowBounds.height)
            .clamp(0.0, 1.0 - normH);

        return AnchoredScreenRegion(
          anchorMode: RegionAnchorMode.windowRelative,
          region: ScreenRegion.normalized(
            x: normX,
            y: normY,
            width: normW,
            height: normH,
            label: raw.label,
          ),
          fallbackAbsolute: raw,
        );
      }
    }

    return AnchoredScreenRegion(
      anchorMode: RegionAnchorMode.absoluteScreen,
      region: raw,
      fallbackAbsolute: raw.isAbsoluteScreen ? raw : null,
    );
  }

  /// Resolves this anchored region back into an absolute screen [ScreenRegion]
  /// projected onto [windowBounds] when available.
  ScreenRegion resolve({Rect? windowBounds}) {
    final hasValidWindow = windowBounds != null &&
        windowBounds.width.isFinite &&
        windowBounds.height.isFinite &&
        windowBounds.width >= 10 &&
        windowBounds.height >= 10;

    if (anchorMode == RegionAnchorMode.windowRelative && hasValidWindow) {
      final normW = region.width.clamp(0.01, 1.0);
      final normH = region.height.clamp(0.01, 1.0);
      final normX = region.x.clamp(0.0, 1.0 - normW);
      final normY = region.y.clamp(0.0, 1.0 - normH);
      return ScreenRegion(
        x: windowBounds.left + normX * windowBounds.width,
        y: windowBounds.top + normY * windowBounds.height,
        width: math.max(10.0, normW * windowBounds.width),
        height: math.max(10.0, normH * windowBounds.height),
        isAbsoluteScreen: true,
        label: region.label,
      );
    }

    return fallbackAbsolute ?? region;
  }

  Map<String, dynamic> toMap() => {
        'anchorMode': anchorMode.name,
        'x': region.x,
        'y': region.y,
        'width': region.width,
        'height': region.height,
        'isAbsoluteScreen': region.isAbsoluteScreen,
        if (region.label != null) 'label': region.label,
        if (fallbackAbsolute != null)
          'fallbackAbsolute': fallbackAbsolute!.toMap(),
      };

  factory AnchoredScreenRegion.fromMap(Map<String, dynamic> map) {
    final modeName = map['anchorMode']?.toString();
    final mode = modeName == RegionAnchorMode.windowRelative.name
        ? RegionAnchorMode.windowRelative
        : RegionAnchorMode.absoluteScreen;

    final rawX = (map['x'] as num?)?.toDouble() ?? 0.0;
    final rawY = (map['y'] as num?)?.toDouble() ?? 0.0;
    final rawW = (map['width'] as num?)?.toDouble() ??
        (mode == RegionAnchorMode.windowRelative ? 0.5 : 100.0);
    final rawH = (map['height'] as num?)?.toDouble() ??
        (mode == RegionAnchorMode.windowRelative ? 0.3 : 100.0);
    final label = map['label'] as String?;

    final fallbackRaw = map['fallbackAbsolute'];
    final fallback = fallbackRaw is Map
        ? ScreenRegion.fromMap(Map<String, dynamic>.from(fallbackRaw))
        : null;

    if (mode == RegionAnchorMode.windowRelative) {
      final safeW = rawW.clamp(0.01, 1.0);
      final safeH = rawH.clamp(0.01, 1.0);
      final safeX = rawX.clamp(0.0, 1.0 - safeW);
      final safeY = rawY.clamp(0.0, 1.0 - safeH);
      return AnchoredScreenRegion(
        anchorMode: mode,
        region: ScreenRegion.normalized(
          x: safeX,
          y: safeY,
          width: safeW,
          height: safeH,
          label: label,
        ),
        fallbackAbsolute: fallback,
      );
    }

    return AnchoredScreenRegion(
      anchorMode: mode,
      region: ScreenRegion(
        x: rawX,
        y: rawY,
        width: rawW,
        height: rawH,
        isAbsoluteScreen: map['isAbsoluteScreen'] as bool? ?? true,
        label: label,
      ),
      fallbackAbsolute: fallback,
    );
  }
}

/// Anchored representation of a [MultiInstanceSlot] that intentionally omits
/// transient OS handles (`windowHwnd`, `windowId`) for cross-device portability.
class AnchoredMultiInstanceSlot {
  final int id;
  final String label;
  final int colorHex;
  final bool enabled;
  final bool scanEnabled;
  final ScanRegionPreset scanPreset;
  final LiveFocusPreset focusPreset;
  final String? windowTitle;
  final AnchoredScreenRegion? scanRegion;
  final AnchoredScreenRegion? focusRegion;

  const AnchoredMultiInstanceSlot({
    required this.id,
    required this.label,
    required this.colorHex,
    this.enabled = true,
    this.scanEnabled = true,
    this.scanPreset = ScanRegionPreset.bottomDialogue,
    this.focusPreset = LiveFocusPreset.disabled,
    this.windowTitle,
    this.scanRegion,
    this.focusRegion,
  });

  factory AnchoredMultiInstanceSlot.capture(
    MultiInstanceSlot slot, {
    Rect? windowBounds,
  }) {
    return AnchoredMultiInstanceSlot(
      id: slot.id,
      label: slot.label,
      colorHex: slot.colorHex,
      enabled: slot.enabled,
      scanEnabled: slot.scanEnabled,
      scanPreset: slot.scanPreset,
      focusPreset: slot.focusPreset,
      windowTitle: slot.windowTitle,
      scanRegion: slot.scanRegion != null
          ? AnchoredScreenRegion.capture(
              slot.scanRegion!,
              windowBounds: windowBounds,
            )
          : null,
      focusRegion: slot.focusRegion != null
          ? AnchoredScreenRegion.capture(
              slot.focusRegion!,
              windowBounds: windowBounds,
            )
          : null,
    );
  }

  MultiInstanceSlot resolve({Rect? windowBounds}) {
    return MultiInstanceSlot(
      id: id,
      label: label,
      colorHex: colorHex,
      enabled: enabled,
      scanEnabled: scanEnabled,
      scanPreset: scanPreset,
      focusPreset: focusPreset,
      windowTitle: windowTitle,
      scanRegion: scanRegion?.resolve(windowBounds: windowBounds),
      focusRegion: focusRegion?.resolve(windowBounds: windowBounds),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'label': label,
        'colorHex': colorHex,
        'enabled': enabled,
        'scanEnabled': scanEnabled,
        'scanPreset': scanPreset.name,
        'focusPreset': focusPreset.name,
        if (windowTitle != null && windowTitle!.isNotEmpty)
          'windowTitle': windowTitle,
        if (scanRegion != null) 'scanRegion': scanRegion!.toMap(),
        if (focusRegion != null) 'focusRegion': focusRegion!.toMap(),
      };

  factory AnchoredMultiInstanceSlot.fromMap(Map<String, dynamic> map) {
    ScanRegionPreset parsedScanPreset = ScanRegionPreset.bottomDialogue;
    final scanPresetName = map['scanPreset']?.toString();
    if (scanPresetName != null) {
      for (final value in ScanRegionPreset.values) {
        if (value.name == scanPresetName) {
          parsedScanPreset = value;
          break;
        }
      }
    }

    LiveFocusPreset parsedFocusPreset = LiveFocusPreset.disabled;
    final focusPresetName = map['focusPreset']?.toString();
    if (focusPresetName != null) {
      for (final value in LiveFocusPreset.values) {
        if (value.name == focusPresetName) {
          parsedFocusPreset = value;
          break;
        }
      }
    }

    final rawScan = map['scanRegion'];
    final rawFocus = map['focusRegion'];

    return AnchoredMultiInstanceSlot(
      id: (map['id'] as num?)?.toInt() ?? 1,
      label: map['label']?.toString() ?? '#1',
      colorHex: (map['colorHex'] as num?)?.toInt() ?? 0xFFA855F7,
      enabled: map['enabled'] as bool? ?? true,
      scanEnabled: map['scanEnabled'] as bool? ?? true,
      scanPreset: parsedScanPreset,
      focusPreset: parsedFocusPreset,
      windowTitle: map['windowTitle']?.toString(),
      scanRegion: rawScan is Map
          ? AnchoredScreenRegion.fromMap(Map<String, dynamic>.from(rawScan))
          : null,
      focusRegion: rawFocus is Map
          ? AnchoredScreenRegion.fromMap(Map<String, dynamic>.from(rawFocus))
          : null,
    );
  }
}

/// Complete, syncable, exportable OCR-Scanner template profile.
///
/// Target Dex (`selectedDexId`) is intentionally excluded so templates can be
/// reused across any Pokédex or Hunt and shared between devices/users.
class ScannerTemplate {
  static const int payloadVersion = 1;

  final String id;
  final String name;
  final ScannerTemplateKind kind;
  final int createdAt;
  final int updatedAt;
  final int deletedAt;

  final ScannerSettings settings;

  // Desktop-specific configuration
  final ScanRegionPreset scanRegionPreset;
  final AnchoredScreenRegion? customZoneA;
  final AnchoredScreenRegion? customZoneB;
  final List<AnchoredScreenRegion> extraFocusRegions;
  final AnchoredScreenRegion? spriteZoneRegion;
  final List<AnchoredMultiInstanceSlot> multiInstanceSlots;
  final RouteZonePreset routeZonePreset;
  final AnchoredScreenRegion? routeZoneRegion;
  final List<String> routeSelectedGames;

  // Camera-specific configuration (Mobile & Desktop Webcam)
  final MobileCameraScanMode cameraScanMode;
  final ScanRegionPreset cameraAutoPreset;
  final List<NormalizedScanRect> cameraRegions;
  final List<int> cameraMultiSlotIds;

  const ScannerTemplate({
    required this.id,
    required this.name,
    required this.kind,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt = 0,
    required this.settings,
    this.scanRegionPreset = ScanRegionPreset.fullWindow,
    this.customZoneA,
    this.customZoneB,
    this.extraFocusRegions = const [],
    this.spriteZoneRegion,
    this.multiInstanceSlots = const [],
    this.routeZonePreset = RouteZonePreset.disabled,
    this.routeZoneRegion,
    this.routeSelectedGames = const [],
    this.cameraScanMode = MobileCameraScanMode.autoFull,
    this.cameraAutoPreset = ScanRegionPreset.fullWindow,
    this.cameraRegions = const [],
    this.cameraMultiSlotIds = const [],
  });

  /// Returns `true` when any desktop zone in this template uses window-relative anchoring.
  bool get hasWindowRelativeZones {
    if (customZoneA?.anchorMode == RegionAnchorMode.windowRelative) return true;
    if (customZoneB?.anchorMode == RegionAnchorMode.windowRelative) return true;
    if (spriteZoneRegion?.anchorMode == RegionAnchorMode.windowRelative) {
      return true;
    }
    if (routeZoneRegion?.anchorMode == RegionAnchorMode.windowRelative) {
      return true;
    }
    if (extraFocusRegions
        .any((r) => r.anchorMode == RegionAnchorMode.windowRelative)) {
      return true;
    }
    return multiInstanceSlots.any(
      (s) =>
          s.scanRegion?.anchorMode == RegionAnchorMode.windowRelative ||
          s.focusRegion?.anchorMode == RegionAnchorMode.windowRelative,
    );
  }

  /// Counts total saved zones for display badges.
  int get zoneCount {
    if (kind == ScannerTemplateKind.camera) return cameraRegions.length;
    int count = 0;
    if (customZoneA != null) count++;
    if (customZoneB != null) count++;
    count += extraFocusRegions.length;
    if (spriteZoneRegion != null) count++;
    if (routeZoneRegion != null) count++;
    for (final slot in multiInstanceSlots) {
      if (slot.scanRegion != null) count++;
      if (slot.focusRegion != null) count++;
    }
    return count;
  }

  ScannerTemplate copyWith({
    String? id,
    String? name,
    ScannerTemplateKind? kind,
    int? createdAt,
    int? updatedAt,
    int? deletedAt,
    ScannerSettings? settings,
    ScanRegionPreset? scanRegionPreset,
    AnchoredScreenRegion? customZoneA,
    bool clearCustomZoneA = false,
    AnchoredScreenRegion? customZoneB,
    bool clearCustomZoneB = false,
    List<AnchoredScreenRegion>? extraFocusRegions,
    AnchoredScreenRegion? spriteZoneRegion,
    bool clearSpriteZoneRegion = false,
    List<AnchoredMultiInstanceSlot>? multiInstanceSlots,
    RouteZonePreset? routeZonePreset,
    AnchoredScreenRegion? routeZoneRegion,
    bool clearRouteZoneRegion = false,
    List<String>? routeSelectedGames,
    MobileCameraScanMode? cameraScanMode,
    ScanRegionPreset? cameraAutoPreset,
    List<NormalizedScanRect>? cameraRegions,
    List<int>? cameraMultiSlotIds,
  }) {
    return ScannerTemplate(
      id: id ?? this.id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      settings: settings ?? this.settings,
      scanRegionPreset: scanRegionPreset ?? this.scanRegionPreset,
      customZoneA: clearCustomZoneA ? null : (customZoneA ?? this.customZoneA),
      customZoneB: clearCustomZoneB ? null : (customZoneB ?? this.customZoneB),
      extraFocusRegions: extraFocusRegions ?? this.extraFocusRegions,
      spriteZoneRegion: clearSpriteZoneRegion
          ? null
          : (spriteZoneRegion ?? this.spriteZoneRegion),
      multiInstanceSlots: multiInstanceSlots ?? this.multiInstanceSlots,
      routeZonePreset: routeZonePreset ?? this.routeZonePreset,
      routeZoneRegion: clearRouteZoneRegion
          ? null
          : (routeZoneRegion ?? this.routeZoneRegion),
      routeSelectedGames: routeSelectedGames ?? this.routeSelectedGames,
      cameraScanMode: cameraScanMode ?? this.cameraScanMode,
      cameraAutoPreset: cameraAutoPreset ?? this.cameraAutoPreset,
      cameraRegions: cameraRegions ?? this.cameraRegions,
      cameraMultiSlotIds: cameraMultiSlotIds ?? this.cameraMultiSlotIds,
    );
  }

  Map<String, dynamic> toPayloadMap() {
    // Strip transient OS/raw region lists from embedded settings; anchored fields own them.
    final cleanSettings = settings
        .copyWith(
          multiInstanceSlots: const [],
          extraFocusRegions: const [],
          clearSpriteZone: true,
          clearRouteCustomRegion: true,
        )
        .toMap()
      ..remove('multiInstanceSlots')
      ..remove('extraFocusRegions')
      ..remove('spriteZoneScreenRegion')
      ..remove('routeCustomRegion');

    return {
      'version': payloadVersion,
      'settings': cleanSettings,
      if (routeSelectedGames.isNotEmpty)
        'routeSelectedGames': routeSelectedGames,
      if (kind == ScannerTemplateKind.desktop) ...{
        'scanRegionPreset': scanRegionPreset.name,
        if (customZoneA != null) 'customZoneA': customZoneA!.toMap(),
        if (customZoneB != null) 'customZoneB': customZoneB!.toMap(),
        'extraFocusRegions': extraFocusRegions.map((r) => r.toMap()).toList(),
        if (spriteZoneRegion != null)
          'spriteZoneRegion': spriteZoneRegion!.toMap(),
        'routeZonePreset': routeZonePreset.name,
        if (routeZoneRegion != null)
          'routeZoneRegion': routeZoneRegion!.toMap(),
        'multiInstanceSlots':
            multiInstanceSlots.map((s) => s.toMap()).toList(),
      },
      if (kind == ScannerTemplateKind.camera) ...{
        'cameraScanMode': cameraScanMode.name,
        'cameraAutoPreset': cameraAutoPreset.name,
        'cameraRegions': cameraRegions.map((r) => r.toMap()).toList(),
        'cameraMultiSlotIds': cameraMultiSlotIds,
      },
    };
  }

  Map<String, dynamic> toDbRow() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'payload_json': jsonEncode(toPayloadMap()),
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
      };

  Map<String, dynamic> toExportMap() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'payload': toPayloadMap(),
      };

  static ScannerTemplateKind? parseKind(String? raw) {
    if (raw == ScannerTemplateKind.desktop.name) {
      return ScannerTemplateKind.desktop;
    }
    if (raw == ScannerTemplateKind.camera.name) {
      return ScannerTemplateKind.camera;
    }
    return null;
  }

  static ScanRegionPreset _parsePreset(Object? raw) {
    final name = raw?.toString();
    for (final value in ScanRegionPreset.values) {
      if (value.name == name) return value;
    }
    return ScanRegionPreset.fullWindow;
  }

  static ScannerTemplate? _fromParsed({
    required String id,
    required String name,
    required ScannerTemplateKind kind,
    required int createdAt,
    required int updatedAt,
    required int deletedAt,
    required Map<String, dynamic> payload,
  }) {
    if (id.trim().isEmpty || name.trim().isEmpty) return null;

    final rawSettings = payload['settings'];
    final settings = rawSettings is Map
        ? ScannerSettings.fromMap(Map<String, dynamic>.from(rawSettings))
        : ScannerSettings.defaults();

    final rawZoneA = payload['customZoneA'];
    final rawZoneB = payload['customZoneB'];
    final rawSprite = payload['spriteZoneRegion'];
    final rawRouteZone = payload['routeZoneRegion'];

    RouteZonePreset routeZonePreset = RouteZonePreset.disabled;
    final routeZoneStr = payload['routeZonePreset']?.toString();
    if (routeZoneStr != null) {
      for (final value in RouteZonePreset.values) {
        if (value.name == routeZoneStr) {
          routeZonePreset = value;
          break;
        }
      }
    }

    final routeSelectedGames = <String>[];
    if (payload['routeSelectedGames'] is List) {
      for (final item in payload['routeSelectedGames'] as List) {
        final s = item.toString().trim();
        if (s.isNotEmpty) routeSelectedGames.add(s);
      }
    }

    final extraFocus = <AnchoredScreenRegion>[];
    if (payload['extraFocusRegions'] is List) {
      for (final item in payload['extraFocusRegions'] as List) {
        if (item is Map) {
          extraFocus.add(
            AnchoredScreenRegion.fromMap(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    final multiSlots = <AnchoredMultiInstanceSlot>[];
    if (payload['multiInstanceSlots'] is List) {
      for (final item in payload['multiInstanceSlots'] as List) {
        if (item is Map) {
          multiSlots.add(
            AnchoredMultiInstanceSlot.fromMap(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    final camScanModeName = payload['cameraScanMode']?.toString();
    final camScanMode =
        camScanModeName == MobileCameraScanMode.customRegions.name
            ? MobileCameraScanMode.customRegions
            : MobileCameraScanMode.autoFull;

    final camRegions = <NormalizedScanRect>[];
    if (payload['cameraRegions'] is List) {
      for (final item in payload['cameraRegions'] as List) {
        if (item is Map) {
          camRegions.add(
            NormalizedScanRect.fromMap(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    final camMultiIds = <int>[];
    if (payload['cameraMultiSlotIds'] is List) {
      for (final item in payload['cameraMultiSlotIds'] as List) {
        final parsed = item is num ? item.toInt() : int.tryParse(item.toString());
        if (parsed != null && parsed >= 2 && !camMultiIds.contains(parsed)) {
          camMultiIds.add(parsed);
        }
      }
      camMultiIds.sort();
    }

    return ScannerTemplate(
      id: id.trim(),
      name: name.trim(),
      kind: kind,
      createdAt: createdAt,
      updatedAt: updatedAt,
      deletedAt: deletedAt,
      settings: settings,
      scanRegionPreset: _parsePreset(payload['scanRegionPreset']),
      customZoneA: rawZoneA is Map
          ? AnchoredScreenRegion.fromMap(Map<String, dynamic>.from(rawZoneA))
          : null,
      customZoneB: rawZoneB is Map
          ? AnchoredScreenRegion.fromMap(Map<String, dynamic>.from(rawZoneB))
          : null,
      extraFocusRegions: List.unmodifiable(extraFocus),
      spriteZoneRegion: rawSprite is Map
          ? AnchoredScreenRegion.fromMap(Map<String, dynamic>.from(rawSprite))
          : null,
      multiInstanceSlots: List.unmodifiable(multiSlots),
      routeZonePreset: routeZonePreset,
      routeZoneRegion: rawRouteZone is Map
          ? AnchoredScreenRegion.fromMap(
              Map<String, dynamic>.from(rawRouteZone),
            )
          : null,
      routeSelectedGames: List.unmodifiable(routeSelectedGames),
      cameraScanMode: camScanMode,
      cameraAutoPreset: _parsePreset(payload['cameraAutoPreset']),
      cameraRegions: List.unmodifiable(camRegions),
      cameraMultiSlotIds: List.unmodifiable(camMultiIds),
    );
  }

  static ScannerTemplate? fromDbRow(Map<String, dynamic> row) {
    try {
      final id = row['id']?.toString() ?? '';
      final name = row['name']?.toString() ?? '';
      final kind = parseKind(row['kind']?.toString());
      if (kind == null) return null;

      final payloadStr = row['payload_json']?.toString() ?? '';
      final decoded = jsonDecode(payloadStr);
      if (decoded is! Map) return null;

      return _fromParsed(
        id: id,
        name: name,
        kind: kind,
        createdAt: (row['created_at'] as num?)?.toInt() ?? 0,
        updatedAt: (row['updated_at'] as num?)?.toInt() ?? 0,
        deletedAt: (row['deleted_at'] as num?)?.toInt() ?? 0,
        payload: Map<String, dynamic>.from(decoded),
      );
    } catch (_) {
      return null;
    }
  }

  static ScannerTemplate? fromExportMap(Map<String, dynamic> map) {
    try {
      final kind = parseKind(map['kind']?.toString());
      if (kind == null) return null;
      final id = map['id']?.toString() ?? '';
      final name = map['name']?.toString() ?? '';

      Map<String, dynamic>? payload;
      if (map['payload'] is Map) {
        payload = Map<String, dynamic>.from(map['payload'] as Map);
      } else if (map['payload_json'] is String) {
        final decoded = jsonDecode(map['payload_json'] as String);
        if (decoded is Map) {
          payload = Map<String, dynamic>.from(decoded);
        }
      }
      if (payload == null) return null;

      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      return _fromParsed(
        id: id,
        name: name,
        kind: kind,
        createdAt: (map['created_at'] as num?)?.toInt() ?? now,
        updatedAt: (map['updated_at'] as num?)?.toInt() ?? now,
        deletedAt: (map['deleted_at'] as num?)?.toInt() ?? 0,
        payload: payload,
      );
    } catch (_) {
      return null;
    }
  }
}
