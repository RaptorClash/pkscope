import 'dart:convert';
import 'package:material_ui/material_ui.dart';

/// Semantic UI color tokens editable independently for light and dark themes.
enum ThemeColorToken {
  primary,
  onPrimary,
  secondary,
  tertiary,
  scaffoldBackground,
  surface,
  appBarBackground,
  onSurface,
  outline,
  error,
  primaryButton,
  fab,
  activeToggle,
  progressBar,
  selectedChip;

  String get jsonKey => name;
}

/// Optional game-status color tokens editable inside the Advanced Theme Studio.
enum SemanticColorToken {
  caught,
  shiny,
  alpha;

  String get jsonKey => name;
}

/// Supported Material 3 dynamic scheme variants stored as portable strings.
enum AppSchemeVariant {
  tonalSpot('tonalSpot', DynamicSchemeVariant.tonalSpot),
  vibrant('vibrant', DynamicSchemeVariant.vibrant),
  expressive('expressive', DynamicSchemeVariant.expressive),
  monochrome('monochrome', DynamicSchemeVariant.monochrome);

  final String key;
  final DynamicSchemeVariant m3Variant;

  const AppSchemeVariant(this.key, this.m3Variant);

  static AppSchemeVariant fromKey(String? raw) {
    for (final v in values) {
      if (v.key == raw) return v;
    }
    return AppSchemeVariant.tonalSpot;
  }

  static AppSchemeVariant fromM3(DynamicSchemeVariant variant) {
    for (final v in values) {
      if (v.m3Variant == variant) return v;
    }
    return AppSchemeVariant.tonalSpot;
  }
}

/// Optional ARGB overrides for one brightness mode.
///
/// Any `null` value indicates automatic harmonization derived from the seed
/// color and background.
class ThemePaletteOverrides {
  final int? primary;
  final int? onPrimary;
  final int? secondary;
  final int? tertiary;
  final int? scaffoldBackground;
  final int? surface;
  final int? appBarBackground;
  final int? onSurface;
  final int? outline;
  final int? error;
  final int? primaryButton;
  final int? fab;
  final int? activeToggle;
  final int? progressBar;
  final int? selectedChip;

  const ThemePaletteOverrides({
    this.primary,
    this.onPrimary,
    this.secondary,
    this.tertiary,
    this.scaffoldBackground,
    this.surface,
    this.appBarBackground,
    this.onSurface,
    this.outline,
    this.error,
    this.primaryButton,
    this.fab,
    this.activeToggle,
    this.progressBar,
    this.selectedChip,
  });

  bool get isEmpty =>
      primary == null &&
      onPrimary == null &&
      secondary == null &&
      tertiary == null &&
      scaffoldBackground == null &&
      surface == null &&
      appBarBackground == null &&
      onSurface == null &&
      outline == null &&
      error == null &&
      primaryButton == null &&
      fab == null &&
      activeToggle == null &&
      progressBar == null &&
      selectedChip == null;

  int? valueFor(ThemeColorToken token) => switch (token) {
    ThemeColorToken.primary => primary,
    ThemeColorToken.onPrimary => onPrimary,
    ThemeColorToken.secondary => secondary,
    ThemeColorToken.tertiary => tertiary,
    ThemeColorToken.scaffoldBackground => scaffoldBackground,
    ThemeColorToken.surface => surface,
    ThemeColorToken.appBarBackground => appBarBackground,
    ThemeColorToken.onSurface => onSurface,
    ThemeColorToken.outline => outline,
    ThemeColorToken.error => error,
    ThemeColorToken.primaryButton => primaryButton,
    ThemeColorToken.fab => fab,
    ThemeColorToken.activeToggle => activeToggle,
    ThemeColorToken.progressBar => progressBar,
    ThemeColorToken.selectedChip => selectedChip,
  };

