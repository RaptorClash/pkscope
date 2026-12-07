import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fault-tolerant guard tracking startup attempts, crash loops, CLI recovery
/// flags, and Android launcher shortcut recovery requests.
///
/// Designed to never throw unhandled exceptions even if `SharedPreferences`
/// or native platform channels fail during a broken startup.
class StartupGuardService {
  StartupGuardService._();

  static final StartupGuardService instance = StartupGuardService._();

  static const String failureCountKey = 'startup_consecutive_failures';
  static const int crashLoopThreshold = 2;
  static const MethodChannel recoveryChannel = MethodChannel(
    'com.pokevault/recovery',
  );

  bool _isStartupComplete = false;
  VoidCallback? _androidRecoveryListener;

  /// Whether the app has reached a healthy initialized UI in the current run.
  bool get isStartupComplete => _isStartupComplete;

  /// Registers a warm-start listener for native Android recovery shortcut
  /// intents received via `onNewIntent` while the app is already running.
  void registerAndroidRecoveryListener(
    VoidCallback onRecoveryRequested, {
    bool? isAndroidOverride,
  }) {
    final bool isAndroid =
        isAndroidOverride ??
        (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);
    if (!isAndroid) return;

    _androidRecoveryListener = onRecoveryRequested;
    recoveryChannel.setMethodCallHandler((call) async {
      if (call.method == 'openRecovery') {
        unawaited(consumeAndroidRecoveryShortcut(isAndroidOverride: isAndroid));
        _androidRecoveryListener?.call();
      }
      return null;
    });
  }

  /// Removes the Android warm-start recovery shortcut listener.
  void clearAndroidRecoveryListener() {
    _androidRecoveryListener = null;
    recoveryChannel.setMethodCallHandler(null);
  }

  /// Returns `true` if [args] contains `--recovery` or `--safe-mode`.
  bool hasRecoveryCliFlag(List<String> args) {
    for (final raw in args) {
      final normalized = raw.trim().toLowerCase();
      if (normalized == '--recovery' || normalized == '--safe-mode') {
        return true;
      }
    }
    return false;
  }

  /// Checks and consumes the Android launcher shortcut recovery launch flag.
  Future<bool> consumeAndroidRecoveryShortcut({
    bool? isAndroidOverride,
    Future<bool?> Function()? invokeOverride,
    Duration timeout = const Duration(milliseconds: 500),
  }) async {
    final bool isAndroid =
        isAndroidOverride ??
        (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);
    if (!isAndroid) return false;

    try {
      final call =
          invokeOverride ??
          () => recoveryChannel.invokeMethod<bool>('consumeRecoveryLaunch');
      final result = await call().timeout(timeout);
      return result == true;
    } catch (e) {
      debugPrint('Android recovery shortcut check skipped: $e');
      return false;
    }
  }

  /// Returns `true` when [crashLoopThreshold] or more consecutive startups
  /// failed before reaching a healthy state.
  bool shouldEnterCrashLoopRecovery(SharedPreferences prefs) {
    try {
      final value = prefs.get(failureCountKey);
      if (value is int) {
        return value >= crashLoopThreshold;
      }
      return false;
    } catch (e) {
      debugPrint('Failed to read crash loop counter: $e');
      return false;
    }
  }

  /// Increments the consecutive startup failure counter before initialization.
  Future<int> beginStartup(SharedPreferences prefs) async {
    _isStartupComplete = false;
    try {
      final raw = prefs.get(failureCountKey);
      final current = raw is int && raw >= 0 ? raw : 0;
      final next = current + 1;
      await prefs.setInt(failureCountKey, next);
      return next;
    } catch (e) {
      debugPrint('Failed to increment startup counter: $e');
      return 0;
    }
  }

  /// Marks the current startup as healthy and resets the crash loop counter.
  Future<void> markStartupHealthy([SharedPreferences? prefs]) async {
    _isStartupComplete = true;
    try {
      final resolvedPrefs = prefs ?? await SharedPreferences.getInstance();
      await resolvedPrefs.setInt(failureCountKey, 0);
    } catch (e) {
      debugPrint('Failed to mark startup healthy: $e');
    }
  }

  /// Resets the crash loop counter manually (e.g. "Continue normally").
  Future<void> resetCrashCounter(SharedPreferences prefs) async {
    try {
      await prefs.setInt(failureCountKey, 0);
    } catch (e) {
      debugPrint('Failed to reset crash counter: $e');
    }
  }

  @visibleForTesting
  void resetForTesting() {
    _isStartupComplete = false;
    clearAndroidRecoveryListener();
  }
}
