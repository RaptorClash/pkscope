import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import 'ml_form_inference_backend.dart';
import 'ml_form_manifest.dart';

/// Native ONNX Runtime backend powered by `flutter_onnxruntime`
/// (Android, iOS, Windows, Linux, macOS).
class OnnxMlFormInferenceBackend implements MlFormInferenceBackend {
  final OnnxRuntime _runtime = OnnxRuntime();
  OrtSession? _session;
  String? _inputName;
  String? _outputName;

  @override
  bool get isSupported => true;

  @override
  bool get isLoaded => _session != null && _inputName != null && _outputName != null;

  @override
  Future<void> loadModel(String modelPath, MlFormManifest manifest) async {
    await dispose();
    final session = await _runtime.createSession(modelPath);
    if (session.inputNames.isEmpty || session.outputNames.isEmpty) {
      await session.close();
      throw const FormatException('ONNX model has no input or output tensors');
    }
    _session = session;
    _inputName = session.inputNames.first;
    _outputName = session.outputNames.first;
  }

  @override
  Future<Float32List?> runInference(
    Float32List inputTensor,
    List<int> shape,
  ) async {
    final session = _session;
    final inputName = _inputName;
    final outputName = _outputName;
    if (session == null || inputName == null || outputName == null) {
      return null;
    }

    OrtValue? inputValue;
    Map<String, OrtValue>? outputs;
    try {
      inputValue = await OrtValue.fromList(inputTensor, shape);
      outputs = await session.run({inputName: inputValue});
      final outputValue = outputs[outputName];
      if (outputValue == null) return null;
      final flat = await outputValue.asFlattenedList();
      final result = Float32List(flat.length);
      for (int i = 0; i < flat.length; i++) {
        final v = flat[i];
        result[i] = v is num ? v.toDouble() : 0.0;
      }
      return result;
    } finally {
      if (outputs != null) {
        for (final out in outputs.values) {
          try {
            await out.dispose();
          } catch (_) {}
        }
      }
      if (inputValue != null) {
        try {
          await inputValue.dispose();
        } catch (_) {}
      }
    }
  }

  @override
  Future<void> dispose() async {
    final session = _session;
    _session = null;
    _inputName = null;
    _outputName = null;
    if (session != null) {
      try {
        await session.close();
      } catch (_) {}
    }
  }
}

MlFormInferenceBackend createPlatformMlFormInferenceBackend() =>
    OnnxMlFormInferenceBackend();
