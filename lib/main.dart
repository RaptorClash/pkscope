// coverage:ignore-file
import 'dart:async';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'providers/theme_provider.dart';
import 'providers/dex_provider.dart';
import 'providers/tutorial_provider.dart';
import 'providers/offline_image_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/shiny_hunt_provider.dart';
import 'services/offline_image_store.dart';
import 'screens/home/home_screen.dart';
import 'screens/settings/update_recovery_screen.dart';
import 'screens/mobile_scanner/widgets/mobile_camera_pip_overlay.dart';
import 'services/api/local_api_lifecycle.dart';
import 'services/database_service.dart';
import 'services/mobile_scanner/mobile_camera_tracker_service.dart';
import 'services/startup_guard_service.dart';
import 'utils/app_environment.dart';
import 'utils/notification_helper.dart';
import 'utils/tracker_platform_helper.dart';
import 'i18n/strings.g.dart';
import 'package:flutter/services.dart';

bool _isRecoveryRouteOpen = false;
NavigatorState? _recoveryRouteNavigator;
bool _fatalStartupRecoveryShown = false;
bool _isInRecoveryMode = false;

@visibleForTesting
void resetRecoveryNavigatorStateForTesting() {
  _isRecoveryRouteOpen = false;
  _recoveryRouteNavigator = null;
  _fatalStartupRecoveryShown = false;
  _isInRecoveryMode = false;
}

/// Opens [UpdateRecoveryScreen] safely from anywhere using [appNavigatorKey],
/// preventing duplicate stacked routes. Falls back to [InitErrorApp] if no
/// navigator is mounted yet (e.g. a root widget crash).
void openRecoveryScreenFromNavigator(
  String reason, {
  NavigatorState? fallbackNavigator,
  void Function(Widget)? runAppOverride,
  bool? isAndroidOverride,
}) {
  final nav = appNavigatorKey.currentState ?? fallbackNavigator;
  if (nav == null) {
    _enterRecoveryApp(
      reason,
      runAppOverride: runAppOverride,
      isAndroidOverride: isAndroidOverride,
    );
    return;
  }
  if (_isRecoveryRouteOpen && (_recoveryRouteNavigator?.mounted ?? false)) {
    return;
  }
  _isRecoveryRouteOpen = true;
  _recoveryRouteNavigator = nav;
  nav
      .push(
        MaterialPageRoute(
          builder: (_) => UpdateRecoveryScreen(
            errorMessage: reason,
            showBackButton: true,
          ),
        ),
      )
      .whenComplete(() {
        _isRecoveryRouteOpen = false;
        _recoveryRouteNavigator = null;
      });
}

void _enterRecoveryApp(
  String errorMessage, {
  SharedPreferences? prefs,
  void Function(Widget)? runAppOverride,
  bool? isAndroidOverride,
}) {
  _isInRecoveryMode = true;
  // Acknowledge Android warm-start recovery intents while InitErrorApp is shown
  // so MainActivity does not retain a stale pendingRecoveryLaunch flag.
  StartupGuardService.instance.registerAndroidRecoveryListener(
    () {},
    isAndroidOverride: isAndroidOverride,
  );
  final mountApp = runAppOverride ?? runApp;
  mountApp(
    InitErrorApp(
      errorMessage: errorMessage,
      onContinueNormally: () => _continueNormallyFromRecovery(prefs),
    ),
  );
}

Future<void> _continueNormallyFromRecovery([
  SharedPreferences? existingPrefs,
]) async {
  final prefs = existingPrefs ?? await SharedPreferences.getInstance();
  final guard = StartupGuardService.instance;
  await guard.resetCrashCounter(prefs);
  await guard.beginStartup(prefs);
  unawaited(guard.consumeAndroidRecoveryShortcut());
  _launchNormalApp(prefs);
}

