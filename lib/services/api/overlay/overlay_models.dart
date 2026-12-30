/// Canvas layout modes for PKScope OBS overlays.
enum OverlayCanvasMode {
  widget('widget'),
  stream16x9('stream16x9'),
  vertical9x16('vertical9x16');

  final String wireName;
  const OverlayCanvasMode(this.wireName);

  static OverlayCanvasMode fromWireName(String? raw) {
    final norm = raw?.trim().toLowerCase();
    for (final mode in OverlayCanvasMode.values) {
      if (mode.wireName.toLowerCase() == norm || mode.name.toLowerCase() == norm) {
        return mode;
      }
    }
    return OverlayCanvasMode.stream16x9;
  }
}

/// Sprite rendering styles available inside overlay widgets.
enum OverlaySpriteStyle {
  home('home'),
  artwork('artwork'),
  pixel('pixel');

  final String wireName;
  const OverlaySpriteStyle(this.wireName);

  static OverlaySpriteStyle fromWireName(String? raw) {
    final norm = raw?.trim().toLowerCase();
    for (final style in OverlaySpriteStyle.values) {
      if (style.wireName == norm || style.name == norm) {
        return style;
      }
    }
    return OverlaySpriteStyle.home;
  }
}

/// Modular widget types supported by the OBS overlay canvas.
enum OverlayWidgetType {
  sprite('sprite'),
  counter('counter'),
  odds('odds'),
  timer('timer'),
  phases('phases'),
  dex('dex'),
  gameCutout('gameCutout'),
  camCutout('camCutout'),
  text('text'),
  image('image');

  final String wireName;
  const OverlayWidgetType(this.wireName);

  static OverlayWidgetType fromWireName(String? raw) {
    final norm = raw?.trim().toLowerCase();
    if (norm == 'game' || norm == 'game_cutout' || norm == 'gamecutout') {
      return OverlayWidgetType.gameCutout;
    }
    if (norm == 'cam' || norm == 'facecam' || norm == 'cam_cutout' || norm == 'camcutout') {
      return OverlayWidgetType.camCutout;
    }
    for (final type in OverlayWidgetType.values) {
      if (type.wireName.toLowerCase() == norm || type.name.toLowerCase() == norm) {
        return type;
      }
    }
    return OverlayWidgetType.text;
  }
}

/// Theme & typography settings for an [OverlayProfile].
class OverlayThemeConfig {
  final String preset;
  final String accentColor;
  final String textColor;
  final String mutedColor;
  final String cardBgColor;
  final double cardOpacity;
  final double blurPx;
  final String borderColor;
  final double borderRadius;
  final String fontFamily;
  final OverlaySpriteStyle spriteStyle;
  final bool enableAnimations;
  final bool autoHideOnPause;

  const OverlayThemeConfig({
    this.preset = 'darkGlass',
    this.accentColor = '#7c5cff',
    this.textColor = '#f8fafc',
    this.mutedColor = '#94a3b8',
    this.cardBgColor = '#101420',
    this.cardOpacity = 0.82,
    this.blurPx = 10,
    this.borderColor = 'rgba(255,255,255,0.14)',
    this.borderRadius = 14,
    this.fontFamily = "'Segoe UI', system-ui, -apple-system, sans-serif",
    this.spriteStyle = OverlaySpriteStyle.home,
    this.enableAnimations = true,
    this.autoHideOnPause = false,
  });

  static double _clampFinite(dynamic raw, double fallback, double min, double max) {
    final val = (raw as num?)?.toDouble();
    if (val == null || !val.isFinite) return fallback;
    return val.clamp(min, max).toDouble();
  }

