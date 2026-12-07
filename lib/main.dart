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
import 'providers/settings_provider.dart';
import 'providers/shiny_hunt_provider.dart';
import 'screens/home/home_screen.dart';
import 'screens/settings/update_recovery_screen.dart';
import 'screens/mobile_scanner/widgets/mobile_camera_pip_overlay.dart';
import 'services/api/local_api_lifecycle.dart';
import 'services/database_service.dart';
import 'services/mobile_scanner/mobile_camera_tracker_service.dart';
import 'utils/notification_helper.dart';
import 'utils/tracker_platform_helper.dart';
import 'i18n/strings.g.dart';
import 'package:flutter/services.dart';

void main() async {
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('Framework Error: ${details.exception}');
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Async Error: $error');

    if (NotificationHelper.scaffoldMessengerKey.currentState != null) {
      NotificationHelper.showError("Unerwarteter Fehler: $error");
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

    PaintingBinding.instance.imageCache.maximumSize = 250;
    PaintingBinding.instance.imageCache.maximumSizeBytes = 1024 * 1024 * 60;
    runApp(
      TranslationProvider(
        child: MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => ThemeProvider()),
            ChangeNotifierProvider(create: (context) => DexProvider()),
            ChangeNotifierProvider(create: (_) => TutorialProvider(prefs)),
            ChangeNotifierProvider(create: (_) => SettingsProvider()),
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
  } catch (e, stackTrace) {
    debugPrint('Fataler Init-Fehler: $e\n$stackTrace');
    runApp(InitErrorApp(errorMessage: e.toString()));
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
    _appLifecycleListener = AppLifecycleListener(
      onExitRequested: () async {
        await LocalApiLifecycle.instance.stop();
        return AppExitResponse.exit;
      },
    );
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
        LocalApiLifecycle.instance.attachAndSync(
          dexProvider: dex,
          shinyHuntProvider: hunts,
          settingsProvider: settings,
        );
      } catch (_) {
        // Widget tests may mount PokedexApp without all root providers.
      }
    }
  }

  @override
  void dispose() {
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
      title: 'Poke Vault',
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

      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: themeProvider.lightPrimaryColor,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: themeProvider.lightBackgroundColor,
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: themeProvider.darkPrimaryColor,
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: themeProvider.darkBackgroundColor,
        useMaterial3: true,
      ),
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

  const InitErrorApp({super.key, required this.errorMessage});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: NotificationHelper.scaffoldMessengerKey,
      theme: ThemeData.light(useMaterial3: true),
      darkTheme: ThemeData.dark(useMaterial3: true),
      themeMode: ThemeMode.system,
      home: UpdateRecoveryScreen(errorMessage: errorMessage),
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