  ThemePaletteOverrides copyWithToken(ThemeColorToken token, int? argb) {
    return ThemePaletteOverrides(
      primary: token == ThemeColorToken.primary ? argb : primary,
      onPrimary: token == ThemeColorToken.onPrimary ? argb : onPrimary,
      secondary: token == ThemeColorToken.secondary ? argb : secondary,
      tertiary: token == ThemeColorToken.tertiary ? argb : tertiary,
      scaffoldBackground: token == ThemeColorToken.scaffoldBackground
          ? argb
          : scaffoldBackground,
      surface: token == ThemeColorToken.surface ? argb : surface,
      appBarBackground: token == ThemeColorToken.appBarBackground
          ? argb
          : appBarBackground,
      onSurface: token == ThemeColorToken.onSurface ? argb : onSurface,
      outline: token == ThemeColorToken.outline ? argb : outline,
      error: token == ThemeColorToken.error ? argb : error,
      primaryButton:
          token == ThemeColorToken.primaryButton ? argb : primaryButton,
      fab: token == ThemeColorToken.fab ? argb : fab,
      activeToggle:
          token == ThemeColorToken.activeToggle ? argb : activeToggle,
      progressBar: token == ThemeColorToken.progressBar ? argb : progressBar,
      selectedChip:
          token == ThemeColorToken.selectedChip ? argb : selectedChip,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    for (final token in ThemeColorToken.values) {
      final v = valueFor(token);
      if (v != null) {
        map[token.jsonKey] = v;
      }
    }
    return map;
  }

  factory ThemePaletteOverrides.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ThemePaletteOverrides();
    int? readInt(String key) {
      final raw = json[key];
      if (raw is int) return raw & 0xFFFFFFFF;
      return null;
    }

    return ThemePaletteOverrides(
      primary: readInt('primary'),
      onPrimary: readInt('onPrimary'),
      secondary: readInt('secondary'),
      tertiary: readInt('tertiary'),
      scaffoldBackground: readInt('scaffoldBackground'),
      surface: readInt('surface'),
      appBarBackground: readInt('appBarBackground'),
      onSurface: readInt('onSurface'),
      outline: readInt('outline'),
      error: readInt('error'),
      primaryButton: readInt('primaryButton'),
      fab: readInt('fab'),
      activeToggle: readInt('activeToggle'),
      progressBar: readInt('progressBar'),
      selectedChip: readInt('selectedChip'),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ThemePaletteOverrides &&
            other.primary == primary &&
            other.onPrimary == onPrimary &&
            other.secondary == secondary &&
            other.tertiary == tertiary &&
            other.scaffoldBackground == scaffoldBackground &&
            other.surface == surface &&
            other.appBarBackground == appBarBackground &&
            other.onSurface == onSurface &&
            other.outline == outline &&
            other.error == error &&
            other.primaryButton == primaryButton &&
            other.fab == fab &&
            other.activeToggle == activeToggle &&
            other.progressBar == progressBar &&
            other.selectedChip == selectedChip;
  }

  @override
  int get hashCode => Object.hash(
    primary,
    onPrimary,
    secondary,
    tertiary,
    scaffoldBackground,
    surface,
    appBarBackground,
    onSurface,
    outline,
    error,
    primaryButton,
    fab,
    activeToggle,
    progressBar,
    selectedChip,
  );
}

/// Optional ARGB overrides for Pokémon game-status indicators.
class SemanticColorOverrides {
  final int? caught;
  final int? shiny;
  final int? alpha;

  const SemanticColorOverrides({this.caught, this.shiny, this.alpha});

  bool get isEmpty => caught == null && shiny == null && alpha == null;

  int? valueFor(SemanticColorToken token) => switch (token) {
    SemanticColorToken.caught => caught,
    SemanticColorToken.shiny => shiny,
    SemanticColorToken.alpha => alpha,
  };

  SemanticColorOverrides copyWithToken(SemanticColorToken token, int? argb) {
    return SemanticColorOverrides(
      caught: token == SemanticColorToken.caught ? argb : caught,
      shiny: token == SemanticColorToken.shiny ? argb : shiny,
      alpha: token == SemanticColorToken.alpha ? argb : alpha,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    if (caught != null) map['caught'] = caught;
    if (shiny != null) map['shiny'] = shiny;
    if (alpha != null) map['alpha'] = alpha;
    return map;
  }

  factory SemanticColorOverrides.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SemanticColorOverrides();
    int? readInt(String key) {
      final raw = json[key];
      if (raw is int) return raw & 0xFFFFFFFF;
      return null;
    }

    return SemanticColorOverrides(
      caught: readInt('caught'),
      shiny: readInt('shiny'),
      alpha: readInt('alpha'),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is SemanticColorOverrides &&
            other.caught == caught &&
            other.shiny == shiny &&
            other.alpha == alpha;
  }

  @override
  int get hashCode => Object.hash(caught, shiny, alpha);
}

/// A named theme preset (built-in or user-created & cloud-synced).
class CustomThemePreset {
  final String id;
  final String name;
  final String updatedAt;
  final bool isDeleted;
  final ThemePaletteOverrides light;
  final ThemePaletteOverrides dark;
  final SemanticColorOverrides semantic;
  final String schemeVariant;
  final double contrastLevel;
  final bool builtIn;

