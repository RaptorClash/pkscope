import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Abstraction over screen wakelock control for deterministic testing.
abstract class WakelockController {
  Future<void> enable();
  Future<void> disable();
}

/// Safe `wakelock_plus` implementation that silently ignores unsupported platforms.
class WakelockPlusController implements WakelockController {
  const WakelockPlusController();

  @override
  Future<void> enable() async {
    if (kIsWeb) return;
    try {
      await WakelockPlus.enable();
    } catch (_) {}
  }

  @override
  Future<void> disable() async {
    if (kIsWeb) return;
    try {
      await WakelockPlus.disable();
    } catch (_) {}
  }
}
