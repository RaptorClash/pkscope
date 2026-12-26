# Suppress R8 missing-class warnings for unused ML Kit Devanagari script
# referenced optionally by google_mlkit_text_recognition.
-dontwarn com.google.mlkit.vision.text.devanagari.**

# Keep ONNX Runtime JNI classes for optional local ML form detection.
-keep class ai.onnxruntime.** { *; }
