import 'dart:math' as math;
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import '../desktop_tracker/desktop_capture_driver.dart';
import '../scanner_core/models/scanner_settings.dart';
import 'camera_scan_region.dart';

/// Pure-Dart image conversion, orientation, preview-to-frame ROI mapping,
/// strict pixel cropping, and display-glare preprocessing for mobile camera frames.
class CameraFrameProcessor {
  CameraFrameProcessor._();

  /// Packs a single-plane BGRA8888 image buffer stripping any row stride padding.
  static Uint8List extractPackedBgraBytes({
    required Uint8List planeBytes,
    required int width,
    required int height,
    required int bytesPerRow,
  }) {
    if (width <= 0 || height <= 0 || planeBytes.isEmpty) {
      return Uint8List(0);
    }
    final rowBytes = width * 4;
    if (bytesPerRow == rowBytes && planeBytes.length >= rowBytes * height) {
      return planeBytes.sublist(0, rowBytes * height);
    }
    final packed = Uint8List(rowBytes * height);
    for (int y = 0; y < height; y++) {
      final srcStart = y * bytesPerRow;
      final dstStart = y * rowBytes;
      if (srcStart + rowBytes <= planeBytes.length) {
        packed.setRange(dstStart, dstStart + rowBytes, planeBytes, srcStart);
      }
    }
    return packed;
  }

  /// Converts Android/iOS YUV420 planes into an upright BGRA8888 [CapturedFrame].
  static CapturedFrame? convertYuv420ToBgraFrame({
    required int width,
    required int height,
    required Uint8List yBytes,
    required Uint8List uBytes,
    required Uint8List vBytes,
    required int yRowStride,
    required int uvRowStride,
    required int uvPixelStride,
    int sensorOrientation = 0,
    String captureMethod = 'mobile_camera_yuv',
  }) {
    if (width <= 0 || height <= 0) return null;
    if (yBytes.isEmpty || uBytes.isEmpty || vBytes.isEmpty) return null;
    if (yRowStride <= 0 || uvRowStride <= 0 || uvPixelStride <= 0) return null;

    final rgbaBgra = Uint8List(width * height * 4);
    for (int y = 0; y < height; y++) {
      final yRowOffset = y * yRowStride;
      final uvRowOffset = (y >> 1) * uvRowStride;
      for (int x = 0; x < width; x++) {
        final yIdx = yRowOffset + x;
        final uvIdx = uvRowOffset + (x >> 1) * uvPixelStride;
        if (yIdx >= yBytes.length ||
            uvIdx >= uBytes.length ||
            uvIdx >= vBytes.length) {
          continue;
        }
        final yVal = yBytes[yIdx];
        final uVal = uBytes[uvIdx];
        final vVal = vBytes[uvIdx];

        final c = yVal - 16;
        final d = uVal - 128;
        final e = vVal - 128;

        final r = ((298 * c + 409 * e + 128) >> 8).clamp(0, 255);
        final g = ((298 * c - 100 * d - 208 * e + 128) >> 8).clamp(0, 255);
        final b = ((298 * c + 516 * d + 128) >> 8).clamp(0, 255);

        final outIdx = (y * width + x) * 4;
        rgbaBgra[outIdx] = b;
        rgbaBgra[outIdx + 1] = g;
        rgbaBgra[outIdx + 2] = r;
        rgbaBgra[outIdx + 3] = 255;
      }
    }

    final baseFrame = CapturedFrame(
      width: width,
      height: height,
      bytes: rgbaBgra,
      pixelFormat: 'bgra8888',
      captureMethod: captureMethod,
    );
    return rotateBgraFrame(baseFrame, sensorOrientation);
  }

