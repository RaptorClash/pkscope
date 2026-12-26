import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';

import '../../../services/camera_ocr/platform_camera_ocr_driver.dart';
import '../../../services/desktop_tracker/desktop_capture_driver.dart';
import '../../../services/desktop_tracker/desktop_ocr_driver.dart';
import '../../../services/desktop_tracker/window_detector.dart';
import '../../../services/desktop_tracker/windows_desktop_bridge.dart';
import '../../../services/mobile_scanner/camera_frame_pump.dart';
import '../../../services/mobile_scanner/camera_image_converter.dart';
import '../../../services/mobile_scanner/camera_scan_region.dart';
import '../../../services/mobile_scanner/camera_still_capture_helper.dart';
import '../../../services/mobile_scanner/mobile_camera_source.dart';
import '../../../services/scanner_core/media/image_frame_decoder.dart';
import '../../../services/scanner_core/models/scanner_settings.dart';

/// Manages hardware webcam discovery, camera stream / polling frame pump,
/// photo import, and platform camera OCR driver lifecycle for
/// [DesktopTrackerScreen].
class DesktopTrackerWebcamController extends ChangeNotifier {
  final DesktopPlatformBridge? Function() bridgeResolver;
  final DesktopOcrDriver? cameraOcrDriverOverride;
  final bool disableHardwareCamera;
  final Future<CapturedFrame?> Function()? sandboxImagePicker;
  final ValueListenable<bool>? isPausedListenable;

  List<CameraDescription> cameras = const [];
  DesktopOcrDriver? cameraOcrDriver;
  MobileCameraSource? cameraSource;
  CameraController? cameraController;
  CameraFramePump? cameraFramePump;

  bool isInitializingCamera = false;
  bool isCameraPermissionDenied = false;
  String? cameraErrorText;
  bool _convertingCameraFrame = false;
  int _cameraGeneration = 0;
  bool _disposed = false;

  MobileCameraScanMode cameraScanMode = MobileCameraScanMode.autoFull;
  List<NormalizedScanRect> cameraRegions = const [];

