import 'dart:async';
import 'dart:isolate';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import '../desktop_tracker/desktop_capture_driver.dart';
import '../scanner_core/models/scanner_settings.dart';
import 'camera_frame_processor.dart';

/// Persistent background worker Isolate for mobile camera frame conversion and
/// NV21 Y-plane contrast preprocessing using zero-copy [TransferableTypedData].
class CameraFrameWorkerIsolate {
  static const Duration defaultRequestTimeout = Duration(seconds: 5);
  static final CameraFrameWorkerIsolate instance =
      CameraFrameWorkerIsolate._();

  CameraFrameWorkerIsolate._();

  Isolate? _isolate;
  ReceivePort? _receivePort;
  ReceivePort? _exitPort;
  SendPort? _sendPort;
  Future<SendPort?>? _startFuture;
  int _generation = 0;
  int _nextId = 1;
  final Map<int, Completer<Object?>> _pending = {};

  Future<SendPort?> _ensureStarted() {
    if (kIsWeb) return Future<SendPort?>.value(null);
    if (_sendPort != null) return Future<SendPort?>.value(_sendPort);
    if (_startFuture != null) return _startFuture!;

    final future = _spawnWorker();
    _startFuture = future;
    return future;
  }

  Future<SendPort?> _spawnWorker() async {
    final gen = _generation;
    final receivePort = ReceivePort();
    _receivePort = receivePort;
    final exitPort = ReceivePort();
    _exitPort = exitPort;
    final handshake = Completer<SendPort?>();

    exitPort.listen((_) {
      if (gen == _generation) {
        _resetState();
      }
      if (!handshake.isCompleted) {
        handshake.complete(null);
      }
    });

    receivePort.listen((message) {
      if (gen != _generation) return;
      if (message is SendPort) {
        _sendPort = message;
        if (!handshake.isCompleted) {
          handshake.complete(message);
        }
        return;
      }
      if (message is List && message.length >= 2 && message[0] is int) {
        final id = message[0] as int;
        final completer = _pending.remove(id);
        if (completer != null && !completer.isCompleted) {
          completer.complete(message[1]);
        }
      }
    }, onDone: () {
      if (gen == _generation) {
        _resetState();
      }
      if (!handshake.isCompleted) {
        handshake.complete(null);
      }
    });

    try {
      final spawned = await Isolate.spawn(
        _workerMain,
        receivePort.sendPort,
        onExit: exitPort.sendPort,
        onError: exitPort.sendPort,
        debugName: 'CameraFrameWorker',
      );
      if (gen != _generation) {
        spawned.kill(priority: Isolate.immediate);
        receivePort.close();
        exitPort.close();
        if (!handshake.isCompleted) {
          handshake.complete(null);
        }
        return null;
      }
      _isolate = spawned;
      return await handshake.future;
    } catch (_) {
      if (gen == _generation) {
        _resetState();
      }
      if (!handshake.isCompleted) {
        handshake.complete(null);
      }
      return null;
    } finally {
      if (gen == _generation) {
        _startFuture = null;
      }
    }
  }

  /// Converts raw camera planes directly into an upright NV21 [CapturedFrame] on the worker isolate.
  Future<CapturedFrame?> convertToUprightNv21({
    required int width,
    required int height,
    required int formatGroupIndex,
    required List<TransferableTypedData> transferablePlanes,
    required List<int> rowStrides,
    required List<int> pixelStrides,
    required int effectiveRotation,
    Duration requestTimeout = defaultRequestTimeout,
  }) async {
    final gen = _generation;
    final port = await _ensureStarted();
    if (port == null || gen != _generation || !identical(port, _sendPort)) {
      return null;
    }

    final id = _nextId++;
    final completer = Completer<Object?>();
    _pending[id] = completer;

    port.send(<Object?>[
      id,
      'convert_nv21',
      width,
      height,
      formatGroupIndex,
      transferablePlanes,
      rowStrides,
      pixelStrides,
      effectiveRotation,
    ]);

    final raw = await completer.future.timeout(
      requestTimeout,
      onTimeout: () {
        _pending.remove(id);
        if (gen == _generation) {
          _resetState();
        }
        return null;
      },
    );
    if (raw is! List || raw.length < 4) return null;
    final outW = raw[0] as int;
    final outH = raw[1] as int;
    final ttd = raw[2] as TransferableTypedData;
    final method = raw[3] as String?;
    return CapturedFrame(
      width: outW,
      height: outH,
      bytes: ttd.materialize().asUint8List(),
      pixelFormat: 'nv21',
      captureMethod: method,
    );
  }