  factory OverlayThemeConfig.fromJson(Map<String, dynamic> json) {
    return OverlayThemeConfig(
      preset: json['preset']?.toString().trim().isNotEmpty == true
          ? json['preset'].toString().trim()
          : 'darkGlass',
      accentColor: _sanitizeCssColor(json['accentColor']?.toString(), '#7c5cff'),
      textColor: _sanitizeCssColor(json['textColor']?.toString(), '#f8fafc'),
      mutedColor: _sanitizeCssColor(json['mutedColor']?.toString(), '#94a3b8'),
      cardBgColor: _sanitizeCssColor(json['cardBgColor']?.toString(), '#101420'),
      cardOpacity: _clampFinite(json['cardOpacity'], 0.82, 0.0, 1.0),
      blurPx: _clampFinite(json['blurPx'], 10.0, 0.0, 40.0),
      borderColor: _sanitizeCssColor(
        json['borderColor']?.toString(),
        'rgba(255,255,255,0.14)',
      ),
      borderRadius: _clampFinite(json['borderRadius'], 14.0, 0.0, 48.0),
      fontFamily: json['fontFamily']?.toString().trim().isNotEmpty == true
          ? json['fontFamily'].toString().trim()
          : "'Segoe UI', system-ui, -apple-system, sans-serif",
      spriteStyle: OverlaySpriteStyle.fromWireName(json['spriteStyle']?.toString()),
      enableAnimations: (json['enableAnimations'] as bool?) ?? true,
      autoHideOnPause: (json['autoHideOnPause'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'preset': preset,
    'accentColor': accentColor,
    'textColor': textColor,
    'mutedColor': mutedColor,
    'cardBgColor': cardBgColor,
    'cardOpacity': cardOpacity,
    'blurPx': blurPx,
    'borderColor': borderColor,
    'borderRadius': borderRadius,
    'fontFamily': fontFamily,
    'spriteStyle': spriteStyle.wireName,
    'enableAnimations': enableAnimations,
    'autoHideOnPause': autoHideOnPause,
  };

  OverlayThemeConfig copyWith({
    String? preset,
    String? accentColor,
    String? textColor,
    String? mutedColor,
    String? cardBgColor,
    double? cardOpacity,
    double? blurPx,
    String? borderColor,
    double? borderRadius,
    String? fontFamily,
    OverlaySpriteStyle? spriteStyle,
    bool? enableAnimations,
    bool? autoHideOnPause,
  }) {
    return OverlayThemeConfig(
      preset: preset ?? this.preset,
      accentColor: accentColor ?? this.accentColor,
      textColor: textColor ?? this.textColor,
      mutedColor: mutedColor ?? this.mutedColor,
      cardBgColor: cardBgColor ?? this.cardBgColor,
      cardOpacity: (cardOpacity ?? this.cardOpacity).clamp(0.0, 1.0).toDouble(),
      blurPx: (blurPx ?? this.blurPx).clamp(0.0, 40.0).toDouble(),
      borderColor: borderColor ?? this.borderColor,
      borderRadius: (borderRadius ?? this.borderRadius).clamp(0.0, 48.0).toDouble(),
      fontFamily: fontFamily ?? this.fontFamily,
      spriteStyle: spriteStyle ?? this.spriteStyle,
      enableAnimations: enableAnimations ?? this.enableAnimations,
      autoHideOnPause: autoHideOnPause ?? this.autoHideOnPause,
    );
  }
}

/// Live alert & animation configuration for an [OverlayProfile].
class OverlayAlertConfig {
  final bool enableCounterBump;
  final bool enablePhaseAlert;
  final bool enableCaughtAlert;
  final int alertDurationMs;

  const OverlayAlertConfig({
    this.enableCounterBump = true,
    this.enablePhaseAlert = true,
    this.enableCaughtAlert = true,
    this.alertDurationMs = 3200,
  });

  factory OverlayAlertConfig.fromJson(Map<String, dynamic> json) {
    final rawDuration = (json['alertDurationMs'] as num?)?.toInt() ?? 3200;
    return OverlayAlertConfig(
      enableCounterBump: (json['enableCounterBump'] as bool?) ?? true,
      enablePhaseAlert: (json['enablePhaseAlert'] as bool?) ?? true,
      enableCaughtAlert: (json['enableCaughtAlert'] as bool?) ?? true,
      alertDurationMs: rawDuration.clamp(800, 15000),
    );
  }

  Map<String, dynamic> toJson() => {
    'enableCounterBump': enableCounterBump,
    'enablePhaseAlert': enablePhaseAlert,
    'enableCaughtAlert': enableCaughtAlert,
    'alertDurationMs': alertDurationMs,
  };

  OverlayAlertConfig copyWith({
    bool? enableCounterBump,
    bool? enablePhaseAlert,
    bool? enableCaughtAlert,
    int? alertDurationMs,
  }) {
    return OverlayAlertConfig(
      enableCounterBump: enableCounterBump ?? this.enableCounterBump,
      enablePhaseAlert: enablePhaseAlert ?? this.enablePhaseAlert,
      enableCaughtAlert: enableCaughtAlert ?? this.enableCaughtAlert,
      alertDurationMs: (alertDurationMs ?? this.alertDurationMs).clamp(800, 15000),
    );
  }
}

/// A single draggable/resizable widget placed on an [OverlayProfile] canvas.
class OverlayWidgetConfig {
  final String id;
  final OverlayWidgetType type;
  final String label;
  final double x;
  final double y;
  final double width;
  final double height;
  final int zIndex;
  final bool visible;
  final String huntBinding; // 'auto' or specific huntId
  final String dexBinding; // 'auto' or specific dexId
  final Map<String, dynamic> options;

  const OverlayWidgetConfig({
    required this.id,
    required this.type,
    required this.label,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.zIndex = 1,
    this.visible = true,
    this.huntBinding = 'auto',
    this.dexBinding = 'auto',
    this.options = const {},
  });

  static double _clampCoord(dynamic raw, double fallback, double min, double max) {
    final v = (raw as num?)?.toDouble();
    if (v == null || !v.isFinite) return fallback;
    return v.clamp(min, max).toDouble();
  }

  factory OverlayWidgetConfig.fromJson(Map<String, dynamic> json) {
    final rawOpts = json['options'];
    final rawId = json['id']?.toString().trim() ?? '';
    return OverlayWidgetConfig(
      id: rawId.isNotEmpty ? rawId : 'w_${DateTime.now().microsecondsSinceEpoch}',
      type: OverlayWidgetType.fromWireName(json['type']?.toString()),
      label: (json['label']?.toString() ?? '').trim(),
      x: _clampCoord(json['x'], 0, 0, 3840),
      y: _clampCoord(json['y'], 0, 0, 3840),
      width: _clampCoord(json['width'], 240, 40, 3840),
      height: _clampCoord(json['height'], 100, 30, 3840),
      zIndex: ((json['zIndex'] as num?)?.toInt() ?? 1).clamp(0, 999),
      visible: (json['visible'] as bool?) ?? true,
      huntBinding: json['huntBinding']?.toString().trim().isNotEmpty == true
          ? json['huntBinding'].toString().trim()
          : 'auto',
      dexBinding: json['dexBinding']?.toString().trim().isNotEmpty == true
          ? json['dexBinding'].toString().trim()
          : 'auto',
      options: rawOpts is Map
          ? Map<String, dynamic>.from(rawOpts)
          : const {},
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.wireName,
    'label': label,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'zIndex': zIndex,
    'visible': visible,
    'huntBinding': huntBinding,
    'dexBinding': dexBinding,
    'options': options,
  };

  OverlayWidgetConfig copyWith({
    String? id,
    OverlayWidgetType? type,
    String? label,
    double? x,
    double? y,
    double? width,
    double? height,
    int? zIndex,
    bool? visible,
    String? huntBinding,
    String? dexBinding,
    Map<String, dynamic>? options,
  }) {
    return OverlayWidgetConfig(
      id: id ?? this.id,
      type: type ?? this.type,
      label: label ?? this.label,
      x: (x ?? this.x).clamp(0, 3840).toDouble(),
      y: (y ?? this.y).clamp(0, 3840).toDouble(),
      width: (width ?? this.width).clamp(40, 3840).toDouble(),
      height: (height ?? this.height).clamp(30, 3840).toDouble(),
      zIndex: (zIndex ?? this.zIndex).clamp(0, 999),
      visible: visible ?? this.visible,
      huntBinding: huntBinding ?? this.huntBinding,
      dexBinding: dexBinding ?? this.dexBinding,
      options: options ?? this.options,
    );
  }
}

/// Complete customizable OBS Browser-Source overlay profile.
class OverlayProfile {
  static const int minCanvasSize = 100;
  static const int maxCanvasSize = 3840;
  static const int maxWidgets = 64;
  static const int maxCustomCssLength = 32768;

  static final RegExp _profileIdPattern = RegExp(r'^[a-z0-9_-]{1,48}$');

  static bool isValidProfileId(String id) => _profileIdPattern.hasMatch(id);

  final String id;
  final String name;
  final int canvasWidth;
  final int canvasHeight;
  final OverlayCanvasMode canvasMode;
  final OverlayThemeConfig theme;
  final List<OverlayWidgetConfig> widgets;
  final String customCss;
  final OverlayAlertConfig alerts;
  final DateTime updatedAt;

  OverlayProfile({
    required this.id,
    required this.name,
    required this.canvasWidth,
    required this.canvasHeight,
    required this.canvasMode,
    this.theme = const OverlayThemeConfig(),
    this.widgets = const [],
    this.customCss = '',
    this.alerts = const OverlayAlertConfig(),
    DateTime? updatedAt,
  }) : updatedAt = (updatedAt ?? DateTime.now()).toUtc();

  factory OverlayProfile.fromJson(Map<String, dynamic> json) {
    final rawId = json['id']?.toString().trim() ?? '';
    final rawName = json['name']?.toString().trim() ?? '';
    final rawWidth = (json['canvasWidth'] as num?)?.toInt() ?? 1920;
    final rawHeight = (json['canvasHeight'] as num?)?.toInt() ?? 1080;
    final rawTheme = json['theme'];
    final rawAlerts = json['alerts'];
    final rawWidgets = json['widgets'];
    final parsedWidgets = <OverlayWidgetConfig>[];
    if (rawWidgets is List) {
      for (final item in rawWidgets) {
        if (parsedWidgets.length >= maxWidgets) break;
        if (item is Map) {
          parsedWidgets.add(
            OverlayWidgetConfig.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    var css = json['customCss']?.toString() ?? '';
    if (css.length > maxCustomCssLength) {
      css = css.substring(0, maxCustomCssLength);
    }

    return OverlayProfile(
      id: rawId,
      name: rawName.isNotEmpty ? rawName : rawId,
      canvasWidth: rawWidth.clamp(minCanvasSize, maxCanvasSize),
      canvasHeight: rawHeight.clamp(minCanvasSize, maxCanvasSize),
      canvasMode: OverlayCanvasMode.fromWireName(json['canvasMode']?.toString()),
      theme: rawTheme is Map
          ? OverlayThemeConfig.fromJson(Map<String, dynamic>.from(rawTheme))
          : const OverlayThemeConfig(),
      widgets: parsedWidgets,
      customCss: css,
      alerts: rawAlerts is Map
          ? OverlayAlertConfig.fromJson(Map<String, dynamic>.from(rawAlerts))
          : const OverlayAlertConfig(),
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'canvasWidth': canvasWidth,
    'canvasHeight': canvasHeight,
    'canvasMode': canvasMode.wireName,
    'theme': theme.toJson(),
    'widgets': widgets.map((w) => w.toJson()).toList(),
    'customCss': customCss,
    'alerts': alerts.toJson(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  OverlayProfile copyWith({
    String? id,
    String? name,
    int? canvasWidth,
    int? canvasHeight,
    OverlayCanvasMode? canvasMode,
    OverlayThemeConfig? theme,
    List<OverlayWidgetConfig>? widgets,
    String? customCss,
    OverlayAlertConfig? alerts,
    DateTime? updatedAt,
  }) {
    final nextWidgets = widgets ?? this.widgets;
    var nextCss = customCss ?? this.customCss;
    if (nextCss.length > maxCustomCssLength) {
      nextCss = nextCss.substring(0, maxCustomCssLength);
    }
    return OverlayProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      canvasWidth: (canvasWidth ?? this.canvasWidth).clamp(minCanvasSize, maxCanvasSize),
      canvasHeight: (canvasHeight ?? this.canvasHeight).clamp(minCanvasSize, maxCanvasSize),
      canvasMode: canvasMode ?? this.canvasMode,
      theme: theme ?? this.theme,
      widgets: nextWidgets.length > maxWidgets
          ? nextWidgets.sublist(0, maxWidgets)
          : List<OverlayWidgetConfig>.from(nextWidgets),
      customCss: nextCss,
      alerts: alerts ?? this.alerts,
      updatedAt: updatedAt ?? DateTime.now().toUtc(),
    );
  }
}

final RegExp _safeColorPattern = RegExp(
  r'^(#[0-9a-fA-F]{3,8}|rgba?\(\s*\d{1,3}\s*,\s*\d{1,3}\s*,\s*\d{1,3}\s*(,\s*(0|1|0?\.\d+)\s*)?\)|transparent)$',
);

String _sanitizeCssColor(String? raw, String fallback) {
  final trimmed = raw?.trim() ?? '';
  if (_safeColorPattern.hasMatch(trimmed)) {
    return trimmed;
  }
  return fallback;
}
