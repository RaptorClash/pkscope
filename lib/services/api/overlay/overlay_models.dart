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
  liveEncounter('liveEncounter'),
  goal('goal'),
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
    if (norm == 'live' || norm == 'live_encounter' || norm == 'liveencounter' || norm == 'focus') {
      return OverlayWidgetType.liveEncounter;
    }
    if (norm == 'goal' || norm == 'milestone') {
      return OverlayWidgetType.goal;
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
  final String canvasBackdrop;
  final String overOddsColor;
  final double cardOpacity;
  final double blurPx;
  final String borderColor;
  final double borderRadius;
  final String fontFamily;
  final OverlaySpriteStyle spriteStyle;
  final bool enableAnimations;
  final bool enableSoundAlerts;
  final bool autoHideOnPause;

  const OverlayThemeConfig({
    this.preset = 'darkGlass',
    this.accentColor = '#7c5cff',
    this.textColor = '#f8fafc',
    this.mutedColor = '#94a3b8',
    this.cardBgColor = '#101420',
    this.canvasBackdrop = 'transparent',
    this.overOddsColor = '#f59e0b',
    this.cardOpacity = 0.82,
    this.blurPx = 10,
    this.borderColor = 'rgba(255,255,255,0.14)',
    this.borderRadius = 14,
    this.fontFamily = "'Segoe UI', system-ui, -apple-system, sans-serif",
    this.spriteStyle = OverlaySpriteStyle.home,
    this.enableAnimations = true,
    this.enableSoundAlerts = false,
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
      canvasBackdrop: _sanitizeCanvasBackdrop(json['canvasBackdrop']?.toString()),
      overOddsColor: _sanitizeCssColor(json['overOddsColor']?.toString(), '#f59e0b'),
      cardOpacity: _clampFinite(json['cardOpacity'], 0.82, 0.0, 1.0),
      blurPx: _clampFinite(json['blurPx'], 10.0, 0.0, 40.0),
      borderColor: _sanitizeCssColor(
        json['borderColor']?.toString(),
        'rgba(255,255,255,0.14)',
      ),
      borderRadius: _clampFinite(json['borderRadius'], 14.0, 0.0, 48.0),
      fontFamily: _sanitizeFontFamily(json['fontFamily']?.toString()),
      spriteStyle: OverlaySpriteStyle.fromWireName(json['spriteStyle']?.toString()),
      enableAnimations: (json['enableAnimations'] as bool?) ?? true,
      enableSoundAlerts: (json['enableSoundAlerts'] as bool?) ?? false,
      autoHideOnPause: (json['autoHideOnPause'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'preset': preset,
    'accentColor': accentColor,
    'textColor': textColor,
    'mutedColor': mutedColor,
    'cardBgColor': cardBgColor,
    'canvasBackdrop': canvasBackdrop,
    'overOddsColor': overOddsColor,
    'cardOpacity': cardOpacity,
    'blurPx': blurPx,
    'borderColor': borderColor,
    'borderRadius': borderRadius,
    'fontFamily': fontFamily,
    'spriteStyle': spriteStyle.wireName,
    'enableAnimations': enableAnimations,
    'enableSoundAlerts': enableSoundAlerts,
    'autoHideOnPause': autoHideOnPause,
  };

  OverlayThemeConfig copyWith({
    String? preset,
    String? accentColor,
    String? textColor,
    String? mutedColor,
    String? cardBgColor,
    String? canvasBackdrop,
    String? overOddsColor,
    double? cardOpacity,
    double? blurPx,
    String? borderColor,
    double? borderRadius,
    String? fontFamily,
    OverlaySpriteStyle? spriteStyle,
    bool? enableAnimations,
    bool? enableSoundAlerts,
    bool? autoHideOnPause,
  }) {
    return OverlayThemeConfig(
      preset: preset ?? this.preset,
      accentColor: _sanitizeCssColor(accentColor ?? this.accentColor, '#7c5cff'),
      textColor: _sanitizeCssColor(textColor ?? this.textColor, '#f8fafc'),
      mutedColor: _sanitizeCssColor(mutedColor ?? this.mutedColor, '#94a3b8'),
      cardBgColor: _sanitizeCssColor(cardBgColor ?? this.cardBgColor, '#101420'),
      canvasBackdrop: _sanitizeCanvasBackdrop(canvasBackdrop ?? this.canvasBackdrop),
      overOddsColor: _sanitizeCssColor(overOddsColor ?? this.overOddsColor, '#f59e0b'),
      cardOpacity: (cardOpacity ?? this.cardOpacity).clamp(0.0, 1.0).toDouble(),
      blurPx: (blurPx ?? this.blurPx).clamp(0.0, 40.0).toDouble(),
      borderColor: _sanitizeCssColor(borderColor ?? this.borderColor, 'rgba(255,255,255,0.14)'),
      borderRadius: (borderRadius ?? this.borderRadius).clamp(0.0, 48.0).toDouble(),
      fontFamily: _sanitizeFontFamily(fontFamily ?? this.fontFamily),
      spriteStyle: spriteStyle ?? this.spriteStyle,
      enableAnimations: enableAnimations ?? this.enableAnimations,
      enableSoundAlerts: enableSoundAlerts ?? this.enableSoundAlerts,
      autoHideOnPause: autoHideOnPause ?? this.autoHideOnPause,
    );
  }
}

/// Live alert & animation configuration for an [OverlayProfile].
class OverlayAlertConfig {
  final bool enableCounterBump;
  final bool enablePhaseAlert;
  final bool enableCaughtAlert;
  final bool enableConfetti;
  final int alertDurationMs;

  const OverlayAlertConfig({
    this.enableCounterBump = true,
    this.enablePhaseAlert = true,
    this.enableCaughtAlert = true,
    this.enableConfetti = true,
    this.alertDurationMs = 3200,
  });

  factory OverlayAlertConfig.fromJson(Map<String, dynamic> json) {
    final rawDuration = (json['alertDurationMs'] as num?)?.toInt() ?? 3200;
    return OverlayAlertConfig(
      enableCounterBump: (json['enableCounterBump'] as bool?) ?? true,
      enablePhaseAlert: (json['enablePhaseAlert'] as bool?) ?? true,
      enableCaughtAlert: (json['enableCaughtAlert'] as bool?) ?? true,
      enableConfetti: (json['enableConfetti'] as bool?) ?? true,
      alertDurationMs: rawDuration.clamp(800, 15000),
    );
  }

  Map<String, dynamic> toJson() => {
    'enableCounterBump': enableCounterBump,
    'enablePhaseAlert': enablePhaseAlert,
    'enableCaughtAlert': enableCaughtAlert,
    'enableConfetti': enableConfetti,
    'alertDurationMs': alertDurationMs,
  };

  OverlayAlertConfig copyWith({
    bool? enableCounterBump,
    bool? enablePhaseAlert,
    bool? enableCaughtAlert,
    bool? enableConfetti,
    int? alertDurationMs,
  }) {
    return OverlayAlertConfig(
      enableCounterBump: enableCounterBump ?? this.enableCounterBump,
      enablePhaseAlert: enablePhaseAlert ?? this.enablePhaseAlert,
      enableCaughtAlert: enableCaughtAlert ?? this.enableCaughtAlert,
      enableConfetti: enableConfetti ?? this.enableConfetti,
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

  static double _clampFiniteValue(double v, double fallback, double min, double max) {
    if (!v.isFinite) return fallback;
    return v.clamp(min, max).toDouble();
  }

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
      x: _clampFiniteValue(x ?? this.x, this.x, 0, 3840),
      y: _clampFiniteValue(y ?? this.y, this.y, 0, 3840),
      width: _clampFiniteValue(width ?? this.width, this.width, 40, 3840),
      height: _clampFiniteValue(height ?? this.height, this.height, 30, 3840),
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
  static const int maxHuntSlots = 4;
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
  final List<String> defaultHuntSlots;
  final String defaultDexId;
  final String language;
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
    List<String> defaultHuntSlots = const ['auto'],
    this.defaultDexId = 'auto',
    this.language = 'auto',
    this.customCss = '',
    this.alerts = const OverlayAlertConfig(),
    DateTime? updatedAt,
  }) : defaultHuntSlots = _sanitizeHuntSlots(defaultHuntSlots),
       updatedAt = (updatedAt ?? DateTime.now()).toUtc();

  static List<String> _sanitizeHuntSlots(List<String> raw) {
    final cleaned = raw
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .take(maxHuntSlots)
        .toList();
    return cleaned.isEmpty ? const ['auto'] : List.unmodifiable(cleaned);
  }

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
    final rawSlots = json['defaultHuntSlots'];
    final parsedSlots = rawSlots is List
        ? rawSlots.map((e) => e.toString()).toList()
        : const <String>['auto'];
    final rawDefaultDex = json['defaultDexId']?.toString().trim() ?? '';
    final rawLang = json['language']?.toString().trim() ?? '';
    final css = sanitizeCustomCss(json['customCss']?.toString());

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
      defaultHuntSlots: parsedSlots,
      defaultDexId: rawDefaultDex.isNotEmpty ? rawDefaultDex : 'auto',
      language: rawLang.isNotEmpty ? rawLang : 'auto',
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
    'defaultHuntSlots': defaultHuntSlots,
    'defaultDexId': defaultDexId,
    'language': language,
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
    List<String>? defaultHuntSlots,
    String? defaultDexId,
    String? language,
    String? customCss,
    OverlayAlertConfig? alerts,
    DateTime? updatedAt,
  }) {
    final nextWidgets = widgets ?? this.widgets;
    final nextCss = sanitizeCustomCss(customCss ?? this.customCss);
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
      defaultHuntSlots: defaultHuntSlots ?? this.defaultHuntSlots,
      defaultDexId: defaultDexId ?? this.defaultDexId,
      language: language ?? this.language,
      customCss: nextCss,
      alerts: alerts ?? this.alerts,
      updatedAt: updatedAt ?? DateTime.now().toUtc(),
    );
  }

  /// Sanitizes user- or import-supplied custom CSS by removing directives that
  /// can trigger external requests or legacy script execution.
  static String sanitizeCustomCss(String? raw) {
    var css = raw ?? '';
    if (css.length > maxCustomCssLength) {
      css = css.substring(0, maxCustomCssLength);
    }
    css = css.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
    css = css.replaceAll(RegExp(r'@import\b[^;]*;?', caseSensitive: false), '');
    css = _stripCssFunctionCalls(css, const ['url', 'image-set', 'expression']);
    css = css.replaceAll(
      RegExp(
        r'(?<![a-zA-Z0-9_-])(behavior|-moz-binding)\s*:[^;{}]*;?',
        caseSensitive: false,
      ),
      '',
    );
    return css.trim();
  }

  static String _stripCssFunctionCalls(String input, List<String> names) {
    final pattern = RegExp(
      '(?<![a-zA-Z0-9_-])(?:${names.join('|')})\\s*\\(',
      caseSensitive: false,
    );
    final out = StringBuffer();
    var cursor = 0;
    while (cursor < input.length) {
      final match = pattern.firstMatch(input.substring(cursor));
      if (match == null) {
        out.write(input.substring(cursor));
        break;
      }
      final start = cursor + match.start;
      out.write(input.substring(cursor, start));
      var i = cursor + match.end;
      var depth = 1;
      String? quote;
      while (i < input.length && depth > 0) {
        final ch = input[i];
        if (quote != null) {
          if (ch == r'\' && i + 1 < input.length) {
            i += 2;
            continue;
          }
          if (ch == quote) {
            quote = null;
          }
        } else if (ch == '"' || ch == "'") {
          quote = ch;
        } else if (ch == '(') {
          depth++;
        } else if (ch == ')') {
          depth--;
        }
        i++;
      }
      cursor = i;
    }
    return out.toString();
  }
}

