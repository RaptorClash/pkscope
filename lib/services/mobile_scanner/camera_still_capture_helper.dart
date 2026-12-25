import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:universal_io/io.dart';

/// Reads the raw bytes of a captured [XFile] and deletes its backing temporary
/// file on non-web platforms in a `finally` block so polling loops never leave
/// orphaned JPEGs in the OS temp/cache directory.
Future<Uint8List> readAndDeleteCapturedXFile(
  XFile xfile, {
  bool? isWebOverride,
}) async {
  try {
    return await xfile.readAsBytes();
  } finally {
    final isWeb = isWebOverride ?? kIsWeb;
    if (!isWeb && xfile.path.isNotEmpty) {
      try {
        final file = File(xfile.path);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {
        // Best-effort cleanup: ignore missing or OS-locked temp files.
      }
    }
  }
}
