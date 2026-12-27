import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../i18n/strings.g.dart';
import '../models/app_theme_models.dart';
import '../theme/pkscope_theme_builder.dart';
import '../utils/notification_helper.dart';

/// Manages active theme overrides, custom color swatches, named presets,
/// Material 3 scheme variant/contrast, and Google Drive theme sync state.
class ThemeProvider extends ChangeNotifier {
  static const Color defaultLightPrimary = PkScopeThemeBuilder.defaultLightPrimary;
  static const Color defaultDarkPrimary = PkScopeThemeBuilder.defaultDarkPrimary;
  static const Color defaultLightBg = PkScopeThemeBuilder.defaultLightBg;
  static const Color defaultDarkBg = PkScopeThemeBuilder.defaultDarkBg;

  static const String _keyLightOverrides = 'themeLightOverrides';
  static const String _keyDarkOverrides = 'themeDarkOverrides';
  static const String _keySemanticOverrides = 'themeSemanticOverrides';
  static const String _keySchemeVariant = 'themeSchemeVariant';
  static const String _keyContrastLevel = 'themeContrastLevel';
  static const String _keyActivePresetId = 'themeActivePresetId';
  static const String _keyActiveThemeUpdatedAt = 'themeActiveUpdatedAt';
  static const String _keyCustomPresets = 'themeCustomPresets';
  static const String _keyCustomAccentColors = 'customAccentColors';
  static const String _keyCustomBgColors = 'customBackgroundColors';

  ThemePaletteOverrides _lightOverrides = const ThemePaletteOverrides();
  ThemePaletteOverrides _darkOverrides = const ThemePaletteOverrides();
  SemanticColorOverrides _semanticOverrides = const SemanticColorOverrides();
  AppSchemeVariant _schemeVariant = AppSchemeVariant.tonalSpot;
  double _contrastLevel = 0.0;
  String? _activePresetId;
  String _activeThemeUpdatedAt = '1970-01-01T00:00:00.000Z';

  List<Color> _customAccentColors = [];
  List<Color> _customBackgroundColors = [];
  List<CustomThemePreset> _customPresets = [];

  /// Optional callback fired whenever active theme or preset state changes
  /// (wired in `main.dart` to trigger debounced Google Drive auto-upload).
  VoidCallback? onThemeMutation;

  late final Future<void> _initFuture;
  bool _isInitialized = false;

  Future<void> get initialized => _initFuture;
  bool get isInitialized => _isInitialized;

  ThemeProvider() {
    _initFuture = _loadPreferences();
  }

  // Backward-compatible core getters
  Color get lightPrimaryColor =>
      Color(_lightOverrides.primary ?? defaultLightPrimary.toARGB32());
  Color get darkPrimaryColor =>
      Color(_darkOverrides.primary ?? defaultDarkPrimary.toARGB32());
  Color get lightBackgroundColor =>
      Color(_lightOverrides.scaffoldBackground ?? defaultLightBg.toARGB32());
  Color get darkBackgroundColor =>
      Color(_darkOverrides.scaffoldBackground ?? defaultDarkBg.toARGB32());

  /// Combined legacy custom color list (accent + background, deduplicated).
  List<Color> get customColors {
    final seen = <int>{};
    final result = <Color>[];
    for (final c in [..._customAccentColors, ..._customBackgroundColors]) {
      if (seen.add(c.toARGB32())) result.add(c);
    }
    return List.unmodifiable(result);
  }

  List<Color> get customAccentColors => List.unmodifiable(_customAccentColors);
  List<Color> get customBackgroundColors =>
      List.unmodifiable(_customBackgroundColors);

  ThemePaletteOverrides get lightOverrides => _lightOverrides;
  ThemePaletteOverrides get darkOverrides => _darkOverrides;
  SemanticColorOverrides get semanticOverrides => _semanticOverrides;
  AppSchemeVariant get schemeVariant => _schemeVariant;
  double get contrastLevel => _contrastLevel;
  String? get activePresetId => _activePresetId;
  String get activeThemeUpdatedAt => _activeThemeUpdatedAt;