  /// Converts a 2-plane semi-planar YUV420 (`Y` plane + interleaved `VU` or `UV` chroma)
  /// frame (common on Android NV21/NV12 Camera2/CameraX streams) to upright BGRA8888.
  static CapturedFrame? convertTwoPlaneYuvToBgraFrame({
    required int width,
    required int height,
    required Uint8List yBytes,
    required Uint8List uvBytes,
    required int yRowStride,
    required int uvRowStride,
    bool isNv21Order = true,
    int sensorOrientation = 0,
    String captureMethod = 'mobile_camera_yuv2',
  }) {
    if (width <= 0 || height <= 0 || yBytes.isEmpty || uvBytes.isEmpty) {
      return null;
    }
    if (yRowStride <= 0 || uvRowStride <= 0) return null;

    final bgra = Uint8List(width * height * 4);
    for (int y = 0; y < height; y++) {
      final yRowOffset = y * yRowStride;
      final uvRowOffset = (y >> 1) * uvRowStride;
      for (int x = 0; x < width; x++) {
        final yIdx = yRowOffset + x;
        final uvIdx = uvRowOffset + ((x >> 1) * 2);
        if (yIdx >= yBytes.length || uvIdx + 1 >= uvBytes.length) continue;

        final yVal = yBytes[yIdx];
        final first = uvBytes[uvIdx];
        final second = uvBytes[uvIdx + 1];
        final vVal = isNv21Order ? first : second;
        final uVal = isNv21Order ? second : first;

        final c = yVal - 16;
        final d = uVal - 128;
        final e = vVal - 128;

        final r = ((298 * c + 409 * e + 128) >> 8).clamp(0, 255);
        final g = ((298 * c - 100 * d - 208 * e + 128) >> 8).clamp(0, 255);
        final b = ((298 * c + 516 * d + 128) >> 8).clamp(0, 255);

        final outIdx = (y * width + x) * 4;
        bgra[outIdx] = b;
        bgra[outIdx + 1] = g;
        bgra[outIdx + 2] = r;
        bgra[outIdx + 3] = 255;
      }
    }

    final baseFrame = CapturedFrame(
      width: width,
      height: height,
      bytes: bgra,
      pixelFormat: 'bgra8888',
      captureMethod: captureMethod,
    );
    return rotateBgraFrame(baseFrame, sensorOrientation);
  }

  /// Converts 3-plane YUV420 planes directly into an upright, even-dimension-aligned
  /// NV21 [CapturedFrame] in a single pass without intermediate BGRA allocation or RGB math.
  static CapturedFrame? convertYuv420ToUprightNv21Frame({
    required int width,
    required int height,
    required Uint8List yBytes,
    required Uint8List uBytes,
    required Uint8List vBytes,
    required int yRowStride,
    required int uvRowStride,
    required int uvPixelStride,
    int sensorOrientation = 0,
    String captureMethod = 'mobile_camera_nv21',
  }) {
    if (width <= 0 || height <= 0) return null;
    if (yBytes.isEmpty || uBytes.isEmpty || vBytes.isEmpty) return null;
    if (yRowStride <= 0 || uvRowStride <= 0 || uvPixelStride <= 0) return null;

    final norm = ((sensorOrientation % 360) + 360) % 360;
    final swap = norm == 90 || norm == 270;
    final rotW = swap ? height : width;
    final rotH = swap ? width : height;
    final evenW = rotW.isEven ? rotW : rotW + 1;
    final evenH = rotH.isEven ? rotH : rotH + 1;
    final ySize = evenW * evenH;
    final nv21 = Uint8List(ySize + (ySize >> 1));

    if (norm == 0 && width.isEven && height.isEven) {
      if (yRowStride == width && yBytes.length >= ySize) {
        nv21.setRange(0, ySize, yBytes, 0);
      } else {
        for (int y = 0; y < height; y++) {
          final srcStart = y * yRowStride;
          if (srcStart + width <= yBytes.length) {
            nv21.setRange(y * width, (y + 1) * width, yBytes, srcStart);
          }
        }
      }
      int uvIdx = ySize;
      final halfH = height >> 1;
      final halfW = width >> 1;
      for (int cy = 0; cy < halfH; cy++) {
        final uvRow = cy * uvRowStride;
        for (int cx = 0; cx < halfW; cx++) {
          final uvOff = uvRow + cx * uvPixelStride;
          nv21[uvIdx++] = uvOff < vBytes.length ? vBytes[uvOff] : 128;
          nv21[uvIdx++] = uvOff < uBytes.length ? uBytes[uvOff] : 128;
        }
      }
      return CapturedFrame(
        width: evenW,
        height: evenH,
        bytes: nv21,
        pixelFormat: 'nv21',
        captureMethod: captureMethod,
      );
    }

    int yIdx = 0;
    for (int dy = 0; dy < evenH; dy++) {
      final cdy = dy < rotH ? dy : rotH - 1;
      for (int dx = 0; dx < evenW; dx++) {
        final cdx = dx < rotW ? dx : rotW - 1;
        final (sx, sy) = _inverseRotatePoint(cdx, cdy, norm, width, height);
        final srcOff = sy * yRowStride + sx;
        nv21[yIdx++] = srcOff < yBytes.length ? yBytes[srcOff] : 0;
      }
    }

    int uvIdx = ySize;
    for (int dy = 0; dy < evenH; dy += 2) {
      final cdy = dy < rotH ? dy : rotH - 1;
      for (int dx = 0; dx < evenW; dx += 2) {
        final cdx = dx < rotW ? dx : rotW - 1;
        final (sx, sy) = _inverseRotatePoint(cdx, cdy, norm, width, height);
        final uvOff = (sy >> 1) * uvRowStride + (sx >> 1) * uvPixelStride;
        nv21[uvIdx++] = uvOff < vBytes.length ? vBytes[uvOff] : 128;
        nv21[uvIdx++] = uvOff < uBytes.length ? uBytes[uvOff] : 128;
      }
    }

    return CapturedFrame(
      width: evenW,
      height: evenH,
      bytes: nv21,
      pixelFormat: 'nv21',
      captureMethod: captureMethod,
    );
  }

