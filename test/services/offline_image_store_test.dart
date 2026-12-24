import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope/models/offline_image_models.dart';
import 'package:pkscope/services/offline_image_store.dart';

void main() {
  late Directory tempDir;
  late OfflineImageStore store;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pkscope_offline_store_test_');
    OfflineImageStore.overrideRootDir = tempDir;
    store = OfflineImageStore.instance;
    store.resetForTesting();
    await store.initialize(dbVersion: 33);
  });

  tearDown(() async {
    OfflineImageStore.resetOverrides();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('URL to relative path mapping', () {
    test('normalizes valid PokeAPI sprite URLs', () {
      expect(
        OfflineImageStore.urlToRelativePath(
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/25.png',
        ),
        'pokemon/other/official-artwork/25.png',
      );
      expect(
        OfflineImageStore.urlToRelativePath(
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/shiny/female/25.png',
        ),
        'pokemon/other/home/shiny/female/25.png',
      );
      expect(
        OfflineImageStore.urlToRelativePath(
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/items/poke-ball.png',
        ),
        'items/poke-ball.png',
      );
    });

    test('rejects non-PokeAPI URLs and path traversal attempts', () {
      expect(
        OfflineImageStore.urlToRelativePath('https://example.com/25.png'),
        isNull,
      );
      expect(
        OfflineImageStore.urlToRelativePath(
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/../../etc/passwd',
        ),
        isNull,
      );
      expect(
        OfflineImageStore.urlToRelativePath(
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/25.png?foo=bar',
        ),
        'pokemon/other/official-artwork/25.png',
      );
      expect(OfflineImageStore.urlToRelativePath(''), isNull);
    });

    test('classifies categories accurately', () {
      expect(
        OfflineImageStore.classifyRelativePath('pokemon/other/official-artwork/25.png'),
        OfflineImageCategory.normalArtwork,
      );
      expect(
        OfflineImageStore.classifyRelativePath('pokemon/other/home/female/25.png'),
        OfflineImageCategory.normalArtwork,
      );
      expect(
        OfflineImageStore.classifyRelativePath('pokemon/other/official-artwork/shiny/25.png'),
        OfflineImageCategory.shinyArtwork,
      );
      expect(
        OfflineImageStore.classifyRelativePath('pokemon/other/home/shiny/25.png'),
        OfflineImageCategory.shinyArtwork,
      );
      expect(
        OfflineImageStore.classifyRelativePath('pokemon/25.png'),
        OfflineImageCategory.pixelSpritesAndItems,
      );
      expect(
        OfflineImageStore.classifyRelativePath('pokemon/shiny/25.png'),
        OfflineImageCategory.pixelSpritesAndItems,
      );
      expect(
        OfflineImageStore.classifyRelativePath('items/poke-ball.png'),
        OfflineImageCategory.pixelSpritesAndItems,
      );
    });
  });

  group('Storage operations & deduplication', () {
    test('creates .nomedia file and cleans up orphaned .tmp files on initialize', () async {
      final nomedia = File(p.join(tempDir.path, '.nomedia'));
      expect(nomedia.existsSync(), isTrue);

      final orphan = File(p.join(tempDir.path, 'pokemon', 'other', 'official-artwork', '1.png.tmp'));
      orphan.parent.createSync(recursive: true);
      orphan.writeAsBytesSync([1, 2, 3]);

      store.resetForTesting();
      await store.initialize(dbVersion: 33);
      expect(orphan.existsSync(), isFalse);
    });

    test('saves atomically, deduplicates identical URLs, and serves synchronously', () async {
      const url = 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/25.png';
      expect(store.getLocalFileSync(url), isNull);

      final bytes = List<int>.filled(128, 42);
      await store.saveBytes(url, bytes);
      final first = store.getLocalFileSync(url);
      expect(first, isNotNull);
      expect(first!.existsSync(), isTrue);
      expect(first.lengthSync(), 128);

      // Saving again overwrites the single deduplicated file
      await store.saveBytes(url, List<int>.filled(256, 7));
      final stats = await store.computeStats();
      expect(stats.totalFiles, 1);
      expect(stats.totalBytes, 256);
      expect(stats.normalArtworkFiles, 1);
      expect(stats.normalArtworkBytes, 256);
    });

    test('persists unavailable_urls.json and clears when DB version changes', () async {
      const relPath = 'pokemon/other/official-artwork/shiny/99999.png';
      await store.markUnavailable(relPath);
      expect(store.isUnavailable(relPath), isTrue);

      // Re-init with same DB version preserves unavailable entry
      store.resetForTesting();
      await store.initialize(dbVersion: 33);
      expect(store.isUnavailable(relPath), isTrue);

      final metaFile = File(p.join(tempDir.path, OfflineImageStore.unavailableFileName));
      expect(metaFile.existsSync(), isTrue);
      final decoded = jsonDecode(metaFile.readAsStringSync()) as Map<String, dynamic>;
      expect(decoded['dbVersion'], 33);

      // Re-init with newer DB version resets unavailable list so new forms are retried
      store.resetForTesting();
      await store.initialize(dbVersion: 34);
      expect(store.isUnavailable(relPath), isFalse);
    });

    test('deleteCategory removes only that category', () async {
      await store.saveBytes(
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/1.png',
        List<int>.filled(100, 1),
      );
      await store.saveBytes(
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/shiny/1.png',
        List<int>.filled(200, 2),
      );
      await store.saveBytes(
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/items/poke-ball.png',
        List<int>.filled(50, 3),
      );

      final freed = await store.deleteCategory(OfflineImageCategory.shinyArtwork);
      expect(freed, 200);

      final stats = await store.computeStats();
      expect(stats.normalArtworkFiles, 1);
      expect(stats.shinyArtworkFiles, 0);
      expect(stats.pixelSpritesAndItemsFiles, 1);
      expect(stats.totalBytes, 150);
    });

    test('deleteUnused removes only unreferenced files', () async {
      await store.saveBytes(
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/1.png',
        List<int>.filled(100, 1),
      );
      await store.saveBytes(
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/2.png',
        List<int>.filled(150, 2),
      );

      final freed = await store.deleteUnused({'pokemon/other/official-artwork/1.png'});
      expect(freed, 150);

      final stats = await store.computeStats();
      expect(stats.totalFiles, 1);
      expect(stats.totalBytes, 100);
    });

    test('deleteAll removes files, unavailable index, and triggers cache clear callback', () async {
      bool cacheCleared = false;
      OfflineImageStore.overrideClearExternalCaches = () async {
        cacheCleared = true;
      };

      await store.saveBytes(
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/25.png',
        List<int>.filled(100, 1),
      );
      await store.markUnavailable('pokemon/other/official-artwork/shiny/9999.png');

      final freed = await store.deleteAll();
      expect(freed, 100);
      expect(cacheCleared, isTrue);
      expect(store.unavailableCount, 0);

      final stats = await store.computeStats();
      expect(stats.totalFiles, 0);
      expect(stats.totalBytes, 0);
    });

    test('concurrent markUnavailable calls persist all paths without losing entries', () async {
      final paths = List.generate(
        20,
        (i) => 'pokemon/other/official-artwork/shiny/${9000 + i}.png',
      );
      await Future.wait(paths.map((p) => store.markUnavailable(p)));

      store.resetForTesting();
      await store.initialize(dbVersion: 33);

      for (final rel in paths) {
        expect(store.isUnavailable(rel), isTrue, reason: 'Missing $rel after concurrent persist');
      }
    });

    test('estimateUnusedBytes returns exact byte count for unreferenced files', () async {
      await store.saveBytes(
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/1.png',
        List<int>.filled(100, 1),
      );
      await store.saveBytes(
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/2.png',
        List<int>.filled(150, 2),
      );
      await store.saveBytes(
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/3.png',
        List<int>.filled(200, 3),
      );

      final unused = await store.estimateUnusedBytes({
        'pokemon/other/official-artwork/1.png',
      });
      expect(unused, 350);
    });

    test('evictMissingPath removes indexed path and getLocalFileSync trusts in-memory index', () async {
      const url = 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/77.png';
      const rel = 'pokemon/other/official-artwork/77.png';
      await store.saveBytes(url, List<int>.filled(64, 9));
      final saved = store.getLocalFileSync(url);
      expect(saved, isNotNull);

      // Delete externally behind store's back: in-memory index is still trusted without existsSync.
      saved!.deleteSync();
      expect(store.getLocalFileSync(url), isNotNull);

      // Evicting the missing path clears it from the index so lookups return null.
      store.evictMissingPath(url);
      expect(store.hasRelativePath(rel), isFalse);
      expect(store.getLocalFileSync(url), isNull);
    });

    test('deleteCategory clears memory image cache only when at least one file is deleted', () async {
      int clearCalls = 0;
      OfflineImageStore.overrideClearMemoryCache = () => clearCalls++;

      // Deleting an empty category must not trigger a cache clear.
      final emptyFreed = await store.deleteCategory(OfflineImageCategory.shinyArtwork);
      expect(emptyFreed, 0);
      expect(clearCalls, 0);

      await store.saveBytes(
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/shiny/1.png',
        List<int>.filled(64, 2),
      );
      final freed = await store.deleteCategory(OfflineImageCategory.shinyArtwork);
      expect(freed, 64);
      expect(clearCalls, 1);
    });

    test('deleteUnused clears memory image cache only when at least one file is deleted', () async {
      int clearCalls = 0;
      OfflineImageStore.overrideClearMemoryCache = () => clearCalls++;

      await store.saveBytes(
        'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/1.png',
        List<int>.filled(64, 1),
      );

      // Everything is referenced -> nothing deleted -> no cache clear.
      final noneFreed = await store.deleteUnused({'pokemon/other/official-artwork/1.png'});
      expect(noneFreed, 0);
      expect(clearCalls, 0);

      // Unreferenced -> deleted -> cache cleared.
      final freed = await store.deleteUnused(<String>{});
      expect(freed, 64);
      expect(clearCalls, 1);
    });
  });
}