  DesktopTrackerWebcamController({
    required this.bridgeResolver,
    this.cameraOcrDriverOverride,
    this.disableHardwareCamera = false,
    this.sandboxImagePicker,
    this.isPausedListenable,
    List<CameraDescription>? initialCameras,
  }) : cameras = initialCameras ?? const [] {
    isPausedListenable?.addListener(_onPauseStateChanged);
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _onPauseStateChanged() {
    if (_disposed) return;
    final paused = isPausedListenable?.value ?? false;
    if (paused) {
      unawaited(cameraFramePump?.pause());
    } else {
      unawaited(cameraFramePump?.resume());
    }
  }

  ValueListenable<WebOcrEngineStatus>? get webOcrStatusListenable {
    if (!kIsWeb) return null;
    final driver = cameraOcrDriver;
    if (driver is WebOcrStatusReportingDriver) {
      return (driver as WebOcrStatusReportingDriver).statusListenable;
    }
    return null;
  }

  DesktopOcrDriver ensureCameraOcrDriver({required String ocrLanguageTag}) {
    return cameraOcrDriver ??= cameraOcrDriverOverride ??
        createPlatformCameraOcrDriver(
          windowsBridge: bridgeResolver(),
          initialLanguageTag: ocrLanguageTag,
        );
  }

  MobileCameraSource ensureCameraSource({
    required String ocrLanguageTag,
    required ScanRegionPreset scanRegion,
  }) {
    final existing = cameraSource;
    if (existing != null) return existing;
    final source = MobileCameraSource(
      ocrDriver: ensureCameraOcrDriver(ocrLanguageTag: ocrLanguageTag),
    );
    source.setOcrLanguageTag(ocrLanguageTag);
    source.setPreprocessProfile(OcrPreprocessProfile.cameraDisplay);
    source.setAutoPreset(scanRegion);
    source.setScanMode(cameraScanMode);
    if (cameraRegions.isNotEmpty) {
      source.setRegions(cameraRegions);
    }
    cameraSource = source;
    return source;
  }

  void setOcrLanguageTag(String tag) {
    cameraSource?.setOcrLanguageTag(tag);
  }

  void setAutoPreset(ScanRegionPreset preset) {
    cameraSource?.setAutoPreset(preset);
  }

  void updateScanMode(MobileCameraScanMode mode) {
    cameraScanMode = mode;
    cameraSource?.setScanMode(mode);
    _safeNotify();
  }

  void updateRegions(List<NormalizedScanRect> regions) {
    cameraRegions = List.unmodifiable(regions);
    cameraSource?.setRegions(cameraRegions);
    _safeNotify();
  }

  Future<void> syncHardwareForSelection({
    required DesktopWindowInfo? window,
    required String ocrLanguageTag,
    required ScanRegionPreset scanRegion,
    required bool Function() isMounted,
    required bool Function() isScanningActive,
    required DesktopWindowInfo? Function() currentWindow,
  }) async {
    if (window == null || !window.isCameraSource) {
      await stopHardwareCamera();
      return;
    }
    if (window.cameraIndex < 0 || window.cameraIndex >= cameras.length) {
      await stopHardwareCamera();
      if (isMounted()) {
        isInitializingCamera = false;
        isCameraPermissionDenied = false;
        cameraErrorText = null;
        _safeNotify();
      }
      return;
    }
    if (disableHardwareCamera) {
      if (isMounted()) {
        isInitializingCamera = false;
        isCameraPermissionDenied = false;
        cameraErrorText = null;
        _safeNotify();
      }
      return;
    }
    await startHardwareCameraController(
      desc: cameras[window.cameraIndex],
      ocrLanguageTag: ocrLanguageTag,
      scanRegion: scanRegion,
      isMounted: isMounted,
      isScanningActive: isScanningActive,
      currentWindow: currentWindow,
    );
  }

  Future<void> stopHardwareCamera() async {
    ++_cameraGeneration;
    await _stopHardwareCameraInternal();
  }

  Future<void> _stopHardwareCameraInternal() async {
    final pump = cameraFramePump;
    cameraFramePump = null;
    await pump?.dispose();
    final prev = cameraController;
    cameraController = null;
    if (prev != null) {
      try {
        if (prev.value.isStreamingImages) {
          await prev.stopImageStream();
        }
      } catch (_) {}
      try {
        await prev.dispose();
      } catch (_) {}
    }
  }

  Future<void> startHardwareCameraController({
    required CameraDescription desc,
    required String ocrLanguageTag,
    required ScanRegionPreset scanRegion,
    required bool Function() isMounted,
    required bool Function() isScanningActive,
    required DesktopWindowInfo? Function() currentWindow,
  }) async {
    if (_disposed || !isMounted()) return;
    final gen = ++_cameraGeneration;
    isInitializingCamera = true;
    cameraErrorText = null;
    isCameraPermissionDenied = false;
    _safeNotify();
    await _stopHardwareCameraInternal();
    if (_disposed || gen != _cameraGeneration || !isMounted()) return;

    final controller = CameraController(
      desc,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: CameraImageConverter.preferredImageFormatGroup(),
    );

    try {
      await controller.initialize();
      final selected = currentWindow();
      if (_disposed ||
          gen != _cameraGeneration ||
          !isMounted() ||
          selected == null ||
          !selected.isCameraSource ||
          selected.cameraIndex != cameras.indexOf(desc)) {
        try {
          await controller.dispose();
        } catch (_) {}
        return;
      }
      cameraController = controller;
      final pump = CameraFramePump(
        forcePollingFallback: kIsWeb,
        startImageStream: () => controller.startImageStream(
          (img) => unawaited(
            _handleCameraStreamImage(
              img,
              desc.sensorOrientation,
              ocrLanguageTag: ocrLanguageTag,
              scanRegion: scanRegion,
              isScanningActive: isScanningActive,
            ),
          ),
        ),
        stopImageStream: () async {
          if (controller.value.isStreamingImages) {
            await controller.stopImageStream();
          }
        },
        captureStillBytes: () async {
          if (!controller.value.isInitialized) return null;
          final xfile = await controller.takePicture();
          return readAndDeleteCapturedXFile(xfile);
        },
        decodeStillFrame: (bytes) =>
            ImageFrameDecoder.decodeBytesToBgraFrame(bytes),
        onDecodedFrame: (frame) async {
          if (_disposed ||
              gen != _cameraGeneration ||
              !isScanningActive() ||
              (isPausedListenable?.value ?? false)) {
            return;
          }
          await ensureCameraSource(
            ocrLanguageTag: ocrLanguageTag,
            scanRegion: scanRegion,
          ).submitCameraFrame(frame);
        },
      );
      cameraFramePump = pump;
      if (isScanningActive() && !(isPausedListenable?.value ?? false)) {
        await pump.start();
      }
      if (_disposed || gen != _cameraGeneration) {
        if (identical(cameraFramePump, pump)) {
          cameraFramePump = null;
        }
        if (identical(cameraController, controller)) {
          cameraController = null;
        }
        await pump.dispose();
        try {
          await controller.dispose();
        } catch (_) {}
        return;
      }
      if (!isMounted()) return;
      isInitializingCamera = false;
      _safeNotify();
    } on CameraException catch (e) {
      try {
        await controller.dispose();
      } catch (_) {}
      if (_disposed || gen != _cameraGeneration || !isMounted()) return;
      final formatted = CameraImageConverter.formatCameraError(e);
      isInitializingCamera = false;
      isCameraPermissionDenied = formatted.isPermissionDenied;
      cameraErrorText = formatted.message;
      _safeNotify();
    } catch (e) {
      try {
        await controller.dispose();
      } catch (_) {}
      if (_disposed || gen != _cameraGeneration || !isMounted()) return;
      isInitializingCamera = false;
      cameraErrorText = e.toString();
      _safeNotify();
    }
  }

  Future<void> _handleCameraStreamImage(
    CameraImage image,
    int sensorOrientation, {
    required String ocrLanguageTag,
    required ScanRegionPreset scanRegion,
    required bool Function() isScanningActive,
  }) async {
    if (_disposed ||
        _convertingCameraFrame ||
        !isScanningActive() ||
        (isPausedListenable?.value ?? false)) {
      return;
    }
    _convertingCameraFrame = true;
    try {
      final upright = await CameraImageConverter.convertCameraImageInIsolate(
        image,
        sensorOrientation,
      );
      if (_disposed ||
          !isScanningActive() ||
          (isPausedListenable?.value ?? false)) {
        return;
      }
      if (upright != null) {
        await ensureCameraSource(
          ocrLanguageTag: ocrLanguageTag,
          scanRegion: scanRegion,
        ).submitCameraFrame(upright);
      }
    } finally {
      _convertingCameraFrame = false;
    }
  }

  Future<bool> importPhotoForWebcam({
    required String ocrLanguageTag,
    required ScanRegionPreset scanRegion,
    required bool Function() isMounted,
    required void Function(MobileCameraSource source) beforeProcess,
  }) async {
    final frame = await CameraImageConverter.pickAndDecodePhotoFrame(
      overridePicker: sandboxImagePicker,
    );
    if (frame == null || !isMounted()) return false;
    final src = ensureCameraSource(
      ocrLanguageTag: ocrLanguageTag,
      scanRegion: scanRegion,
    );
    beforeProcess(src);
    await src.processPhotoFrame(frame);
    return true;
  }

  Future<void> stopAndDisposeSource() async {
    await stopHardwareCamera();
    final source = cameraSource;
    cameraSource = null;
    final driver = cameraOcrDriver;
    cameraOcrDriver = null;
    final driverOwnedBySource =
        source != null && identical(source.ocrDriver, driver);
    await source?.dispose();
    if (!driverOwnedBySource && driver is DisposableOcrDriver) {
      try {
        await driver.dispose();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    isPausedListenable?.removeListener(_onPauseStateChanged);
    unawaited(stopAndDisposeSource());
    super.dispose();
  }
}
