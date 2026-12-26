import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope/services/google_drive_sync_service.dart';
import 'package:pkscope/services/proof_media_storage_service.dart';
import 'package:pkscope_core/models.dart' show EventProofMediaRef;

void main() {
  late Directory tempDir;
  late ProofMediaStorageService storage;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('pkscope_drive_proof_');
    storage = ProofMediaStorageService(databaseDirectory: tempDir.path);
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('hash-delta upload skips already synced SHA-256 and defers videos on mobile when wifiOnly is true', () async {
    final imgSrc = File(p.join(tempDir.path, 'photo.jpg'))..writeAsBytesSync([1, 2, 3, 4]);
    final dupSrc = File(p.join(tempDir.path, 'dup.png'))..writeAsBytesSync([5, 6, 7, 8]);
    final vidSrc = File(p.join(tempDir.path, 'clip.mp4'))..writeAsBytesSync([9, 10, 11, 12]);

    final imgRef = await storage.saveProofFile(instanceId: 'i1', sourceFilePath: imgSrc.path);
    final dupRef = await storage.saveProofFile(instanceId: 'i1', sourceFilePath: dupSrc.path);
    final vidRef = await storage.saveProofFile(instanceId: 'i1', sourceFilePath: vidSrc.path);

    final uploaded = <String>[];
    final result = await GoogleDriveSyncService.syncProofMediaDeltaWithAdapters(
      localRefs: [imgRef, dupRef, vidRef],
      storageService: storage,
      wifiOnlyVideos: true,
      connectivityCheck: () async => [ConnectivityResult.mobile],
      listRemoteHashes: () async => {dupRef.sha256},
      uploadFile: (ref, file) async {
        uploaded.add(ref.sha256);
      },
    );

    expect(result.uploadedCount, 1);
    expect(result.skippedExistingCount, 1);
    expect(result.deferredVideoCount, 1);
    expect(uploaded, [imgRef.sha256]);
  });

  test('lazy download verifies SHA-256 and rejects corrupted payloads', () async {
    final goodBytes = [42, 43, 44, 45];
    final goodHash = sha256.convert(goodBytes).toString();
    final ref = EventProofMediaRef(
      id: 'm_remote',
      fileName: 'remote.jpg',
      mimeType: 'image/jpeg',
      sha256: goodHash,
      sizeBytes: goodBytes.length,
      relativePath: 'proofs/i_remote/${goodHash.substring(0, 12)}_remote.jpg',
    );

    // Corrupted download -> must return false and NOT leave corrupt file behind
    final okBad = await GoogleDriveSyncService.downloadProofMediaLazyWithAdapters(
      mediaRef: ref,
      storageService: storage,
      downloadBytes: (sha) async => [0, 0, 0, 0],
    );
    expect(okBad, isFalse);
    expect(storage.resolveLocalFile(ref.relativePath).existsSync(), isFalse);

    // Valid download -> returns true and saves locally
    final okGood = await GoogleDriveSyncService.downloadProofMediaLazyWithAdapters(
      mediaRef: ref,
      storageService: storage,
      downloadBytes: (sha) async => goodBytes,
    );
    expect(okGood, isTrue);
    expect(storage.resolveLocalFile(ref.relativePath).existsSync(), isTrue);
  });
}
