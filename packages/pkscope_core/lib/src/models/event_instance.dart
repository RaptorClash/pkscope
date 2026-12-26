import 'dart:convert';

/// Reference to an external proof photo or video stored under `<database_dir>/proofs/<instance_id>/`.
///
/// Binary blobs are never persisted in SQLite so Cloud Sync JSON stays small and fast.
class EventProofMediaRef {
  final String id;
  final String fileName;
  final String mimeType;
  final String sha256;
  final int sizeBytes;
  final String relativePath;
  final String thumbnailPath;
  final int createdAt;

  const EventProofMediaRef({
    required this.id,
    required this.fileName,
    required this.mimeType,
    required this.sha256,
    this.sizeBytes = 0,
    required this.relativePath,
    this.thumbnailPath = '',
    this.createdAt = 0,
  });

  bool get isVideo => mimeType.toLowerCase().startsWith('video/');

  bool get isImage => mimeType.toLowerCase().startsWith('image/');

  factory EventProofMediaRef.fromMap(Map<String, dynamic> map) {
    return EventProofMediaRef(
      id: map['id']?.toString() ?? '',
      fileName: map['file_name']?.toString() ?? map['fileName']?.toString() ?? '',
      mimeType: map['mime_type']?.toString() ??
          map['mimeType']?.toString() ??
          'application/octet-stream',
      sha256: map['sha256']?.toString() ?? '',
      sizeBytes: (map['size_bytes'] as num?)?.toInt() ??
          (map['sizeBytes'] as num?)?.toInt() ??
          0,
      relativePath: map['relative_path']?.toString() ??
          map['relativePath']?.toString() ??
          '',
      thumbnailPath: map['thumbnail_path']?.toString() ??
          map['thumbnailPath']?.toString() ??
          '',
      createdAt: (map['created_at'] as num?)?.toInt() ??
          (map['createdAt'] as num?)?.toInt() ??
          0,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'file_name': fileName,
    'mime_type': mimeType,
    'sha256': sha256,
    'size_bytes': sizeBytes,
    'relative_path': relativePath,
    'thumbnail_path': thumbnailPath,
    'created_at': createdAt,
  };

  factory EventProofMediaRef.fromJson(Map<String, dynamic> json) =>
      EventProofMediaRef.fromMap(json);

  Map<String, dynamic> toJson() => toMap();
}

/// A collector's individual redeemed or traded copy of an [EventDistribution].
class EventInstance {
  static const List<String> allProofTypes = [
    'self_redeemed',
    'wondercard_proof',
    'video_proof',
    'a_button_proof',
    'traded',
  ];

  final String id;
  final String dexId;
  final String eventId;
  final String language;
  final String redeemDate;
  final String nature;
  final Map<String, int> ivs;
  final List<String> proofTypes;
  final String notes;
  final List<EventProofMediaRef> mediaRefs;
  final int createdAt;
  final int updatedAt;
  final int deletedAt;

  const EventInstance({
    required this.id,
    required this.dexId,
    required this.eventId,
    this.language = '',
    this.redeemDate = '',
    this.nature = '',
    this.ivs = const {},
    this.proofTypes = const [],
    this.notes = '',
    this.mediaRefs = const [],
    this.createdAt = 0,
    this.updatedAt = 0,
    this.deletedAt = 0,
  });

  bool get isDeleted => deletedAt > 0;

  EventInstance copyWith({
    String? id,
    String? dexId,
    String? eventId,
    String? language,
    String? redeemDate,
    String? nature,
    Map<String, int>? ivs,
    List<String>? proofTypes,
    String? notes,
    List<EventProofMediaRef>? mediaRefs,
    int? createdAt,
    int? updatedAt,
    int? deletedAt,
  }) {
    return EventInstance(
      id: id ?? this.id,
      dexId: dexId ?? this.dexId,
      eventId: eventId ?? this.eventId,
      language: language ?? this.language,
      redeemDate: redeemDate ?? this.redeemDate,
      nature: nature ?? this.nature,
      ivs: ivs ?? Map<String, int>.from(this.ivs),
      proofTypes: proofTypes ?? List<String>.from(this.proofTypes),
      notes: notes ?? this.notes,
      mediaRefs: mediaRefs ?? List<EventProofMediaRef>.from(this.mediaRefs),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  factory EventInstance.fromMap(Map<String, dynamic> map) {
    Map<String, int> parseIvs(Object? raw) {
      try {
        final decoded = raw is String ? jsonDecode(raw) : raw;
        if (decoded is Map) {
          final out = <String, int>{};
          for (final entry in decoded.entries) {
            if (entry.value is num) {
              out[entry.key.toString()] = (entry.value as num).toInt();
            }
          }
          return out;
        }
      } catch (_) {}
      return const {};
    }

    List<String> parseStrings(Object? raw) {
      try {
        final decoded = raw is String ? jsonDecode(raw) : raw;
        if (decoded is List) {
          return decoded.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
        }
      } catch (_) {}
      return const [];
    }

    List<EventProofMediaRef> parseMedia(Object? raw) {
      try {
        final decoded = raw is String ? jsonDecode(raw) : raw;
        if (decoded is List) {
          return decoded
              .whereType<Map>()
              .map((m) => EventProofMediaRef.fromMap(Map<String, dynamic>.from(m)))
              .toList();
        }
      } catch (_) {}
      return const [];
    }

    return EventInstance(
      id: map['id']?.toString() ?? '',
      dexId: map['dex_id']?.toString() ?? map['dexId']?.toString() ?? '',
      eventId: map['event_id']?.toString() ?? map['eventId']?.toString() ?? '',
      language: map['language']?.toString() ?? '',
      redeemDate:
          map['redeem_date']?.toString() ?? map['redeemDate']?.toString() ?? '',
      nature: map['nature']?.toString() ?? '',
      ivs: parseIvs(map['ivs_json'] ?? map['ivs']),
      proofTypes: parseStrings(map['proof_types'] ?? map['proofTypes']),
      notes: map['notes']?.toString() ?? '',
      mediaRefs: parseMedia(map['media_refs_json'] ?? map['mediaRefs']),
      createdAt: (map['created_at'] as num?)?.toInt() ??
          (map['createdAt'] as num?)?.toInt() ??
          0,
      updatedAt: (map['updated_at'] as num?)?.toInt() ??
          (map['updatedAt'] as num?)?.toInt() ??
          0,
      deletedAt: (map['deleted_at'] as num?)?.toInt() ??
          (map['deletedAt'] as num?)?.toInt() ??
          0,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'dex_id': dexId,
    'event_id': eventId,
    'language': language,
    'redeem_date': redeemDate,
    'nature': nature,
    'ivs_json': jsonEncode(ivs),
    'proof_types': jsonEncode(proofTypes),
    'notes': notes,
    'media_refs_json': jsonEncode(mediaRefs.map((m) => m.toMap()).toList()),
    'created_at': createdAt,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
  };

  factory EventInstance.fromJson(Map<String, dynamic> json) =>
      EventInstance.fromMap(json);

  Map<String, dynamic> toJson() => {
    'id': id,
    'dexId': dexId,
    'eventId': eventId,
    'language': language,
    'redeemDate': redeemDate,
    'nature': nature,
    'ivs': ivs,
    'proofTypes': proofTypes,
    'notes': notes,
    'mediaRefs': mediaRefs.map((m) => m.toJson()).toList(),
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'deletedAt': deletedAt,
  };
}
