import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/import/catch_list_models.dart';
import 'package:pkscope/services/import/catch_list_parser.dart';

void main() {
  group('CatchListParser', () {
    test('returns unknown and empty records for blank input', () {
      final res = CatchListParser.parse('   \n\t  ');
      expect(res.format, CatchListFormat.unknown);
      expect(res.records, isEmpty);
    });

    test('auto-detects and parses Showdown export with nicknames, forms, and shiny flag', () {
      const showdown = '''
Sparky (Pikachu) (M) @ Light Ball
Ability: Static
Shiny: Yes
- Thunderbolt

Vulpix-Alola (F) @ Focus Sash
Ability: Snow Warning

Charizard-Mega-X @ Charizardite X
Ability: Tough Claws

Nidoran-F
Ability: Poison Point
''';
      final res = CatchListParser.parse(showdown);
      expect(res.format, CatchListFormat.showdown);
      expect(res.records, hasLength(4));

      expect(res.records[0].name, 'Pikachu');
      expect(res.records[0].isShiny, isTrue);
      expect(res.records[0].isCaught, isTrue);

      expect(res.records[1].name, 'Vulpix');
      expect(res.records[1].formHint, 'alola');

      expect(res.records[2].name, 'Charizard');
      expect(res.records[2].formHint, 'mega-x');

      expect(res.records[3].name, 'Nidoran-F');
    });

    test('auto-detects and parses CSV with quoted fields, semicolon delimiter, and DE/EN headers', () {
      const csv = '''dex_number;name;form;caught;shiny;alpha
4;"Glumanda, Starter";;ja;false;0
37;Vulpix;Alola;true;x;false
25;Pikachu;;1;0;yes
''';
      final res = CatchListParser.parse(csv);
      expect(res.format, CatchListFormat.csv);
      expect(res.records, hasLength(3));

      expect(res.records[0].dexNumber, 4);
      expect(res.records[0].name, 'Glumanda, Starter');
      expect(res.records[0].isCaught, isTrue);
      expect(res.records[0].isShiny, isFalse);

      expect(res.records[1].dexNumber, 37);
      expect(res.records[1].formHint, 'alola');
      expect(res.records[1].isShiny, isTrue);

      expect(res.records[2].dexNumber, 25);
      expect(res.records[2].isAlpha, isTrue);
    });

    test('auto-detects and parses HOME / PokedexTracker / generic JSON formats', () {
      const trackerJson = '{"tracker":"pokedextracker","caught":[1, "4", "37_alola"]}';
      final trackerRes = CatchListParser.parse(trackerJson);
      expect(trackerRes.format, CatchListFormat.homeJson);
      expect(trackerRes.records, hasLength(3));
      expect(trackerRes.records[0].dexNumber, 1);
      expect(trackerRes.records[2].rawLine, '37_alola');

      const genericArray = '[{"id":25,"name":"Pikachu","caught":true,"shiny":true}]';
      final arrayRes = CatchListParser.parse(genericArray);
      expect(arrayRes.format, CatchListFormat.homeJson);
      expect(arrayRes.records, hasLength(1));
      expect(arrayRes.records[0].dexNumber, 25);
      expect(arrayRes.records[0].isShiny, isTrue);

      const brokenJson = '{"caught": [broken';
      final brokenRes = CatchListParser.parse(brokenJson);
      expect(brokenRes.format, CatchListFormat.homeJson);
      expect(brokenRes.records, isEmpty);
    });

    test('parses plain text lists with dex numbers, unique IDs, and names', () {
      const plain = '''
#025
4
37_alola
Glumanda
''';
      final res = CatchListParser.parse(plain);
      expect(res.format, CatchListFormat.plainList);
      expect(res.records, hasLength(4));
      expect(res.records[0].dexNumber, 25);
      expect(res.records[1].dexNumber, 4);
      expect(res.records[2].formHint, 'alola');
      expect(res.records[3].name, 'Glumanda');
    });
  });
}
