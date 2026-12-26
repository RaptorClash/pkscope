import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope/services/dex_storage_service.dart';
import 'package:pkscope/services/proof_media_storage_service.dart';
import 'package:pkscope_core/models.dart' show EventInstance;

void main() {
  late Directory srcDir;
  late Directory dstDir;

  setUp(() {
    srcDir = Directory.systemTemp.createTempSync('pkscope_zip_src_');
    dstDir = Directory.systemTemp.createTempSync('pkscope_zip_dst_');
  });

  tearDown(() {
    if (srcDir.existsSync()) srcDir.deleteSync(recursive: true);
    if (dstDir.existsSync()) dstDir.deleteSync(recursive: true);
  });

  test('exports and re-imports full ZIP backup with proofs and verifies SHA-256', () async {
    final srcStorage = ProofMediaStorageService(databaseDirectory: srcDir.path);
    final img = File(p.join(srcDir.path, 'proof.png'))..writeAsBytesSync([10, 20, 30, 40]);
    final ref = await srcStorage.saveProofFile(instanceId: 'inst_z', sourceFilePath: img.path);
    final inst = EventInstance(
      id: 'inst_z',
      dexId: 'd1',
      eventId: 'g6_mew',
      language: 'GER',
      mediaRefs: [ref],
    );

    final backupJson = {
      'dexes': [],
      'folders': [],
      'structure': {'root': []},
      'shiny_hunts': [],
      'event_instances': [inst.toMap()],
    };

    final zipBytes = await DexStorageService.exportFullBackupZipBytes(
      backupData: backupJson,
      databaseDirectory: srcDir.path,
      includeProofs: true,
    );
    expect(zipBytes, isNotEmpty);

    final imported = await DexStorageService.importFullBackupZipBytes(
      zipBytes: zipBytes,
      targetDatabaseDirectory: dstDir.path,
    );
    expect((imported.backupData['event_instances'] as List).length, 1);
    expect(imported.restoredProofCount, 1);

    final restoredFile = File(p.joinAll([dstDir.path, ...ref.relativePath.split('/')]));
    expect(restoredFile.existsSync(), isTrue);
    expect(sha256.convert(restoredFile.readAsBytesSync()).toString(), ref.sha256);
  });

  test('rejects Zip-Slip path traversal entries cleanly during import', () async {
    final archive = Archive();
    final jsonBytes = utf8.encode(jsonEncode({'dexes': [], 'event_instances': []}));
    archive.addFile(ArchiveFile('backup.json', jsonBytes.length, jsonBytes));
    archive.addFile(ArchiveFile('proofs/../../evil.txt', 4, utf8.encode('hack')));
    final zipBytes = ZipEncoder().encode(archive);

    expect(
      () => DexStorageService.importFullBackupZipBytes(
        zipBytes: zipBytes,
        targetDatabaseDirectory: dstDir.path,
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('rejects embedded Windows drive letter entries cleanly during import', () async {
    final archive = Archive();
    final jsonBytes = utf8.encode(jsonEncode({'dexes': [], 'event_instances': []}));
    archive.addFile(ArchiveFile('backup.json', jsonBytes.length, jsonBytes));
    archive.addFile(ArchiveFile('proofs/C:/evil.txt', 4, utf8.encode('hack')));
    final zipBytes = ZipEncoder().encode(archive);

    expect(
      () => DexStorageService.importFullBackupZipBytes(
        zipBytes: zipBytes,
        targetDatabaseDirectory: dstDir.path,
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('skips unreferenced proof files not declared in backup.json during ZIP import', () async {
    final srcStorage = ProofMediaStorageService(databaseDirectory: srcDir.path);
    final img = File(p.join(srcDir.path, 'proof.png'))..writeAsBytesSync([10, 20, 30, 40]);
    final ref = await srcStorage.saveProofFile(instanceId: 'inst_ref', sourceFilePath: img.path);
    final inst = EventInstance(
      id: 'inst_ref',
      dexId: 'd1',
      eventId: 'g6_mew',
      language: 'GER',
      mediaRefs: [ref],
    );

    final archive = Archive();
    final jsonBytes = utf8.encode(jsonEncode({
      'dexes': [],
      'folders': [],
      'structure': {'root': []},
      'shiny_hunts': [],
      'event_instances': [inst.toMap()],
    }));
    archive.addFile(ArchiveFile('backup.json', jsonBytes.length, jsonBytes));
    final refBytes = File(p.joinAll([srcDir.path, ...ref.relativePath.split('/')])).readAsBytesSync();
    archive.addFile(ArchiveFile(ref.relativePath, refBytes.length, refBytes));
    final orphanBytes = utf8.encode('unreferenced');
    archive.addFile(ArchiveFile('proofs/orphan/sneaky.png', orphanBytes.length, orphanBytes));
    final zipBytes = ZipEncoder().encode(archive);

    final imported = await DexStorageService.importFullBackupZipBytes(
      zipBytes: zipBytes,
      targetDatabaseDirectory: dstDir.path,
    );
    expect(imported.restoredProofCount, 1);

    final restoredFile = File(p.joinAll([dstDir.path, ...ref.relativePath.split('/')]));
    final orphanFile = File(p.join(dstDir.path, 'proofs', 'orphan', 'sneaky.png'));
    expect(restoredFile.existsSync(), isTrue);
    expect(orphanFile.existsSync(), isFalse);
  });
}
