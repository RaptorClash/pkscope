import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope/services/mobile_scanner/camera_still_capture_helper.dart';

class _ThrowingXFile extends XFile {
  _ThrowingXFile(super.path);

  @override
  Future<Uint8List> readAsBytes() async {
    throw const FileSystemException('simulated read failure');
  }
}

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('pkscope_cam_helper_test_');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('readAndDeleteCapturedXFile', () {
    test('reads exact bytes and deletes backing temp file on IO', () async {
      final file = File(p.join(tempDir.path, 'camera_desktop_0_123.jpg'));
      final expected = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);
      await file.writeAsBytes(expected);

      final result = await readAndDeleteCapturedXFile(
        XFile(file.path),
        isWebOverride: false,
      );

      expect(result, equals(expected));
      expect(file.existsSync(), isFalse);
    });

    test('deletes backing temp file even when readAsBytes throws', () async {
      final file = File(p.join(tempDir.path, 'camera_desktop_0_456.jpg'));
      await file.writeAsBytes([1, 2, 3, 4]);

      await expectLater(
        () => readAndDeleteCapturedXFile(
          _ThrowingXFile(file.path),
          isWebOverride: false,
        ),
        throwsA(isA<FileSystemException>()),
      );

      expect(file.existsSync(), isFalse);
    });

    test('does not delete backing file when isWebOverride is true', () async {
      final file = File(p.join(tempDir.path, 'camera_web_0_789.jpg'));
      final expected = Uint8List.fromList([9, 8, 7]);
      await file.writeAsBytes(expected);

      final result = await readAndDeleteCapturedXFile(
        XFile(file.path),
        isWebOverride: true,
      );

      expect(result, equals(expected));
      expect(file.existsSync(), isTrue);
    });

    test('handles in-memory XFile with empty path without attempting delete', () async {
      final expected = Uint8List.fromList([10, 20, 30]);
      final xfile = XFile.fromData(expected, name: 'memory.jpg');

      final result = await readAndDeleteCapturedXFile(
        xfile,
        isWebOverride: false,
      );

      expect(result, equals(expected));
    });
  });
}
