import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/screens/desktop_tracker/controllers/desktop_tracker_snipping_coordinator.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_system_snipping_service.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/desktop_tracker/windows_desktop_bridge.dart';

class _FakeSnippingService extends DesktopSystemSnippingService {
  bool clipResult = true;
  CapturedFrame? snippetResult;

  @override
  Future<bool> triggerWindowsScreenclip() async => clipResult;

  @override
  Future<CapturedFrame?> captureDesktopSnippet() async => snippetResult;
}

void main() {
  group('DesktopTrackerSnippingCoordinator', () {
    test('tracks all DesktopSnippingTarget transitions and resets cleanly on cancel', () {
      final coord = DesktopTrackerSnippingCoordinator(
        snippingService: _FakeSnippingService(),
      );

      expect(coord.isSnipping, isFalse);
      expect(coord.activeTarget, isNull);
      expect(coord.activeMultiSlotId, isNull);

      coord.startOverlay(DesktopSnippingTarget.zoneA);
      expect(coord.isSnipping, isTrue);
      expect(coord.activeTarget, DesktopSnippingTarget.zoneA);

      coord.startOverlay(DesktopSnippingTarget.multiSlotFocus, multiSlotId: 3);
      expect(coord.activeTarget, DesktopSnippingTarget.multiSlotFocus);
      expect(coord.activeMultiSlotId, 3);
      expect(coord.isMultiSlotFocus, isTrue);

      coord.cancel();
      expect(coord.isSnipping, isFalse);
      expect(coord.activeTarget, isNull);
      expect(coord.activeMultiSlotId, isNull);
    });

    test('prevents overlapping native snipping launches', () async {
      final coord = DesktopTrackerSnippingCoordinator(
        snippingService: _FakeSnippingService(),
      );
      int calls = 0;
      final region = ScreenRegion(x: 0, y: 0, width: 100, height: 50, isAbsoluteScreen: true);

      final f1 = coord.launchNative(
        launcher: () async {
          calls++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return ScreenRegionCaptureResult(region: region);
        },
      );
      final f2 = coord.launchNative(
        launcher: () async {
          calls++;
          return ScreenRegionCaptureResult(region: region);
        },
      );

      final r1 = await f1;
      final r2 = await f2;
      expect(calls, 1);
      expect(r1?.region, region);
      expect(r2, isNull);
      expect(coord.isLaunching, isFalse);
    });

    test('delegates Win+Shift+S capture and clipboard reading', () async {
      final frame = CapturedFrame(
        bytes: Uint8List(4),
        width: 1,
        height: 1,
        pixelFormat: 'bgra8888',
      );
      final service = _FakeSnippingService()
        ..clipResult = true
        ..snippetResult = frame;
      final coord = DesktopTrackerSnippingCoordinator(snippingService: service);

      final snip = await coord.captureSystemSnip(
        delay: Duration.zero,
      );
      expect(snip.launched, isTrue);
      expect(snip.frame, frame);

      service.snippetResult = null;
      expect(await coord.readClipboardImage(), isNull);
    });
  });
}
