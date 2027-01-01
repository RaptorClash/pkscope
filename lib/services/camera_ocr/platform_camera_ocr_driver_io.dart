import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../desktop_tracker/desktop_capture_driver.dart';
import '../desktop_tracker/desktop_ocr_driver.dart';
import '../desktop_tracker/windows_desktop_bridge.dart';
import '../mobile_scanner/camera_frame_processor.dart';
import '../mobile_scanner/mobile_ocr_driver.dart';
import '../scanner_core/models/scanner_settings.dart';

/// Output returned by an invoked Linux OCR subprocess.
class LinuxOcrProcessResult {
  final int exitCode;
  final String stdout;
  final String stderr;

  const LinuxOcrProcessResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });
}

/// Exception thrown when the `tesseract` binary cannot be spawned on Linux.
class LinuxOcrExecutableMissingException implements Exception {
  final String message;

  const LinuxOcrExecutableMissingException(this.message);

  @override
  String toString() => message;
}

/// Exception thrown when the Linux `tesseract` subprocess exceeds its timeout.
class LinuxOcrTimeoutException implements Exception {
  final Duration timeout;

  const LinuxOcrTimeoutException(this.timeout);

  @override
  String toString() =>
      'tesseract timed out after ${timeout.inMilliseconds}ms';
}

typedef LinuxProcessRunner = Future<LinuxOcrProcessResult> Function(
  String executable,
  List<String> arguments, {
  required Uint8List stdinBytes,
});

/// Windows Camera OCR driver reusing native WinRT `Windows Media OCR` over [DesktopPlatformBridge].
class WindowsCameraOcrDriver
    implements
        LanguageAwareOcrDriver,
        PreprocessAwareOcrDriver,
        DiagnosticOcrDriver {
  final DesktopPlatformBridge bridge;
  String? _languageTag;
  OcrPreprocessProfile _preprocessProfile;
  @override
  String? lastDiagnosticHint;

  WindowsCameraOcrDriver({
    DesktopPlatformBridge? bridge,
    String? initialLanguageTag,
    OcrPreprocessProfile initialPreprocessProfile =
        OcrPreprocessProfile.cameraDisplay,
  })  : bridge = bridge ?? WindowsDesktopBridge.instance,
        _languageTag = initialLanguageTag,
        _preprocessProfile = initialPreprocessProfile;

  @override
  String? get languageTag => _languageTag;

  @override
  void setLanguageTag(String? languageTag) {
    _languageTag = languageTag;
  }

  @override
  OcrPreprocessProfile get preprocessProfile => _preprocessProfile;

  @override
  void setPreprocessProfile(OcrPreprocessProfile profile) {
    _preprocessProfile = profile;
  }

  @override
  Future<List<String>> recognizeText(CapturedFrame frame) async {
    if (frame.width <= 0 || frame.height <= 0 || frame.bytes.isEmpty) {
      return const [];
    }
    final result = await bridge.recognizeText(
      frame,
      languageTag: _languageTag,
      preprocessProfile: _preprocessProfile.name,
    );
    if (!result.ocrSucceeded) {
      lastDiagnosticHint = result.errorHint ?? 'Windows Media OCR fehlgeschlagen';
      return const [];
    }
    lastDiagnosticHint = null;
    return result.lines
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList(growable: false);
  }
}

/// macOS Camera OCR driver backed by native Apple Vision (`VNRecognizeTextRequest`).
class MacosVisionOcrDriver
    implements
        LanguageAwareOcrDriver,
        PreprocessAwareOcrDriver,
        DiagnosticOcrDriver {
  final MethodChannel channel;
  String? _languageTag;
  OcrPreprocessProfile _preprocessProfile;
  @override
  String? lastDiagnosticHint;

  MacosVisionOcrDriver({
    this.channel = const MethodChannel('pkscope/macos_vision_ocr'),
    String? initialLanguageTag,
    OcrPreprocessProfile initialPreprocessProfile =
        OcrPreprocessProfile.cameraDisplay,
  })  : _languageTag = initialLanguageTag,
        _preprocessProfile = initialPreprocessProfile;

  @override
  String? get languageTag => _languageTag;

  @override
  void setLanguageTag(String? languageTag) {
    _languageTag = languageTag;
  }

  @override
  OcrPreprocessProfile get preprocessProfile => _preprocessProfile;

  @override
  void setPreprocessProfile(OcrPreprocessProfile profile) {
    _preprocessProfile = profile;
  }

  @override
  Future<List<String>> recognizeText(CapturedFrame frame) async {
    if (frame.width <= 0 || frame.height <= 0 || frame.bytes.isEmpty) {
      return const [];
    }
    final processed = CameraFrameProcessor.applyPreprocessProfile(
      frame,
      _preprocessProfile,
    );
    try {
      final raw = await channel.invokeMapMethod<String, dynamic>(
        'recognizeText',
        {
          'width': processed.width,
          'height': processed.height,
          'pixelFormat': processed.pixelFormat,
          'bytes': processed.bytes,
          if (_languageTag != null && _languageTag!.isNotEmpty)
            'languageTag': _languageTag,
          'preprocessProfile': _preprocessProfile.name,
        },
      );
      if (raw == null) {
        lastDiagnosticHint = 'macOS Vision Channel hat null geliefert';
        return const [];
      }
      final succeeded = raw['ocrSucceeded'] as bool? ?? true;
      if (!succeeded) {
        lastDiagnosticHint =
            raw['errorHint']?.toString() ?? 'macOS Vision OCR fehlgeschlagen';
        return const [];
      }
      final linesRaw = raw['lines'] as List? ?? const [];
      lastDiagnosticHint = null;
      return linesRaw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    } on MissingPluginException {
      lastDiagnosticHint =
          'macOS Vision OCR Channel nicht registriert (kein macOS-Build).';
      return const [];
    } catch (e) {
      lastDiagnosticHint = 'macOS Vision OCR Fehler: $e';
      return const [];
    }
  }
}

