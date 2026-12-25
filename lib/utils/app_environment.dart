import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pkscope_core/pkscope_core.dart';

/// Resolves runtime build environment properties (Dev vs. Production).
class AppEnvironment {
  AppEnvironment._();

  @visibleForTesting
  static bool? debugOverrideIsDebugMode;

  @visibleForTesting
  static String? debugOverrideAppFlavor;

  @visibleForTesting
  static bool debugUseFlavorOverride = false;

  @visibleForTesting
  static void resetForTesting() {
    debugOverrideIsDebugMode = null;
    debugOverrideAppFlavor = null;
    debugUseFlavorOverride = false;
  }

  /// Returns `true` for debug builds (`kDebugMode`) or Android/Flutter `dev` flavor.
  static bool get isDevBuild {
    final isDebug = debugOverrideIsDebugMode ?? kDebugMode;
    final flavor = debugUseFlavorOverride ? debugOverrideAppFlavor : appFlavor;
    return isDebug || flavor == 'dev';
  }

  /// Display title for the application (`PKScope Dev` in Dev builds, `PKScope` otherwise).
  static String get appTitle =>
      isDevBuild ? AppIdentity.devAppName : AppIdentity.appName;

  /// Default Local API port (`59124` in Dev builds, `59123` in Production builds).
  static int get defaultLocalApiPort =>
      isDevBuild ? AppIdentity.defaultDevApiPort : AppIdentity.defaultApiPort;
}