  const CustomThemePreset({
    required this.id,
    required this.name,
    required this.updatedAt,
    this.isDeleted = false,
    this.light = const ThemePaletteOverrides(),
    this.dark = const ThemePaletteOverrides(),
    this.semantic = const SemanticColorOverrides(),
    this.schemeVariant = 'tonalSpot',
    this.contrastLevel = 0.0,
    this.builtIn = false,
  });

  CustomThemePreset copyWith({
    String? id,
    String? name,
    String? updatedAt,
    bool? isDeleted,
    ThemePaletteOverrides? light,
    ThemePaletteOverrides? dark,
    SemanticColorOverrides? semantic,
    String? schemeVariant,
    double? contrastLevel,
    bool? builtIn,
  }) {
    return CustomThemePreset(
      id: id ?? this.id,
      name: name ?? this.name,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      light: light ?? this.light,
      dark: dark ?? this.dark,
      semantic: semantic ?? this.semantic,
      schemeVariant: schemeVariant ?? this.schemeVariant,
      contrastLevel: contrastLevel ?? this.contrastLevel,
      builtIn: builtIn ?? this.builtIn,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'updatedAt': updatedAt,
    'isDeleted': isDeleted,
    'light': light.toJson(),
    'dark': dark.toJson(),
    'semantic': semantic.toJson(),
    'schemeVariant': AppSchemeVariant.fromKey(schemeVariant).key,
    'contrastLevel': contrastLevel.clamp(0.0, 1.0),
  };

  factory CustomThemePreset.fromJson(Map<String, dynamic> json) {
    final idRaw = json['id'];
    final nameRaw = json['name'];
    final updatedRaw = json['updatedAt'];
    final variantRaw = json['schemeVariant'];
    final contrastRaw = json['contrastLevel'];

    final id = (idRaw is String && idRaw.trim().isNotEmpty)
        ? idRaw.trim()
        : 'custom_${DateTime.now().toUtc().microsecondsSinceEpoch}';
    final name = (nameRaw is String && nameRaw.trim().isNotEmpty)
        ? nameRaw.trim()
        : 'Custom Theme';
    final updatedAt = (updatedRaw is String && updatedRaw.trim().isNotEmpty)
        ? updatedRaw.trim()
        : DateTime.now().toUtc().toIso8601String();
    final contrast = contrastRaw is num
        ? contrastRaw.toDouble().clamp(0.0, 1.0)
        : 0.0;

    return CustomThemePreset(
      id: id,
      name: name,
      updatedAt: updatedAt,
      isDeleted: json['isDeleted'] == true,
      light: ThemePaletteOverrides.fromJson(
        json['light'] is Map<String, dynamic>
            ? json['light'] as Map<String, dynamic>
            : (json['light'] is Map
                  ? Map<String, dynamic>.from(json['light'] as Map)
                  : null),
      ),
      dark: ThemePaletteOverrides.fromJson(
        json['dark'] is Map<String, dynamic>
            ? json['dark'] as Map<String, dynamic>
            : (json['dark'] is Map
                  ? Map<String, dynamic>.from(json['dark'] as Map)
                  : null),
      ),
      semantic: SemanticColorOverrides.fromJson(
        json['semantic'] is Map<String, dynamic>
            ? json['semantic'] as Map<String, dynamic>
            : (json['semantic'] is Map
                  ? Map<String, dynamic>.from(json['semantic'] as Map)
                  : null),
      ),
      schemeVariant: AppSchemeVariant.fromKey(
        variantRaw is String ? variantRaw : null,
      ).key,
      contrastLevel: contrast,
      builtIn: false,
    );
  }
}

/// Curated 1-click theme presets shipped with PKScope.
abstract final class BuiltInThemePresets {
  static const String _baseTime = '2026-01-01T00:00:00.000Z';

