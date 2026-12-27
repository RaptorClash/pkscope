import 'desktop_capture_driver.dart';

/// Live telemetry emitted by [DesktopWindowSource] on every OCR scan cycle.
class LiveOcrScanStatus {
  final int scanCount;
  final DateTime? lastScanAt;
  final List<String> recognizedLines;
  final CapturedFrame? latestFrame;

  const LiveOcrScanStatus({
    this.scanCount = 0,
    this.lastScanAt,
    this.recognizedLines = const [],
    this.latestFrame,
  });

  String get previewText => recognizedLines.join(' · ');
}

/// Computes sampled luminance / non-black stats for diagnosing blank or dark frames.
String computeFrameBrightnessSummary(CapturedFrame frame) {
  if (frame.width <= 0 || frame.height <= 0) return 'empty-dims';
  final isNv21 = frame.pixelFormat == 'nv21';
  if (!isNv21 && frame.pixelFormat != 'bgra8888') {
    return 'fmt=${frame.pixelFormat} (${frame.bytes.length}B)';
  }
  final totalPixels = frame.width * frame.height;
  final expectedBytes =
      isNv21 ? totalPixels + (totalPixels ~/ 2) : totalPixels * 4;
  if (frame.bytes.length < expectedBytes || expectedBytes < 1) {
    return 'short-buf (${frame.bytes.length}/$expectedBytes B)';
  }

  final step = totalPixels > 2400 ? totalPixels ~/ 1200 : 1;
  int minLuma = 255;
  int maxLuma = 0;
  int sumLuma = 0;
  int nonBlack = 0;
  int sampled = 0;

  for (int px = 0; px < totalPixels; px += step) {
    final int luma;
    if (isNv21) {
      luma = frame.bytes[px].clamp(0, 255);
    } else {
      final off = px * 4;
      final b = frame.bytes[off];
      final g = frame.bytes[off + 1];
      final r = frame.bytes[off + 2];
      luma = ((r * 299 + g * 587 + b * 114) ~/ 1000).clamp(0, 255);
    }
    if (luma < minLuma) minLuma = luma;
    if (luma > maxLuma) maxLuma = luma;
    if (luma > 5) nonBlack++;
    sumLuma += luma;
    sampled++;
  }
  if (sampled == 0) return 'no-samples';
  final avg = sumLuma ~/ sampled;
  final pct = ((nonBlack * 100) / sampled).round();
  if (maxLuma <= 2) {
    return 'luma=0..$maxLuma ALL_BLACK (nonBlack=0%)';
  }
  return 'luma=$minLuma..$maxLuma avg=$avg nonBlack=$pct%';
}

/// Computes a fast, deterministic pixel-content fingerprint over evenly sampled pixels
/// using an odd pixel stride so small localized text changes never fall between
/// stride intervals and identical static frames skip expensive OCR.
int computeFrameFingerprint(CapturedFrame frame) {
  final bytes = frame.bytes;
  int hash = 2166136261;
  hash = ((hash ^ frame.width) * 16777619) & 0x7FFFFFFF;
  hash = ((hash ^ frame.height) * 16777619) & 0x7FFFFFFF;
  hash = ((hash ^ bytes.length) * 16777619) & 0x7FFFFFFF;
  if (bytes.isEmpty) return hash;

  if (bytes.length < 4) {
    for (int i = 0; i < bytes.length; i++) {
      hash = ((hash ^ bytes[i]) * 16777619) & 0x7FFFFFFF;
    }
    return hash;
  }

  final totalPixels = bytes.length ~/ 4;
  final pixelStep = totalPixels <= 2048 ? 1 : ((totalPixels ~/ 2048) | 1);
  for (int px = 0; px < totalPixels; px += pixelStep) {
    final off = px * 4;
    final rgb = bytes[off] | (bytes[off + 1] << 8) | (bytes[off + 2] << 16);
    hash = ((hash ^ rgb) * 16777619) & 0x7FFFFFFF;
  }
  for (int i = totalPixels * 4; i < bytes.length; i++) {
    hash = ((hash ^ bytes[i]) * 16777619) & 0x7FFFFFFF;
  }
  // Always mix first & last byte so small single-line bottom/top shifts are caught
  hash = ((hash ^ bytes.first) * 16777619) & 0x7FFFFFFF;
  hash = ((hash ^ bytes.last) * 16777619) & 0x7FFFFFFF;
  return hash;
}
