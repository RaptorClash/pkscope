import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path/path.dart' as p;
import 'package:universal_io/io.dart';
import '../models/offline_image_models.dart';
import 'database_path_helper.dart';

/// Deduplicated, portable disk store for offline Pokémon images.
///
/// Stores assets at `<database_dir>/image_cache/<relative_sprite_path>` (never
/// inside the OS Documents folder, and never uploaded to Google Drive / backups).
/// Maintains an in-memory index for O(1) synchronous lookup in image widgets.
class OfflineImageStore {
  static final OfflineImageStore instance = OfflineImageStore._();

  OfflineImageStore._();

  /// Base URL prefix stripped to create deterministic relative disk paths.
  static const String pokeApiSpritesPrefix =
      'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/';

  static const String unavailableFileName = 'unavailable_urls.json';
  static const String _noMediaFileName = '.nomedia';

  @visibleForTesting
  static Directory? overrideRootDir;

  @visibleForTesting
  static Future<void> Function()? overrideClearExternalCaches;

  @visibleForTesting
  static VoidCallback? overrideClearMemoryCache;

  @visibleForTesting
  static bool overrideSimulateDiskFull = false;

  @visibleForTesting
  static void resetOverrides() {
    overrideRootDir = null;
    overrideClearExternalCaches = null;
    overrideClearMemoryCache = null;
    overrideSimulateDiskFull = false;
  }

  Directory? _rootDir;
  final Set<String> _existingPaths = <String>{};
  final Set<String> _unavailablePaths = <String>{};
  int? _unavailableDbVersion;
  bool _initialized = false;
  Future<void>? _initFuture;
  Future<void> _persistChain = Future<void>.value();
  bool _persistScheduled = false;

  bool get isInitialized => _initialized;
  int get unavailableCount => _unavailablePaths.length;

  /// Clears in-memory state (for unit tests).
  @visibleForTesting
  void resetForTesting() {
    _rootDir = null;
    _existingPaths.clear();
    _unavailablePaths.clear();
    _unavailableDbVersion = null;
    _initialized = false;
    _initFuture = null;
    _persistChain = Future<void>.value();
    _persistScheduled = false;
  }

