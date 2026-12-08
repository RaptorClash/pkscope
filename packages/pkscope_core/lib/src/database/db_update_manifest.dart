/// Data models for PokéVault's Over-the-Air (OTA) Pokédex database updates.
library;

/// A single versioned Pokédex database snapshot in `manifest.json`.
class DbVersionEntry {
  final String version;
  final String publishedAt;
  final int schemaVersion;
  final String assetName;
  final String downloadUrl;
  final String sha256Gzip;
  final String sha256Sqlite;
  final String contentHash;
  final int sizeBytesGzip;
  final int sizeBytesSqlite;
  final String diffSummary;
  final String diffKind;
  final Map<String, int> diffCounts;
  final Map<String, int> rowCounts;

  const DbVersionEntry({
    required this.version,
    required this.publishedAt,
    required this.schemaVersion,
    required this.assetName,
    required this.downloadUrl,
    required this.sha256Gzip,
    required this.sha256Sqlite,
    required this.contentHash,
    required this.sizeBytesGzip,
    required this.sizeBytesSqlite,
    this.diffSummary = '',
    this.diffKind = '',
    this.diffCounts = const {},
    this.rowCounts = const {},
  });

  static Map<String, int> _parseIntMap(Object? raw) {
    final parsed = <String, int>{};
    if (raw is Map) {
      for (final entry in raw.entries) {
        final v = entry.value;
        if (v is num) {
          parsed[entry.key.toString()] = v.toInt();
        }
      }
    }
    return parsed;
  }

  factory DbVersionEntry.fromJson(Map<String, dynamic> json) {
    return DbVersionEntry(
      version: json['version']?.toString() ?? '',
      publishedAt: json['published_at']?.toString() ?? '',
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 1,
      assetName: json['asset_name']?.toString() ?? '',
      downloadUrl: json['download_url']?.toString() ?? '',
      sha256Gzip: json['sha256_gzip']?.toString() ?? '',
      sha256Sqlite: json['sha256_sqlite']?.toString() ?? '',
      contentHash: json['content_hash']?.toString() ?? '',
      sizeBytesGzip: (json['size_bytes_gzip'] as num?)?.toInt() ?? 0,
      sizeBytesSqlite: (json['size_bytes_sqlite'] as num?)?.toInt() ?? 0,
      diffSummary: json['diff_summary']?.toString() ?? '',
      diffKind: json['diff_kind']?.toString() ?? '',
      diffCounts: _parseIntMap(json['diff_counts']),
      rowCounts: _parseIntMap(json['row_counts']),
    );
  }

  Map<String, dynamic> toJson() => {
    'version': version,
    'published_at': publishedAt,
    'schema_version': schemaVersion,
    'asset_name': assetName,
    'download_url': downloadUrl,
    'sha256_gzip': sha256Gzip,
    'sha256_sqlite': sha256Sqlite,
    'content_hash': contentHash,
    'size_bytes_gzip': sizeBytesGzip,
    'size_bytes_sqlite': sizeBytesSqlite,
    'diff_summary': diffSummary,
    if (diffKind.isNotEmpty) 'diff_kind': diffKind,
    if (diffCounts.isNotEmpty) 'diff_counts': diffCounts,
    'row_counts': rowCounts,
  };

  bool isCompatibleWith(
    int maxSupportedSchemaVersion, {
    int minSupportedSchemaVersion = 1,
  }) =>
      schemaVersion >= minSupportedSchemaVersion &&
      schemaVersion <= maxSupportedSchemaVersion;

  double get sizeMb => sizeBytesGzip / (1024 * 1024);
}

/// Remote OTA manifest published to GitHub Release `data-latest`.
class DbUpdateManifest {
  final int manifestVersion;
  final int schemaVersion;
  final String latestVersion;
  final String checkedAt;
  final List<DbVersionEntry> versions;

  const DbUpdateManifest({
    required this.manifestVersion,
    required this.schemaVersion,
    required this.latestVersion,
    required this.checkedAt,
    required this.versions,
  });

  factory DbUpdateManifest.fromJson(Map<String, dynamic> json) {
    final rawVersions = json['versions'] as List<dynamic>? ?? const [];
    return DbUpdateManifest(
      manifestVersion: (json['manifest_version'] as num?)?.toInt() ?? 1,
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 1,
      latestVersion: json['latest_version']?.toString() ?? '',
      checkedAt: json['checked_at']?.toString() ?? '',
      versions: rawVersions
          .whereType<Map<String, dynamic>>()
          .map(DbVersionEntry.fromJson)
          .toList(),
    );
  }

