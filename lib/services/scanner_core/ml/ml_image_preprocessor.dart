import 'dart:math' as math;
import 'dart:typed_data';

import '../../desktop_tracker/desktop_capture_driver.dart';
import '../../desktop_tracker/screen_region.dart';
import 'ml_form_manifest.dart';

/// Pure-Dart bilinear resizer and channel normalizer converting raw
/// `bgra8888` / `rgba8888` [CapturedFrame] pixels into flat `Float32List`
/// tensors matching [MlFormManifest.inputLayout], `mean`, and `std`.
class MlImagePreprocessor {
  MlImagePreprocessor._();

  /// Converts [frame] into a normalized float32 tensor of shape `[1, 3, H, W]`
  /// (`NCHW`) or `[1, H, W, 3]` (`NHWC`).
  ///
  /// Returns `null` when [frame] has invalid dimensions, truncated pixel bytes,
  /// or an unsupported pixel format.
  static Float32List? preprocess(
    CapturedFrame frame,
    MlFormManifest manifest, {
    ScreenRegion? spriteRegion,
    bool isPreCropped = false,
  }) {
    if (frame.width <= 0 || frame.height <= 0) return null;
    final format = frame.pixelFormat.toLowerCase();
    final bool isBgra;
    if (format == 'bgra8888') {
      isBgra = true;
    } else if (format == 'rgba8888') {
      isBgra = false;
    } else {
      return null;
    }

    final expectedBytes = frame.width * frame.height * 4;
    if (frame.bytes.length < expectedBytes || expectedBytes < 4) return null;

    int x0;
    int y0;
    int x1;
    int y1;
    if (spriteRegion != null) {
      x0 = spriteRegion.x.floor().clamp(0, frame.width - 1);
      y0 = spriteRegion.y.floor().clamp(0, frame.height - 1);
      x1 = (spriteRegion.x + spriteRegion.width)
          .ceil()
          .clamp(x0 + 1, frame.width);
      y1 = (spriteRegion.y + spriteRegion.height)
          .ceil()
          .clamp(y0 + 1, frame.height);
    } else if (isPreCropped) {
      x0 = 0;
      y0 = 0;
      x1 = frame.width;
      y1 = frame.height;
    } else {
      // Matches VisualFormColorMatcher default opponent battle sprite crop.
      x0 = (frame.width * 0.50).floor();
      x1 = math.max(x0 + 1, (frame.width * 0.90).ceil());
      y0 = (frame.height * 0.12).floor();
      y1 = math.max(y0 + 1, (frame.height * 0.58).ceil());
    }

    final cropW = x1 - x0;
    final cropH = y1 - y0;
    if (cropW <= 0 || cropH <= 0) return null;

    final outW = manifest.inputWidth;
    final outH = manifest.inputHeight;
    final planeSize = outW * outH;
    final tensor = Float32List(3 * planeSize);

    final meanR = manifest.mean[0];
    final meanG = manifest.mean[1];
    final meanB = manifest.mean[2];
    final invStdR = 1.0 / manifest.std[0];
    final invStdG = 1.0 / manifest.std[1];
    final invStdB = 1.0 / manifest.std[2];
    final bytes = frame.bytes;
    final frameW = frame.width;
    final rOff = isBgra ? 2 : 0;
    const gOff = 1;
    final bOff = isBgra ? 0 : 2;
    final isNchw = manifest.inputLayout == MlInputLayout.nchw;

    for (int dy = 0; dy < outH; dy++) {
      final sy = y0 + (outH > 1 ? (dy / (outH - 1)) * (cropH - 1) : 0.0);
      final sy0 = sy.floor().clamp(y0, y1 - 1);
      final sy1 = math.min(sy0 + 1, y1 - 1);
      final fy = sy - sy0;
      final invFy = 1.0 - fy;

      for (int dx = 0; dx < outW; dx++) {
        final sx = x0 + (outW > 1 ? (dx / (outW - 1)) * (cropW - 1) : 0.0);
        final sx0 = sx.floor().clamp(x0, x1 - 1);
        final sx1 = math.min(sx0 + 1, x1 - 1);
        final fx = sx - sx0;
        final invFx = 1.0 - fx;

        final i00 = (sy0 * frameW + sx0) * 4;
        final i10 = (sy0 * frameW + sx1) * 4;
        final i01 = (sy1 * frameW + sx0) * 4;
        final i11 = (sy1 * frameW + sx1) * 4;

        final w00 = invFx * invFy;
        final w10 = fx * invFy;
        final w01 = invFx * fy;
        final w11 = fx * fy;

        final r = (bytes[i00 + rOff] * w00 +
                bytes[i10 + rOff] * w10 +
                bytes[i01 + rOff] * w01 +
                bytes[i11 + rOff] * w11) /
            255.0;
        final g = (bytes[i00 + gOff] * w00 +
                bytes[i10 + gOff] * w10 +
                bytes[i01 + gOff] * w01 +
                bytes[i11 + gOff] * w11) /
            255.0;
        final b = (bytes[i00 + bOff] * w00 +
                bytes[i10 + bOff] * w10 +
                bytes[i01 + bOff] * w01 +
                bytes[i11 + bOff] * w11) /
            255.0;

        final nr = (r - meanR) * invStdR;
        final ng = (g - meanG) * invStdG;
        final nb = (b - meanB) * invStdB;

        final pixelIdx = dy * outW + dx;
        if (isNchw) {
          tensor[pixelIdx] = nr;
          tensor[planeSize + pixelIdx] = ng;
          tensor[2 * planeSize + pixelIdx] = nb;
        } else {
          final base = pixelIdx * 3;
          tensor[base] = nr;
          tensor[base + 1] = ng;
          tensor[base + 2] = nb;
        }
      }
    }

    return tensor;
  }
}
