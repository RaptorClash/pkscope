import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../i18n/strings.g.dart';
import '../i18n/language_registry.g.dart';
import '../services/google_drive_sync_service.dart';
import '../services/secure_secret_store.dart';
import '../services/shiny_lock_service.dart';

/// Provider managing persistent user preferences such as theme, language, and cloud credentials.
///
/// Persists values in [SharedPreferences] and keeps [LocaleSettings] in sync when language changes.
class SettingsProvider with ChangeNotifier {
  /// The active UI theme mode (light, dark, or system).
  ThemeMode themeMode = ThemeMode.system;

  /// The active App UI language code (e.g. `"de"`, `"en"`, `"fr"`).
  String currentLanguage = 'en';

  /// The selected Pokémon franchise language code (or `"auto"`).
  String pokemonLanguage = 'auto';

  /// Resolves the effective language code for Pokémon data.
  String get effectivePokemonLanguage =>
      LanguageRegistry.resolveEffectivePokemonLanguage(
        currentLanguage,
        pokemonLanguage,
      );

  String _googleClientId = '';
  bool _autoSyncEnabled = false;
  bool _allowShinyLockOverride = false;
  bool _wifiOnlyImageDownloads = true;
  bool _offlineImagesOnly = false;
  bool _showEventsGalleryLinks = true;
  bool _autoRefreshEventFeed = true;
  bool _syncProofVideosWifiOnly = true;
  bool _syncActiveTheme = true;

  /// Lightweight synchronous mirror of [offlineImagesOnly] for image widgets.
  static bool offlineImagesOnlyMirror = false;

  /// Google OAuth2 Client ID for Drive synchronization.
  String get googleClientId => _googleClientId;

  /// Whether automated background sync is enabled on state mutations.
  bool get autoSyncEnabled => _autoSyncEnabled;

  /// Whether users are allowed to check/mark shiny-locked entries anyway.
  bool get allowShinyLockOverride => _allowShinyLockOverride;

  /// Device-local preference: pause offline image downloads when not on Wi-Fi/Ethernet.
  bool get wifiOnlyImageDownloads => _wifiOnlyImageDownloads;

  /// Device-local preference: avoid network fetches for uncached Pokémon images.
  bool get offlineImagesOnly => _offlineImagesOnly;

  /// Whether GitHub/download archive links for EXPIRED EventsGallery events are shown.
  bool get showEventsGalleryLinks => _showEventsGalleryLinks;

  /// Whether `events_updates.json` is automatically refreshed at most once per day.
  bool get autoRefreshEventFeed => _autoRefreshEventFeed;

  /// Whether proof video uploads to Google Drive wait for Wi-Fi/Ethernet.
  bool get syncProofVideosWifiOnly => _syncProofVideosWifiOnly;

  /// Device-local preference: whether the active theme is synced via Google Drive.
  /// Named custom presets are always synced regardless of this flag.
  bool get syncActiveTheme => _syncActiveTheme;
  String _googleClientSecret = '';

  /// Google OAuth2 Client Secret for Drive synchronization.
  String get googleClientSecret => _googleClientSecret;

  /// Updates and persists the Google OAuth2 [id].
  Future<void> setGoogleClientId(String id) async {
    _googleClientId = id;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('googleClientId', id);
  }

  /// Enables or disables automated background cloud sync.
  Future<void> setAutoSyncEnabled(bool enabled) async {
    _autoSyncEnabled = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('autoSyncEnabled', enabled);
  }

  /// Enables or disables overriding shiny-lock restrictions when marking entries.
  Future<void> setAllowShinyLockOverride(bool enabled) async {
    _allowShinyLockOverride = enabled;
    ShinyLockService.allowOverride = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('allowShinyLockOverride', enabled);
  }

  /// Enables or disables Wi-Fi-only offline image downloads (device-local).
  Future<void> setWifiOnlyImageDownloads(bool enabled) async {
    _wifiOnlyImageDownloads = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('wifiOnlyImageDownloads', enabled);
  }

  /// Enables or disables offline-only image rendering mode (device-local).
  Future<void> setOfflineImagesOnly(bool enabled) async {
    _offlineImagesOnly = enabled;
    offlineImagesOnlyMirror = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('offlineImagesOnly', enabled);
  }

  Future<void> setShowEventsGalleryLinks(bool enabled) async {
    _showEventsGalleryLinks = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('showEventsGalleryLinks', enabled);
  }

