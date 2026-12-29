import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/dex_view_models.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/utils/evolution_line_resolver.dart';

DexDisplayEntry _entry({
  required int id,
  required String name,
  required int chainId,
  String uniqueId = '',
  String formName = 'normal',
  String formType = 'normal',
  String suffix = '',
}) {
  final form = PokemonForm(
    name: formName,
    formType: formType,
    minGen: 1,
    imageId: id,
    types: const ['normal'],
    exclusiveRegions: const [],
  );
  return DexDisplayEntry(
    pokemon: Pokemon(
      id: id,
      nameDe: name,
      nameEn: name,
      hasGenderDifferences: false,
      genderRate: 4,
      captureRate: 45,
      evolutionChainId: chainId,
      eggGroups: const [],
      weight: 10.0,
      speed: 50,
      forms: [form],
    ),
    uniqueId: uniqueId.isEmpty ? '$id' : uniqueId,
    displaySuffix: suffix,
    imageUrl: '',
    form: form,
  );
}

void main() {
  group('EvolutionLineResolver', () {
    final charmander = _entry(id: 4, name: 'Charmander', chainId: 2);
    final charmeleon = _entry(id: 5, name: 'Charmeleon', chainId: 2);
    final charizard = _entry(id: 6, name: 'Charizard', chainId: 2);
    final charizardMegaX = _entry(
      id: 6,
      name: 'Charizard',
      chainId: 2,
      uniqueId: '6_mega-x',
      formName: 'mega-x',
      formType: 'mega',
      suffix: 'Mega X',
    );
    final charizardGmax = _entry(
      id: 6,
      name: 'Charizard',
      chainId: 2,
      uniqueId: '6_gmax',
      formName: 'gmax',
      formType: 'gmax',
      suffix: 'Gmax',
    );

    final vulpix = _entry(id: 37, name: 'Vulpix', chainId: 15);
    final ninetales = _entry(id: 38, name: 'Ninetales', chainId: 15);
    final alolanVulpix = _entry(
      id: 37,
      name: 'Vulpix',
      chainId: 15,
      uniqueId: '37_alola',
      formName: 'alola',
      formType: 'regional',
      suffix: 'Alola',
    );
    final alolanNinetales = _entry(
      id: 38,
      name: 'Ninetales',
      chainId: 15,
      uniqueId: '38_alola',
      formName: 'alola',
      formType: 'regional',
      suffix: 'Alola',
    );

    final pichu = _entry(id: 172, name: 'Pichu', chainId: 10);
    final pikachu = _entry(id: 25, name: 'Pikachu', chainId: 10);
    final raichu = _entry(id: 26, name: 'Raichu', chainId: 10);
    final alolanRaichu = _entry(
      id: 26,
      name: 'Raichu',
      chainId: 10,
      uniqueId: '26_alola',
      formName: 'alola',
      formType: 'regional',
      suffix: 'Alola',
    );

    final singleStage = _entry(id: 132, name: 'Ditto', chainId: 66);
    final noChain = _entry(id: 9999, name: 'Missing', chainId: -1, uniqueId: '9999');

    final all = [
      charmander,
      charmeleon,
      charizard,
      charizardMegaX,
      charizardGmax,
      vulpix,
      ninetales,
      alolanVulpix,
      alolanNinetales,
      pichu,
      pikachu,
      raichu,
      alolanRaichu,
      singleStage,
      noChain,
      DexDisplayEntry.placeholderEntry(),
    ];

    test('standard seed resolves standard evolution line excluding mega/gmax', () {
      final line = EvolutionLineResolver.resolveEvolutionLine(charmander, all);
      expect(line.map((e) => e.uniqueId), ['4', '5', '6']);
    });

    test('regional seed resolves matching regional line excluding base counterparts', () {
      final kantoLine = EvolutionLineResolver.resolveEvolutionLine(vulpix, all);
      expect(kantoLine.map((e) => e.uniqueId), ['37', '38']);

      final alolaLine = EvolutionLineResolver.resolveEvolutionLine(alolanVulpix, all);
      expect(alolaLine.map((e) => e.uniqueId), ['37_alola', '38_alola']);
    });

    test('cross-gen regional evolution includes shared base pre-evos but excludes base target', () {
      final line = EvolutionLineResolver.resolveEvolutionLine(alolanRaichu, all);
      expect(line.map((e) => e.uniqueId), ['172', '25', '26_alola']);
    });

    test('mega/gmax seed includes base line plus the seed itself', () {
      final line = EvolutionLineResolver.resolveEvolutionLine(charizardMegaX, all);
      expect(line.map((e) => e.uniqueId), containsAll(['4', '5', '6', '6_mega-x']));
      expect(line.map((e) => e.uniqueId), isNot(contains('6_gmax')));
    });

    test('single-stage and unknown chainId return only the seed', () {
      expect(EvolutionLineResolver.resolveEvolutionLine(singleStage, all).map((e) => e.uniqueId), ['132']);
      expect(EvolutionLineResolver.resolveEvolutionLine(noChain, all).map((e) => e.uniqueId), ['9999']);
    });

    test('resolveForSelection deduplicates overlapping lines and ignores placeholders', () {
      final result = EvolutionLineResolver.resolveForSelection(
        [charmander, charizard, DexDisplayEntry.placeholderEntry()],
        all,
      );
      expect(result.map((e) => e.uniqueId), ['4', '5', '6']);
    });
  });
}
