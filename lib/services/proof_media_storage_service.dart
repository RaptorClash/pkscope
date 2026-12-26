import 'package:universal_io/io.dart';
import 'package:crypto/crypto.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope_core/models.dart' show EventProofMediaRef;
import 'package:uuid/uuid.dart';
import 'database_path_helper.dart';

/// Portable local file storage for Event Dex collector proof photos and videos.
///
/// Always persists files strictly inside `<database_dir>/proofs/<instance_id>/`
/// — never in OS Documents directories and never as SQLite BLOBs.
class ProofMediaStorageService {
  final String? _databaseDirectoryOverride;

  ProofMediaStorageService({String? databaseDirectory})
      : _databaseDirectoryOverride = databaseDirectory;

  Future<String> resolveDatabaseDirectory() async {
    if (_databaseDirectoryOverride != null &&
        _databaseDirectoryOverride.isNotEmpty) {
      return _databaseDirectoryOverride;
    }
    return DatabasePathHelper.resolveDatabaseDirectory();
  }

  /// Validates that a path segment (`instanceId`, etc.) cannot escape `proofs/`.
  static String validateSafeSegment(String segment, String label) {
    final trimmed = segment.trim();
    if (trimmed.isEmpty ||
        trimmed.contains('..') ||
        trimmed.contains('/') ||
        trimmed.contains('\\') ||
        trimmed.contains(':')) {
      throw ArgumentError('Unsafe $label: "$segment"');
    }
    return trimmed;
  }

  /// Sanitizes an arbitrary filename into a safe filesystem basename.
  static String sanitizeFileName(String rawName) {
    final base = p.basename(rawName.trim());
    final cleaned = base.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return cleaned.isEmpty ? 'proof.bin' : cleaned;
  }

  /// Detects common image/video MIME types from file extension.
  static String detectMimeType(String filePath) {
    switch (p.extension(filePath).toLowerCase()) {
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.png':
        return 'image/png';
      case '.webp':
        return 'image/webp';
      case '.gif':
        return 'image/gif';
      case '.heic':
        return 'image/heic';
      case '.mp4':
      case '.m4v':
        return 'video/mp4';
      case '.mov':
        return 'video/quicktime';
      case '.mkv':
        return 'video/x-matroska';
      case '.webm':
        return 'video/webm';
      case '.avi':
        return 'video/x-msvideo';
      default:
        return 'application/octet-stream';
    }
  }

  /// Computes a streaming SHA-256 hex digest without buffering large videos in RAM.
  Future<String> computeSha256(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  /// Verifies that [file] matches [expectedSha256] (case-insensitive).
  Future<bool> verifySha256(File file, String expectedSha256) async {
    if (!file.existsSync() || expectedSha256.trim().isEmpty) return false;
    final actual = await computeSha256(file);
    return actual.toLowerCase() == expectedSha256.trim().toLowerCase();
  }

  /// Copies [sourceFilePath] atomically into `<database_dir>/proofs/<instanceId>/`.
  Future<EventProofMediaRef> saveProofFile({
    required String instanceId,
    required String sourceFilePath,
  }) async {
    final safeInstanceId = validateSafeSegment(instanceId, 'instanceId');
    final src = File(sourceFilePath);
    if (!src.existsSync()) {
      throw FileSystemException('Source proof file not found', sourceFilePath);
    }

    final hash = await computeSha256(src);
    final sanitized = sanitizeFileName(sourceFilePath);
    final prefix = hash.substring(0, 12);
    final destFileName = '${prefix}_$sanitized';
    final relativePath = 'proofs/$safeInstanceId/$destFileName';

    final dbDir = await resolveDatabaseDirectory();
    final targetDir = Directory(p.join(dbDir, 'proofs', safeInstanceId));
    if (!targetDir.existsSync()) {
      await targetDir.create(recursive: true);
    }
    final destFile = File(p.join(targetDir.path, destFileName));
    final tmpFile = File('${destFile.path}.tmp');
    await src.copy(tmpFile.path);
    await tmpFile.rename(destFile.path);

    final stat = await destFile.stat();
    return EventProofMediaRef(
      id: const Uuid().v4(),
      fileName: sanitized,
      mimeType: detectMimeType(sanitized),
      sha256: hash,
      sizeBytes: stat.size,
      relativePath: relativePath,
      createdAt: DateTime.now().toUtc().millisecondsSinceEpoch,
    );
  }

  File _resolveWithinDbDir(String dbDir, String relativePath) {
    final normalized = relativePath.trim().replaceAll('\\', '/');
    if (normalized.isEmpty ||
        normalized.startsWith('/') ||
        normalized.contains('..') ||
        normalized.contains(':') ||
        !normalized.startsWith('proofs/')) {
      throw ArgumentError('Unsafe proof relativePath: "$relativePath"');
    }
    final resolved = p.joinAll([dbDir, ...normalized.split('/')]);
    final rootAbs = p.normalize(p.absolute(dbDir));
    final resolvedAbs = p.normalize(p.absolute(resolved));
    if (!p.isWithin(rootAbs, resolvedAbs)) {
      throw ArgumentError('Proof path escapes database directory: "$relativePath"');
    }
    return File(resolved);
  }

  /// Resolves a stored [relativePath] safely inside the database directory.
  File resolveLocalFile(String relativePath) {
    final dbDir = _databaseDirectoryOverride;
    if (dbDir == null || dbDir.isEmpty) {
      throw StateError('Use resolveLocalFileAsync when databaseDirectory is not injected.');
    }
    return _resolveWithinDbDir(dbDir, relativePath);
  }

  /// Async resolver safe when using default [DatabasePathHelper] resolution.
  Future<File> resolveLocalFileAsync(String relativePath) async {
    final dbDir = await resolveDatabaseDirectory();
    return _resolveWithinDbDir(dbDir, relativePath);
  }

  /// Deletes a single stored media file if present.
  Future<void> deleteMediaFile(String relativePath) async {
    try {
      final file = await resolveLocalFileAsync(relativePath);
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (_) {}
  }

  /// Removes all local proof files stored for [instanceId].
  Future<void> deleteInstanceMedia(String instanceId) async {
    final safeInstanceId = validateSafeSegment(instanceId, 'instanceId');
    final dbDir = await resolveDatabaseDirectory();
    final dir = Directory(p.join(dbDir, 'proofs', safeInstanceId));
    if (dir.existsSync()) {
      await dir.delete(recursive: true);
    }
  }

  /// Opens a local video proof in the OS native video player via `open_filex`.
  Future<OpenResult> openWithSystemPlayer(String relativePath) async {
    final file = await resolveLocalFileAsync(relativePath);
    return OpenFilex.open(file.path);
  }
}