  /// Converts a 2-plane semi-planar YUV420 (`Y` + interleaved `VU`/`UV`) frame directly
  /// into an upright, even-dimension-aligned NV21 [CapturedFrame] without BGRA conversion.
  static CapturedFrame? convertTwoPlaneYuvToUprightNv21Frame({
    required int width,
    required int height,
    required Uint8List yBytes,
    required Uint8List uvBytes,
    required int yRowStride,
    required int uvRowStride,
    bool isNv21Order = true,
    int sensorOrientation = 0,
    String captureMethod = 'mobile_camera_nv21',
  }) {
    if (width <= 0 || height <= 0 || yBytes.isEmpty || uvBytes.isEmpty) {
      return null;
    }
    if (yRowStride <= 0 || uvRowStride <= 0) return null;

    final norm = ((sensorOrientation % 360) + 360) % 360;
    final swap = norm == 90 || norm == 270;
    final rotW = swap ? height : width;
    final rotH = swap ? width : height;
    final evenW = rotW.isEven ? rotW : rotW + 1;
    final evenH = rotH.isEven ? rotH : rotH + 1;
    final ySize = evenW * evenH;
    final uvSize = ySize >> 1;
    final nv21 = Uint8List(ySize + uvSize);

    if (norm == 0 && isNv21Order && width.isEven && height.isEven) {
      if (yRowStride == width && yBytes.length >= ySize) {
        nv21.setRange(0, ySize, yBytes, 0);
      } else {
        for (int y = 0; y < height; y++) {
          final srcStart = y * yRowStride;
          if (srcStart + width <= yBytes.length) {
            nv21.setRange(y * width, (y + 1) * width, yBytes, srcStart);
          }
        }
      }
      if (uvRowStride == width && uvBytes.length >= uvSize) {
        nv21.setRange(ySize, ySize + uvSize, uvBytes, 0);
      } else {
        final halfH = height >> 1;
        for (int cy = 0; cy < halfH; cy++) {
          final srcStart = cy * uvRowStride;
          if (srcStart + width <= uvBytes.length) {
            nv21.setRange(
              ySize + cy * width,
              ySize + (cy + 1) * width,
              uvBytes,
              srcStart,
            );
          }
        }
      }
      return CapturedFrame(
        width: evenW,
        height: evenH,
        bytes: nv21,
        pixelFormat: 'nv21',
        captureMethod: captureMethod,
      );
    }

    int yIdx = 0;
    for (int dy = 0; dy < evenH; dy++) {
      final cdy = dy < rotH ? dy : rotH - 1;
      for (int dx = 0; dx < evenW; dx++) {
        final cdx = dx < rotW ? dx : rotW - 1;
        final (sx, sy) = _inverseRotatePoint(cdx, cdy, norm, width, height);
        final srcOff = sy * yRowStride + sx;
        nv21[yIdx++] = srcOff < yBytes.length ? yBytes[srcOff] : 0;
      }
    }

    int uvIdx = ySize;
    for (int dy = 0; dy < evenH; dy += 2) {
      final cdy = dy < rotH ? dy : rotH - 1;
      for (int dx = 0; dx < evenW; dx += 2) {
        final cdx = dx < rotW ? dx : rotW - 1;
        final (sx, sy) = _inverseRotatePoint(cdx, cdy, norm, width, height);
        final uvOff = (sy >> 1) * uvRowStride + ((sx >> 1) * 2);
        if (uvOff + 1 < uvBytes.length) {
          final first = uvBytes[uvOff];
          final second = uvBytes[uvOff + 1];
          nv21[uvIdx++] = isNv21Order ? first : second;
          nv21[uvIdx++] = isNv21Order ? second : first;
        } else {
          nv21[uvIdx++] = 128;
          nv21[uvIdx++] = 128;
        }
      }
    }

    return CapturedFrame(
      width: evenW,
      height: evenH,
      bytes: nv21,
      pixelFormat: 'nv21',
      captureMethod: captureMethod,
    );
  }