  Future<void> setAutoRefreshEventFeed(bool enabled) async {
    _autoRefreshEventFeed = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('autoRefreshEventFeed', enabled);
  }

  Future<void> setSyncProofVideosWifiOnly(bool enabled) async {
    _syncProofVideosWifiOnly = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('syncProofVideosWifiOnly', enabled);
  }

  /// Enables or disables syncing the active theme colors across devices.
  Future<void> setSyncActiveTheme(bool enabled) async {
    _syncActiveTheme = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('syncActiveTheme', enabled);
  }

  final SecureSecretStore? _injectedSecretStore;
  SecureSecretStore get _secretStore =>
      _injectedSecretStore ?? SecretStorage.instance;

  bool _isPersistingSecret = false;
  bool _hasPendingSecretWrite = false;
  String _pendingSecretValue = '';
  Completer<void>? _nextSecretWriteCompleter;

  /// Updates and persists the Google OAuth2 client [secret] in encrypted storage.
  ///
  /// Concurrent calls are serialized and intermediate values are coalesced so
  /// rapid typing never races out of order against OS keystore writes.
  Future<void> setGoogleClientSecret(String secret) {
    _googleClientSecret = secret;
    notifyListeners();

    if (_isPersistingSecret) {
      _pendingSecretValue = secret;
      _hasPendingSecretWrite = true;
      _nextSecretWriteCompleter ??= Completer<void>();
      return _nextSecretWriteCompleter!.future;
    }

    return _runSecretPersistence(secret);
  }