void main(List<String> args) async {
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('Framework Error: ${details.exception}');
  };

  ErrorWidget.builder = (FlutterErrorDetails details) {
    return RecoveryErrorWidget(details: details);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Async Error: $error');

    if (!StartupGuardService.instance.isStartupComplete &&
        !_fatalStartupRecoveryShown &&
        !_isInRecoveryMode) {
      _fatalStartupRecoveryShown = true;
      _enterRecoveryApp('$error\n\n$stack');
      return true;
    }

    if (NotificationHelper.scaffoldMessengerKey.currentState != null) {
      NotificationHelper.showError(
        t.unexpected_error.replaceAll('{error}', error.toString()),
      );
    }
    return true;
  };

  try {
    WidgetsFlutterBinding.ensureInitialized();
    LocaleSettings.useDeviceLocaleSync();

    if (kIsWeb) {
      databaseFactory = databaseFactoryFfiWeb;
    } else if (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final prefs = await SharedPreferences.getInstance();
    SettingsProvider.offlineImagesOnlyMirror =
        prefs.getBool('offlineImagesOnly') ?? false;
    final savedLanguage = prefs.getString('language');
    if (savedLanguage != null && savedLanguage.isNotEmpty) {
      try {
        LocaleSettings.setLocaleRawSync(savedLanguage);
      } catch (_) {}
    }

    PaintingBinding.instance.imageCache.maximumSize = 250;
    PaintingBinding.instance.imageCache.maximumSizeBytes = 1024 * 1024 * 60;

    final guard = StartupGuardService.instance;
    String? recoveryReason;
    if (guard.hasRecoveryCliFlag(args)) {
      recoveryReason = t.recovery_manual_reason;
    } else if (await guard.consumeAndroidRecoveryShortcut()) {
      recoveryReason = t.recovery_manual_reason;
    } else if (guard.shouldEnterCrashLoopRecovery(prefs)) {
      recoveryReason = t.recovery_crash_loop_reason;
    }

    if (recoveryReason != null) {
      _enterRecoveryApp(recoveryReason, prefs: prefs);
      return;
    }

    await guard.beginStartup(prefs);
    if (!kIsWeb) {
      try {
        await OfflineImageStore.instance.initialize(
          dbVersion: DatabaseService.currentAppDbVersion,
        );
      } catch (e) {
        debugPrint('OfflineImageStore init failed: $e');
      }
    }
    _launchNormalApp(prefs);
  } catch (e, stackTrace) {
    debugPrint('Fataler Init-Fehler: $e\n$stackTrace');
    _enterRecoveryApp(e.toString());
  }
}

void _launchNormalApp(SharedPreferences prefs) {
  _isInRecoveryMode = false;
  _fatalStartupRecoveryShown = false;
  runApp(
    TranslationProvider(
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
          ChangeNotifierProvider(
            create: (context) {
              final settings = context.read<SettingsProvider>();
              return DexProvider(
                isAutoSyncEnabled: () => settings.autoSyncEnabled,
              );
            },
          ),
          ChangeNotifierProvider(create: (_) => TutorialProvider(prefs)),
          ChangeNotifierProvider(
            create: (context) {
              final settings = context.read<SettingsProvider>();
              return OfflineImageProvider(
                wifiOnlyGetter: () => settings.wifiOnlyImageDownloads,
              );
            },
          ),
          ChangeNotifierProvider(create: (context) {
            final dexProvider = context.read<DexProvider>();
            return ShinyHuntProvider(dexProvider: dexProvider);
          }),
        ],
        child: const PokedexApp(),
      ),
    ),
  );
  if (!kIsWeb) {
    unawaited(_runStartupDatabaseUpdateCheck());
  }
}

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

class PokedexApp extends StatefulWidget {
  const PokedexApp({super.key});

  @override
  State<PokedexApp> createState() => _PokedexAppState();
}

class _PokedexAppState extends State<PokedexApp> {
  bool _apiLifecycleAttached = false;
  AppLifecycleListener? _appLifecycleListener;

  @override
  void initState() {
    super.initState();
    StartupGuardService.instance.registerAndroidRecoveryListener(() {
      openRecoveryScreenFromNavigator(t.recovery_manual_reason);
    });
    _appLifecycleListener = AppLifecycleListener(
      onResume: () {
        unawaited(_checkPendingAndroidRecoveryShortcut());
      },
      onExitRequested: () async {
        await LocalApiLifecycle.instance.stop();
        return AppExitResponse.exit;
      },
    );
  }