  static const List<CustomThemePreset> all = [
    CustomThemePreset(
      id: 'masterball',
      name: 'Masterball',
      updatedAt: _baseTime,
      builtIn: true,
      light: ThemePaletteOverrides(
        primary: 0xFF7E57C2,
        scaffoldBackground: 0xFFF7F7F8,
      ),
      dark: ThemePaletteOverrides(
        primary: 0xFF9575CD,
        scaffoldBackground: 0xFF121212,
      ),
    ),
    CustomThemePreset(
      id: 'pokeball',
      name: 'Pokéball Classic',
      updatedAt: _baseTime,
      builtIn: true,
      light: ThemePaletteOverrides(
        primary: 0xFFE53935,
        scaffoldBackground: 0xFFF7F7F8,
      ),
      dark: ThemePaletteOverrides(
        primary: 0xFFEF5350,
        scaffoldBackground: 0xFF141213,
      ),
    ),
    CustomThemePreset(
      id: 'amoled',
      name: 'AMOLED Stealth',
      updatedAt: _baseTime,
      builtIn: true,
      light: ThemePaletteOverrides(
        primary: 0xFF00838F,
        scaffoldBackground: 0xFFF2F7F8,
      ),
      dark: ThemePaletteOverrides(
        primary: 0xFF26C6DA,
        scaffoldBackground: 0xFF000000,
        surface: 0xFF0A0A0E,
        appBarBackground: 0xFF050507,
        outline: 0xFF22242C,
      ),
    ),
    CustomThemePreset(
      id: 'rotom',
      name: 'Rotom Plasma',
      updatedAt: _baseTime,
      builtIn: true,
      light: ThemePaletteOverrides(
        primary: 0xFFE65100,
        scaffoldBackground: 0xFFFFF8F3,
      ),
      dark: ThemePaletteOverrides(
        primary: 0xFFFF7043,
        secondary: 0xFF38BDF8,
        scaffoldBackground: 0xFF0F172A,
        surface: 0xFF1A2438,
        appBarBackground: 0xFF0F172A,
      ),
    ),
    CustomThemePreset(
      id: 'emerald',
      name: 'Emerald Forest',
      updatedAt: _baseTime,
      builtIn: true,
      light: ThemePaletteOverrides(
        primary: 0xFF2E7D32,
        scaffoldBackground: 0xFFF3F8F4,
      ),
      dark: ThemePaletteOverrides(
        primary: 0xFF43A047,
        scaffoldBackground: 0xFF0D1512,
        surface: 0xFF15221D,
        appBarBackground: 0xFF0F1A16,
      ),
    ),
    CustomThemePreset(
      id: 'ocean',
      name: 'Sapphire Ocean',
      updatedAt: _baseTime,
      builtIn: true,
      light: ThemePaletteOverrides(
        primary: 0xFF1E88E5,
        scaffoldBackground: 0xFFF0F6FC,
      ),
      dark: ThemePaletteOverrides(
        primary: 0xFF42A5F5,
        scaffoldBackground: 0xFF0D1624,
        surface: 0xFF152236,
        appBarBackground: 0xFF0E1929,
      ),
    ),
  ];

  static CustomThemePreset? findById(String? id) {
    if (id == null) return null;
    for (final preset in all) {
      if (preset.id == id) return preset;
    }
    return null;
  }
}

/// Encodes and decodes portable theme share codes (`pktheme1:<base64url>` or raw JSON).
abstract final class ThemeShareCodec {
  static const String prefix = 'pktheme1:';
  static const int currentSchemaVersion = 1;

  static Map<String, dynamic> _toShareMap(CustomThemePreset preset) => {
    'v': currentSchemaVersion,
    'name': preset.name,
    'light': preset.light.toJson(),
    'dark': preset.dark.toJson(),
    'semantic': preset.semantic.toJson(),
    'schemeVariant': AppSchemeVariant.fromKey(preset.schemeVariant).key,
    'contrastLevel': preset.contrastLevel.clamp(0.0, 1.0),
  };

  static String encodePresetJson(CustomThemePreset preset) {
    return jsonEncode(_toShareMap(preset));
  }

