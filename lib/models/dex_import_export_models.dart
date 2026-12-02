import 'user_dex.dart';

/// Represents a self-contained subset of user Dexes and their folders for selective export.
class DexBundleExportData {
  final List<UserDex> dexes;
  final List<DexFolder> folders;
  final Map<String, List<String>> structure;

  const DexBundleExportData({
    required this.dexes,
    required this.folders,
    required this.structure,
  });

  bool get isEmpty => dexes.isEmpty && folders.isEmpty;
}

/// Normalized import payload parsed from a Dex bundle, full backup, single Dex JSON, or Cloud Sync v2 JSON.
class ParsedDexImportBundle {
  final List<UserDex> dexes;
  final List<DexFolder> folders;
  final Map<String, List<String>> structure;
  final String exportType;
  final bool hasShinyHunts;
  final String? sourceFileName;

  const ParsedDexImportBundle({
    required this.dexes,
    required this.folders,
    required this.structure,
    required this.exportType,
    required this.hasShinyHunts,
    this.sourceFileName,
  });

  /// Returns the direct parent folder title for [dexId], or `null` if it resides at root.
  String? folderTitleForDex(String dexId) {
    final folderMap = {for (final f in folders) f.id: f.title};
    for (final entry in structure.entries) {
      if (entry.key == 'root') continue;
      if (entry.value.contains(dexId)) {
        return folderMap[entry.key];
      }
    }
    return null;
  }
}

/// Summary returned after committing a non-destructive selective Dex import.
class DexImportResult {
  final int importedDexCount;
  final int importedFolderCount;
  final List<String> importedDexIds;
  final String? bundleFolderId;

  const DexImportResult({
    required this.importedDexCount,
    required this.importedFolderCount,
    required this.importedDexIds,
    this.bundleFolderId,
  });
}
