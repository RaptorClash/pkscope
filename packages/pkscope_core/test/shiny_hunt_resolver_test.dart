import 'package:pkscope_core/pkscope_core.dart';
import 'package:test/test.dart';

ShinyHunt _hunt({
  required String id,
  required String title,
  required DateTime createdAt,
}) {
  return ShinyHunt(
    id: id,
    title: title,
    pokemonId: 25,
    pokemonName: 'Pikachu',
    game: 'Emerald',
    generation: 3.0,
    method: 'Wild',
    baseOdds: 8192.0,
    createdAt: createdAt,
    updatedAt: createdAt,
  );
}

void main() {
  group('resolveShinyHuntByInstanceId', () {
    final huntB = _hunt(
      id: 'hunt_b',
      title: 'Beta Hunt',
      createdAt: DateTime.utc(2026, 1, 2),
    );
    final huntA2 = _hunt(
      id: 'hunt_a2',
      title: 'Alpha Two',
      createdAt: DateTime.utc(2026, 1, 1),
    );
    final huntA1 = _hunt(
      id: 'hunt_a1',
      title: 'Alpha One',
      createdAt: DateTime.utc(2026, 1, 1),
    );
    final activeHunts = [huntB, huntA2, huntA1];

    test('matches exact id or title case-insensitively before numeric fallback', () {
      expect(
        resolveShinyHuntByInstanceId(activeHunts, 'HUNT_B').id,
        'hunt_b',
      );
      expect(
        resolveShinyHuntByInstanceId(activeHunts, '  alpha two  ').id,
        'hunt_a2',
      );
    });

    test('sorts deterministically by createdAt ascending then id ascending', () {
      expect(
        resolveShinyHuntByInstanceId(activeHunts, 'emu-1').id,
        'hunt_a1',
      );
      expect(
        resolveShinyHuntByInstanceId(activeHunts, 'emu-2').id,
        'hunt_a2',
      );
      expect(
        resolveShinyHuntByInstanceId(activeHunts, 'emu-3').id,
        'hunt_b',
      );
    });

    test('uses last numeric group for multi-number instance IDs like gen3-emu-2', () {
      final twoHunts = [huntB, huntA1];
      expect(
        resolveShinyHuntByInstanceId(twoHunts, 'gen3-emu-1').id,
        'hunt_a1',
      );
      expect(
        resolveShinyHuntByInstanceId(twoHunts, 'gen3-emu-2').id,
        'hunt_b',
      );
    });

    test('throws StateError with custom idHint for out-of-range or unknown instanceId', () {
      final twoHunts = [huntA1, huntB];
      expect(
        () => resolveShinyHuntByInstanceId(
          twoHunts,
          'emu-0',
          idHint: '--id',
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(contains('emu-0'), contains('--id'), contains('hunt_a1')),
          ),
        ),
      );
      expect(
        () => resolveShinyHuntByInstanceId(twoHunts, 'emu-3', idHint: '--id'),
        throwsA(isA<StateError>()),
      );
      expect(
        () => resolveShinyHuntByInstanceId(twoHunts, 'unknown', idHint: '--id'),
        throwsA(isA<StateError>()),
      );
    });
  });
}