  static String encodePreset(CustomThemePreset preset) {
    final jsonStr = encodePresetJson(preset);
    final encoded = base64Url.encode(utf8.encode(jsonStr)).replaceAll('=', '');
    return '$prefix$encoded';
  }

  static CustomThemePreset decodePreset(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Theme share code is empty.');
    }

    String jsonStr;
    if (trimmed.startsWith('pktheme')) {
      if (!trimmed.startsWith(prefix)) {
        throw const FormatException('Unsupported theme share code version.');
      }
      final payload = trimmed.substring(prefix.length).trim();
      if (payload.isEmpty) {
        throw const FormatException('Theme share code payload is empty.');
      }
      final padded = payload.padRight(
        payload.length + ((4 - payload.length % 4) % 4),
        '=',
      );
      try {
        jsonStr = utf8.decode(base64Url.decode(padded));
      } catch (_) {
        throw const FormatException('Invalid base64url theme payload.');
      }
    } else {
      jsonStr = trimmed;
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(jsonStr);
    } catch (_) {
      throw const FormatException('Invalid JSON in theme share payload.');
    }

    if (decoded is! Map) {
      throw const FormatException('Theme share payload must be a JSON object.');
    }
    final map = Map<String, dynamic>.from(decoded);
    final version = map['v'];
    if (version is int && version != currentSchemaVersion) {
      throw FormatException('Unsupported theme schema version: $version');
    }
    final name = map['name'];
    if (name is! String || name.trim().isEmpty) {
      throw const FormatException('Theme share payload is missing a valid name.');
    }

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final uniqueId = 'custom_${DateTime.now().toUtc().microsecondsSinceEpoch}';
    return CustomThemePreset.fromJson({
      ...map,
      'id': uniqueId,
      'name': name.trim(),
      'updatedAt': nowIso,
      'isDeleted': false,
    });
  }
}

/// Parses and formats HEX (`#RGB`, `#RRGGBB`, `#AARRGGBB`) and `rgb()`/`rgba()` color strings.
abstract final class ColorInputParser {
  static final RegExp _hexRegex = RegExp(r'^#?([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$');
  static final RegExp _rgbRegex = RegExp(
    r'^rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})(?:\s*,\s*([0-9]*\.?[0-9]+))?\s*\)$',
    caseSensitive: false,
  );

  static Color? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final hexMatch = _hexRegex.firstMatch(trimmed);
    if (hexMatch != null) {
      var hex = hexMatch.group(1)!;
      if (hex.length == 3) {
        hex = '${hex[0]}${hex[0]}${hex[1]}${hex[1]}${hex[2]}${hex[2]}';
      }
      if (hex.length == 6) {
        hex = 'FF$hex';
      }
      final val = int.tryParse(hex, radix: 16);
      if (val == null) return null;
      return Color(val);
    }

    final rgbMatch = _rgbRegex.firstMatch(trimmed);
    if (rgbMatch != null) {
      final r = int.tryParse(rgbMatch.group(1)!);
      final g = int.tryParse(rgbMatch.group(2)!);
      final b = int.tryParse(rgbMatch.group(3)!);
      final aRaw = rgbMatch.group(4);
      final a = aRaw == null ? 1.0 : double.tryParse(aRaw);

      if (r == null || g == null || b == null || a == null) return null;
      if (r < 0 || r > 255 || g < 0 || g > 255 || b < 0 || b > 255) {
        return null;
      }
      if (a < 0.0 || a > 1.0) return null;

      return Color.fromARGB((a * 255).round().clamp(0, 255), r, g, b);
    }

    return null;
  }

  static String toHex(Color color, {bool includeAlpha = false}) {
    final argb = color.toARGB32();
    final hex = argb.toRadixString(16).padLeft(8, '0').toUpperCase();
    return includeAlpha ? '#$hex' : '#${hex.substring(2)}';
  }

  static String toRgba(Color color) {
    final r = (color.r * 255).round().clamp(0, 255);
    final g = (color.g * 255).round().clamp(0, 255);
    final b = (color.b * 255).round().clamp(0, 255);
    final a = color.a.toStringAsFixed(2);
    return 'rgba($r, $g, $b, $a)';
  }
}