  List<DbVersionEntry> compatibleVersions(
    int maxSupportedSchemaVersion, {
    int minSupportedSchemaVersion = 1,
  }) =>
      versions
          .where(
            (v) => v.isCompatibleWith(
              maxSupportedSchemaVersion,
              minSupportedSchemaVersion: minSupportedSchemaVersion,
            ),
          )
          .toList();

  DbVersionEntry? latestCompatible(
    int maxSupportedSchemaVersion, {
    int minSupportedSchemaVersion = 1,
  }) {
    final compat = compatibleVersions(
      maxSupportedSchemaVersion,
      minSupportedSchemaVersion: minSupportedSchemaVersion,
    );
    return compat.isEmpty ? null : compat.first;
  }

  DbVersionEntry? findVersion(String version) {
    for (final v in versions) {
      if (v.version == version) return v;
    }
    return null;
  }
}

/// Sync-safe subset of database update preferences stored in Cloud Sync JSON.
class DbUpdatePrefs {
  final bool autoUpdateEnabled;
  final String? pinnedVersion;
  final int updatedAtMs;

  const DbUpdatePrefs({
    required this.autoUpdateEnabled,
    required this.pinnedVersion,
    required this.updatedAtMs,
  });

  factory DbUpdatePrefs.fromJson(Map<String, dynamic> json) {
    final rawPin = json['pinned_version']?.toString();
    return DbUpdatePrefs(
      autoUpdateEnabled: json['auto_update_enabled'] as bool? ?? true,
      pinnedVersion: (rawPin == null || rawPin.isEmpty) ? null : rawPin,
      updatedAtMs: (json['updated_at'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'auto_update_enabled': autoUpdateEnabled,
    'pinned_version': pinnedVersion,
    'updated_at': updatedAtMs,
  };
}

/// Local persistent OTA state saved alongside `pokedex.sqlite` as `db_update_state.json`.
class DbUpdateLocalState {
  static const String bundledVersionId = 'bundled';

  final String activeVersion;
  final String? activeSha256;
  final int activeSchemaVersion;
  final String? previousVersion;
  final String? previousSha256;
  final int? previousSchemaVersion;
  final String? pendingVersion;
  final String? pendingSha256;
  final int? pendingSchemaVersion;
  final bool pendingResetToBundled;
  final String? failedVersion;
  final bool autoUpdateEnabled;
  final String? pinnedVersion;
  final String? lastCheckedAt;
  final int prefsUpdatedAtMs;

  const DbUpdateLocalState({
    this.activeVersion = bundledVersionId,
    this.activeSha256,
    this.activeSchemaVersion = 1,
    this.previousVersion,
    this.previousSha256,
    this.previousSchemaVersion,
    this.pendingVersion,
    this.pendingSha256,
    this.pendingSchemaVersion,
    this.pendingResetToBundled = false,
    this.failedVersion,
    this.autoUpdateEnabled = true,
    this.pinnedVersion,
    this.lastCheckedAt,
    this.prefsUpdatedAtMs = 0,
  });

  bool get isBundled => activeVersion == bundledVersionId;
  bool get isPinned => pinnedVersion != null && pinnedVersion!.isNotEmpty;
  bool get hasPendingAction =>
      pendingResetToBundled ||
      (pendingVersion != null && pendingVersion!.isNotEmpty);

  DbUpdatePrefs toPrefs() => DbUpdatePrefs(
    autoUpdateEnabled: autoUpdateEnabled,
    pinnedVersion: pinnedVersion,
    updatedAtMs: prefsUpdatedAtMs,
  );

  DbUpdateLocalState copyWith({
    String? activeVersion,
    String? activeSha256,
    bool clearActiveSha256 = false,
    int? activeSchemaVersion,
    String? previousVersion,
    bool clearPreviousVersion = false,
    String? previousSha256,
    bool clearPreviousSha256 = false,
    int? previousSchemaVersion,
    bool clearPreviousSchemaVersion = false,
    String? pendingVersion,
    bool clearPendingVersion = false,
    String? pendingSha256,
    bool clearPendingSha256 = false,
    int? pendingSchemaVersion,
    bool clearPendingSchemaVersion = false,
    bool? pendingResetToBundled,
    String? failedVersion,
    bool clearFailedVersion = false,
    bool? autoUpdateEnabled,
    String? pinnedVersion,
    bool clearPinnedVersion = false,
    String? lastCheckedAt,
    int? prefsUpdatedAtMs,
  }) {
    return DbUpdateLocalState(
      activeVersion: activeVersion ?? this.activeVersion,
      activeSha256: clearActiveSha256
          ? null
          : (activeSha256 ?? this.activeSha256),
      activeSchemaVersion: activeSchemaVersion ?? this.activeSchemaVersion,
      previousVersion: clearPreviousVersion
          ? null
          : (previousVersion ?? this.previousVersion),
      previousSha256: clearPreviousSha256
          ? null
          : (previousSha256 ?? this.previousSha256),
      previousSchemaVersion: clearPreviousSchemaVersion
          ? null
          : (previousSchemaVersion ?? this.previousSchemaVersion),
      pendingVersion: clearPendingVersion
          ? null
          : (pendingVersion ?? this.pendingVersion),
      pendingSha256: clearPendingSha256
          ? null
          : (pendingSha256 ?? this.pendingSha256),
      pendingSchemaVersion: clearPendingSchemaVersion
          ? null
          : (pendingSchemaVersion ?? this.pendingSchemaVersion),
      pendingResetToBundled:
          pendingResetToBundled ?? this.pendingResetToBundled,
      failedVersion: clearFailedVersion
          ? null
          : (failedVersion ?? this.failedVersion),
      autoUpdateEnabled: autoUpdateEnabled ?? this.autoUpdateEnabled,
      pinnedVersion: clearPinnedVersion
          ? null
          : (pinnedVersion ?? this.pinnedVersion),
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      prefsUpdatedAtMs: prefsUpdatedAtMs ?? this.prefsUpdatedAtMs,
    );
  }

  /// Merges remote Cloud-Sync [remotePrefs] using Last-Write-Wins on [updatedAtMs].
  ({DbUpdateLocalState state, bool changed}) mergeRemotePrefs(
    DbUpdatePrefs remotePrefs,
  ) {
    if (remotePrefs.updatedAtMs <= prefsUpdatedAtMs) {
      return (state: this, changed: false);
    }
    final changed =
        autoUpdateEnabled != remotePrefs.autoUpdateEnabled ||
        pinnedVersion != remotePrefs.pinnedVersion;
    final next = copyWith(
      autoUpdateEnabled: remotePrefs.autoUpdateEnabled,
      pinnedVersion: remotePrefs.pinnedVersion,
      clearPinnedVersion: remotePrefs.pinnedVersion == null,
      prefsUpdatedAtMs: remotePrefs.updatedAtMs,
    );
    return (state: next, changed: changed);
  }

  static String? _nullableStr(Object? value) {
    final s = value?.toString();
    return (s == null || s.isEmpty) ? null : s;
  }

  factory DbUpdateLocalState.fromJson(Map<String, dynamic> json) {
    return DbUpdateLocalState(
      activeVersion: json['active_version']?.toString() ?? bundledVersionId,
      activeSha256: _nullableStr(json['active_sha256']),
      activeSchemaVersion:
          (json['active_schema_version'] as num?)?.toInt() ?? 1,
      previousVersion: _nullableStr(json['previous_version']),
      previousSha256: _nullableStr(json['previous_sha256']),
      previousSchemaVersion:
          (json['previous_schema_version'] as num?)?.toInt(),
      pendingVersion: _nullableStr(json['pending_version']),
      pendingSha256: _nullableStr(json['pending_sha256']),
      pendingSchemaVersion:
          (json['pending_schema_version'] as num?)?.toInt(),
      pendingResetToBundled: json['pending_reset_to_bundled'] as bool? ?? false,
      failedVersion: _nullableStr(json['failed_version']),
      autoUpdateEnabled: json['auto_update_enabled'] as bool? ?? true,
      pinnedVersion: _nullableStr(json['pinned_version']),
      lastCheckedAt: _nullableStr(json['last_checked_at']),
      prefsUpdatedAtMs: (json['prefs_updated_at'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'active_version': activeVersion,
    'active_sha256': activeSha256,
    'active_schema_version': activeSchemaVersion,
    'previous_version': previousVersion,
    'previous_sha256': previousSha256,
    'previous_schema_version': previousSchemaVersion,
    'pending_version': pendingVersion,
    'pending_sha256': pendingSha256,
    'pending_schema_version': pendingSchemaVersion,
    'pending_reset_to_bundled': pendingResetToBundled,
    'failed_version': failedVersion,
    'auto_update_enabled': autoUpdateEnabled,
    'pinned_version': pinnedVersion,
    'last_checked_at': lastCheckedAt,
    'prefs_updated_at': prefsUpdatedAtMs,
  };
}