  /// Normalizes a PokeAPI sprite URL into a safe POSIX-style relative path,
  /// or returns `null` if the URL is outside the PokeAPI sprites host or unsafe.
  static String? urlToRelativePath(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty || !trimmed.startsWith(pokeApiSpritesPrefix)) {
      return null;
    }
    var rel = trimmed.substring(pokeApiSpritesPrefix.length);
    final queryIdx = rel.indexOf('?');
    if (queryIdx >= 0) rel = rel.substring(0, queryIdx);
    final fragIdx = rel.indexOf('#');
    if (fragIdx >= 0) rel = rel.substring(0, fragIdx);
    rel = rel.replaceAll('\\', '/');
    while (rel.startsWith('/')) {
      rel = rel.substring(1);
    }
    if (rel.isEmpty || rel.contains('..') || rel.contains(':')) {
      return null;
    }
    final segments = rel.split('/');
    if (segments.any((s) => s.isEmpty || s == '.' || s == '..')) {
      return null;
    }
    return segments.join('/');
  }

  /// Maps a normalized relative sprite path to its [OfflineImageCategory].
  static OfflineImageCategory classifyRelativePath(String relativePath) {
    final normalized = relativePath.toLowerCase();
    if (normalized.startsWith('pokemon/other/')) {
      if (normalized.contains('/shiny/')) {
        return OfflineImageCategory.shinyArtwork;
      }
      return OfflineImageCategory.normalArtwork;
    }
    return OfflineImageCategory.pixelSpritesAndItems;
  }

  /// Initializes the local cache folder, `.nomedia`, in-memory index, and 404 metadata.
  Future<void> initialize({int? dbVersion}) {
    if (kIsWeb) return Future.value();
    if (_initialized) return Future.value();
    return _initFuture ??= _doInitialize(dbVersion: dbVersion);
  }

  Future<void> _doInitialize({int? dbVersion}) async {
    try {
      final root = await _resolveRootDir();
      if (!root.existsSync()) {
        root.createSync(recursive: true);
      }
      _rootDir = root;

      // Prevent Android MediaStore from indexing Pokémon sprites in the gallery.
      final nomedia = File(p.join(root.path, _noMediaFileName));
      if (!nomedia.existsSync()) {
        try {
          nomedia.writeAsStringSync('');
        } catch (_) {}
      }

      _existingPaths.clear();
      await _scanDirectory(root, cleanOrphanedTemp: true);
      await _loadUnavailable(expectedDbVersion: dbVersion);
      _initialized = true;
    } finally {
      _initFuture = null;
    }
  }

  Future<Directory> _resolveRootDir() async {
    if (overrideRootDir != null) return overrideRootDir!;
    final dbDir = await DatabasePathHelper.resolveDatabaseDirectory();
    return Directory(p.join(dbDir, 'image_cache'));
  }

  Future<void> _scanDirectory(Directory root, {required bool cleanOrphanedTemp}) async {
    if (!root.existsSync()) return;
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (name.endsWith('.tmp')) {
        if (cleanOrphanedTemp) {
          try {
            await entity.delete();
          } catch (_) {}
        }
        continue;
      }
      if (name == _noMediaFileName || name == unavailableFileName) {
        continue;
      }
      final rel = p.relative(entity.path, from: root.path).replaceAll('\\', '/');
      if (rel.isNotEmpty && !rel.startsWith('..')) {
        _existingPaths.add(rel);
      }
    }
  }

  File _fileForRelativePath(String relativePath) {
    final root = _rootDir;
    if (root == null) {
      throw StateError('OfflineImageStore not initialized');
    }
    return File(p.joinAll([root.path, ...relativePath.split('/')]));
  }

  /// Synchronously returns the local [File] for [url] if indexed on disk.
  ///
  /// Trusts the in-memory [_existingPaths] index to avoid synchronous disk
  /// `existsSync()` stats during UI builds; external deletions are evicted via
  /// [evictMissingPath] from image `errorBuilder` callbacks.
  File? getLocalFileSync(String url) {
    if (kIsWeb || _rootDir == null) return null;
    final rel = urlToRelativePath(url);
    if (rel == null || !_existingPaths.contains(rel)) return null;
    return _fileForRelativePath(rel);
  }

  /// Removes [url] from the in-memory index after a local file read fails.
  void evictMissingPath(String url) {
    final rel = urlToRelativePath(url);
    if (rel != null) {
      _existingPaths.remove(rel);
    }
  }

  void _clearMemoryImageCache() {
    if (overrideClearMemoryCache != null) {
      overrideClearMemoryCache!();
      return;
    }
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    } catch (_) {}
  }

  /// Whether [relativePath] is indexed as existing on disk.
  bool hasRelativePath(String relativePath) => _existingPaths.contains(relativePath);

  /// Whether [relativePath] was previously recorded as permanently 404 / unavailable.
  bool isUnavailable(String relativePath) => _unavailablePaths.contains(relativePath);

  /// Atomically writes [bytes] for [url] via `.tmp` + rename.
  ///
  /// Throws [FileSystemException] on disk-full or I/O errors so the downloader
  /// can cleanly transition to `pausedDiskFull`.
  Future<File?> saveBytes(String url, List<int> bytes) async {
    if (kIsWeb) return null;
    if (!_initialized) await initialize();
    if (overrideSimulateDiskFull) {
      throw const FileSystemException('No space left on device (simulated ENOSPC)');
    }
    final rel = urlToRelativePath(url);
    if (rel == null) return null;
    final target = _fileForRelativePath(rel);
    final parent = target.parent;
    if (!parent.existsSync()) {
      parent.createSync(recursive: true);
    }
    final tmp = File('${target.path}.tmp');
    try {
      await tmp.writeAsBytes(bytes, flush: true);
      if (target.existsSync()) {
        try {
          target.deleteSync();
        } catch (_) {}
      }
      await tmp.rename(target.path);
      _existingPaths.add(rel);
      return target;
    } catch (_) {
      try {
        if (tmp.existsSync()) tmp.deleteSync();
      } catch (_) {}
      rethrow;
    }
  }

  /// Marks [relativePath] as permanently unavailable (HTTP 404) and persists it.
  Future<void> markUnavailable(String relativePath, {int? dbVersion}) async {
    if (kIsWeb) return;
    if (!_initialized) await initialize(dbVersion: dbVersion);
    if (dbVersion != null) _unavailableDbVersion = dbVersion;
    if (_unavailablePaths.add(relativePath)) {
      await _persistUnavailable();
    }
  }

  /// Clears the `unavailable_urls.json` index (e.g. after a `pokedex.sqlite` update).
  Future<void> clearUnavailableUrls({int? dbVersion}) async {
    if (kIsWeb) return;
    if (!_initialized) await initialize(dbVersion: dbVersion);
    _unavailablePaths.clear();
    if (dbVersion != null) _unavailableDbVersion = dbVersion;
    final meta = _rootDir == null
        ? null
        : File(p.join(_rootDir!.path, unavailableFileName));
    if (meta != null && meta.existsSync()) {
      try {
        await meta.delete();
      } catch (_) {}
    }
  }

  Future<void> _loadUnavailable({int? expectedDbVersion}) async {
    _unavailablePaths.clear();
    _unavailableDbVersion = expectedDbVersion;
    final root = _rootDir;
    if (root == null) return;
    final meta = File(p.join(root.path, unavailableFileName));
    if (!meta.existsSync()) return;
    try {
      final raw = await meta.readAsString();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final storedVersion = (decoded['dbVersion'] as num?)?.toInt();
      if (expectedDbVersion != null &&
          storedVersion != null &&
          storedVersion != expectedDbVersion) {
        // DB updated -> reset unavailable URLs so newly fixed sprites are retried.
        await meta.delete();
        return;
      }
      _unavailableDbVersion = storedVersion ?? expectedDbVersion;
      final list = decoded['paths'];
      if (list is List) {
        for (final item in list) {
          if (item is String && item.isNotEmpty) {
            _unavailablePaths.add(item);
          }
        }
      }
    } catch (_) {
      // Corrupt metadata is safely ignored and rebuilt on demand.
    }
  }

  Future<void> _persistUnavailable() {
    if (_persistScheduled) return _persistChain;
    _persistScheduled = true;
    _persistChain = _persistChain.then((_) async {
      _persistScheduled = false;
      await _writeUnavailableFile();
    });
    return _persistChain;
  }

  Future<void> _writeUnavailableFile() async {
    final root = _rootDir;
    if (root == null) return;
    final meta = File(p.join(root.path, unavailableFileName));
    final tmp = File('${meta.path}.tmp');
    final payload = jsonEncode({
      'dbVersion': _unavailableDbVersion,
      'paths': _unavailablePaths.toList()..sort(),
    });
    try {
      await tmp.writeAsString(payload, flush: true);
      if (meta.existsSync()) {
        try {
          meta.deleteSync();
        } catch (_) {}
      }
      await tmp.rename(meta.path);
    } catch (_) {
      try {
        if (tmp.existsSync()) tmp.deleteSync();
      } catch (_) {}
    }
  }

  /// Scans disk and computes exact file counts and byte totals per category.
  Future<OfflineStorageStats> computeStats() async {
    if (kIsWeb) return OfflineStorageStats.empty;
    if (!_initialized) await initialize();
    final root = _rootDir;
    if (root == null || !root.existsSync()) {
      return OfflineStorageStats(unavailableCount: _unavailablePaths.length);
    }

    int normalFiles = 0, normalBytes = 0;
    int shinyFiles = 0, shinyBytes = 0;
    int spriteFiles = 0, spriteBytes = 0;

    try {
      await for (final entity in root.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (name == _noMediaFileName ||
            name == unavailableFileName ||
            name.endsWith('.tmp')) {
          continue;
        }
        final rel = p.relative(entity.path, from: root.path).replaceAll('\\', '/');
        final len = await entity.length();
        switch (classifyRelativePath(rel)) {
          case OfflineImageCategory.normalArtwork:
            normalFiles++;
            normalBytes += len;
            break;
          case OfflineImageCategory.shinyArtwork:
            shinyFiles++;
            shinyBytes += len;
            break;
          case OfflineImageCategory.pixelSpritesAndItems:
            spriteFiles++;
            spriteBytes += len;
            break;
        }
      }
    } on FileSystemException {
      // Directory may have been removed concurrently (e.g. cache wipe or teardown).
      return OfflineStorageStats(unavailableCount: _unavailablePaths.length);
    }

    return OfflineStorageStats(
      normalArtworkFiles: normalFiles,
      normalArtworkBytes: normalBytes,
      shinyArtworkFiles: shinyFiles,
      shinyArtworkBytes: shinyBytes,
      pixelSpritesAndItemsFiles: spriteFiles,
      pixelSpritesAndItemsBytes: spriteBytes,
      unavailableCount: _unavailablePaths.length,
    );
  }

  /// Computes exact total bytes occupied by cached files NOT in [referencedPaths].
  Future<int> estimateUnusedBytes(Set<String> referencedPaths) async {
    if (kIsWeb) return 0;
    if (!_initialized) await initialize();
    int unusedBytes = 0;
    for (final rel in _existingPaths.toList()) {
      if (referencedPaths.contains(rel)) continue;
      final file = _fileForRelativePath(rel);
      if (file.existsSync()) {
        try {
          unusedBytes += await file.length();
        } catch (_) {}
      }
    }
    return unusedBytes;
  }

  /// Deletes all locally cached files in [category] and returns bytes freed.
  Future<int> deleteCategory(OfflineImageCategory category) async {
    if (kIsWeb) return 0;
    if (!_initialized) await initialize();
    int freed = 0;
    final toRemove = <String>[];
    for (final rel in _existingPaths) {
      if (classifyRelativePath(rel) != category) continue;
      final file = _fileForRelativePath(rel);
      if (file.existsSync()) {
        try {
          freed += file.lengthSync();
          await file.delete();
        } catch (_) {}
      }
      toRemove.add(rel);
    }
    _existingPaths.removeAll(toRemove);
    if (toRemove.isNotEmpty) {
      _clearMemoryImageCache();
    }
    return freed;
  }

  /// Deletes all locally cached files whose relative path is NOT in [referencedPaths].
  Future<int> deleteUnused(Set<String> referencedPaths) async {
    if (kIsWeb) return 0;
    if (!_initialized) await initialize();
    int freed = 0;
    final toRemove = <String>[];
    for (final rel in _existingPaths) {
      if (referencedPaths.contains(rel)) continue;
      final file = _fileForRelativePath(rel);
      if (file.existsSync()) {
        try {
          freed += file.lengthSync();
          await file.delete();
        } catch (_) {}
      }
      toRemove.add(rel);
    }
    _existingPaths.removeAll(toRemove);
    if (toRemove.isNotEmpty) {
      _clearMemoryImageCache();
    }
    return freed;
  }

  /// Deletes all offline images, clears `unavailable_urls.json`, and optionally
  /// clears Flutter's in-memory image cache + legacy `DefaultCacheManager`.
  Future<int> deleteAll({bool clearMemoryAndTempCache = true}) async {
    if (kIsWeb) return 0;
    if (!_initialized) await initialize();
    int freed = 0;
    final root = _rootDir;
    if (root != null && root.existsSync()) {
      for (final rel in _existingPaths.toList()) {
        final file = _fileForRelativePath(rel);
        if (file.existsSync()) {
          try {
            freed += file.lengthSync();
            await file.delete();
          } catch (_) {}
        }
      }
      _existingPaths.clear();
      await clearUnavailableUrls();
    }

    if (clearMemoryAndTempCache) {
      if (overrideClearExternalCaches != null) {
        await overrideClearExternalCaches!();
      } else {
        try {
          PaintingBinding.instance.imageCache.clear();
          PaintingBinding.instance.imageCache.clearLiveImages();
        } catch (_) {}
        try {
          await DefaultCacheManager().emptyCache();
        } catch (_) {}
      }
    }

    return freed;
  }
}
