import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pokevault/services/startup_guard_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ThrowingSharedPreferences implements SharedPreferences {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw StateError('Corrupt SharedPreferences');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    StartupGuardService.instance.resetForTesting();
    SharedPreferences.setMockInitialValues({});
  });

  group('StartupGuardService CLI flags', () {
    test('detects --recovery and --safe-mode case-insensitively', () {
      final guard = StartupGuardService.instance;

      expect(guard.hasRecoveryCliFlag(['--recovery']), isTrue);
      expect(guard.hasRecoveryCliFlag(['--safe-mode']), isTrue);
      expect(guard.hasRecoveryCliFlag(['--RECOVERY']), isTrue);
      expect(guard.hasRecoveryCliFlag(['--foo', '--Safe-Mode', '--bar']), isTrue);
      expect(guard.hasRecoveryCliFlag([]), isFalse);
      expect(guard.hasRecoveryCliFlag(['--verbose', '--port=8080']), isFalse);
      expect(guard.hasRecoveryCliFlag(['recovery']), isFalse);
    });
  });

  group('StartupGuardService crash-loop state machine', () {
    test('triggers recovery after 2 consecutive startup failures and resets on healthy or manual reset', () async {
      final guard = StartupGuardService.instance;
      final prefs = await SharedPreferences.getInstance();

      expect(guard.isStartupComplete, isFalse);
      expect(guard.shouldEnterCrashLoopRecovery(prefs), isFalse);

      // 1st failed startup
      final count1 = await guard.beginStartup(prefs);
      expect(count1, 1);
      expect(guard.shouldEnterCrashLoopRecovery(prefs), isFalse);

      // 2nd failed startup
      final count2 = await guard.beginStartup(prefs);
      expect(count2, 2);
      expect(guard.shouldEnterCrashLoopRecovery(prefs), isTrue);

      // Manual reset ("Trotzdem normal starten")
      await guard.resetCrashCounter(prefs);
      expect(guard.shouldEnterCrashLoopRecovery(prefs), isFalse);
      expect(prefs.getInt(StartupGuardService.failureCountKey), 0);

      // Next startup begins and then completes cleanly
      await guard.beginStartup(prefs);
      expect(guard.isStartupComplete, isFalse);
      await guard.markStartupHealthy(prefs);
      expect(guard.isStartupComplete, isTrue);
      expect(prefs.getInt(StartupGuardService.failureCountKey), 0);
      expect(guard.shouldEnterCrashLoopRecovery(prefs), isFalse);
    });

    test('tolerates corrupt non-int preference values and throwing SharedPreferences without crashing', () async {
      final guard = StartupGuardService.instance;
      SharedPreferences.setMockInitialValues({
        StartupGuardService.failureCountKey: 'not_an_int',
      });
      final prefs = await SharedPreferences.getInstance();

      expect(guard.shouldEnterCrashLoopRecovery(prefs), isFalse);
      expect(await guard.beginStartup(prefs), 1);

      final broken = _ThrowingSharedPreferences();
      expect(guard.shouldEnterCrashLoopRecovery(broken), isFalse);
      expect(await guard.beginStartup(broken), 0);
      await guard.resetCrashCounter(broken);
      await guard.markStartupHealthy(broken);
      expect(guard.isStartupComplete, isTrue);
    });
  });

  group('StartupGuardService Android recovery shortcut', () {
    test('returns true on Android when native channel reports recovery launch', () async {
      final guard = StartupGuardService.instance;
      final result = await guard.consumeAndroidRecoveryShortcut(
        isAndroidOverride: true,
        invokeOverride: () async => true,
      );
      expect(result, isTrue);
    });

    test('returns false on non-Android platforms without invoking channel', () async {
      final guard = StartupGuardService.instance;
      var invoked = false;
      final result = await guard.consumeAndroidRecoveryShortcut(
        isAndroidOverride: false,
        invokeOverride: () async {
          invoked = true;
          return true;
        },
      );
      expect(result, isFalse);
      expect(invoked, isFalse);
    });

    test('returns false safely on MissingPluginException or timeout', () async {
      final guard = StartupGuardService.instance;

      final missingResult = await guard.consumeAndroidRecoveryShortcut(
        isAndroidOverride: true,
        invokeOverride: () async => throw MissingPluginException('not registered'),
      );
      expect(missingResult, isFalse);

      final timeoutResult = await guard.consumeAndroidRecoveryShortcut(
        isAndroidOverride: true,
        timeout: const Duration(milliseconds: 20),
        invokeOverride: () => Completer<bool?>().future,
      );
      expect(timeoutResult, isFalse);
    });

    test('warm-start listener triggers callback on openRecovery and stops after clear', () async {
      final guard = StartupGuardService.instance;
      var callCount = 0;

      guard.registerAndroidRecoveryListener(
        () => callCount++,
        isAndroidOverride: true,
      );
      addTearDown(guard.clearAndroidRecoveryListener);

      const codec = StandardMethodCodec();
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            StartupGuardService.recoveryChannel.name,
            codec.encodeMethodCall(const MethodCall('openRecovery')),
            (_) {},
          );
      expect(callCount, 1);

      guard.clearAndroidRecoveryListener();

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            StartupGuardService.recoveryChannel.name,
            codec.encodeMethodCall(const MethodCall('openRecovery')),
            (_) {},
          );
      expect(callCount, 1);
    });

    test('no-op Android recovery listener acknowledges openRecovery cleanly', () async {
      final guard = StartupGuardService.instance;
      guard.registerAndroidRecoveryListener(() {}, isAndroidOverride: true);
      addTearDown(guard.clearAndroidRecoveryListener);

      const codec = StandardMethodCodec();
      ByteData? reply;
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            StartupGuardService.recoveryChannel.name,
            codec.encodeMethodCall(const MethodCall('openRecovery')),
            (data) {
              reply = data;
            },
          );

      expect(reply, isNotNull);
      expect(codec.decodeEnvelope(reply!), isNull);
    });
  });
}
