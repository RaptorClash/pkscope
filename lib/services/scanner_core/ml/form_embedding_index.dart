import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Visual sprite style tag stored in the `PKML` v1 prototype flags byte.
enum FormPrototypeStyle {
  sprite2d(0),
  home3d(1),
  artwork(2),
  other(3);

  final int code;
  const FormPrototypeStyle(this.code);

  static FormPrototypeStyle fromCode(int code) {
    for (final value in values) {
      if (value.code == code) return value;
    }
    return FormPrototypeStyle.other;
  }
}

/// Single L2-normalized reference embedding for one Pokémon form variant.
class FormEmbeddingPrototype {
  final int pokemonId;
  final int imageId;
  final String formName;
  final bool isShiny;
  final FormPrototypeStyle styleTag;
  final Float32List vector;

  FormEmbeddingPrototype({
    required this.pokemonId,
    required this.imageId,
    required this.formName,
    required this.isShiny,
    required this.styleTag,
    required this.vector,
  });
}

/// Match result returned by [FormEmbeddingIndex] or classifier-mode inference.
class MlFormMatch {
  final String formName;
  final int? imageId;
  final double confidence;
  final bool matchedShinyPrototype;

  const MlFormMatch({
    required this.formName,
    this.imageId,
    required this.confidence,
    this.matchedShinyPrototype = false,
  });
}

/// Compact binary index (`PKML` v1) holding multi-prototype L2-normalized
/// feature embeddings (2D sprites, 3D HOME renders, artwork — normal & shiny)
/// grouped by `pokemonId` for O(K) species-conditioned cosine matching.
class FormEmbeddingIndex {
  static const List<int> magicBytes = [0x50, 0x4B, 0x4D, 0x4C]; // 'PKML'
  static const int formatVersion = 1;
  static const int headerSizeBytes = 12;
  static const double defaultMinMargin = 0.03;

  final int embeddingDim;
  final int prototypeCount;
  final Map<int, List<FormEmbeddingPrototype>> _bySpecies;

  FormEmbeddingIndex._({
    required this.embeddingDim,
    required this.prototypeCount,
    required this._bySpecies,
  });

  factory FormEmbeddingIndex({
    required int embeddingDim,
    required List<FormEmbeddingPrototype> prototypes,
  }) {
    if (embeddingDim <= 0) {
      throw const FormatException('embeddingDim must be positive');
    }
    final map = <int, List<FormEmbeddingPrototype>>{};
    for (final proto in prototypes) {
      if (proto.vector.length != embeddingDim) {
        throw FormatException(
          'Prototype vector length ${proto.vector.length} does not match '
          'embeddingDim $embeddingDim',
        );
      }
      final normalized = _normalizeCopy(proto.vector);
      if (normalized == null) {
        throw FormatException(
          'Prototype vector for #${proto.pokemonId}/${proto.formName} has zero norm',
        );
      }
      map.putIfAbsent(proto.pokemonId, () => []).add(
            FormEmbeddingPrototype(
              pokemonId: proto.pokemonId,
              imageId: proto.imageId,
              formName: proto.formName,
              isShiny: proto.isShiny,
              styleTag: proto.styleTag,
              vector: normalized,
            ),
          );
    }
    return FormEmbeddingIndex._(
      embeddingDim: embeddingDim,
      prototypeCount: prototypes.length,
      bySpecies: map,
    );
  }

  /// Parses a `PKML` v1 binary payload.
  ///
  /// Throws [FormatException] on invalid magic, unsupported version, zero
  /// dimensions, or truncated bytes.
  factory FormEmbeddingIndex.fromBytes(Uint8List bytes) {
    if (bytes.length < headerSizeBytes) {
      throw const FormatException('PKML payload shorter than 12-byte header');
    }
    for (int i = 0; i < 4; i++) {
      if (bytes[i] != magicBytes[i]) {
        throw const FormatException('Invalid PKML magic header');
      }
    }

    final view = ByteData.sublistView(bytes);
    final version = view.getUint16(4, Endian.little);
    if (version != formatVersion) {
      throw FormatException('Unsupported PKML version: $version');
    }
    final dim = view.getUint16(6, Endian.little);
    if (dim == 0) {
      throw const FormatException('PKML embeddingDim must be greater than 0');
    }
    final count = view.getUint32(8, Endian.little);

    final bySpecies = <int, List<FormEmbeddingPrototype>>{};
    int offset = headerSizeBytes;
    final vectorByteLen = dim * 4;

    for (int i = 0; i < count; i++) {
      if (offset + 8 > bytes.length) {
        throw const FormatException('Truncated PKML record header');
      }
      final pokemonId = view.getUint16(offset, Endian.little);
      offset += 2;
      final imageId = view.getUint32(offset, Endian.little);
      offset += 4;
      final flags = view.getUint8(offset);
      offset += 1;
      final nameLen = view.getUint8(offset);
      offset += 1;

      if (offset + nameLen + vectorByteLen > bytes.length) {
        throw const FormatException('Truncated PKML record payload');
      }
      final formName = utf8.decode(
        Uint8List.sublistView(bytes, offset, offset + nameLen),
      );
      offset += nameLen;

      final vector = Float32List(dim);
      for (int d = 0; d < dim; d++) {
        vector[d] = view.getFloat32(offset + d * 4, Endian.little);
      }
      offset += vectorByteLen;

      final isShiny = (flags & 0x01) != 0;
      final styleTag = FormPrototypeStyle.fromCode((flags >> 1) & 0x07);

      bySpecies.putIfAbsent(pokemonId, () => []).add(
            FormEmbeddingPrototype(
              pokemonId: pokemonId,
              imageId: imageId,
              formName: formName,
              isShiny: isShiny,
              styleTag: styleTag,
              vector: vector,
            ),
          );
    }

    return FormEmbeddingIndex._(
      embeddingDim: dim,
      prototypeCount: count,
      bySpecies: bySpecies,
    );
  }

