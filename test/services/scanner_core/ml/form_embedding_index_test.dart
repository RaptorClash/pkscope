import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/scanner_core/ml/form_embedding_index.dart';

void main() {
  group('FormEmbeddingIndex (PKML v1)', () {
    test('round-trips binary serialization and preserves shiny/style flags', () {
      final original = FormEmbeddingIndex(
        embeddingDim: 4,
        prototypes: [
          FormEmbeddingPrototype(
            pokemonId: 25,
            imageId: 25,
            formName: 'normal',
            isShiny: false,
            styleTag: FormPrototypeStyle.sprite2d,
            vector: Float32List.fromList([1.0, 0.0, 0.0, 0.0]),
          ),
          FormEmbeddingPrototype(
            pokemonId: 25,
            imageId: 10094,
            formName: 'original-cap',
            isShiny: true,
            styleTag: FormPrototypeStyle.home3d,
            vector: Float32List.fromList([0.0, 1.0, 0.0, 0.0]),
          ),
          FormEmbeddingPrototype(
            pokemonId: 666,
            imageId: 666,
            formName: 'meadow',
            isShiny: false,
            styleTag: FormPrototypeStyle.artwork,
            vector: Float32List.fromList([0.0, 0.0, 1.0, 0.0]),
          ),
        ],
      );

      final bytes = original.toBytes();
      final decoded = FormEmbeddingIndex.fromBytes(bytes);

      expect(decoded.embeddingDim, 4);
      expect(decoded.prototypeCount, 3);
      expect(decoded.hasSpecies(25), isTrue);
      expect(decoded.hasSpecies(666), isTrue);
      expect(decoded.hasSpecies(999), isFalse);

      final match = decoded.matchSpecies(
        pokemonId: 25,
        queryVector: Float32List.fromList([0.0, 2.0, 0.0, 0.0]), // unnormalized
        candidateForms: const ['normal', 'original-cap'],
        minConfidence: 0.72,
      );
      expect(match, isNotNull);
      expect(match!.formName, 'original-cap');
      expect(match.imageId, 10094);
      expect(match.matchedShinyPrototype, isTrue);
      expect(match.confidence, closeTo(1.0, 1e-5));
    });

    test('multi-prototype same-form entries do not compete in margin check', () {
      final index = FormEmbeddingIndex(
        embeddingDim: 3,
        prototypes: [
          FormEmbeddingPrototype(
            pokemonId: 201,
            imageId: 201,
            formName: 'a',
            isShiny: false,
            styleTag: FormPrototypeStyle.sprite2d,
            vector: Float32List.fromList([1.0, 0.0, 0.0]),
          ),
          FormEmbeddingPrototype(
            pokemonId: 201,
            imageId: 201,
            formName: 'a',
            isShiny: false,
            styleTag: FormPrototypeStyle.home3d,
            vector: Float32List.fromList([0.99, 0.141, 0.0]),
          ),
          FormEmbeddingPrototype(
            pokemonId: 201,
            imageId: 201,
            formName: 'b',
            isShiny: false,
            styleTag: FormPrototypeStyle.sprite2d,
            vector: Float32List.fromList([0.0, 1.0, 0.0]),
          ),
        ],
      );

      final match = index.matchSpecies(
        pokemonId: 201,
        queryVector: Float32List.fromList([0.995, 0.1, 0.0]),
        candidateForms: const ['a', 'b'],
        minConfidence: 0.72,
        minMargin: 0.05,
      );
      expect(match, isNotNull);
      expect(match!.formName, 'a');
    });

    test('returns null when margin or confidence is below threshold', () {
      final index = FormEmbeddingIndex(
        embeddingDim: 2,
        prototypes: [
          FormEmbeddingPrototype(
            pokemonId: 327,
            imageId: 327,
            formName: 'a',
            isShiny: false,
            styleTag: FormPrototypeStyle.sprite2d,
            vector: Float32List.fromList([1.0, 0.0]),
          ),
          FormEmbeddingPrototype(
            pokemonId: 327,
            imageId: 327,
            formName: 'b',
            isShiny: false,
            styleTag: FormPrototypeStyle.sprite2d,
            vector: Float32List.fromList([0.0, 1.0]),
          ),
        ],
      );

      // Ambiguous 45-degree vector (cos = 0.707 for both forms)
      expect(
        index.matchSpecies(
          pokemonId: 327,
          queryVector: Float32List.fromList([1.0, 1.0]),
          candidateForms: const ['a', 'b'],
          minConfidence: 0.65,
          minMargin: 0.03,
        ),
        isNull,
      );

      // Zero-norm vector
      expect(
        index.matchSpecies(
          pokemonId: 327,
          queryVector: Float32List.fromList([0.0, 0.0]),
          candidateForms: const ['a', 'b'],
          minConfidence: 0.50,
        ),
        isNull,
      );

      // Wrong vector length
      expect(
        index.matchSpecies(
          pokemonId: 327,
          queryVector: Float32List.fromList([1.0, 0.0, 0.0]),
          candidateForms: const ['a', 'b'],
          minConfidence: 0.50,
        ),
        isNull,
      );
    });

    test('ignores prototypes outside candidateForms', () {
      final index = FormEmbeddingIndex(
        embeddingDim: 2,
        prototypes: [
          FormEmbeddingPrototype(
            pokemonId: 25,
            imageId: 10094,
            formName: 'original-cap',
            isShiny: false,
            styleTag: FormPrototypeStyle.sprite2d,
            vector: Float32List.fromList([1.0, 0.0]),
          ),
          FormEmbeddingPrototype(
            pokemonId: 25,
            imageId: 25,
            formName: 'normal',
            isShiny: false,
            styleTag: FormPrototypeStyle.sprite2d,
            vector: Float32List.fromList([0.0, 1.0]),
          ),
        ],
      );

      final match = index.matchSpecies(
        pokemonId: 25,
        queryVector: Float32List.fromList([1.0, 0.0]),
        candidateForms: const ['normal', 'hoenn-cap'],
        minConfidence: 0.50,
      );
      expect(match, isNull);
    });

    test('throws FormatException on invalid magic, version, or truncated data',
        () {
      expect(
        () => FormEmbeddingIndex.fromBytes(Uint8List.fromList([1, 2, 3])),
        throwsFormatException,
      );

      final badMagic = Uint8List.fromList([
        0x58, 0x58, 0x58, 0x58, // XXXX
        1, 0, // version
        2, 0, // dim
        0, 0, 0, 0, // count
      ]);
      expect(() => FormEmbeddingIndex.fromBytes(badMagic), throwsFormatException);

      final valid = FormEmbeddingIndex(
        embeddingDim: 4,
        prototypes: [
          FormEmbeddingPrototype(
            pokemonId: 1,
            imageId: 1,
            formName: 'normal',
            isShiny: false,
            styleTag: FormPrototypeStyle.sprite2d,
            vector: Float32List.fromList([1, 0, 0, 0]),
          ),
        ],
      ).toBytes();
      final truncated = Uint8List.sublistView(valid, 0, valid.length - 5);
      expect(
        () => FormEmbeddingIndex.fromBytes(truncated),
        throwsFormatException,
      );
    });
  });
}