  /// Non-deleted user-created presets sorted by name.
  List<CustomThemePreset> get activePresets {
    final list = _customPresets.where((p) => !p.isDeleted).toList();
    return List.unmodifiable(list);
  }

  /// All user-created presets including deleted tombstones for cloud sync.
  List<CustomThemePreset> get allPresetsIncludingDeleted =>
      List.unmodifiable(_customPresets);

  ThemePaletteOverrides overridesFor(bool isDarkMode) =>
      isDarkMode ? _darkOverrides : _lightOverrides;

  ThemeData buildThemeData(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return PkScopeThemeBuilder.buildThemeData(
      brightness: brightness,
      overrides: isDark ? _darkOverrides : _lightOverrides,
      semantic: _semanticOverrides,
      variant: _schemeVariant.m3Variant,
      contrastLevel: _contrastLevel,
    );
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // 1. Load structured overrides if present
      final lightRaw = prefs.getString(_keyLightOverrides);
      final darkRaw = prefs.getString(_keyDarkOverrides);
      final semRaw = prefs.getString(_keySemanticOverrides);

      if (lightRaw != null) {
        _lightOverrides = ThemePaletteOverrides.fromJson(
          _safeDecodeMap(lightRaw),
        );
      }
      if (darkRaw != null) {
        _darkOverrides = ThemePaletteOverrides.fromJson(
          _safeDecodeMap(darkRaw),
        );
      }
      if (semRaw != null) {
        _semanticOverrides = SemanticColorOverrides.fromJson(
          _safeDecodeMap(semRaw),
        );
      }

      // 2. Fallback / migrate legacy individual keys
      if (lightRaw == null) {
        final legacyLightPrimary = prefs.getInt('lightPrimary');
        final legacyLightBg = prefs.getInt('lightBg');
        _lightOverrides = ThemePaletteOverrides(
          primary: legacyLightPrimary,
          scaffoldBackground: legacyLightBg,
        );
      }
      if (darkRaw == null) {
        final legacyDarkPrimary = prefs.getInt('darkPrimary');
        final legacyDarkBg = prefs.getInt('darkBg');
        _darkOverrides = ThemePaletteOverrides(
          primary: legacyDarkPrimary,
          scaffoldBackground: legacyDarkBg,
        );
      }

      // 3. Variant, contrast & preset metadata
      _schemeVariant = AppSchemeVariant.fromKey(
        prefs.getString(_keySchemeVariant),
      );
      _contrastLevel = (prefs.getDouble(_keyContrastLevel) ?? 0.0).clamp(
        0.0,
        1.0,
      );
      _activePresetId = prefs.getString(_keyActivePresetId);
      _activeThemeUpdatedAt =
          prefs.getString(_keyActiveThemeUpdatedAt) ?? _activeThemeUpdatedAt;

      // 4. Separate custom color lists + legacy customColors migration
      final accentStrings = prefs.getStringList(_keyCustomAccentColors);
      final bgStrings = prefs.getStringList(_keyCustomBgColors);
      if (accentStrings != null) {
        _customAccentColors = _parseColorList(accentStrings);
      } else if (prefs.containsKey('customColors')) {
        _customAccentColors = _parseColorList(
          prefs.getStringList('customColors') ?? const [],
        );
      }
      if (bgStrings != null) {
        _customBackgroundColors = _parseColorList(bgStrings);
      }

      // 5. Load named custom presets
      final presetsRaw = prefs.getString(_keyCustomPresets);
      if (presetsRaw != null) {
        try {
          final decoded = jsonDecode(presetsRaw);
          if (decoded is List) {
            _customPresets = decoded
                .whereType<Map>()
                .map((m) => CustomThemePreset.fromJson(
                  Map<String, dynamic>.from(m),
                ))
                .toList();
          }
        } catch (_) {
          _customPresets = [];
        }
      }
    } catch (e) {
      NotificationHelper.showError('${t.error_load_prefs} $e');
    } finally {
      _isInitialized = true;
      notifyListeners();
    }
  }

  Map<String, dynamic>? _safeDecodeMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  List<Color> _parseColorList(List<String> raw) {
    final result = <Color>[];
    for (final s in raw) {
      final parsed = int.tryParse(s);
      if (parsed != null) result.add(Color(parsed));
    }
    return result;
  }

  String _nowIso() => DateTime.now().toUtc().toIso8601String();

  Future<void> _persistActiveTheme({bool fireMutation = true}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyLightOverrides,
      jsonEncode(_lightOverrides.toJson()),
    );
    await prefs.setString(
      _keyDarkOverrides,
      jsonEncode(_darkOverrides.toJson()),
    );
    await prefs.setString(
      _keySemanticOverrides,
      jsonEncode(_semanticOverrides.toJson()),
    );
    await prefs.setString(_keySchemeVariant, _schemeVariant.key);
    await prefs.setDouble(_keyContrastLevel, _contrastLevel);
    if (_activePresetId != null) {
      await prefs.setString(_keyActivePresetId, _activePresetId!);
    } else {
      await prefs.remove(_keyActivePresetId);
    }
    await prefs.setString(_keyActiveThemeUpdatedAt, _activeThemeUpdatedAt);

    // Keep legacy keys in sync for downgrade safety
    if (_lightOverrides.primary != null) {
      await prefs.setInt('lightPrimary', _lightOverrides.primary!);
    } else {
      await prefs.remove('lightPrimary');
    }
    if (_darkOverrides.primary != null) {
      await prefs.setInt('darkPrimary', _darkOverrides.primary!);
    } else {
      await prefs.remove('darkPrimary');
    }
    if (_lightOverrides.scaffoldBackground != null) {
      await prefs.setInt('lightBg', _lightOverrides.scaffoldBackground!);
    } else {
      await prefs.remove('lightBg');
    }
    if (_darkOverrides.scaffoldBackground != null) {
      await prefs.setInt('darkBg', _darkOverrides.scaffoldBackground!);
    } else {
      await prefs.remove('darkBg');
    }

    if (fireMutation) {
      onThemeMutation?.call();
    }
  }

  Future<void> _persistCustomColors() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _keyCustomAccentColors,
      _customAccentColors.map((c) => c.toARGB32().toString()).toList(),
    );
    await prefs.setStringList(
      _keyCustomBgColors,
      _customBackgroundColors.map((c) => c.toARGB32().toString()).toList(),
    );
    await prefs.setStringList(
      'customColors',
      customColors.map((c) => c.toARGB32().toString()).toList(),
    );
  }

  Future<void> _persistCustomPresets({bool fireMutation = true}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyCustomPresets,
      jsonEncode(_customPresets.map((p) => p.toJson()).toList()),
    );
    if (fireMutation) {
      onThemeMutation?.call();
    }
  }

  Future<void> updateThemeColor(Color newColor, bool isDarkMode) async {
    try {
      await setTokenOverride(
        isDarkMode: isDarkMode,
        token: ThemeColorToken.primary,
        color: newColor,
      );
    } catch (e) {
      NotificationHelper.showError('${t.error_update_theme_color} $e');
    }
  }

  Future<void> updateBackgroundColor(Color newColor, bool isDarkMode) async {
    await _initFuture;
    try {
      final argb = newColor.toARGB32();
      if (isDarkMode) {
        // Clear surface/appBar overrides so they harmonize cleanly with new bg
        _darkOverrides = _darkOverrides
            .copyWithToken(ThemeColorToken.scaffoldBackground, argb)
            .copyWithToken(ThemeColorToken.surface, null)
            .copyWithToken(ThemeColorToken.appBarBackground, null);
      } else {
        _lightOverrides = _lightOverrides
            .copyWithToken(ThemeColorToken.scaffoldBackground, argb)
            .copyWithToken(ThemeColorToken.surface, null)
            .copyWithToken(ThemeColorToken.appBarBackground, null);
      }
      _activePresetId = null;
      _activeThemeUpdatedAt = _nowIso();
      notifyListeners();
      await _persistActiveTheme();
    } catch (e) {
      NotificationHelper.showError('${t.error_update_background_color} $e');
    }
  }

  Future<void> setTokenOverride({
    required bool isDarkMode,
    required ThemeColorToken token,
    required Color? color,
  }) async {
    await _initFuture;
    final argb = color?.toARGB32();
    if (isDarkMode) {
      _darkOverrides = _darkOverrides.copyWithToken(token, argb);
    } else {
      _lightOverrides = _lightOverrides.copyWithToken(token, argb);
    }
    _activePresetId = null;
    _activeThemeUpdatedAt = _nowIso();
    notifyListeners();
    await _persistActiveTheme();
  }

  Future<void> setSemanticOverride(
    SemanticColorToken token,
    Color? color,
  ) async {
    await _initFuture;
    _semanticOverrides = _semanticOverrides.copyWithToken(
      token,
      color?.toARGB32(),
    );
    _activePresetId = null;
    _activeThemeUpdatedAt = _nowIso();
    notifyListeners();
    await _persistActiveTheme();
  }

  Future<void> setSchemeVariant(AppSchemeVariant variant) async {
    await _initFuture;
    if (_schemeVariant == variant) return;
    _schemeVariant = variant;
    _activePresetId = null;
    _activeThemeUpdatedAt = _nowIso();
    notifyListeners();
    await _persistActiveTheme();
  }

  Future<void> setContrastLevel(double level) async {
    await _initFuture;
    final clamped = level.clamp(0.0, 1.0);
    if (_contrastLevel == clamped) return;
    _contrastLevel = clamped;
    _activePresetId = null;
    _activeThemeUpdatedAt = _nowIso();
    notifyListeners();
    await _persistActiveTheme();
  }

  Future<void> addCustomColor(Color color) async {
    await addCustomAccentColor(color);
  }

  Future<void> addCustomAccentColor(Color color) async {
    await _initFuture;
    try {
      final argb = color.toARGB32();
      if (!_customAccentColors.any((c) => c.toARGB32() == argb)) {
        _customAccentColors.add(Color(argb));
        notifyListeners();
        await _persistCustomColors();
      }
    } catch (e) {
      NotificationHelper.showError('${t.error_add_custom_color} $e');
    }
  }

  Future<void> removeCustomAccentColor(Color color) async {
    await _initFuture;
    final argb = color.toARGB32();
    final before = _customAccentColors.length;
    _customAccentColors.removeWhere((c) => c.toARGB32() == argb);
    if (_customAccentColors.length != before) {
      notifyListeners();
      await _persistCustomColors();
    }
  }

  Future<void> addCustomBackgroundColor(Color color) async {
    await _initFuture;
    try {
      final argb = color.toARGB32();
      if (!_customBackgroundColors.any((c) => c.toARGB32() == argb)) {
        _customBackgroundColors.add(Color(argb));
        notifyListeners();
        await _persistCustomColors();
      }
    } catch (e) {
      NotificationHelper.showError('${t.error_add_custom_color} $e');
    }
  }

  Future<void> removeCustomBackgroundColor(Color color) async {
    await _initFuture;
    final argb = color.toARGB32();
    final before = _customBackgroundColors.length;
    _customBackgroundColors.removeWhere((c) => c.toARGB32() == argb);
    if (_customBackgroundColors.length != before) {
      notifyListeners();
      await _persistCustomColors();
    }
  }

  Future<void> applyPreset(CustomThemePreset preset) async {
    await _initFuture;
    _lightOverrides = preset.light;
    _darkOverrides = preset.dark;
    _semanticOverrides = preset.semantic;
    _schemeVariant = AppSchemeVariant.fromKey(preset.schemeVariant);
    _contrastLevel = preset.contrastLevel.clamp(0.0, 1.0);
    _activePresetId = preset.id;
    _activeThemeUpdatedAt = _nowIso();
    notifyListeners();
    await _persistActiveTheme();
  }

  Future<CustomThemePreset> saveCustomPreset({
    required String name,
    String? overwriteId,
  }) async {
    await _initFuture;
    final trimmed = name.trim().isEmpty ? 'Custom Theme' : name.trim();
    final now = _nowIso();
    final existingIdx = overwriteId != null
        ? _customPresets.indexWhere((p) => p.id == overwriteId)
        : -1;

    final CustomThemePreset preset;
    if (existingIdx != -1) {
      preset = _customPresets[existingIdx].copyWith(
        name: trimmed,
        updatedAt: now,
        isDeleted: false,
        light: _lightOverrides,
        dark: _darkOverrides,
        semantic: _semanticOverrides,
        schemeVariant: _schemeVariant.key,
        contrastLevel: _contrastLevel,
        builtIn: false,
      );
      _customPresets[existingIdx] = preset;
    } else {
      final id = 'custom_${DateTime.now().toUtc().microsecondsSinceEpoch}';
      preset = CustomThemePreset(
        id: id,
        name: trimmed,
        updatedAt: now,
        light: _lightOverrides,
        dark: _darkOverrides,
        semantic: _semanticOverrides,
        schemeVariant: _schemeVariant.key,
        contrastLevel: _contrastLevel,
        builtIn: false,
      );
      _customPresets.add(preset);
    }

    _activePresetId = preset.id;
    _activeThemeUpdatedAt = now;
    notifyListeners();
    await _persistCustomPresets(fireMutation: false);
    await _persistActiveTheme();
    return preset;
  }

  Future<void> importCustomPreset(
    CustomThemePreset preset, {
    bool applyImmediately = true,
  }) async {
    await _initFuture;
    final now = _nowIso();
    final normalized = preset.copyWith(
      updatedAt: now,
      isDeleted: false,
      builtIn: false,
    );
    final idx = _customPresets.indexWhere((p) => p.id == normalized.id);
    if (idx != -1) {
      _customPresets[idx] = normalized;
    } else {
      _customPresets.add(normalized);
    }
    if (applyImmediately) {
      _lightOverrides = normalized.light;
      _darkOverrides = normalized.dark;
      _semanticOverrides = normalized.semantic;
      _schemeVariant = AppSchemeVariant.fromKey(normalized.schemeVariant);
      _contrastLevel = normalized.contrastLevel.clamp(0.0, 1.0);
      _activePresetId = normalized.id;
      _activeThemeUpdatedAt = now;
      notifyListeners();
      await _persistCustomPresets(fireMutation: false);
      await _persistActiveTheme();
    } else {
      notifyListeners();
      await _persistCustomPresets();
    }
  }

  Future<void> renameCustomPreset(String id, String newName) async {
    await _initFuture;
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final idx = _customPresets.indexWhere((p) => p.id == id);
    if (idx == -1) return;
    _customPresets[idx] = _customPresets[idx].copyWith(
      name: trimmed,
      updatedAt: _nowIso(),
    );
    notifyListeners();
    await _persistCustomPresets();
  }

  Future<void> deleteCustomPreset(String id) async {
    await _initFuture;
    final idx = _customPresets.indexWhere((p) => p.id == id);
    if (idx == -1) return;
    _customPresets[idx] = _customPresets[idx].copyWith(
      isDeleted: true,
      updatedAt: _nowIso(),
    );
    if (_activePresetId == id) {
      _activePresetId = null;
      _activeThemeUpdatedAt = _nowIso();
    }
    notifyListeners();
    await _persistCustomPresets(fireMutation: false);
    await _persistActiveTheme();
  }

  CustomThemePreset buildSnapshotPreset(String name) {
    return CustomThemePreset(
      id: _activePresetId ?? 'snapshot',
      name: name.trim().isEmpty ? 'Custom Theme' : name.trim(),
      updatedAt: _nowIso(),
      light: _lightOverrides,
      dark: _darkOverrides,
      semantic: _semanticOverrides,
      schemeVariant: _schemeVariant.key,
      contrastLevel: _contrastLevel,
    );
  }

  Future<void> resetToDefault() async {
    await _initFuture;
    try {
      _lightOverrides = const ThemePaletteOverrides();
      _darkOverrides = const ThemePaletteOverrides();
      _semanticOverrides = const SemanticColorOverrides();
      _schemeVariant = AppSchemeVariant.tonalSpot;
      _contrastLevel = 0.0;
      _activePresetId = null;
      _activeThemeUpdatedAt = _nowIso();
      notifyListeners();
      await _persistActiveTheme();
    } catch (e) {
      NotificationHelper.showError('${t.error_reset_to_default} $e');
    }
  }

  /// Exports theme state for Google Drive cloud sync.
  ///
  /// Named custom presets (incl. tombstones) are always exported.
  /// Active theme overrides are exported only when [includeActiveTheme] is true.
  Map<String, dynamic> exportSyncPayload({required bool includeActiveTheme}) {
    final payload = <String, dynamic>{
      'custom_presets': _customPresets.map((p) => p.toJson()).toList(),
    };
    if (includeActiveTheme) {
      payload['active_theme'] = {
        'updatedAt': _activeThemeUpdatedAt,
        'activePresetId': _activePresetId,
        'light': _lightOverrides.toJson(),
        'dark': _darkOverrides.toJson(),
        'semantic': _semanticOverrides.toJson(),
        'schemeVariant': _schemeVariant.key,
        'contrastLevel': _contrastLevel,
      };
    }
    return payload;
  }

  /// Merges remote `theme_prefs` into local state.
  ///
  /// Named custom presets are always merged by `id` + `updatedAt` (LWW with tombstones).
  /// Active theme overrides are applied only when [applyActiveTheme] is true
  /// and remote `updatedAt` is strictly newer than local.
  Future<bool> mergeSyncPayload(
    Map<String, dynamic>? remote, {
    required bool applyActiveTheme,
  }) async {
    await _initFuture;
    if (remote == null || remote.isEmpty) return false;
    var changed = false;

    final remotePresetsRaw = remote['custom_presets'];
    if (remotePresetsRaw is List) {
      final byId = <String, CustomThemePreset>{
        for (final p in _customPresets) p.id: p,
      };
      var presetsChanged = false;
      for (final item in remotePresetsRaw.whereType<Map>()) {
        final incoming = CustomThemePreset.fromJson(
          Map<String, dynamic>.from(item),
        );
        final existing = byId[incoming.id];
        if (existing == null ||
            _isNewerIso(incoming.updatedAt, existing.updatedAt)) {
          byId[incoming.id] = incoming;
          presetsChanged = true;
        }
      }
      if (presetsChanged) {
        _customPresets = byId.values.toList();
        await _persistCustomPresets(fireMutation: false);
        changed = true;
      }
    }

    if (applyActiveTheme && remote['active_theme'] is Map) {
      final activeMap = Map<String, dynamic>.from(remote['active_theme'] as Map);
      final remoteUpdatedAt = activeMap['updatedAt'] as String? ?? '';
      if (_isNewerIso(remoteUpdatedAt, _activeThemeUpdatedAt)) {
        _lightOverrides = ThemePaletteOverrides.fromJson(
          activeMap['light'] is Map
              ? Map<String, dynamic>.from(activeMap['light'] as Map)
              : null,
        );
        _darkOverrides = ThemePaletteOverrides.fromJson(
          activeMap['dark'] is Map
              ? Map<String, dynamic>.from(activeMap['dark'] as Map)
              : null,
        );
        _semanticOverrides = SemanticColorOverrides.fromJson(
          activeMap['semantic'] is Map
              ? Map<String, dynamic>.from(activeMap['semantic'] as Map)
              : null,
        );
        _schemeVariant = AppSchemeVariant.fromKey(
          activeMap['schemeVariant'] as String?,
        );
        final rawContrast = activeMap['contrastLevel'];
        _contrastLevel = rawContrast is num
            ? rawContrast.toDouble().clamp(0.0, 1.0)
            : 0.0;
        _activePresetId = activeMap['activePresetId'] as String?;
        _activeThemeUpdatedAt = remoteUpdatedAt;
        await _persistActiveTheme(fireMutation: false);
        changed = true;
      }
    }

    if (changed) {
      notifyListeners();
    }
    return changed;
  }

  static bool _isNewerIso(String candidate, String current) {
    final c = DateTime.tryParse(candidate);
    final cur = DateTime.tryParse(current);
    if (c == null) return false;
    if (cur == null) return true;
    return c.isAfter(cur);
  }
}
