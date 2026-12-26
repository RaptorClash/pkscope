import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope/services/proof_media_storage_service.dart';

void main() {
  late Directory tempDir;
  late ProofMediaStorageService service;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('pkscope_proof_test_');
    service = ProofMediaStorageService(databaseDirectory: tempDir.path);
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('saves proof photo with SHA-256 and sanitizes filename', () async {
    final src = File(p.join(tempDir.path, 'src_wc (1).jpg'));
    await src.writeAsBytes([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);

    final ref = await service.saveProofFile(
      instanceId: 'inst_1',
      sourceFilePath: src.path,
    );

    expect(ref.isImage, isTrue);
    expect(ref.isVideo, isFalse);
    expect(ref.sha256.length, 64);
    expect(ref.sizeBytes, 8);
    expect(ref.relativePath.startsWith('proofs/inst_1/'), isTrue);

    final resolved = service.resolveLocalFile(ref.relativePath);
    expect(resolved.existsSync(), isTrue);
    expect(await service.verifySha256(resolved, ref.sha256), isTrue);
  });

  test('detects video MIME type and deletes instance media folder cleanly', () async {
    final src = File(p.join(tempDir.path, 'redeem.mp4'));
    await src.writeAsBytes(List.filled(32, 7));

    final ref = await service.saveProofFile(
      instanceId: 'inst_vid',
      sourceFilePath: src.path,
    );
    expect(ref.isVideo, isTrue);
    expect(ref.mimeType, 'video/mp4');

    final resolved = service.resolveLocalFile(ref.relativePath);
    expect(resolved.existsSync(), isTrue);

    await service.deleteInstanceMedia('inst_vid');
    expect(resolved.existsSync(), isFalse);
  });

  test('rejects path traversal in instanceId and relativePath', () async {
    final src = File(p.join(tempDir.path, 'ok.png'));
    await src.writeAsBytes([1, 2, 3]);

    expect(
      () => service.saveProofFile(
        instanceId: '../escape',
        sourceFilePath: src.path,
      ),
      throwsA(isA<ArgumentError>()),
    );

    expect(
      () => service.resolveLocalFile('../../etc/passwd'),
      throwsA(isA<ArgumentError>()),
    );

    expect(
      () => service.resolveLocalFile('proofs/C:/evil.txt'),
      throwsA(isA<ArgumentError>()),
    );

    expect(
      () => service.resolveLocalFile('proofs/inst/D:evil.jpg'),
      throwsA(isA<ArgumentError>()),
    );

    await expectLater(
      () => service.resolveLocalFileAsync('proofs/C:/evil.txt'),
      throwsA(isA<ArgumentError>()),
    );

    await expectLater(
      () => service.resolveLocalFileAsync('proofs/inst/D:evil.jpg'),
      throwsA(isA<ArgumentError>()),
    );
  });
}