  Future<void> _checkPendingAndroidRecoveryShortcut() async {
    final shouldOpen = await StartupGuardService.instance
        .consumeAndroidRecoveryShortcut();
    if (shouldOpen && mounted) {
      openRecoveryScreenFromNavigator(t.recovery_manual_reason);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_apiLifecycleAttached) {
      _apiLifecycleAttached = true;
      try {
        final dex = context.read<DexProvider>();
        final hunts = context.read<ShinyHuntProvider>();
        final settings = context.read<SettingsProvider>();
        final themeProvider = context.read<ThemeProvider>();
        LocalApiLifecycle.instance.attachAndSync(
          dexProvider: dex,
          shinyHuntProvider: hunts,
          settingsProvider: settings,
        );
        themeProvider.onThemeMutation = dex.triggerAutoUpload;
        dex.syncCoordinator.themePrefsExporter = () =>
            themeProvider.isInitialized
                ? themeProvider.exportSyncPayload(
                    includeActiveTheme: settings.syncActiveTheme,
                  )
                : null;
        dex.syncCoordinator.themePrefsMerger = (remote) async {
          await themeProvider.mergeSyncPayload(
            remote,
            applyActiveTheme: settings.syncActiveTheme,
          );
        };
      } catch (_) {
        // Widget tests may mount PokedexApp without all root providers.
      }
    }
  }

  @override
  void dispose() {
    StartupGuardService.instance.clearAndroidRecoveryListener();
    _appLifecycleListener?.dispose();
    LocalApiLifecycle.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final settingsProvider = context.watch<SettingsProvider>();
    Locale? appLocale;
    try {
      appLocale = TranslationProvider.of(context).flutterLocale;
    } catch (_) {
      appLocale = LocaleSettings.currentLocale.flutterLocale;
    }

    return MaterialApp(
      title: AppEnvironment.appTitle,
      debugShowCheckedModeBanner: false,
      locale: appLocale,
      supportedLocales: AppLocaleUtils.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      scaffoldMessengerKey: NotificationHelper.scaffoldMessengerKey,
      scrollBehavior: AppScrollBehavior(),
      navigatorKey: appNavigatorKey,

      builder: (context, child) {
        return Focus(
          canRequestFocus: false,
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent) {
              final currentFocus = FocusManager.instance.primaryFocus;
              bool isTextFieldActive = false;

              if (currentFocus != null && currentFocus.context != null) {
                isTextFieldActive =
                    currentFocus.context!.widget is EditableText ||
                    currentFocus.context!
                            .findAncestorWidgetOfExactType<EditableText>() !=
                        null ||
                    currentFocus.context!
                            .findAncestorWidgetOfExactType<TextField>() !=
                        null;
              }

              if (event.logicalKey == LogicalKeyboardKey.f8) {
                openRecoveryScreenFromNavigator(t.recovery_manual_reason);
                return KeyEventResult.handled;
              }

              final isModifierPressed =
                  HardwareKeyboard.instance.isControlPressed ||
                  HardwareKeyboard.instance.isMetaPressed;
              if (!isTextFieldActive &&
                  event.logicalKey == LogicalKeyboardKey.keyU &&
                  isModifierPressed &&
                  HardwareKeyboard.instance.isShiftPressed) {
                openRecoveryScreenFromNavigator(t.recovery_manual_reason);
                return KeyEventResult.handled;
              }

              if (event.logicalKey == LogicalKeyboardKey.escape) {
                if (isTextFieldActive) {
                  currentFocus?.unfocus();
                  return KeyEventResult.handled;
                }
                if (appNavigatorKey.currentState?.canPop() ?? false) {
                  appNavigatorKey.currentState?.maybePop();
                  return KeyEventResult.handled;
                }
              }

              if (event.logicalKey == LogicalKeyboardKey.backspace ||
                  event.logicalKey == LogicalKeyboardKey.browserBack) {
                if (isTextFieldActive) {
                  return KeyEventResult.ignored;
                }

                if (appNavigatorKey.currentState?.canPop() ?? false) {
                  appNavigatorKey.currentState?.maybePop();
                  return KeyEventResult.handled;
                }
              }
            }
            return KeyEventResult.ignored;
          },
          child: Stack(
            children: [
              child ?? const SizedBox(),
              if (TrackerPlatformHelper.isMobile)
                MobileCameraPipOverlay(
                  service: MobileCameraTrackerService.instance,
                ),
            ],
          ),
        );
      },

