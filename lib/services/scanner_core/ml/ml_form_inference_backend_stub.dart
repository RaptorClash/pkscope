import 'dart:typed_data';

import 'ml_form_inference_backend.dart';
import 'ml_form_manifest.dart';

/// Stub backend for platforms without native ONNX Runtime (e.g. Web).
class UnsupportedMlFormInferenceBackend implements MlFormInferenceBackend {
  @override
  bool get isSupported => false;

  @override
  bool get isLoaded => false;

  @override
  Future<void> loadModel(String modelPath, MlFormManifest manifest) async {}

  @override
  Future<Float32List?> runInference(
    Float32List inputTensor,
    List<int> shape,
  ) async =>
      null;

  @override
  Future<void> dispose() async {}
}

MlFormInferenceBackend createPlatformMlFormInferenceBackend() =>
    UnsupportedMlFormInferenceBackend();