  /// Runs 256-entry LUT contrast preprocessing on an NV21 [CapturedFrame] on the worker isolate.
  Future<CapturedFrame> preprocessNv21Luma(
    CapturedFrame frame,
    OcrPreprocessProfile profile, {
    Duration requestTimeout = defaultRequestTimeout,
  }) async {
    if (profile == OcrPreprocessProfile.standard ||
        frame.pixelFormat != 'nv21' ||
        frame.width <= 0 ||
        frame.height <= 0 ||
        frame.bytes.isEmpty) {
      return frame;
    }
    final gen = _generation;
    final port = await _ensureStarted();
    if (port == null || gen != _generation || !identical(port, _sendPort)) {
      return CameraFrameProcessor.applyPreprocessProfile(frame, profile);
    }

    final rawBytes = frame.bytes is Uint8List
        ? frame.bytes as Uint8List
        : Uint8List.fromList(frame.bytes);
    final id = _nextId++;
    final completer = Completer<Object?>();
    _pending[id] = completer;

    port.send(<Object?>[
      id,
      'preprocess_nv21',
      frame.width,
      frame.height,
      TransferableTypedData.fromList([rawBytes]),
      profile.index,
      frame.captureMethod,
    ]);

    final raw = await completer.future.timeout(
      requestTimeout,
      onTimeout: () {
        _pending.remove(id);
        if (gen == _generation) {
          _resetState();
        }
        return null;
      },
    );
    if (raw is! TransferableTypedData) {
      return frame;
    }
    return CapturedFrame(
      width: frame.width,
      height: frame.height,
      bytes: raw.materialize().asUint8List(),
      pixelFormat: 'nv21',
      captureMethod: frame.captureMethod,
    );
  }

  /// Terminates the persistent worker isolate and completes any pending requests safely.
  Future<void> dispose() async {
    _resetState();
  }

  /// Kills the underlying worker isolate directly without resetting state, used
  /// in tests to verify `onExit` crash recovery.
  @visibleForTesting
  void killWorkerForTesting() {
    _isolate?.kill(priority: Isolate.immediate);
  }

  void _resetState() {
    _generation++;
    final pending = Map<int, Completer<Object?>>.from(_pending);
    _pending.clear();
    for (final completer in pending.values) {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }
    _sendPort = null;
    _startFuture = null;
    _receivePort?.close();
    _receivePort = null;
    _exitPort?.close();
    _exitPort = null;
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
  }

  static void _workerMain(SendPort mainPort) {
    final workerPort = ReceivePort();
    mainPort.send(workerPort.sendPort);

    workerPort.listen((message) {
      if (message is! List || message.length < 2 || message[0] is! int) return;
      final id = message[0] as int;
      final op = message[1];

      try {
        if (op == 'convert_nv21' && message.length >= 9) {
          final width = message[2] as int;
          final height = message[3] as int;
          final formatGroupIndex = message[4] as int;
          final transferablePlanes =
              (message[5] as List).cast<TransferableTypedData>();
          final rowStrides = (message[6] as List).cast<int>();
          final pixelStrides = (message[7] as List).cast<int>();
          final effectiveRotation = message[8] as int;

          final planeBytes = transferablePlanes
              .map((t) => t.materialize().asUint8List())
              .toList(growable: false);
          final converted = convertRawPlanesToNv21(
            width: width,
            height: height,
            formatGroup: ImageFormatGroup.values[formatGroupIndex],
            planeBytes: planeBytes,
            rowStrides: rowStrides,
            pixelStrides: pixelStrides,
            effectiveRotation: effectiveRotation,
          );
          if (converted == null) {
            mainPort.send(<Object?>[id, null]);
            return;
          }
          final bytes = converted.bytes is Uint8List
              ? converted.bytes as Uint8List
              : Uint8List.fromList(converted.bytes);
          mainPort.send(<Object?>[
            id,
            <Object?>[
              converted.width,
              converted.height,
              TransferableTypedData.fromList([bytes]),
              converted.captureMethod,
            ],
          ]);
          return;
        }

        if (op == 'preprocess_nv21' && message.length >= 7) {
          final width = message[2] as int;
          final height = message[3] as int;
          final ttd = message[4] as TransferableTypedData;
          final profileIdx = message[5] as int;
          final captureMethod = message[6] as String?;

          final inputFrame = CapturedFrame(
            width: width,
            height: height,
            bytes: ttd.materialize().asUint8List(),
            pixelFormat: 'nv21',
            captureMethod: captureMethod,
          );
          final processed = CameraFrameProcessor.applyPreprocessProfile(
            inputFrame,
            OcrPreprocessProfile.values[profileIdx],
          );
          final outBytes = processed.bytes is Uint8List
              ? processed.bytes as Uint8List
              : Uint8List.fromList(processed.bytes);
          mainPort.send(<Object?>[
            id,
            TransferableTypedData.fromList([outBytes]),
          ]);
          return;
        }
      } catch (_) {}

      mainPort.send(<Object?>[id, null]);
    });
  }