  @pragma('vm:prefer-inline')
  static (int, int) _inverseRotatePoint(
    int dx,
    int dy,
    int norm,
    int srcW,
    int srcH,
  ) {
    return switch (norm) {
      90 => (dy, srcH - 1 - dx),
      180 => (srcW - 1 - dx, srcH - 1 - dy),
      270 => (srcW - 1 - dy, dx),
      _ => (dx, dy),
    };
  }

  /// Maps Flutter [DeviceOrientation] to clockwise device rotation degrees.
  static int deviceOrientationToDegrees(DeviceOrientation? orientation) {
    return switch (orientation) {
      DeviceOrientation.landscapeLeft => 90,
      DeviceOrientation.portraitDown => 180,
      DeviceOrientation.landscapeRight => 270,
      DeviceOrientation.portraitUp || null => 0,
    };
  }

  /// Resolves the effective clockwise rotation needed to make a camera sensor frame
  /// upright for OCR, accounting for both [sensorOrientation] and [deviceRotationDegrees].
  static int resolveEffectiveRotationDegrees({
    required int sensorOrientation,
    required int deviceRotationDegrees,
    bool isFrontCamera = false,
  }) {
    final s = ((sensorOrientation % 360) + 360) % 360;
    final d = ((deviceRotationDegrees % 360) + 360) % 360;
    if (isFrontCamera) {
      return (s + d) % 360;
    }
    return (s - d + 360) % 360;
  }

  /// Rotates a BGRA8888 [CapturedFrame] clockwise by 0, 90, 180, or 270 degrees.
  static CapturedFrame rotateBgraFrame(CapturedFrame frame, int degrees) {
    final norm = ((degrees % 360) + 360) % 360;
    if (norm == 0 ||
        frame.width <= 0 ||
        frame.height <= 0 ||
        frame.pixelFormat != 'bgra8888') {
      return frame;
    }

    final srcW = frame.width;
    final srcH = frame.height;
    final src = frame.bytes;
    if (src.length < srcW * srcH * 4) return frame;

    final swap = norm == 90 || norm == 270;
    final dstW = swap ? srcH : srcW;
    final dstH = swap ? srcW : srcH;
    final dst = Uint8List(dstW * dstH * 4);

    for (int sy = 0; sy < srcH; sy++) {
      for (int sx = 0; sx < srcW; sx++) {
        int dx;
        int dy;
        switch (norm) {
          case 90:
            dx = srcH - 1 - sy;
            dy = sx;
            break;
          case 180:
            dx = srcW - 1 - sx;
            dy = srcH - 1 - sy;
            break;
          case 270:
            dx = sy;
            dy = srcW - 1 - sx;
            break;
          default:
            dx = sx;
            dy = sy;
        }
        final sOff = (sy * srcW + sx) * 4;
        final dOff = (dy * dstW + dx) * 4;
        dst[dOff] = src[sOff];
        dst[dOff + 1] = src[sOff + 1];
        dst[dOff + 2] = src[sOff + 2];
        dst[dOff + 3] = src[sOff + 3];
      }
    }

    return CapturedFrame(
      width: dstW,
      height: dstH,
      bytes: dst,
      pixelFormat: 'bgra8888',
      captureMethod: frame.captureMethod,
    );
  }