      theme: themeProvider.buildThemeData(Brightness.light),
      darkTheme: themeProvider.buildThemeData(Brightness.dark),
      themeMode: settingsProvider.themeMode,
      home: const HomeScreen(),
    );
  }
}

class AppScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
  };
}

class InitErrorApp extends StatelessWidget {
  final String errorMessage;
  final FutureOr<void> Function()? onContinueNormally;

  const InitErrorApp({
    super.key,
    required this.errorMessage,
    this.onContinueNormally,
  });

  @override
  Widget build(BuildContext context) {
    return TranslationProvider(
      child: Builder(
        builder: (context) {
          Locale? appLocale;
          try {
            appLocale = TranslationProvider.of(context).flutterLocale;
          } catch (_) {
            appLocale = LocaleSettings.currentLocale.flutterLocale;
          }
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: appLocale,
            supportedLocales: AppLocaleUtils.supportedLocales,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            scaffoldMessengerKey: NotificationHelper.scaffoldMessengerKey,
            theme: ThemeData.light(useMaterial3: true),
            darkTheme: ThemeData.dark(useMaterial3: true),
            themeMode: ThemeMode.system,
            home: UpdateRecoveryScreen(
              errorMessage: errorMessage,
              onContinueNormally: onContinueNormally,
            ),
          );
        },
      ),
    );
  }
}

/// Compact fallback card rendered when a widget build throws an uncaught error,
/// offering a direct button to open [UpdateRecoveryScreen] instead of a grey
/// screen in release builds.
class RecoveryErrorWidget extends StatelessWidget {
  final FlutterErrorDetails details;

  const RecoveryErrorWidget({super.key, required this.details});

  @override
  Widget build(BuildContext context) {
    final exceptionText = details.exceptionAsString();
    final brightness =
        MediaQuery.maybePlatformBrightnessOf(context) ?? Brightness.dark;
    final bool isDark = brightness == Brightness.dark;
    final Color cardBgColor =
        isDark ? const Color(0xFF2B1416) : const Color(0xFFFFF5F5);
    final Color textColor = isDark ? Colors.white : const Color(0xFF1C1B1F);

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        color: Colors.transparent,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBgColor,
                  border: Border.all(
                    color: Colors.redAccent.withValues(alpha: 0.75),
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: Colors.redAccent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            t.recovery_widget_error_title,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: textColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      exceptionText,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: textColor),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: () {
                        openRecoveryScreenFromNavigator(
                          details.toString(),
                        );
                      },
                      icon: const Icon(Icons.health_and_safety_outlined, size: 18),
                      label: Text(
                        t.recovery_open_button,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _runStartupDatabaseUpdateCheck() async {
  try {
    try {
      await DatabaseService.instance.appDatabase;
    } catch (_) {
      // Proceed even if initial DB open failed; background check handles network/state safely.
    }
    final updateService = await DatabaseService.instance.createDatabaseUpdateService();
    if (updateService == null) return;
    try {
      final staged = await updateService.checkAndStageInBackground();
      if (staged) {
        DatabaseService.instance.notifyDbUpdateStateChanged();
        if (NotificationHelper.scaffoldMessengerKey.currentState != null) {
          NotificationHelper.showInfo(t.db_update_background_staged_toast);
        } else {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            NotificationHelper.showInfo(t.db_update_background_staged_toast);
          });
          WidgetsBinding.instance.ensureVisualUpdate();
        }
      }
    } finally {
      updateService.dispose();
    }
  } catch (e) {
    debugPrint('Startup DB OTA check failed: $e');
  }
}
