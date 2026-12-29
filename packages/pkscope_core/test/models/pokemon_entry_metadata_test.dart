import 'package:pkscope_core/pkscope_core.dart';
import 'package:test/test.dart';

void main() {
  group('PokemonEntryMetadata', () {
    test('normalizes whitespace-only values to null and reports emptiness', () {
      const empty = PokemonEntryMetadata.empty();
      expect(empty.isEmpty, isTrue);
      expect(empty.isNotEmpty, isFalse);

      final whitespace = PokemonEntryMetadata(
        ball: '   ',
        caughtDate: '\t\n',
        originGame: '',
        notes: '  ',
      );
      expect(whitespace.ball, isNull);
      expect(whitespace.caughtDate, isNull);
      expect(whitespace.originGame, isNull);
      expect(whitespace.notes, isNull);
      expect(whitespace.isEmpty, isTrue);
      expect(whitespace, equals(empty));
    });

    test('trims non-empty values and supports equality and hashCode', () {
      final a = PokemonEntryMetadata(
        ball: '  moon_ball ',
        caughtDate: ' 2026-08-14 ',
        originGame: ' emerald ',
        notes: ' 6IV Ribbon Master ',
      );
      final b = PokemonEntryMetadata(
        ball: 'moon_ball',
        caughtDate: '2026-08-14',
        originGame: 'emerald',
        notes: '6IV Ribbon Master',
      );

      expect(a.isNotEmpty, isTrue);
      expect(a.ball, equals('moon_ball'));
      expect(a.caughtDate, equals('2026-08-14'));
      expect(a.originGame, equals('emerald'));
      expect(a.notes, equals('6IV Ribbon Master'));
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
    });

    test('copyWith updates fields and supports explicit clear flags', () {
      final base = PokemonEntryMetadata(
        ball: 'poke_ball',
        caughtDate: '2026-01-01',
        originGame: 'scarlet',
        notes: 'Starter',
      );

      final updated = base.copyWith(ball: 'luxury_ball', notes: 'EV trained');
      expect(updated.ball, equals('luxury_ball'));
      expect(updated.caughtDate, equals('2026-01-01'));
      expect(updated.originGame, equals('scarlet'));
      expect(updated.notes, equals('EV trained'));

      final cleared = updated.copyWith(
        clearBall: true,
        clearCaughtDate: true,
        clearOriginGame: true,
        clearNotes: true,
      );
      expect(cleared.isEmpty, isTrue);
      expect(cleared.ball, isNull);
      expect(cleared.caughtDate, isNull);
      expect(cleared.originGame, isNull);
      expect(cleared.notes, isNull);
    });

    test('toJson / fromJson roundtrips and tolerates missing or null keys', () {
      final full = PokemonEntryMetadata(
        ball: 'dream_ball',
        caughtDate: '2025-12-24',
        originGame: 'pokemon_bank',
        notes: 'Gift from event & trade',
      );
      final json = full.toJson();
      expect(json, equals({
        'ball': 'dream_ball',
        'caughtDate': '2025-12-24',
        'originGame': 'pokemon_bank',
        'notes': 'Gift from event & trade',
      }));
      expect(PokemonEntryMetadata.fromJson(json), equals(full));

      final partial = PokemonEntryMetadata(ball: 'premier_ball');
      expect(partial.toJson(), equals({'ball': 'premier_ball'}));

      final fromEmpty = PokemonEntryMetadata.fromJson(const {});
      expect(fromEmpty.isEmpty, isTrue);

      final fromNulls = PokemonEntryMetadata.fromJson({
        'ball': null,
        'caughtDate': '',
        'originGame': '   ',
        'notes': null,
      });
      expect(fromNulls.isEmpty, isTrue);
    });
  });

  group('UserDex.entryMetadata integration', () {
    test('copyWith deep-copies entryMetadata map without aliasing', () {
      final original = UserDex(
        id: 'd1',
        title: 'Living Dex',
        region: 'national',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        entryMetadata: {
          '25': PokemonEntryMetadata(ball: 'poke_ball', notes: 'Original'),
        },
      );

      final copied = original.copyWith();
      copied.entryMetadata['25'] = PokemonEntryMetadata(ball: 'moon_ball');
      copied.entryMetadata['1'] = PokemonEntryMetadata(originGame: 'red');

      expect(original.entryMetadata['25']?.ball, equals('poke_ball'));
      expect(original.entryMetadata.containsKey('1'), isFalse);
    });

    test('toJson omits empty metadata entries and fromJson handles legacy JSON', () {
      final dex = UserDex(
        id: 'd2',
        title: 'Ribbon Dex',
        region: 'hoenn',
        includeGenders: false,
        includeRegional: false,
        includeMega: false,
        includeGMax: false,
        includeOther: false,
        isShinyDex: false,
        entryMetadata: {
          '25': PokemonEntryMetadata(ball: 'moon_ball', originGame: 'emerald'),
          '1': const PokemonEntryMetadata.empty(),
        },
      );

      final json = dex.toJson();
      expect(json.containsKey('entryMetadata'), isTrue);
      final metaJson = json['entryMetadata'] as Map<String, dynamic>;
      expect(metaJson.keys, equals(['25']));

      final restored = UserDex.fromJson(json);
      expect(restored.entryMetadata['25']?.ball, equals('moon_ball'));
      expect(restored.entryMetadata['25']?.originGame, equals('emerald'));
      expect(restored.entryMetadata.containsKey('1'), isFalse);

      // Legacy backup without entryMetadata key
      final legacyJson = Map<String, dynamic>.from(json)..remove('entryMetadata');
      final legacyRestored = UserDex.fromJson(legacyJson);
      expect(legacyRestored.entryMetadata, isEmpty);
    });
  });
}
