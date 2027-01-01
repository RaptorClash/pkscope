import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/utils/dex_logic_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Pokemon createDummyPokemon(int id, String name, {List<PokemonForm>? forms}) {
    return Pokemon(
      id: id,
      nameDe: name,
      nameEn: name,
      hasGenderDifferences: false,
      genderRate: -1,
      captureRate: 255,
      evolutionChainId: -1,
      eggGroups: [],
      weight: 1.0,
      speed: 10,
      forms: forms ?? [],
    );
  }

  DexDisplayEntry createEntry(
    int id,
    String name, {
    String? uniqueId,
    PokemonForm? form,
    String? imageUrl,
    String? eventRegionKey,
    String? eventId,
  }) {
    return DexDisplayEntry(
      pokemon: createDummyPokemon(id, name, forms: form != null ? [form] : []),
      uniqueId: uniqueId ?? '$id',
      displaySuffix: '',
      imageUrl: imageUrl ?? 'https://example.com/$id.png',
      form: form,
      eventRegionKey: eventRegionKey,
      eventId: eventId,
    );
  }

  UserDex createDummyDex({
    String region = 'kanto',
    List<CustomBoxState>? customBoxes,
    bool isShinyDex = false,
    List<String>? shinyIds,
  }) {
    return UserDex(
      id: 'test_dex',
      title: 'Test Dex',
      region: region,
      includeGenders: false,
      includeRegional: true,
      includeMega: true,
      includeGMax: true,
      includeOther: false,
      isShinyDex: isShinyDex,
      shinyIds: shinyIds,
      customBoxes: customBoxes ?? [],
    );
  }

  group('DexBoxPacker Isolated Tests (TDD)', () {
    test('generateBoxes creates standard 30-capacity boxes when separateForms is false', () {
      final entries = List.generate(
        65,
        (i) => createEntry(i + 1, 'Pokemon ${i + 1}'),
      );
      final dex = createDummyDex();

      final boxes = DexBoxPacker.generateBoxes(
        entries,
        false,
        dex,
        language: 'de',
      );

      expect(boxes.length, equals(3));
      expect(boxes[0].entries.length, equals(30));
      expect(boxes[1].entries.length, equals(30));
      expect(boxes[2].entries.length, equals(5));
      expect(boxes[0].title, contains('Box 1'));
      expect(boxes[1].title, contains('Box 2'));
      expect(boxes[2].title, contains('Box 3'));
    });

    test('generateBoxes organizes entries by regions and categories when separateForms is true', () {
    final megaForm = PokemonForm(
      name: 'mega',
      formType: 'mega',
      minGen: 6,
      imageId: 3,
      types: ['grass', 'poison'],
      exclusiveRegions: [],
    );
    final normalForm = PokemonForm(
      name: 'normal',
      formType: 'normal',
      minGen: 1,
      imageId: 3,
      types: ['grass', 'poison'],
      exclusiveRegions: [],
    );
    final entries = [
      createEntry(1, 'Bulbasaur'),
      createEntry(2, 'Ivysaur'),
      createEntry(3, 'Venusaur'),
      DexDisplayEntry(
        pokemon: createDummyPokemon(3, 'Venusaur', forms: [normalForm, megaForm]),
        uniqueId: '3_mega',
        displaySuffix: '',
        imageUrl: 'https://example.com/3_mega.png',
        form: megaForm,
      ),
    ];
      final dex = createDummyDex();

      final boxes = DexBoxPacker.generateBoxes(
        entries,
        true,
        dex,
        language: 'de',
      );

      expect(boxes.isNotEmpty, isTrue);
      // Base entries in Kanto
      expect(boxes.any((b) => b.regionKey == 'kanto'), isTrue);
      // Mega entry in Mega category
      expect(boxes.any((b) => b.title.contains('Mega')), isTrue);
    });

    test('generateBoxes preserves custom boxes and pads to dimensions', () {
      final entries = [
        createEntry(1, 'Bulbasaur'),
        createEntry(25, 'Pikachu'),
      ];
      final customBox = CustomBoxState(
        title: 'Custom Box 1',
        pokemonIds: ['1', '25'],
        regionKey: 'custom',
        columns: 6,
        rows: 5,
      );
      final dex = createDummyDex(customBoxes: [customBox]);

      final boxes = DexBoxPacker.generateBoxes(
        entries,
        false,
        dex,
        language: 'de',
      );

      expect(boxes.length, equals(1));
      expect(boxes.first.title, equals('Custom Box 1'));
      expect(boxes.first.entries.length, equals(30));
      expect(boxes.first.entries[0].uniqueId, equals('1'));
      expect(boxes.first.entries[1].uniqueId, equals('25'));
      expect(boxes.first.entries[2].uniqueId.isEmpty, isTrue);
    });

    test('generateBoxesIsolateTask executes identically to generateBoxes for isolate computing', () {
      final entries = List.generate(
        15,
        (i) => createEntry(i + 1, 'Pokemon ${i + 1}'),
      );
      final dex = createDummyDex();
      final args = GenerateBoxesArgs(entries, false, dex, 'de');

      final boxes = DexBoxPacker.generateBoxesIsolateTask(args);

      expect(boxes.length, equals(1));
      expect(boxes.first.entries.length, equals(15));
      expect(boxes.first.title, contains('Box 1'));
    });

    group('Shiny sprite preservation and upgrades (Issue #104)', () {
      const officialNormal25 =
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/25.png';
      const officialShiny25 =
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/shiny/25.png';
      const officialNormal1 =
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/1.png';
      const officialShiny1 =
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/shiny/1.png';
      const homeFemaleShiny25 =
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/shiny/female/25.png';
      const eventShiny150 =
          'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/shiny/150.png';

      test('Shiny Dex custom boxes preserve /shiny/ URLs for unmarked Pokémon', () {
        final entries = [
          createEntry(25, 'Pikachu', imageUrl: officialShiny25),
          createEntry(25, 'Pikachu', uniqueId: '25_f', imageUrl: homeFemaleShiny25),
        ];
        final customBox = CustomBoxState(
          title: 'Shiny Custom',
          pokemonIds: ['25', '25_f'],
          regionKey: 'custom',
          columns: 6,
          rows: 5,
        );
        final dex = createDummyDex(isShinyDex: true, customBoxes: [customBox]);

        final boxes = DexBoxPacker.generateBoxes(
          entries,
          false,
          dex,
          language: 'de',
        );

        expect(boxes.first.entries[0].imageUrl, equals(officialShiny25));
        expect(boxes.first.entries[1].imageUrl, equals(homeFemaleShiny25));
      });

      test('Shiny Dex custom boxes preserve /shiny/ URL for marked shiny Pokémon', () {
        final entries = [
          createEntry(25, 'Pikachu', imageUrl: officialShiny25),
        ];
        final customBox = CustomBoxState(
          title: 'Shiny Custom',
          pokemonIds: ['25'],
          regionKey: 'custom',
          columns: 6,
          rows: 5,
        );
        final dex = createDummyDex(
          isShinyDex: true,
          shinyIds: ['25'],
          customBoxes: [customBox],
        );

        final boxes = DexBoxPacker.generateBoxes(
          entries,
          false,
          dex,
          language: 'de',
        );

        expect(boxes.first.entries[0].imageUrl, equals(officialShiny25));
      });

      test('Non-Shiny Dex standard boxes (separateForms: false) upgrade manually marked shinys', () {
        final entries = [
          createEntry(1, 'Bulbasaur', imageUrl: officialNormal1),
          createEntry(25, 'Pikachu', imageUrl: officialNormal25),
        ];
        final dex = createDummyDex(isShinyDex: false, shinyIds: ['25']);

        final boxes = DexBoxPacker.generateBoxes(
          entries,
          false,
          dex,
          language: 'de',
        );

        expect(boxes.first.entries[0].imageUrl, equals(officialNormal1));
        expect(boxes.first.entries[1].imageUrl, equals(officialShiny25));
      });

      test('Non-Shiny Dex standard boxes (separateForms: true) upgrade manually marked shinys', () {
        final entries = [
          createEntry(1, 'Bulbasaur', imageUrl: officialNormal1),
          createEntry(25, 'Pikachu', imageUrl: officialNormal25),
        ];
        final dex = createDummyDex(isShinyDex: false, shinyIds: ['25']);

        final boxes = DexBoxPacker.generateBoxes(
          entries,
          true,
          dex,
          language: 'de',
        );

        final allEntries = boxes.expand((b) => b.entries).toList();
        final bulba = allEntries.firstWhere((e) => e.uniqueId == '1');
        final pika = allEntries.firstWhere((e) => e.uniqueId == '25');
        expect(bulba.imageUrl, equals(officialNormal1));
        expect(pika.imageUrl, equals(officialShiny25));
      });

      test('Non-Shiny Dex custom boxes upgrade manually marked shinys and keep others normal', () {
        final entries = [
          createEntry(1, 'Bulbasaur', imageUrl: officialNormal1),
          createEntry(25, 'Pikachu', imageUrl: officialNormal25),
        ];
        final customBox = CustomBoxState(
          title: 'Mixed Custom',
          pokemonIds: ['1', '25'],
          regionKey: 'custom',
          columns: 6,
          rows: 5,
        );
        final dex = createDummyDex(
          isShinyDex: false,
          shinyIds: ['25'],
          customBoxes: [customBox],
        );

        final boxes = DexBoxPacker.generateBoxes(
          entries,
          false,
          dex,
          language: 'de',
        );

        expect(boxes.first.entries[0].imageUrl, equals(officialNormal1));
        expect(boxes.first.entries[1].imageUrl, equals(officialShiny25));
      });

      test('Non-Shiny Dex custom boxes preserve guaranteed_shiny event URL, eventId, and eventRegionKey', () {
        final entries = [
          createEntry(
            150,
            'Mewtwo',
            uniqueId: 'event_ev_1',
            imageUrl: eventShiny150,
            eventId: 'ev_1',
            eventRegionKey: 'events',
          ),
        ];
        final customBox = CustomBoxState(
          title: 'Events',
          pokemonIds: ['event_ev_1'],
          regionKey: 'custom',
          columns: 6,
          rows: 5,
        );
        final dex = createDummyDex(
          isShinyDex: false,
          customBoxes: [customBox],
        );

        final boxes = DexBoxPacker.generateBoxes(
          entries,
          false,
          dex,
          language: 'de',
        );

        final entry = boxes.first.entries[0];
        expect(entry.imageUrl, equals(eventShiny150));
        expect(entry.eventId, equals('ev_1'));
        expect(entry.eventRegionKey, equals('events'));
      });

      test('generateBoxesIsolateTask matches generateBoxes for custom and standard shiny cases', () {
        final shinyCustomEntries = [
          createEntry(25, 'Pikachu', imageUrl: officialShiny25),
        ];
        final shinyCustomDex = createDummyDex(
          isShinyDex: true,
          customBoxes: [
            CustomBoxState(
              title: 'Shiny Custom',
              pokemonIds: ['25'],
              regionKey: 'custom',
              columns: 6,
              rows: 5,
            ),
          ],
        );
        final customIsolateBoxes = DexBoxPacker.generateBoxesIsolateTask(
          GenerateBoxesArgs(shinyCustomEntries, false, shinyCustomDex, 'de'),
        );
        expect(
          customIsolateBoxes.first.entries[0].imageUrl,
          equals(officialShiny25),
        );

        final standardEntries = [
          createEntry(1, 'Bulbasaur', imageUrl: officialNormal1),
          createEntry(25, 'Pikachu', imageUrl: officialNormal25),
        ];
        final standardDex = createDummyDex(
          isShinyDex: false,
          shinyIds: ['1'],
        );
        final standardIsolateBoxes = DexBoxPacker.generateBoxesIsolateTask(
          GenerateBoxesArgs(standardEntries, false, standardDex, 'de'),
        );
        expect(
          standardIsolateBoxes.first.entries[0].imageUrl,
          equals(officialShiny1),
        );
        expect(
          standardIsolateBoxes.first.entries[1].imageUrl,
          equals(officialNormal25),
        );
      });

      test('custom box _special_ fallback resolves by pokemonId, type, and region', () {
        final entries = [
          createEntry(
            52,
            'Meowth',
            uniqueId: '52_special_99_trade_kanto_normal',
            imageUrl: officialNormal25,
          ),
        ];
        final dex = createDummyDex(
          customBoxes: [
            CustomBoxState(
              title: 'Trades',
              pokemonIds: ['52_special_1_trade_kanto_normal'],
              regionKey: 'custom',
              columns: 6,
              rows: 5,
            ),
          ],
        );

        final boxes = DexBoxPacker.generateBoxes(
          entries,
          false,
          dex,
          language: 'en',
        );

        expect(boxes.first.entries[0].pokemon.id, equals(52));
        expect(
          boxes.first.entries[0].uniqueId,
          equals('52_special_1_trade_kanto_normal'),
        );
      });

      test('statusIndex parameter matches non-indexed shiny resolution', () {
        final entries = [
          createEntry(1, 'Bulbasaur', imageUrl: officialNormal1),
          createEntry(25, 'Pikachu', imageUrl: officialNormal25),
        ];
        final dex = createDummyDex(
          shinyIds: ['1'],
          customBoxes: [
            CustomBoxState(
              title: 'Box 1',
              pokemonIds: ['1', '25'],
              regionKey: 'custom',
              columns: 6,
              rows: 5,
            ),
          ],
        );
        final statusIndex = DexStatusIndex.fromDex(dex);

        final withIndex = DexBoxPacker.generateBoxes(
          entries,
          false,
          dex,
          language: 'en',
          statusIndex: statusIndex,
        );
        final withoutIndex = DexBoxPacker.generateBoxes(
          entries,
          false,
          dex,
          language: 'en',
        );

        expect(
          withIndex.first.entries[0].imageUrl,
          equals(withoutIndex.first.entries[0].imageUrl),
        );
        expect(withIndex.first.entries[0].imageUrl, equals(officialShiny1));
        expect(withIndex.first.entries[1].imageUrl, equals(officialNormal25));
      });

      test('volume test: 2000 entries and 67 custom boxes (2010 slots) pack accurately and quickly', () {
        const count = 2000;
        const boxesCount = 67;
        const slotsPerBox = 30;
        final entries = <DexDisplayEntry>[];
        final shinyIds = <String>[];
        final customBoxes = <CustomBoxState>[];

        for (int i = 1; i <= count; i++) {
          final baseId = '${i}_normal';
          entries.add(
            createEntry(
              i,
              'Pokemon $i',
              uniqueId: baseId,
              imageUrl:
                  'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/$i.png',
            ),
          );
          if (i % 4 == 0) {
            shinyIds.add('${baseId}__1000_$i');
          }
        }

        for (int b = 0; b < boxesCount; b++) {
          final slotIds = <String>[];
          for (int s = 0; s < slotsPerBox; s++) {
            final idx = b * slotsPerBox + s + 1;
            if (idx <= count) {
              slotIds.add('${idx}_normal__1000_$idx');
            } else {
              slotIds.add('');
            }
          }
          customBoxes.add(
            CustomBoxState(
              title: 'Box ${b + 1}',
              pokemonIds: slotIds,
              regionKey: 'custom',
              columns: 6,
              rows: 5,
            ),
          );
        }

        final dex = createDummyDex(
          shinyIds: shinyIds,
          customBoxes: customBoxes,
        );

        final sw = Stopwatch()..start();
        final boxes = DexBoxPacker.generateBoxes(
          entries,
          false,
          dex,
          language: 'en',
        );
        sw.stop();

        expect(boxes.length, equals(boxesCount));
        final resolved = boxes
            .expand((b) => b.entries)
            .where((e) => e.uniqueId.isNotEmpty)
            .toList();
        expect(resolved.length, equals(count));
        final shinyCount = resolved
            .where((e) => e.imageUrl.contains('/shiny/'))
            .length;
        expect(shinyCount, equals(500));
        expect(sw.elapsedMilliseconds, lessThan(2000));
      });
    });

    test('Issue #135: generateBoxes does not mutate customBox.pokemonIds in-place for special boxes', () {
      final entries = [
        createEntry(25, 'Pikachu', uniqueId: '25_special_trade_kanto_normal'),
        createEntry(133, 'Eevee', uniqueId: '133_special_gift_kanto_normal'),
      ];
      final originalSlots = [
        '',
        '25_special_trade_kanto_normal',
        '',
        '133_special_gift_kanto_normal',
      ];
      final specialBox = CustomBoxState(
        title: 'Trades',
        pokemonIds: List<String>.from(originalSlots),
        regionKey: 'kanto',
        columns: 2,
        rows: 2,
      );
      final dex = createDummyDex(customBoxes: [specialBox]);

      final boxes = DexBoxPacker.generateBoxes(
        entries,
        false,
        dex,
        language: 'en',
      );

      // Returned BoxData is packed
      expect(boxes.first.entries[0].uniqueId, equals('25_special_trade_kanto_normal'));
      expect(boxes.first.entries[1].uniqueId, equals('133_special_gift_kanto_normal'));
      expect(boxes.first.entries[2].uniqueId, isEmpty);
      expect(boxes.first.entries[3].uniqueId, isEmpty);
      // Input CustomBoxState.pokemonIds must NOT have been mutated in-place
      expect(specialBox.pokemonIds, equals(originalSlots));
    });
  });
}