  /// Synchronous conversion helper shared with Web fallback and worker isolate.
  static CapturedFrame? convertRawPlanesToNv21({
    required int width,
    required int height,
    required ImageFormatGroup formatGroup,
    required List<Uint8List> planeBytes,
    required List<int> rowStrides,
    required List<int> pixelStrides,
    required int effectiveRotation,
  }) {
    if (planeBytes.length >= 3) {
      if (rowStrides.length < 2 || pixelStrides.length < 2) return null;
      return CameraFrameProcessor.convertYuv420ToUprightNv21Frame(
        width: width,
        height: height,
        yBytes: planeBytes[0],
        uBytes: planeBytes[1],
        vBytes: planeBytes[2],
        yRowStride: rowStrides[0],
        uvRowStride: rowStrides[1],
        uvPixelStride: pixelStrides[1],
        sensorOrientation: effectiveRotation,
      );
    }

    if (planeBytes.length == 2) {
      if (rowStrides.length < 2) return null;
      return CameraFrameProcessor.convertTwoPlaneYuvToUprightNv21Frame(
        width: width,
        height: height,
        yBytes: planeBytes[0],
        uvBytes: planeBytes[1],
        yRowStride: rowStrides[0],
        uvRowStride: rowStrides[1],
        isNv21Order: formatGroup == ImageFormatGroup.nv21,
        sensorOrientation: effectiveRotation,
      );
    }

    if (planeBytes.isNotEmpty) {
      final p0 = planeBytes.first;
      if (formatGroup == ImageFormatGroup.nv21 &&
          p0.length < width * height * 4) {
        final stride = (rowStrides.isNotEmpty && rowStrides.first >= width)
            ? rowStrides.first
            : width;
        final yLen = stride * height;
        if (p0.length > yLen) {
          return CameraFrameProcessor.convertTwoPlaneYuvToUprightNv21Frame(
            width: width,
            height: height,
            yBytes: Uint8List.sublistView(p0, 0, yLen),
            uvBytes: Uint8List.sublistView(p0, yLen),
            yRowStride: stride,
            uvRowStride: stride,
            isNv21Order: true,
            sensorOrientation: effectiveRotation,
          );
        }
      }

      if (rowStrides.isEmpty) return null;
      final bgra = CameraFrameProcessor.extractPackedBgraBytes(
        planeBytes: p0,
        width: width,
        height: height,
        bytesPerRow: rowStrides.first,
      );
      final rotatedBgra = CameraFrameProcessor.rotateBgraFrame(
        CapturedFrame(
          width: width,
          height: height,
          bytes: bgra,
          pixelFormat: 'bgra8888',
          captureMethod: 'camera_bgra',
        ),
        effectiveRotation,
      );
      final aligned = CameraFrameProcessor.bgraToEvenAlignedNv21(rotatedBgra);
      if (aligned.bytes.isEmpty) return null;
      return CapturedFrame(
        width: aligned.width,
        height: aligned.height,
        bytes: aligned.bytes,
        pixelFormat: 'nv21',
        captureMethod: 'mobile_camera_nv21',
      );
    }

    return null;
  }
}