  Future<void> _persistGoogleClientSecret(String secret) async {
    if (secret.isEmpty) {
      await _secretStore.delete('googleClientSecret');
    } else {
      await _secretStore.write('googleClientSecret', secret);
    }
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey('googleClientSecret')) {
      await prefs.remove('googleClientSecret');
    }
  }

  Future<void> _runSecretPersistence(String initialSecret) async {
    _isPersistingSecret = true;
    var valueToWrite = initialSecret;
    Completer<void>? currentBatchCompleter;

    try {
      while (true) {
        Object? writeError;
        StackTrace? writeStackTrace;
        try {
          await _persistGoogleClientSecret(valueToWrite);
        } catch (e, st) {
          writeError = e;
          writeStackTrace = st;
        }

        if (currentBatchCompleter != null &&
            !currentBatchCompleter.isCompleted) {
          if (writeError != null) {
            currentBatchCompleter.completeError(writeError, writeStackTrace);
          } else {
            currentBatchCompleter.complete();
          }
          currentBatchCompleter = null;
        } else if (writeError != null && !_hasPendingSecretWrite) {
          Error.throwWithStackTrace(writeError, writeStackTrace!);
        }

        if (!_hasPendingSecretWrite) {
          break;
        }
        valueToWrite = _pendingSecretValue;
        _hasPendingSecretWrite = false;
        currentBatchCompleter = _nextSecretWriteCompleter;
        _nextSecretWriteCompleter = null;
      }
    } finally {
      _isPersistingSecret = false;
      final remaining = _nextSecretWriteCompleter;
      _nextSecretWriteCompleter = null;
      _hasPendingSecretWrite = false;
      if (currentBatchCompleter != null && !currentBatchCompleter.isCompleted) {
        currentBatchCompleter.complete();
      }
      if (remaining != null && !remaining.isCompleted) {
        remaining.complete();
      }
    }
  }

  late final Future<void> _initFuture;
  bool _isInitialized = false;

  /// Completes once initial preferences and credentials have been loaded.
  Future<void> get initialized => _initFuture;

  /// Whether initial preference loading has finished.
  bool get isInitialized => _isInitialized;

  final bool _isWeb;
  final Future<bool> Function(String clientId, String clientSecret)?
      _injectedRestoreSignIn;

  SettingsProvider({
    SecureSecretStore? secretStore,
    @visibleForTesting bool? isWebOverride,
    @visibleForTesting
    Future<bool> Function(String clientId, String clientSecret)?
        restoreSignInOverride,
  })  : _injectedSecretStore = secretStore,
        _isWeb = isWebOverride ?? kIsWeb,
        _injectedRestoreSignIn = restoreSignInOverride {
    _initFuture = _init();
  }

  Future<void> _init() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      _googleClientId = prefs.getString('googleClientId') ?? '';
      _autoSyncEnabled = prefs.getBool('autoSyncEnabled') ?? false;
      _allowShinyLockOverride = prefs.getBool('allowShinyLockOverride') ?? false;
      ShinyLockService.allowOverride = _allowShinyLockOverride;
      _wifiOnlyImageDownloads = prefs.getBool('wifiOnlyImageDownloads') ?? true;
      _offlineImagesOnly = prefs.getBool('offlineImagesOnly') ?? false;
      offlineImagesOnlyMirror = _offlineImagesOnly;
      _showEventsGalleryLinks = prefs.getBool('showEventsGalleryLinks') ?? true;
      _autoRefreshEventFeed = prefs.getBool('autoRefreshEventFeed') ?? true;
      _syncProofVideosWifiOnly = prefs.getBool('syncProofVideosWifiOnly') ?? true;
      _syncActiveTheme = prefs.getBool('syncActiveTheme') ?? true;
      _googleClientSecret =
          await SecretStorage.readWithLegacyMigration(
            key: 'googleClientSecret',
            prefs: prefs,
            store: _secretStore,
          ) ??
          '';

      if (prefs.containsKey('language')) {
        currentLanguage = prefs.getString('language')!;
      } else {
        final locale = WidgetsBinding.instance.platformDispatcher.locale;
        String? matchedCode;

        if (locale.scriptCode != null && locale.scriptCode!.isNotEmpty) {
          matchedCode = LanguageRegistry.findByCode(
            '${locale.languageCode}-${locale.scriptCode}',
          )?.code;
        }
        if (matchedCode == null &&
            locale.countryCode != null &&
            locale.countryCode!.isNotEmpty) {
          matchedCode = LanguageRegistry.findByCode(
            '${locale.languageCode}-${locale.countryCode}',
          )?.code;
        }
        matchedCode ??= LanguageRegistry.findByCode(locale.languageCode)?.code;

        currentLanguage = matchedCode ?? 'en';
        await prefs.setString('language', currentLanguage);
      }

      currentLanguage = prefs.getString('language') ?? currentLanguage;
      pokemonLanguage = prefs.getString('pokemonLanguage') ?? 'auto';

      try {
        LocaleSettings.setLocaleRawSync(currentLanguage);
      } catch (_) {
        LocaleSettings.setLocaleSync(
          currentLanguage == 'de' ? AppLocale.de : AppLocale.en,
        );
      }

      String tm = 'system';
      try {
        tm = prefs.getString('themeMode') ?? 'system';
      } catch (_) {
        int oldTheme = prefs.getInt('themeMode') ?? 0;
        if (oldTheme == 1) {
          tm = 'light';
        } else if (oldTheme == 2) {
          tm = 'dark';
        }
        await prefs.setString('themeMode', tm);
      }

      if (tm == 'light') {
        themeMode = ThemeMode.light;
      } else if (tm == 'dark') {
        themeMode = ThemeMode.dark;
      }

      final canRestoreSignIn = _isWeb
          ? _googleClientId.isNotEmpty
          : (_googleClientId.isNotEmpty && _googleClientSecret.isNotEmpty);
      if (canRestoreSignIn) {
        final restore =
            _injectedRestoreSignIn ?? GoogleDriveSyncService.instance.restoreSignIn;
        bool restored = await restore(
          _googleClientId,
          _googleClientSecret,
        );
        if (restored) {
          notifyListeners();
        }
      }
    } finally {
      _isInitialized = true;
      notifyListeners();
    }
  }

  /// Changes the active App UI language to [lang] (e.g. `"de"` or `"en"`) and updates translations.
  void setLanguage(String lang) {
    currentLanguage = lang;
    try {
      LocaleSettings.setLocaleRawSync(lang);
    } catch (_) {
      LocaleSettings.setLocaleSync(lang == 'de' ? AppLocale.de : AppLocale.en);
    }
    notifyListeners();
    SharedPreferences.getInstance().then((prefs) {
      prefs.setString('language', lang);
    });
  }

  /// Changes the Pokémon data language to [lang] (e.g. `"auto"`, `"de"`, `"ja"`).
  void setPokemonLanguage(String lang) {
    pokemonLanguage = lang;
    notifyListeners();
    SharedPreferences.getInstance().then((prefs) {
      prefs.setString('pokemonLanguage', lang);
    });
  }

  /// Sets and persists the UI [ThemeMode] (`system`, `light`, or `dark`).
  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    final serialized = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await prefs.setString('themeMode', serialized);
  }

  /// Toggles between light and dark theme mode.
  void toggleTheme() async {
    final next = themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    await setThemeMode(next);
  }
}