  /// Maps a rectangle drawn in camera preview widget coordinates into normalized `[0..1]`
  /// frame coordinates, compensating for [BoxFit.cover] / [BoxFit.contain] letterboxing or cropping.
  static Rect mapWidgetRectToNormalized({
    required Rect widgetRect,
    required Size widgetSize,
    required Size frameSize,
    BoxFit fit = BoxFit.cover,
  }) {
    if (widgetSize.width <= 0 ||
        widgetSize.height <= 0 ||
        frameSize.width <= 0 ||
        frameSize.height <= 0) {
      return const Rect.fromLTWH(0, 0, 1, 1);
    }

    final fitted = applyBoxFit(fit, frameSize, widgetSize);
    final sourceSize = fitted.source;
    final destSize = fitted.destination;
    final srcDx = (frameSize.width - sourceSize.width) / 2.0;
    final srcDy = (frameSize.height - sourceSize.height) / 2.0;
    final dstDx = (widgetSize.width - destSize.width) / 2.0;
    final dstDy = (widgetSize.height - destSize.height) / 2.0;

    final scaleX = destSize.width / sourceSize.width;
    final scaleY = destSize.height / sourceSize.height;
    if (scaleX <= 0 || scaleY <= 0) {
      return const Rect.fromLTWH(0, 0, 1, 1);
    }

    final frameLeft =
        (srcDx + (widgetRect.left - dstDx) / scaleX).clamp(0.0, frameSize.width);
    final frameTop =
        (srcDy + (widgetRect.top - dstDy) / scaleY).clamp(0.0, frameSize.height);
    final frameRight =
        (srcDx + (widgetRect.right - dstDx) / scaleX).clamp(0.0, frameSize.width);
    final frameBottom =
        (srcDy + (widgetRect.bottom - dstDy) / scaleY).clamp(0.0, frameSize.height);

    final normL = (frameLeft / frameSize.width).clamp(0.0, 1.0);
    final normT = (frameTop / frameSize.height).clamp(0.0, 1.0);
    final normR = (frameRight / frameSize.width).clamp(normL, 1.0);
    final normB = (frameBottom / frameSize.height).clamp(normT, 1.0);

    return Rect.fromLTRB(normL, normT, normR, normB);
  }

  /// Strictly crops a BGRA8888 or NV21 [CapturedFrame] to the pixel bounds of [region],
  /// guaranteeing no text outside the drawn rectangle leaks into OCR.
  static CapturedFrame? cropFrameToNormalizedRect(
    CapturedFrame frame,
    NormalizedScanRect region,
  ) {
    if (frame.width <= 0 || frame.height <= 0) {
      return null;
    }
    if (frame.pixelFormat == 'nv21') {
      return _cropNv21FrameToNormalizedRect(frame, region);
    }
    if (frame.pixelFormat != 'bgra8888') {
      return null;
    }
    final expectedLen = frame.width * frame.height * 4;
    if (frame.bytes.length < expectedLen) return null;

    final x0 = (region.left * frame.width).floor().clamp(0, frame.width - 1);
    final y0 = (region.top * frame.height).floor().clamp(0, frame.height - 1);
    final cropW = math.max(
      1,
      math.min(frame.width - x0, (region.width * frame.width).round()),
    );
    final cropH = math.max(
      1,
      math.min(frame.height - y0, (region.height * frame.height).round()),
    );

    final out = Uint8List(cropW * cropH * 4);
    final src = frame.bytes;
    final rowBytes = cropW * 4;
    for (int row = 0; row < cropH; row++) {
      final srcStart = ((y0 + row) * frame.width + x0) * 4;
      final dstStart = row * rowBytes;
      out.setRange(dstStart, dstStart + rowBytes, src, srcStart);
    }

    return CapturedFrame(
      width: cropW,
      height: cropH,
      bytes: out,
      pixelFormat: 'bgra8888',
      captureMethod: '${frame.captureMethod ?? 'camera'}_roi',
    );
  }

