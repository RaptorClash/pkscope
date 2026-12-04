import 'package:pokevault_core/pokevault_core.dart';
import 'package:test/test.dart';

void main() {
  group('CoreDexEntryBuilder Regional Scoping (TDD)', () {
    final pichu = Pokemon(
      id: 172,
      nameDe: 'Pichu',
      nameEn: 'Pichu',
      names: const {'de': 'Pichu', 'en': 'Pichu'},
      hasGenderDifferences: false,
      genderRate: 4,
      captureRate: 190,
      evolutionChainId: 10,
      eggGroups: const ['no-eggs'],
      weight: 2.0,
      speed: 60,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 2,
          imageId: 172,
          types: const ['electric'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'spiky-eared',
          formType: 'other',
          minGen: 4,
          imageId: 172,
          types: const ['electric'],
          exclusiveRegions: const ['updated_johto_regional'],
        ),
      ],
    );

    final pikachu = Pokemon(
      id: 25,
      nameDe: 'Pikachu',
      nameEn: 'Pikachu',
      names: const {'de': 'Pikachu', 'en': 'Pikachu'},
      hasGenderDifferences: false,
      genderRate: 4,
      captureRate: 190,
      evolutionChainId: 10,
      eggGroups: const ['field'],
      weight: 6.0,
      speed: 90,
      forms: [
        PokemonForm(
          name: 'normal',
          formType: 'normal',
          minGen: 1,
          imageId: 25,
          types: const ['electric'],
          exclusiveRegions: const [],
        ),
        PokemonForm(
          name: 'original-cap',
          formType: 'other',
          minGen: 7,
          imageId: 10094,
          types: const ['electric'],
          exclusiveRegions: const [
            'alola_regional',
            'galar_regional',
            'paldea_regional',
          ],
        ),
        PokemonForm(
          name: 'cosplay',
          formType: 'other',
          minGen: 6,
          imageId: 10085,
          types: const ['electric'],
          exclusiveRegions: const ['updated_hoenn_regional'],
        ),
      ],
    );

    test('includes 172_spiky-eared in updated_johto_regional and excludes Gen 6/7 forms', () {
      final hgssDex = UserDex(
        id: 'hgss',
        title: 'HGSS',
        region: 'updated_johto_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: true,
        isShinyDex: false,
      );

      final uids = CoreDexEntryBuilder.buildEntries(hgssDex, [pichu, pikachu])
          .map((e) => e.uniqueId)
          .toList();

      expect(uids, contains('172_spiky-eared'));
      expect(uids, isNot(contains('25_original-cap')));
      expect(uids, isNot(contains('25_cosplay')));
    });

    test('excludes 172_spiky-eared from original johto_regional', () {
      final johtoDex = UserDex(
        id: 'johto',
        title: 'Johto',
        region: 'johto_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: true,
        isShinyDex: false,
      );

      final uids = CoreDexEntryBuilder.buildEntries(johtoDex, [pichu])
          .map((e) => e.uniqueId)
          .toList();

      expect(uids, isNot(contains('172_spiky-eared')));
    });

    test('includes all forms in national_overall regardless of minGen/exclusiveRegions', () {
      final natDex = UserDex(
        id: 'nat',
        title: 'National',
        region: 'national_overall',
        includeGenders: false,
        includeRegional: true,
        includeMega: true,
        includeGMax: true,
        includeOther: true,
        isShinyDex: false,
      );

      final uids = CoreDexEntryBuilder.buildEntries(natDex, [pichu, pikachu])
          .map((e) => e.uniqueId)
          .toList();

      expect(uids, containsAll(['172_spiky-eared', '25_original-cap', '25_cosplay']));
    });

    test('excludes exclusiveRegions Cap Pikachu from Lets Go, Hisui, and Lumiose and resolves sub-region native regional forms', () {
      final meowth = Pokemon(
        id: 52,
        nameDe: 'Mauzi',
        nameEn: 'Meowth',
        names: const {'de': 'Mauzi', 'en': 'Meowth'},
        hasGenderDifferences: false,
        genderRate: 4,
        captureRate: 255,
        evolutionChainId: 22,
        eggGroups: const ['field'],
        weight: 4.2,
        speed: 90,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 1,
            imageId: 52,
            types: const ['normal'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'alola',
            formType: 'regional',
            minGen: 7,
            imageId: 10107,
            types: const ['dark'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'galar',
            formType: 'regional',
            minGen: 8,
            imageId: 10161,
            types: const ['steel'],
            exclusiveRegions: const [],
          ),
        ],
      );

      for (final reg in ['letsgo_kanto_regional', 'hisui_regional', 'lumiose_regional']) {
        final dex = UserDex(
          id: reg,
          title: reg,
          region: reg,
          includeGenders: false,
          includeRegional: false,
          includeMega: false,
          includeGMax: false,
          includeOther: true,
          isShinyDex: false,
        );
        final uids = CoreDexEntryBuilder.buildEntries(dex, [pikachu])
            .map((e) => e.uniqueId)
            .toList();
        expect(uids, isNot(contains('25_original-cap')), reason: '$reg must exclude original-cap');
      }

      final melemeleDex = UserDex(
        id: 'melemele',
        title: 'Melemele',
        region: 'melemele_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      expect(
        CoreDexEntryBuilder.buildEntries(melemeleDex, [meowth]).map((e) => e.uniqueId).toList(),
        equals(['52_alola']),
      );

      final crownTundraDex = UserDex(
        id: 'crown',
        title: 'Crown Tundra',
        region: 'crown_tundra_regional',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
      );
      expect(
        CoreDexEntryBuilder.buildEntries(crownTundraDex, [meowth]).map((e) => e.uniqueId).toList(),
        equals(['52_galar']),
      );
    });
  });
}
