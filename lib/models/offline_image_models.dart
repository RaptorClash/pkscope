/// Category of locally cached offline Pokémon images.
enum OfflineImageCategory {
  /// Standard official artwork & Home form/gender renders.
  normalArtwork,

  /// Shiny official artwork & Home form/gender renders.
  shinyArtwork,

  /// Pixel sprites (normal & shiny) and item/ball sprites.
  pixelSpritesAndItems,
}

/// Lifecycle state of the global offline image downloader.
enum OfflineDownloadStatus {
  idle,
  downloading,
  pausedByUser,
  pausedNoWifi,
  pausedDiskFull,
  completed,
  cancelled,
  error,
}

/// Single deduplicated image asset belonging to a downloadable set.
class OfflineImageEntry {
  final String url;
  final String? fallbackUrl;
  final String relativePath;
  final OfflineImageCategory category;

  const OfflineImageEntry({
    required this.url,
    this.fallbackUrl,
    required this.relativePath,
    required this.category,
  });
}

/// Exact disk usage statistics across all offline image categories.
class OfflineStorageStats {
  final int normalArtworkFiles;
  final int normalArtworkBytes;
  final int shinyArtworkFiles;
  final int shinyArtworkBytes;
  final int pixelSpritesAndItemsFiles;
  final int pixelSpritesAndItemsBytes;
  final int unavailableCount;

  const OfflineStorageStats({
    this.normalArtworkFiles = 0,
    this.normalArtworkBytes = 0,
    this.shinyArtworkFiles = 0,
    this.shinyArtworkBytes = 0,
    this.pixelSpritesAndItemsFiles = 0,
    this.pixelSpritesAndItemsBytes = 0,
    this.unavailableCount = 0,
  });

  static const OfflineStorageStats empty = OfflineStorageStats();

  int get totalFiles =>
      normalArtworkFiles + shinyArtworkFiles + pixelSpritesAndItemsFiles;

  int get totalBytes =>
      normalArtworkBytes + shinyArtworkBytes + pixelSpritesAndItemsBytes;

  int filesFor(OfflineImageCategory category) {
    switch (category) {
      case OfflineImageCategory.normalArtwork:
        return normalArtworkFiles;
      case OfflineImageCategory.shinyArtwork:
        return shinyArtworkFiles;
      case OfflineImageCategory.pixelSpritesAndItems:
        return pixelSpritesAndItemsFiles;
    }
  }

  int bytesFor(OfflineImageCategory category) {
    switch (category) {
      case OfflineImageCategory.normalArtwork:
        return normalArtworkBytes;
      case OfflineImageCategory.shinyArtwork:
        return shinyArtworkBytes;
      case OfflineImageCategory.pixelSpritesAndItems:
        return pixelSpritesAndItemsBytes;
    }
  }

  /// Average bytes per local file in [category], or `null` if none exist yet.
  double? averageBytesFor(OfflineImageCategory category) {
    final files = filesFor(category);
    if (files <= 0) return null;
    return bytesFor(category) / files;
  }
}

/// Pre-download size and count estimate after deduplication.
class OfflineDownloadEstimate {
  final int totalCount;
  final int alreadyLocalCount;
  final int unavailableCount;
  final int missingCount;
  final int estimatedMissingBytes;

  const OfflineDownloadEstimate({
    required this.totalCount,
    required this.alreadyLocalCount,
    required this.unavailableCount,
    required this.missingCount,
    required this.estimatedMissingBytes,
  });

  static const OfflineDownloadEstimate empty = OfflineDownloadEstimate(
    totalCount: 0,
    alreadyLocalCount: 0,
    unavailableCount: 0,
    missingCount: 0,
    estimatedMissingBytes: 0,
  );

  bool get isComplete => totalCount > 0 && missingCount == 0;

  double get localCoverageFraction {
    final effectiveTotal = totalCount - unavailableCount;
    if (effectiveTotal <= 0) return 1.0;
    return (alreadyLocalCount / effectiveTotal).clamp(0.0, 1.0);
  }
}

/// Live progress snapshot exposed by `OfflineImageProvider`.
class OfflineDownloadProgress {
  final String label;
  final int completedCount;
  final int totalCount;
  final int downloadedBytes;
  final int failedCount;
  final int skippedCount;
  final int fallbackCount;
  final OfflineDownloadStatus status;
  final String? errorMessage;

  const OfflineDownloadProgress({
    this.label = '',
    this.completedCount = 0,
    this.totalCount = 0,
    this.downloadedBytes = 0,
    this.failedCount = 0,
    this.skippedCount = 0,
    this.fallbackCount = 0,
    this.status = OfflineDownloadStatus.idle,
    this.errorMessage,
  });

  static const OfflineDownloadProgress idle = OfflineDownloadProgress();

  bool get isActive =>
      status == OfflineDownloadStatus.downloading ||
      status == OfflineDownloadStatus.pausedByUser ||
      status == OfflineDownloadStatus.pausedNoWifi ||
      status == OfflineDownloadStatus.pausedDiskFull;

  double get fraction {
    if (totalCount <= 0) return 0.0;
    return ((completedCount + failedCount) / totalCount).clamp(0.0, 1.0);
  }

  OfflineDownloadProgress copyWith({
    String? label,
    int? completedCount,
    int? totalCount,
    int? downloadedBytes,
    int? failedCount,
    int? skippedCount,
    int? fallbackCount,
    OfflineDownloadStatus? status,
    String? errorMessage,
    bool clearError = false,
  }) {
    return OfflineDownloadProgress(
      label: label ?? this.label,
      completedCount: completedCount ?? this.completedCount,
      totalCount: totalCount ?? this.totalCount,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      failedCount: failedCount ?? this.failedCount,
      skippedCount: skippedCount ?? this.skippedCount,
      fallbackCount: fallbackCount ?? this.fallbackCount,
      status: status ?? this.status,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
