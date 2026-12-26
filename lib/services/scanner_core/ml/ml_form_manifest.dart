/// Execution mode of an optional local ML form-detection model pack.
enum MlModelMode {
  /// Feature extractor producing L2-normalized vectors compared against
  /// precomputed per-form prototypes in `form_embeddings.bin` (`PKML`).
  embedding,

  /// End-to-end classifier producing class logits mapped via `labels.json`.
  classifier,
}

/// Tensor memory layout expected by an ONNX image model.
enum MlInputLayout {
  /// Channel-first: `[1, 3, height, width]`.
  nchw,

  /// Channel-last: `[1, height, width, 3]`.
  nhwc,
}

/// Validated metadata manifest (`ml_form_manifest.json`) describing an optional
/// local ML form-detection model pack.
class MlFormManifest {
  static const int supportedSchemaVersion = 1;
  static const List<double> defaultMean = [0.485, 0.456, 0.406];
  static const List<double> defaultStd = [0.229, 0.224, 0.225];
  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-fA-F]{64}$');
  static final RegExp _drivePrefixPattern = RegExp(r'^[a-zA-Z]:');

  final int schemaVersion;
  final String modelVersion;
  final MlModelMode mode;
  final String displayName;
  final String modelFile;
  final String modelSha256;
  final int modelBytes;
  final String? embeddingsFile;
  final String? embeddingsSha256;
  final int? embeddingsBytes;
  final String? labelsFile;
  final String? labelsSha256;
  final int inputWidth;
  final int inputHeight;
  final MlInputLayout inputLayout;
  final List<double> mean;
  final List<double> std;
  final int embeddingDim;
  final String? publishedAt;
  final String? releaseNotes;
  final String? downloadBaseUrl;
  final List<MlFormManifest> versions;

  const MlFormManifest({
    required this.schemaVersion,
    required this.modelVersion,
    required this.mode,
    this.displayName = 'MobileNetV3-Small',
    required this.modelFile,
    required this.modelSha256,
    required this.modelBytes,
    this.embeddingsFile,
    this.embeddingsSha256,
    this.embeddingsBytes,
    this.labelsFile,
    this.labelsSha256,
    this.inputWidth = 224,
    this.inputHeight = 224,
    this.inputLayout = MlInputLayout.nchw,
    this.mean = defaultMean,
    this.std = defaultStd,
    this.embeddingDim = 576,
    this.publishedAt,
    this.releaseNotes,
    this.downloadBaseUrl,
    this.versions = const [],
  });

  /// Combined download size in bytes of the model and embedding index (if any).
  int get totalBytes => modelBytes + (embeddingsBytes ?? 0);

  /// Returns [versions] when populated, otherwise `[this]`.
  List<MlFormManifest> get allVersions =>
      versions.isNotEmpty ? versions : [this];

  /// Parses and strictly validates a decoded JSON manifest map.
  factory MlFormManifest.fromJson(Map<String, dynamic> json) =>
      MlFormManifest._fromJsonInternal(json, allowNestedVersions: true);

  factory MlFormManifest._fromJsonInternal(
    Map<String, dynamic> json, {
    required bool allowNestedVersions,
  }) {
    final schemaVersion = _requirePositiveInt(json, 'schemaVersion');
    if (schemaVersion != supportedSchemaVersion) {
      throw FormatException(
        'Unsupported ML manifest schemaVersion: $schemaVersion '
        '(expected $supportedSchemaVersion)',
      );
    }

    final modelVersion = (json['modelVersion'] as String?)?.trim() ?? '';
    if (modelVersion.isEmpty) {
      throw const FormatException('Missing or empty modelVersion');
    }

    final modeStr = (json['mode'] as String?)?.trim().toLowerCase() ?? '';
    final MlModelMode mode;
    switch (modeStr) {
      case 'embedding':
        mode = MlModelMode.embedding;
        break;
      case 'classifier':
        mode = MlModelMode.classifier;
        break;
      default:
        throw FormatException('Unsupported ML model mode: "$modeStr"');
    }

    final displayName =
        (json['displayName'] as String?)?.trim().isNotEmpty == true
            ? (json['displayName'] as String).trim()
            : 'MobileNetV3-Small';

    final modelFile = _requireSafeFileName(json['modelFile'], 'modelFile');
    final modelSha256 = _requireSha256(json['modelSha256'], 'modelSha256');
    final modelBytes = _requirePositiveInt(json, 'modelBytes');

    String? embeddingsFile;
    String? embeddingsSha256;
    int? embeddingsBytes;
    String? labelsFile;
    String? labelsSha256;

    if (mode == MlModelMode.embedding) {
      embeddingsFile =
          _requireSafeFileName(json['embeddingsFile'], 'embeddingsFile');
      embeddingsSha256 =
          _requireSha256(json['embeddingsSha256'], 'embeddingsSha256');
      embeddingsBytes = _requirePositiveInt(json, 'embeddingsBytes');
    } else {
      labelsFile = _requireSafeFileName(json['labelsFile'], 'labelsFile');
      labelsSha256 = _requireSha256(json['labelsSha256'], 'labelsSha256');
    }

    final inputWidth =
        json.containsKey('inputWidth') ? _requirePositiveInt(json, 'inputWidth') : 224;
    final inputHeight = json.containsKey('inputHeight')
        ? _requirePositiveInt(json, 'inputHeight')
        : 224;

    final layoutStr =
        (json['inputLayout'] as String?)?.trim().toLowerCase() ?? 'nchw';
    final MlInputLayout inputLayout;
    switch (layoutStr) {
      case 'nchw':
        inputLayout = MlInputLayout.nchw;
        break;
      case 'nhwc':
        inputLayout = MlInputLayout.nhwc;
        break;
      default:
        throw FormatException('Unsupported inputLayout: "$layoutStr"');
    }

    final mean = json.containsKey('mean')
        ? _parseRgbVector(json['mean'], 'mean', forbidZero: false)
        : List<double>.unmodifiable(defaultMean);
    final std = json.containsKey('std')
        ? _parseRgbVector(json['std'], 'std', forbidZero: true)
        : List<double>.unmodifiable(defaultStd);

    int embeddingDim = 576;
    if (json.containsKey('embeddingDim') && json['embeddingDim'] != null) {
      embeddingDim = _requirePositiveInt(json, 'embeddingDim');
    } else if (mode == MlModelMode.embedding) {
      throw const FormatException(
        'Missing embeddingDim for embedding mode manifest',
      );
    }

    final publishedAt = _optionalTrimmedString(json['publishedAt']);
    final releaseNotes = _optionalTrimmedString(json['releaseNotes']);
    final downloadBaseUrl = _parseOptionalHttpsBaseUrl(json['downloadBaseUrl']);

    List<MlFormManifest> versions = const [];
    if (allowNestedVersions && json.containsKey('versions') && json['versions'] != null) {
      final rawVersions = json['versions'];
      if (rawVersions is! List) {
        throw const FormatException('Manifest "versions" must be a JSON list');
      }
      final parsed = <MlFormManifest>[];
      for (final item in rawVersions) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException(
            'Each entry in manifest "versions" must be a JSON object',
          );
        }
        parsed.add(
          MlFormManifest._fromJsonInternal(item, allowNestedVersions: false),
        );
      }
      versions = List<MlFormManifest>.unmodifiable(parsed);
    }

    return MlFormManifest(
      schemaVersion: schemaVersion,
      modelVersion: modelVersion,
      mode: mode,
      displayName: displayName,
      modelFile: modelFile,
      modelSha256: modelSha256,
      modelBytes: modelBytes,
      embeddingsFile: embeddingsFile,
      embeddingsSha256: embeddingsSha256,
      embeddingsBytes: embeddingsBytes,
      labelsFile: labelsFile,
      labelsSha256: labelsSha256,
      inputWidth: inputWidth,
      inputHeight: inputHeight,
      inputLayout: inputLayout,
      mean: mean,
      std: std,
      embeddingDim: embeddingDim,
      publishedAt: publishedAt,
      releaseNotes: releaseNotes,
      downloadBaseUrl: downloadBaseUrl,
      versions: versions,
    );
  }

  Map<String, dynamic> toJson({bool includeVersions = true}) => {
        'schemaVersion': schemaVersion,
        'modelVersion': modelVersion,
        'mode': mode.name,
        'displayName': displayName,
        'modelFile': modelFile,
        'modelSha256': modelSha256,
        'modelBytes': modelBytes,
        if (embeddingsFile != null) 'embeddingsFile': embeddingsFile,
        if (embeddingsSha256 != null) 'embeddingsSha256': embeddingsSha256,
        if (embeddingsBytes != null) 'embeddingsBytes': embeddingsBytes,
        if (labelsFile != null) 'labelsFile': labelsFile,
        if (labelsSha256 != null) 'labelsSha256': labelsSha256,
        'inputWidth': inputWidth,
        'inputHeight': inputHeight,
        'inputLayout': inputLayout.name,
        'mean': mean,
        'std': std,
        'embeddingDim': embeddingDim,
        if (publishedAt != null) 'publishedAt': publishedAt,
        if (releaseNotes != null) 'releaseNotes': releaseNotes,
        if (downloadBaseUrl != null) 'downloadBaseUrl': downloadBaseUrl,
        if (includeVersions && versions.isNotEmpty)
          'versions': versions
              .map((v) => v.toJson(includeVersions: false))
              .toList(growable: false),
      };

  static int _requirePositiveInt(Map<String, dynamic> json, String key) {
    final raw = json[key];
    final value = raw is int ? raw : (raw is num ? raw.toInt() : null);
    if (value == null || value <= 0) {
      throw FormatException('Invalid or non-positive integer for "$key": $raw');
    }
    return value;
  }

  static String _requireSafeFileName(Object? raw, String field) {
    if (raw is! String) {
      throw FormatException('Missing string filename for "$field"');
    }
    final name = raw.trim();
    if (name.isEmpty ||
        name == '.' ||
        name == '..' ||
        name.contains('..') ||
        name.contains('/') ||
        name.contains(r'\') ||
        name.contains('\x00') ||
        _drivePrefixPattern.hasMatch(name)) {
      throw FormatException('Unsafe filename for "$field": "$raw"');
    }
    return name;
  }

  static String _requireSha256(Object? raw, String field) {
    if (raw is! String) {
      throw FormatException('Missing SHA-256 string for "$field"');
    }
    final trimmed = raw.trim().toLowerCase();
    if (!_sha256Pattern.hasMatch(trimmed)) {
      throw FormatException('Invalid SHA-256 hex digest for "$field": "$raw"');
    }
    return trimmed;
  }

  static List<double> _parseRgbVector(
    Object? raw,
    String field, {
    required bool forbidZero,
  }) {
    if (raw is! List || raw.length != 3) {
      throw FormatException('Expected 3-element numeric list for "$field"');
    }
    final result = <double>[];
    for (final item in raw) {
      if (item is! num || item.isNaN || item.isInfinite) {
        throw FormatException('Invalid numeric entry in "$field": $item');
      }
      final val = item.toDouble();
      if (forbidZero && val == 0.0) {
        throw FormatException('Zero std value is not allowed in "$field"');
      }
      result.add(val);
    }
    return List<double>.unmodifiable(result);
  }

  static String? _optionalTrimmedString(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _parseOptionalHttpsBaseUrl(Object? raw) {
    if (raw == null) return null;
    if (raw is! String) {
      throw FormatException('Invalid downloadBaseUrl: $raw');
    }
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme.toLowerCase() != 'https' || uri.host.isEmpty) {
      throw FormatException(
        'downloadBaseUrl must be a valid HTTPS URL with a host: "$raw"',
      );
    }
    return trimmed.replaceFirst(RegExp(r'/+$'), '');
  }
}