final RegExp _safeColorPattern = RegExp(
  r'^(#[0-9a-fA-F]{3,8}|rgba?\(\s*\d{1,3}\s*,\s*\d{1,3}\s*,\s*\d{1,3}\s*(,\s*(0|1|0?\.\d+)\s*)?\)|transparent)$',
);

final RegExp _safeGradientPattern = RegExp(
  r'^(linear|radial)-gradient\([a-zA-Z0-9\s,#.%()-]+\)$',
);

String _sanitizeCssColor(String? raw, String fallback) {
  final trimmed = raw?.trim() ?? '';
  if (_safeColorPattern.hasMatch(trimmed)) {
    return trimmed;
  }
  return fallback;
}

String _sanitizeCanvasBackdrop(String? raw) {
  final trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty || trimmed == 'transparent') return 'transparent';
  if (_safeColorPattern.hasMatch(trimmed)) return trimmed;
  if (_safeGradientPattern.hasMatch(trimmed) && !trimmed.contains('url(')) {
    return trimmed;
  }
  return 'transparent';
}

String _sanitizeFontFamily(String? raw) {
  const fallback = "'Segoe UI', system-ui, -apple-system, sans-serif";
  final trimmed = raw?.trim() ?? '';
  if (trimmed.isEmpty) return fallback;
  final cleaned = trimmed.replaceAll(RegExp(r'[\r\n;{}<>]'), '').trim();
  if (cleaned.isEmpty) return fallback;
  return cleaned.length > 120 ? cleaned.substring(0, 120) : cleaned;
}
