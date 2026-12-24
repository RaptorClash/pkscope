import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/offline_image_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/services/offline_image_catalog.dart';
import 'package:pkscope/services/offline_image_store.dart';

Pokemon _makePokemon(int id, {bool hasGenderDiff = false, List<PokemonForm> forms = const []}) {
  return Pokemon(
    id: id,
    nameDe: 'Pokemon $id',
    nameEn: 'Pokemon $id',
    hasGenderDifferences: hasGenderDiff,
    genderRate: 4,
    captureRate: 45,
    evolutionChainId: id,
    eggGroups: const ['field'],
    weight: 6.0,
    speed: 90,
    forms: forms,
  );
}

UserDex _makeDex(String id, String region, {bool isShiny = false, bool includeGenders = false}) {
  return UserDex(
    id: id,
    title: id,
    region: region,
    includeGenders: includeGenders,
    includeRegional: false,
    includeMega: false,
    includeGMax: false,
    includeOther: false,
    isShinyDex: isShiny,
  );
}

void main() {
  late Directory tempDir;
  late OfflineImageStore store;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pkscope_offline_catalog_test_');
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

  group('OfflineImageCatalog collection & deduplication', () {
    test('collectAll deduplicates URLs across normal, shiny, and sprites', () {
      final pokemon = [
        _makePokemon(1),
        _makePokemon(25, hasGenderDiff: true),
      ];
      final entries = OfflineImageCatalog.collectAll(pokemon);
      final paths = entries.map((e) => e.relativePath).toList();
      expect(paths.length, paths.toSet().length);
      expect(paths, contains('pokemon/other/official-artwork/1.png'));
      expect(paths, contains('pokemon/other/official-artwork/shiny/1.png'));
      expect(paths, contains('pokemon/other/home/female/25.png'));
      expect(paths, contains('pokemon/other/home/shiny/female/25.png'));
      expect(paths, contains('pokemon/1.png'));
      expect(paths, contains('pokemon/shiny/1.png'));
      expect(paths, contains('items/poke-ball.png'));
    });

    test('overlapping Dexes share identical relative paths without duplicates', () {
      final pokemon = [_makePokemon(1), _makePokemon(4), _makePokemon(25)];
      final dexA = _makeDex('dex_a', 'kanto');
      final dexB = _makeDex('dex_b', 'national_overall');

      final entriesA = OfflineImageCatalog.collectForDex(dexA, pokemon, const []);
      final entriesB = OfflineImageCatalog.collectForDex(dexB, pokemon, const []);

      final pathsA = entriesA.map((e) => e.relativePath).toSet();
      final pathsB = entriesB.map((e) => e.relativePath).toSet();
      expect(pathsA.intersection(pathsB), contains('pokemon/other/official-artwork/1.png'));

      final referenced = OfflineImageCatalog.collectReferencedPaths(
        [dexA, dexB],
        pokemon,
        const [],
      );
      expect(referenced, containsAll(pathsA.union(pathsB)));
      // Includes 3 primary artwork paths + 3 fallback pixel sprite paths + item sprites.
      expect(referenced.length, 6 + OfflineImageCatalog.itemSpriteIds.length);
    });

    test('empty Dex returns empty entry list and zero estimate', () {
      final emptyDex = _makeDex('empty', 'kanto');
      final entries = OfflineImageCatalog.collectForDex(emptyDex, const [], const []);
      expect(entries, isEmpty);

      final est = OfflineImageCatalog.estimateDownload(entries, store);
      expect(est.totalCount, 0);
      expect(est.missingCount, 0);
      expect(est.alreadyLocalCount, 0);
      expect(est.estimatedMissingBytes, 0);
    });

    test('collectReferencedPaths preserves item sprites', () {
      final pokemon = [_makePokemon(1)];
      final dex = _makeDex('dex_a', 'kanto');

      final referenced = OfflineImageCatalog.collectReferencedPaths(
        [dex],
        pokemon,
        const [],
      );
      expect(referenced, contains('items/poke-ball.png'));
      expect(referenced, contains('items/golden-razz-berry.png'));
      for (final itemId in OfflineImageCatalog.itemSpriteIds) {
        expect(referenced, contains('items/$itemId.png'));
      }
    });

    test('collectAll includes Spiky-eared Pichu artwork (normal and shiny)', () {
      final pichu = _makePokemon(
        172,
        forms: [
          PokemonForm(
            name: 'spiky-eared',
            formType: 'other',
            minGen: 4,
            imageId: 172,
            types: const ['electric'],
            exclusiveRegions: const [],
          ),
        ],
      );
      final paths = OfflineImageCatalog.collectAll([pichu])
          .map((e) => e.relativePath)
          .toSet();
      expect(paths, contains('pokemon/other/official-artwork/172-spiky-eared.png'));
      expect(paths, contains('pokemon/other/official-artwork/shiny/172-spiky-eared.png'));
    });

    test('collectAll includes gender-difference Home sprites and pixel fallbacks', () {
      final pikachu = _makePokemon(25, hasGenderDiff: true);
      final meowstic = _makePokemon(
        678,
        hasGenderDiff: true,
        forms: [
          PokemonForm(
            name: 'male',
            formType: 'gender',
            minGen: 6,
            imageId: 678,
            types: const ['psychic'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'female',
            formType: 'gender',
            minGen: 6,
            imageId: 678,
            types: const ['psychic'],
            exclusiveRegions: const [],
          ),
        ],
      );

      final paths = OfflineImageCatalog.collectAll([pikachu, meowstic])
          .map((e) => e.relativePath)
          .toSet();

      // Standard gender-difference Pokemon (no explicit male/female forms)
      expect(paths, contains('pokemon/other/home/25.png'));
      expect(paths, contains('pokemon/other/home/shiny/25.png'));
      expect(paths, contains('pokemon/other/home/female/25.png'));
      expect(paths, contains('pokemon/other/home/shiny/female/25.png'));
      expect(paths, contains('pokemon/female/25.png'));
      expect(paths, contains('pokemon/shiny/female/25.png'));

      // Explicit male/female form Pokemon
      expect(paths, contains('pokemon/other/home/678-male.png'));
      expect(paths, contains('pokemon/other/home/shiny/678-male.png'));
      expect(paths, contains('pokemon/other/home/678-female.png'));
      expect(paths, contains('pokemon/other/home/shiny/678-female.png'));
      expect(paths, contains('pokemon/678-female.png'));
      expect(paths, contains('pokemon/shiny/678-female.png'));
    });
  });

  group('Size estimation & calibration', () {
    test('skips already-local and unavailable entries', () async {
      final entries = [
        const OfflineImageEntry(
          url: 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/1.png',
          relativePath: 'pokemon/other/official-artwork/1.png',
          category: OfflineImageCategory.normalArtwork,
        ),
        const OfflineImageEntry(
          url: 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/2.png',
          relativePath: 'pokemon/other/official-artwork/2.png',
          category: OfflineImageCategory.normalArtwork,
        ),
        const OfflineImageEntry(
          url: 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/3.png',
          relativePath: 'pokemon/other/official-artwork/3.png',
          category: OfflineImageCategory.normalArtwork,
        ),
      ];

      await store.saveBytes(entries[0].url, List<int>.filled(100000, 1));
      await store.markUnavailable(entries[1].relativePath);

      final stats = await store.computeStats();
      final est = OfflineImageCatalog.estimateDownload(
        entries,
        store,
        stats: stats,
      );
      expect(est.totalCount, 3);
      expect(est.alreadyLocalCount, 1);
      expect(est.unavailableCount, 1);
      expect(est.missingCount, 1);
      // Uses calibrated average from local file of same category (100000 bytes)
      expect(est.estimatedMissingBytes, 100000);
    });

    test('uses measured default averages when no local files exist in category', () {
      const entries = [
        OfflineImageEntry(
          url: 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/1.png',
          relativePath: 'pokemon/other/official-artwork/1.png',
          category: OfflineImageCategory.normalArtwork,
        ),
        OfflineImageEntry(
          url: 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/items/poke-ball.png',
          relativePath: 'items/poke-ball.png',
          category: OfflineImageCategory.pixelSpritesAndItems,
        ),
      ];

      final est = OfflineImageCatalog.estimateDownload(entries, store);
      expect(est.missingCount, 2);
      expect(
        est.estimatedMissingBytes,
        OfflineImageCatalog.defaultBytesOfficialArtwork + OfflineImageCatalog.defaultBytesItemSprite,
      );
    });
  });
}
