import 'dart:typed_data';

import 'ml_form_manifest.dart';
import 'ml_form_inference_backend_stub.dart'
    if (dart.library.io) 'ml_form_inference_backend_io.dart';

/// Platform-agnostic ONNX inference backend enabling deterministic fake
/// backends in unit tests and graceful fallback on Web.
abstract class MlFormInferenceBackend {
  /// Whether local ONNX inference is supported on the current platform.
  bool get isSupported;

  /// Whether a model session is currently loaded and ready for inference.
  bool get isLoaded;

  /// Loads an `.onnx` model from [modelPath] according to [manifest].
  Future<void> loadModel(String modelPath, MlFormManifest manifest);

  /// Runs a forward pass on [inputTensor] with tensor [shape].
  ///
  /// Returns the flattened output float32 values, or `null` if unavailable.
  Future<Float32List?> runInference(Float32List inputTensor, List<int> shape);

  /// Releases native session resources.
  Future<void> dispose();
}

/// Creates the default platform-appropriate [MlFormInferenceBackend].
MlFormInferenceBackend createDefaultMlFormInferenceBackend() =>
    createPlatformMlFormInferenceBackend();