  static CapturedFrame? _cropNv21FrameToNormalizedRect(
    CapturedFrame frame,
    NormalizedScanRect region,
  ) {
    if (frame.width < 2 ||
        frame.height < 2 ||
        !frame.width.isEven ||
        !frame.height.isEven) {
      return null;
    }
    final ySize = frame.width * frame.height;
    final expectedLen = ySize + (ySize ~/ 2);
    if (frame.bytes.length < expectedLen) return null;

    final x0 = ((region.left * frame.width).floor().clamp(0, frame.width - 2)) & ~1;
    final y0 = ((region.top * frame.height).floor().clamp(0, frame.height - 2)) & ~1;
    final maxW = (frame.width - x0) & ~1;
    final maxH = (frame.height - y0) & ~1;
    if (maxW < 2 || maxH < 2) return null;

    final rawW = math.max(2, (region.width * frame.width).round());
    final rawH = math.max(2, (region.height * frame.height).round());
    final cropW = math.max(2, math.min(maxW, rawW) & ~1);
    final cropH = math.max(2, math.min(maxH, rawH) & ~1);

    final dstYSize = cropW * cropH;
    final out = Uint8List(dstYSize + (dstYSize >> 1));
    final src = frame.bytes;

    for (int row = 0; row < cropH; row++) {
      final srcStart = (y0 + row) * frame.width + x0;
      final dstStart = row * cropW;
      out.setRange(dstStart, dstStart + cropW, src, srcStart);
    }

    final uvRows = cropH >> 1;
    final srcUvStartRow = y0 >> 1;
    for (int row = 0; row < uvRows; row++) {
      final srcStart = ySize + (srcUvStartRow + row) * frame.width + x0;
      final dstStart = dstYSize + row * cropW;
      out.setRange(dstStart, dstStart + cropW, src, srcStart);
    }

    return CapturedFrame(
      width: cropW,
      height: cropH,
      bytes: out,
      pixelFormat: 'nv21',
      captureMethod: '${frame.captureMethod ?? 'camera'}_roi',
    );
  }

  static Uint8List _buildContrastLut(
    int minLuma,
    int span,
    double contrastBoost,
  ) {
    final lut = Uint8List(256);
    for (int v = 0; v < 256; v++) {
      final stretched = ((v - minLuma) * 255.0) / span;
      final boosted = ((stretched - 128.0) * contrastBoost) + 128.0;
      lut[v] = boosted.round().clamp(0, 255);
    }
    return lut;
  }