/// Linux Camera OCR driver invoking system `tesseract` CLI via binary PPM (`P6`) stdin.
class LinuxTesseractOcrDriver
    implements
        LanguageAwareOcrDriver,
        PreprocessAwareOcrDriver,
        DiagnosticOcrDriver {
  final LinuxProcessRunner _processRunner;
  final Duration timeout;
  String? _languageTag;
  OcrPreprocessProfile _preprocessProfile;
  @override
  String? lastDiagnosticHint;

  LinuxTesseractOcrDriver({
    String? initialLanguageTag,
    OcrPreprocessProfile initialPreprocessProfile =
        OcrPreprocessProfile.cameraDisplay,
    LinuxProcessRunner? processRunner,
    this.timeout = const Duration(seconds: 5),
  })  : _languageTag = initialLanguageTag,
        _preprocessProfile = initialPreprocessProfile,
        _processRunner = processRunner ??
            ((executable, arguments, {required stdinBytes}) =>
                _defaultProcessRunner(
                  executable,
                  arguments,
                  stdinBytes: stdinBytes,
                  timeout: timeout,
                ));

  @override
  String? get languageTag => _languageTag;

  @override
  void setLanguageTag(String? languageTag) {
    _languageTag = languageTag;
  }

  @override
  OcrPreprocessProfile get preprocessProfile => _preprocessProfile;

  @override
  void setPreprocessProfile(OcrPreprocessProfile profile) {
    _preprocessProfile = profile;
  }

  /// Maps PKScope / BCP-47 language codes to installed Tesseract traineddata codes.
  static String mapLanguageToTesseract(String? languageTag) {
    final norm = (languageTag ?? '').trim().toLowerCase();
    if (norm.startsWith('de')) return 'deu';
    if (norm.startsWith('fr')) return 'fra';
    if (norm.startsWith('es')) return 'spa';
    if (norm.startsWith('it')) return 'ita';
    if (norm.startsWith('ja')) return 'jpn';
    if (norm.startsWith('ko')) return 'kor';
    if (norm.startsWith('zh-hant') || norm.startsWith('zh_tw')) {
      return 'chi_tra';
    }
    if (norm.startsWith('zh')) return 'chi_sim';
    if (norm.startsWith('nl')) return 'nld';
    if (norm.startsWith('pl')) return 'pol';
    if (norm.startsWith('pt')) return 'por';
    if (norm.startsWith('ru')) return 'rus';
    return 'eng';
  }

  /// Encodes raw pixels (`bgra8888`, `rgba8888`, or `rgb888`) into an uncompressed
  /// binary PPM (`P6`) buffer for `tesseract stdin`.
  static Uint8List encodeAsPpm(CapturedFrame frame) {
    final header = ascii.encode('P6\n${frame.width} ${frame.height}\n255\n');
    final pixelCount = frame.width * frame.height;
    final out = Uint8List(header.length + pixelCount * 3);
    out.setAll(0, header);
    final src = frame.bytes;
    final fmt = frame.pixelFormat.trim().toLowerCase();
    int dstIdx = header.length;

    if (fmt == 'rgb888') {
      final copyLen =
          src.length < pixelCount * 3 ? src.length : pixelCount * 3;
      out.setRange(dstIdx, dstIdx + copyLen, src, 0);
      return out;
    }

    final isRgba = fmt == 'rgba8888';
    for (int i = 0; i < pixelCount; i++) {
      final srcIdx = i * 4;
      if (srcIdx + 2 >= src.length) break;
      if (isRgba) {
        out[dstIdx++] = src[srcIdx]; // R
        out[dstIdx++] = src[srcIdx + 1]; // G
        out[dstIdx++] = src[srcIdx + 2]; // B
      } else {
        out[dstIdx++] = src[srcIdx + 2]; // R
        out[dstIdx++] = src[srcIdx + 1]; // G
        out[dstIdx++] = src[srcIdx]; // B
      }
    }
    return out;
  }

  /// Backwards-compatible wrapper for [encodeAsPpm].
  static Uint8List encodeBgraAsPpm(CapturedFrame frame) => encodeAsPpm(frame);

  static Future<LinuxOcrProcessResult> _defaultProcessRunner(
    String executable,
    List<String> arguments, {
    required Uint8List stdinBytes,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    try {
      final process = await Process.start(executable, arguments);
      // Attach stdout/stderr listeners BEFORE writing stdin to avoid pipe buffer deadlocks.
      final stdoutFuture = utf8.decodeStream(process.stdout);
      final stderrFuture = utf8.decodeStream(process.stderr);

      Future<void> writeStdin() async {
        try {
          process.stdin.add(stdinBytes);
          await process.stdin.close();
        } catch (_) {
          // Process may exit early (broken pipe); exitCode/stderr will report why.
        }
      }

      try {
        final (_, exitCode, stdoutStr, stderrStr) = await (
          writeStdin(),
          process.exitCode,
          stdoutFuture,
          stderrFuture,
        ).wait.timeout(timeout);
        return LinuxOcrProcessResult(
          exitCode: exitCode,
          stdout: stdoutStr,
          stderr: stderrStr,
        );
      } on TimeoutException {
        process.kill(ProcessSignal.sigkill);
        unawaited(stdoutFuture.catchError((_) => ''));
        unawaited(stderrFuture.catchError((_) => ''));
        throw LinuxOcrTimeoutException(timeout);
      }
    } on ProcessException catch (e) {
      throw LinuxOcrExecutableMissingException(e.message);
    }
  }

  @override
  Future<List<String>> recognizeText(CapturedFrame frame) async {
    if (frame.width <= 0 || frame.height <= 0 || frame.bytes.isEmpty) {
      return const [];
    }
    final processed = CameraFrameProcessor.applyPreprocessProfile(
      frame,
      _preprocessProfile,
    );
    final ppm = encodeAsPpm(processed);
    final lang = mapLanguageToTesseract(_languageTag);

    try {
      final result = await _processRunner(
        'tesseract',
        ['stdin', 'stdout', '-l', lang, '--psm', '6'],
        stdinBytes: ppm,
      ).timeout(
        timeout,
        onTimeout: () => throw LinuxOcrTimeoutException(timeout),
      );
      if (result.exitCode != 0) {
        lastDiagnosticHint =
            'tesseract ($lang) Exit ${result.exitCode}: ${result.stderr.trim()}';
        return const [];
      }
      lastDiagnosticHint = null;
      return result.stdout
          .split(RegExp(r'\r?\n'))
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList(growable: false);
    } on LinuxOcrTimeoutException {
      lastDiagnosticHint =
          'tesseract ($lang) Timeout nach ${timeout.inMilliseconds}ms';
      return const [];
    } on LinuxOcrExecutableMissingException {
      lastDiagnosticHint =
          'Systempaket "tesseract-ocr" nicht gefunden. Installieren z. B. mit: sudo apt install tesseract-ocr tesseract-ocr-deu tesseract-ocr-eng';
      return const [];
    } catch (e) {
      lastDiagnosticHint = 'Linux Tesseract Fehler: $e';
      return const [];
    }
  }
}

/// Testable selector mapping IO [TargetPlatform] to its native offline OCR driver.
DesktopOcrDriver selectIoCameraOcrDriverForPlatform(
  TargetPlatform platform, {
  DesktopPlatformBridge? windowsBridge,
  String? initialLanguageTag,
  OcrPreprocessProfile initialPreprocessProfile =
      OcrPreprocessProfile.cameraDisplay,
}) {
  switch (platform) {
    case TargetPlatform.android:
    case TargetPlatform.iOS:
      return MobileOcrDriver(
        initialLanguageTag: initialLanguageTag,
        initialPreprocessProfile: initialPreprocessProfile,
      );
    case TargetPlatform.windows:
      return WindowsCameraOcrDriver(
        bridge: windowsBridge,
        initialLanguageTag: initialLanguageTag,
        initialPreprocessProfile: initialPreprocessProfile,
      );
    case TargetPlatform.macOS:
      return MacosVisionOcrDriver(
        initialLanguageTag: initialLanguageTag,
        initialPreprocessProfile: initialPreprocessProfile,
      );
    case TargetPlatform.linux:
    case TargetPlatform.fuchsia:
      return LinuxTesseractOcrDriver(
        initialLanguageTag: initialLanguageTag,
        initialPreprocessProfile: initialPreprocessProfile,
      );
  }
}

/// IO factory entry point matched by conditional import in `platform_camera_ocr_driver.dart`.
DesktopOcrDriver createPlatformCameraOcrDriver({
  Object? windowsBridge,
  String? initialLanguageTag,
  OcrPreprocessProfile initialPreprocessProfile =
      OcrPreprocessProfile.cameraDisplay,
}) {
  final bridge = windowsBridge is DesktopPlatformBridge ? windowsBridge : null;
  return selectIoCameraOcrDriverForPlatform(
    defaultTargetPlatform,
    windowsBridge: bridge,
    initialLanguageTag: initialLanguageTag,
    initialPreprocessProfile: initialPreprocessProfile,
  );
}