  /// Serializes this index into the canonical `PKML` v1 little-endian format.
  Uint8List toBytes() {
    final builder = BytesBuilder(copy: false);
    final header = ByteData(headerSizeBytes);
    for (int i = 0; i < 4; i++) {
      header.setUint8(i, magicBytes[i]);
    }
    header.setUint16(4, formatVersion, Endian.little);
    header.setUint16(6, embeddingDim, Endian.little);
    header.setUint32(8, prototypeCount, Endian.little);
    builder.add(header.buffer.asUint8List());

    for (final entries in _bySpecies.values) {
      for (final proto in entries) {
        final nameBytes = utf8.encode(proto.formName);
        if (nameBytes.length > 255) {
          throw FormatException(
            'Form name exceeds 255 UTF-8 bytes: ${proto.formName}',
          );
        }
        final recHeader = ByteData(8);
        recHeader.setUint16(0, proto.pokemonId, Endian.little);
        recHeader.setUint32(4 - 2, proto.imageId, Endian.little);
        final flags =
            (proto.isShiny ? 0x01 : 0x00) | ((proto.styleTag.code & 0x07) << 1);
        recHeader.setUint8(6, flags);
        recHeader.setUint8(7, nameBytes.length);
        builder.add(recHeader.buffer.asUint8List());
        builder.add(nameBytes);

        final vecData = ByteData(embeddingDim * 4);
        for (int d = 0; d < embeddingDim; d++) {
          vecData.setFloat32(d * 4, proto.vector[d], Endian.little);
        }
        builder.add(vecData.buffer.asUint8List());
      }
    }

    return builder.toBytes();
  }

  /// Returns `true` when at least one prototype exists for [pokemonId].
  bool hasSpecies(int pokemonId) => _bySpecies.containsKey(pokemonId);

  /// Matches [queryVector] against candidate forms of [pokemonId] via cosine
  /// similarity.
  ///
  /// Aggregates the highest score **per distinct form name** so multiple
  /// prototypes of the same form (2D, 3D HOME, Artwork, Shiny) reinforce the
  /// form rather than competing against each other in the margin check.
  MlFormMatch? matchSpecies({
    required int pokemonId,
    required Float32List queryVector,
    required List<String> candidateForms,
    required double minConfidence,
    double minMargin = defaultMinMargin,
  }) {
    if (queryVector.length != embeddingDim) return null;
    if (candidateForms.length < 2) return null;
    final prototypes = _bySpecies[pokemonId];
    if (prototypes == null || prototypes.isEmpty) return null;

    final queryNorm = _normalizeCopy(queryVector);
    if (queryNorm == null) return null;

    final candidateSet = candidateForms.toSet();
    final bestPerForm = <String, _ScoredForm>{};

    for (final proto in prototypes) {
      if (!candidateSet.contains(proto.formName)) continue;
      double dot = 0.0;
      final pv = proto.vector;
      for (int d = 0; d < embeddingDim; d++) {
        dot += queryNorm[d] * pv[d];
      }
      final existing = bestPerForm[proto.formName];
      if (existing == null || dot > existing.score) {
        bestPerForm[proto.formName] = _ScoredForm(
          formName: proto.formName,
          imageId: proto.imageId,
          score: dot,
          isShiny: proto.isShiny,
        );
      }
    }

    if (bestPerForm.isEmpty) return null;

    _ScoredForm? best;
    double secondBestScore = double.negativeInfinity;
    for (final scored in bestPerForm.values) {
      if (best == null || scored.score > best.score) {
        if (best != null) {
          secondBestScore = best.score;
        }
        best = scored;
      } else if (scored.score > secondBestScore) {
        secondBestScore = scored.score;
      }
    }

    if (best == null || best.score < minConfidence) return null;
    if (bestPerForm.length >= 2 && (best.score - secondBestScore) < minMargin) {
      return null;
    }

    return MlFormMatch(
      formName: best.formName,
      imageId: best.imageId,
      confidence: best.score.clamp(0.0, 1.0),
      matchedShinyPrototype: best.isShiny,
    );
  }

  static Float32List? _normalizeCopy(Float32List input) {
    double sumSq = 0.0;
    for (int i = 0; i < input.length; i++) {
      final v = input[i];
      if (v.isNaN || v.isInfinite) return null;
      sumSq += v * v;
    }
    if (sumSq <= 1e-12) return null;
    final invNorm = 1.0 / math.sqrt(sumSq);
    final out = Float32List(input.length);
    for (int i = 0; i < input.length; i++) {
      out[i] = input[i] * invNorm;
    }
    return out;
  }
}

class _ScoredForm {
  final String formName;
  final int imageId;
  final double score;
  final bool isShiny;

  const _ScoredForm({
    required this.formName,
    required this.imageId,
    required this.score,
    required this.isShiny,
  });
}
