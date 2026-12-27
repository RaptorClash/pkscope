import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/screens/desktop_tracker/controllers/desktop_tracker_background_handoff.dart';

void main() {
  group('DesktopTrackerBackgroundHandoff.shouldKeepAlive', () {
    test('returns false when keepTrackingInBackground is disabled', () {
      expect(
        DesktopTrackerBackgroundHandoff.shouldKeepAlive(
          keepTrackingInBackground: false,
          isCameraSourceSelected: false,
          autoCounterUsingThisCoordinator: false,
          isServiceTrackingActive: true,
          isScanningActive: true,
          hasUserToggledScan: true,
          hasCustomScreenRegion: true,
          showFloatingHud: true,
        ),
        isFalse,
      );
    });

    test('returns false for camera source unless auto-counter owns coordinator', () {
      expect(
        DesktopTrackerBackgroundHandoff.shouldKeepAlive(
          keepTrackingInBackground: true,
          isCameraSourceSelected: true,
          autoCounterUsingThisCoordinator: false,
          isServiceTrackingActive: true,
          isScanningActive: true,
          hasUserToggledScan: true,
          hasCustomScreenRegion: true,
          showFloatingHud: true,
        ),
        isFalse,
      );

      expect(
        DesktopTrackerBackgroundHandoff.shouldKeepAlive(
          keepTrackingInBackground: true,
          isCameraSourceSelected: true,
          autoCounterUsingThisCoordinator: true,
          isServiceTrackingActive: false,
          isScanningActive: false,
          hasUserToggledScan: false,
          hasCustomScreenRegion: false,
          showFloatingHud: false,
        ),
        isTrue,
      );
    });

    test('keeps alive for desktop when any tracking signal is active', () {
      expect(
        DesktopTrackerBackgroundHandoff.shouldKeepAlive(
          keepTrackingInBackground: true,
          isCameraSourceSelected: false,
          autoCounterUsingThisCoordinator: false,
          isServiceTrackingActive: false,
          isScanningActive: false,
          hasUserToggledScan: false,
          hasCustomScreenRegion: false,
          showFloatingHud: false,
        ),
        isFalse,
      );
      expect(
        DesktopTrackerBackgroundHandoff.shouldKeepAlive(
          keepTrackingInBackground: true,
          isCameraSourceSelected: false,
          autoCounterUsingThisCoordinator: false,
          isServiceTrackingActive: false,
          isScanningActive: false,
          hasUserToggledScan: false,
          hasCustomScreenRegion: false,
          showFloatingHud: true,
        ),
        isTrue,
      );
    });
  });
}