  /// Applies contrast/luminance preprocessing suited to photographed LCD/OLED displays.
  static CapturedFrame applyPreprocessProfile(
    CapturedFrame frame,
    OcrPreprocessProfile profile,
  ) {
    if (profile == OcrPreprocessProfile.standard ||
        frame.width <= 0 ||
        frame.height <= 0 ||
        frame.bytes.isEmpty) {
      return frame;
    }

    final contrastBoost =
        profile == OcrPreprocessProfile.pixelArtDs ? 1.25 : 1.15;

    if (frame.pixelFormat == 'nv21') {
      final pixelCount = frame.width * frame.height;
      final expectedLen = pixelCount + (pixelCount ~/ 2);
      if (frame.bytes.length < expectedLen) return frame;

      int minLuma = 255;
      int maxLuma = 0;
      final step = pixelCount > 4000 ? pixelCount ~/ 2000 : 1;
      for (int p = 0; p < pixelCount; p += step) {
        final luma = frame.bytes[p];
        if (luma < minLuma) minLuma = luma;
        if (luma > maxLuma) maxLuma = luma;
      }

      final span = maxLuma - minLuma;
      if (span < 8) return frame;

      final lut = _buildContrastLut(minLuma, span, contrastBoost);
      final bytes = Uint8List.fromList(frame.bytes);
      for (int i = 0; i < pixelCount; i++) {
        bytes[i] = lut[bytes[i]];
      }

      return CapturedFrame(
        width: frame.width,
        height: frame.height,
        bytes: bytes,
        pixelFormat: frame.pixelFormat,
        captureMethod: frame.captureMethod,
      );
    }

    final fmt = frame.pixelFormat.toLowerCase();
    final isRgba = fmt == 'rgba8888';
    if (fmt != 'bgra8888' && !isRgba) {
      return frame;
    }
    final rOff = isRgba ? 0 : 2;
    final bOff = isRgba ? 2 : 0;

    final pixelCount = frame.width * frame.height;
    if (frame.bytes.length < pixelCount * 4) return frame;
    final bytes = Uint8List.fromList(frame.bytes);

    // Sample luminance min/max to stretch washed-out camera display contrast
    int minLuma = 255;
    int maxLuma = 0;
    final step = pixelCount > 4000 ? pixelCount ~/ 2000 : 1;
    for (int p = 0; p < pixelCount; p += step) {
      final off = p * 4;
      final luma =
          (bytes[off + rOff] * 299 +
                  bytes[off + 1] * 587 +
                  bytes[off + bOff] * 114) ~/
              1000;
      if (luma < minLuma) minLuma = luma;
      if (luma > maxLuma) maxLuma = luma;
    }

    final span = maxLuma - minLuma;
    if (span < 8) return frame;

    final lut = _buildContrastLut(minLuma, span, contrastBoost);
    for (int i = 0; i + 3 < bytes.length; i += 4) {
      bytes[i] = lut[bytes[i]];
      bytes[i + 1] = lut[bytes[i + 1]];
      bytes[i + 2] = lut[bytes[i + 2]];
    }

    return CapturedFrame(
      width: frame.width,
      height: frame.height,
      bytes: bytes,
      pixelFormat: frame.pixelFormat,
      captureMethod: frame.captureMethod,
    );
  }

  /// Converts a BGRA8888 [CapturedFrame] to an even-dimension-aligned NV21 payload
  /// (`Y` plane followed by interleaved `VU` chroma) required by Android Google ML Kit.
  /// Odd dimensions (e.g. from arbitrary user-drawn ROIs) are edge-padded by 1 pixel so
  /// no characters are clipped and the NV21 chroma plane never overflows or truncates.
  static ({int width, int height, Uint8List bytes}) bgraToEvenAlignedNv21(
    CapturedFrame frame,
  ) {
    final srcW = frame.width;
    final srcH = frame.height;
    if (srcW <= 0 || srcH <= 0 || frame.bytes.length < srcW * srcH * 4) {
      return (width: 0, height: 0, bytes: Uint8List(0));
    }

    final evenW = srcW.isEven ? srcW : srcW + 1;
    final evenH = srcH.isEven ? srcH : srcH + 1;
    final frameSize = evenW * evenH;
    final nv21 = Uint8List(frameSize + (frameSize ~/ 2));
    int yIndex = 0;
    int uvIndex = frameSize;

    for (int j = 0; j < evenH; j++) {
      final sj = j < srcH ? j : srcH - 1;
      for (int i = 0; i < evenW; i++) {
        final si = i < srcW ? i : srcW - 1;
        final off = (sj * srcW + si) * 4;
        final b = frame.bytes[off];
        final g = frame.bytes[off + 1];
        final r = frame.bytes[off + 2];

        final y = (((66 * r + 129 * g + 25 * b + 128) >> 8) + 16).clamp(0, 255);
        nv21[yIndex++] = y;

        if ((j & 1) == 0 && (i & 1) == 0 && uvIndex + 1 < nv21.length) {
          final u = (((-38 * r - 74 * g + 112 * b + 128) >> 8) + 128).clamp(0, 255);
          final v = (((112 * r - 94 * g - 18 * b + 128) >> 8) + 128).clamp(0, 255);
          nv21[uvIndex++] = v;
          nv21[uvIndex++] = u;
        }
      }
    }
    return (width: evenW, height: evenH, bytes: nv21);
  }

  /// Converts a BGRA8888 [CapturedFrame] to NV21 (`Y` plane followed by interleaved `VU` chroma)
  /// required by Android Google ML Kit `InputImage.fromBytes`.
  static Uint8List bgraToNv21(CapturedFrame frame) {
    return bgraToEvenAlignedNv21(frame).bytes;
  }
}
