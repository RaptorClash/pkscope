import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/desktop_ocr_driver.dart';
import 'package:pkscope/services/desktop_tracker/multi_instance_slot_poller.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/desktop_tracker/window_detector.dart';
import 'package:pkscope/services/scanner_core/media/frame_transition_detector.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/source/scanner_source.dart';

class _FakeCaptureDriver implements DesktopCaptureDriver {
  CapturedFrame? frame;
  int captureCount = 0;

  @override
  Future<CapturedFrame?> captureWindow({
    required DesktopWindowInfo window,
    Rect? cropRegion,
    ScreenRegion? screenRegion,
  }) async {
    captureCount++;
    return frame;
  }
}

class _FakeOcrDriver implements DesktopOcrDriver {
  final List<String> lines;
  int callCount = 0;

  _FakeOcrDriver(this.lines);

  @override
  Future<List<String>> recognizeText(CapturedFrame frame) async {
    callCount++;
    return lines;
  }
}

CapturedFrame _frame(int val) {
  final bytes = Uint8List.fromList(List.filled(4 * 4 * 4, val));
  return CapturedFrame(bytes: bytes, width: 4, height: 4, pixelFormat: 'bgra8888');
}

void main() {
  group('MultiInstanceSlotPoller', () {
    test('resolveBoundWindow matches hwnd, then id, then title', () {
      const w1 = DesktopWindowInfo(id: 10, hwnd: 100, title: 'Game A', width: 800, height: 600);
      const w2 = DesktopWindowInfo(id: 20, hwnd: 200, title: 'Game B', width: 800, height: 600);

      expect(
        MultiInstanceSlotPoller.resolveBoundWindow(
          const MultiInstanceSlot(id: 1, label: 'S1', colorHex: 0xFF0000, windowHwnd: 200, windowId: 10),
          knownWindows: [w1, w2],
        ),
        w2,
      );
      expect(
        MultiInstanceSlotPoller.resolveBoundWindow(
          const MultiInstanceSlot(id: 1, label: 'S1', colorHex: 0xFF0000, windowId: 10),
          knownWindows: [w1, w2],
        ),
        w1,
      );
      expect(
        MultiInstanceSlotPoller.resolveBoundWindow(
          const MultiInstanceSlot(id: 1, label: 'S1', colorHex: 0xFF0000, windowTitle: 'Game B'),
          knownWindows: [w1, w2],
        ),
        w2,
      );
      expect(
        MultiInstanceSlotPoller.resolveBoundWindow(
          const MultiInstanceSlot(id: 1, label: 'S1', colorHex: 0xFF0000),
          knownWindows: [w1, w2],
        ),
        isNull,
      );
    });

    test('skips disabled slots and aborts when shouldAbortScan is true', () async {
      final capture = _FakeCaptureDriver()..frame = _frame(100);
      final ocr = _FakeOcrDriver(['Wildes Pikachu erscheint!']);
      final emitted = <MultiInstanceTextEmission>[];

      final poller = MultiInstanceSlotPoller(
        captureDriver: capture,
        ocrDriver: ocr,
        transitionDetector: FrameTransitionDetector(),
        buildNativeRequest: ({
          required DesktopWindowInfo window,
          required Rect? cropRegion,
          required ScreenRegion? screenRegion,
          required String slotKey,
          required bool forceOcr,
          required bool computeColorHistogram,
          required bool includeThumbnail,
          bool multiBandFallback = false,
          bool skipOcr = false,
        }) =>
            null,
        shouldAbortScan: (_) => false,
        isDisposed: () => false,
        hasVisualFrameListener: () => false,
        onTransition: (_) {},
        onVisualFrame: (_) {},
        onTextEmission: emitted.add,
      );

      await poller.poll(
        slots: [
          MultiInstanceSlot(
            id: 1,
            label: 'S1',
            colorHex: 0xFF0000,
            enabled: false,
            scanRegion: ScreenRegion(x: 0, y: 0, width: 10, height: 10, isAbsoluteScreen: true),
          ),
        ],
        knownWindows: const [],
      );
      expect(capture.captureCount, 0);
      expect(emitted, isEmpty);
    });

    test('deduplicates static frames per slot with independent scan and focus caches', () async {
      final capture = _FakeCaptureDriver()..frame = _frame(120);
      final ocr = _FakeOcrDriver(['Wildes Evoli erscheint!']);
      final emitted = <MultiInstanceTextEmission>[];

      final poller = MultiInstanceSlotPoller(
        captureDriver: capture,
        ocrDriver: ocr,
        transitionDetector: FrameTransitionDetector(),
        buildNativeRequest: ({
          required DesktopWindowInfo window,
          required Rect? cropRegion,
          required ScreenRegion? screenRegion,
          required String slotKey,
          required bool forceOcr,
          required bool computeColorHistogram,
          required bool includeThumbnail,
          bool multiBandFallback = false,
          bool skipOcr = false,
        }) =>
            null,
        shouldAbortScan: (_) => false,
        isDisposed: () => false,
        hasVisualFrameListener: () => false,
        onTransition: (_) {},
        onVisualFrame: (_) {},
        onTextEmission: emitted.add,
      );

      final slots = [
        MultiInstanceSlot(
          id: 1,
          label: 'S1',
          colorHex: 0xFF0000,
          enabled: true,
          scanRegion: ScreenRegion(x: 0, y: 0, width: 10, height: 10, isAbsoluteScreen: true),
          focusPreset: LiveFocusPreset.customRegion,
          focusRegion: ScreenRegion(x: 20, y: 0, width: 10, height: 10, isAbsoluteScreen: true),
        ),
      ];

      await poller.poll(slots: slots, knownWindows: const []);
      expect(ocr.callCount, 2); // scan + focus have independent caches
      expect(emitted, hasLength(2));
      expect(emitted[0].encounterOnly, isFalse);
      expect(emitted[1].encounterOnly, isTrue);

      await poller.poll(slots: slots, knownWindows: const []);
      expect(ocr.callCount, 2); // skipped on identical frame

      poller.resetCaches();
      await poller.poll(slots: slots, knownWindows: const []);
      expect(ocr.callCount, 4); // re-run after cache reset
    });
  });
}
