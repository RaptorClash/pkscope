import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:pkscope_core/models.dart' show EventInstance;
import 'package:universal_io/io.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_selector/file_selector.dart';

import '../models/dex_import_export_models.dart';
import '../models/user_dex.dart';
import '../models/shiny_hunt.dart';
import '../utils/notification_helper.dart';
import '../providers/dex_provider.dart';
import '../i18n/strings.g.dart';
import 'database_path_helper.dart';
import 'database_service.dart';

export 'database_service.dart' show InvalidSqliteBackupException;

/// Thrown when the local `user_data.sqlite` file does not exist during export.
class UserDatabaseNotFoundException extends FileSystemException {
  const UserDatabaseNotFoundException(String path)
    : super('Local user database not found', path);
}

// Top-Level-Funktion für Isolate-Ausführung
String _encodeJsonTask(Map<String, dynamic> data) {
  return jsonEncode(data);
}

/// Service providing file export and import functionality for local JSON backups
/// and selective Dex/folder bundles.
///
/// Offloads JSON encoding to a background isolate via [compute] to prevent UI jank.
/// Adapts file storage strategy to the target platform (Direct file writing on Desktop,
/// native Android public download storage with fallback sharing, and SharePlus on iOS/Web).
class DexStorageService {
  /// Exports all Dexes, folders, structure, and shiny hunts to a JSON backup file.
  ///
  /// Serializes the [dexes] list and additional data retrieved from [provider] in a
  /// background isolate, then delivers or shares the resulting file based on platform.
  static Future<void> exportDexes(
    List<UserDex> dexes,
    DexProvider provider,
  ) async {
    try {
      List<ShinyHunt> shinyHunts = [];
      try {
        shinyHunts = await provider.db.getAllShinyHunts();
      } catch (_) {
        shinyHunts = [];
      }
      List<Map<String, dynamic>> scannerTemplates = [];
      try {
        scannerTemplates = await provider.db.getScannerTemplates();
      } catch (_) {
        scannerTemplates = [];
      }
      List<Map<String, dynamic>> eventInstancesData = [];
      try {
        eventInstancesData =
            provider.eventInstances.map((i) => i.toMap()).toList();
      } catch (_) {
        eventInstancesData = [];
      }
      final Map<String, dynamic> exportData = {
        'dexes': dexes.map((d) => d.toJson()).toList(),
        'folders': provider.folders.map((f) => f.toJson()).toList(),
        'structure': provider.structure,
        'shiny_hunts': shinyHunts.map((h) => h.toMap()).toList(),
        if (scannerTemplates.isNotEmpty) 'scanner_templates': scannerTemplates,
        if (eventInstancesData.isNotEmpty) 'event_instances': eventInstancesData,
      };

      final String jsonString = await compute(_encodeJsonTask, exportData);

      final String dateString = DateTime.now().toIso8601String().split('T')[0];
      final String timestamp = DateTime.now().millisecondsSinceEpoch.toString();
      final String fileName = 'pkscope_backup_${dateString}_$timestamp.json';

      await _writeOrShareJson(
        jsonString,
        fileName,
        successMessage: t.backup_success,
        androidSuccessMessage: t.backup_success_android,
      );
    } catch (e) {
      NotificationHelper.showError("${t.error_export} $e");
    }
  }

  /// Exports all Dexes, folders, structure, and shiny hunts directly from
  /// [DatabaseService] without requiring [DexProvider] (e.g. in recovery mode).
  static Future<String?> exportJsonFromDatabaseService({
    DatabaseService? dbService,
    Future<String?> Function(String fileName, String jsonString)? saveOverride,
    bool showNotifications = false,
  }) async {
    final db = dbService ?? DatabaseService.instance;
    final dexes = await db.getAllUserDexes();
    final folders = await db.getAllFolders();
    final structure = await db.getStructure();
    List<ShinyHunt> shinyHunts = [];
    try {
      shinyHunts = await db.getAllShinyHunts();
    } catch (_) {
      shinyHunts = [];
    }
    List<Map<String, dynamic>> scannerTemplates = [];
    try {
      scannerTemplates = await db.getScannerTemplates();
    } catch (_) {
      scannerTemplates = [];
    }
    List<Map<String, dynamic>> eventInstances = [];
    try {
      final rows = await db.getAllEventInstances();
      eventInstances = rows.map((i) => i.toMap()).toList();
    } catch (_) {
      eventInstances = [];
    }

    final Map<String, dynamic> exportData = {
      'dexes': dexes.map((d) => d.toJson()).toList(),
      'folders': folders.map((f) => f.toJson()).toList(),
      'structure': structure,
      'shiny_hunts': shinyHunts.map((h) => h.toMap()).toList(),
      if (scannerTemplates.isNotEmpty) 'scanner_templates': scannerTemplates,
      if (eventInstances.isNotEmpty) 'event_instances': eventInstances,
    };

    final String jsonString = await compute(_encodeJsonTask, exportData);
    final String dateString = DateTime.now().toIso8601String().split('T')[0];
    final String timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final String fileName = 'pkscope_backup_${dateString}_$timestamp.json';

    if (saveOverride != null) {
      return saveOverride(fileName, jsonString);
    }

    final savedPath = await _writeOrShareJson(
      jsonString,
      fileName,
      successMessage: t.backup_success,
      androidSuccessMessage: t.backup_success_android,
      showNotifications: showNotifications,
      useDesktopSaveDialog: true,
    );
    return savedPath;
  }

  /// Exports a consistent copy of the local `user_data.sqlite` file.
  ///
  /// Uses a transactional `VACUUM INTO` snapshot when possible (capturing
  /// uncommitted WAL pages without running migrations) and falls back to a raw
  /// 1:1 file copy if the database is corrupted. Returns the written file path
  /// (or share identifier), or `null` if cancelled by user.
  static Future<String?> exportRawSqliteDatabase({
    String? sourceDbPathOverride,
    Future<void> Function()? checkpointOverride,
    Future<String?> Function(String suggestedName, Uint8List bytes)? saveOverride,
    bool showNotifications = true,
  }) async {
    if (kIsWeb && sourceDbPathOverride == null) {
      throw UnsupportedError('Raw SQLite export is not supported on Web.');
    }

    final String dbPath =
        sourceDbPathOverride ??
        p.join(
          await DatabasePathHelper.resolveDatabaseDirectory(),
          'user_data.sqlite',
        );
    final sourceFile = File(dbPath);
    if (!await sourceFile.exists()) {
      throw UserDatabaseNotFoundException(dbPath);
    }

    final String dateString = DateTime.now().toIso8601String().split('T')[0];
    final String timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final String fileName = 'pkscope_user_data_${dateString}_$timestamp.sqlite';

    if (checkpointOverride != null) {
      await checkpointOverride();
      if (saveOverride != null) {
        final bytes = await sourceFile.readAsBytes();
        return saveOverride(fileName, bytes);
      }
      return _copyOrShareFile(
        dbPath,
        fileName,
        typeGroupLabel: 'SQLite Database',
        extensions: const ['sqlite', 'db'],
        successMessage: t.backup_success,
        androidSuccessMessage: t.backup_success_android,
        showNotifications: showNotifications,
      );
    }

    final tempSnapshotPath = p.join(
      Directory.systemTemp.path,
      'pkscope_snapshot_${DateTime.now().microsecondsSinceEpoch}.sqlite',
    );
    try {
      final snapshotOk = await DatabaseService.instance
          .exportUserDatabaseSnapshot(dbPath, tempSnapshotPath);
      final String sourceToExportPath;
      if (snapshotOk) {
        sourceToExportPath = tempSnapshotPath;
      } else {
        await DatabaseService.instance.checkpointUserDatabaseForExport();
        sourceToExportPath = dbPath;
      }

      if (saveOverride != null) {
        final bytes = await File(sourceToExportPath).readAsBytes();
        return await saveOverride(fileName, bytes);
      }

      return await _copyOrShareFile(
        sourceToExportPath,
        fileName,
        typeGroupLabel: 'SQLite Database',
        extensions: const ['sqlite', 'db'],
        successMessage: t.backup_success,
        androidSuccessMessage: t.backup_success_android,
        showNotifications: showNotifications,
      );
    } finally {
      try {
        final tempFile = File(tempSnapshotPath);
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      } catch (_) {}
    }
  }

  /// Returns the [XTypeGroup] filter list for picking a `.sqlite` / `.db` backup.
  ///
  /// Uses a wildcard MIME type on Android so Storage Access Framework providers
  /// never grey out `.sqlite` files lacking a `MimeTypeMap` entry; schema and
  /// header checks are enforced strictly by [DatabaseService.validateUserDatabaseFile].
  static List<XTypeGroup> buildSqliteImportTypeGroups({bool? isAndroidOverride}) {
    final bool useAndroidWildcard =
        !kIsWeb && (isAndroidOverride ?? Platform.isAndroid);
    if (useAndroidWildcard) {
      return const [
        XTypeGroup(label: 'SQLite Database', mimeTypes: ['*/*']),
      ];
    }
    return const [
      XTypeGroup(label: 'SQLite Database', extensions: ['sqlite', 'db', 'bak']),
    ];
  }

  /// Opens a file picker for a `.sqlite` / `.db` backup, validates its format
  /// and PKScope schema, and replaces the local `user_data.sqlite` safely.
  ///
  /// Returns the selected file name/path, or `null` if cancelled.
  static Future<String?> importRawSqliteDatabase({
    String? sourceFilePathOverride,
    String? targetDbPathOverride,
    Future<void> Function()? reopenOverride,
    bool showNotifications = true,
  }) async {
    if (kIsWeb && sourceFilePathOverride == null) {
      throw UnsupportedError('Raw SQLite import is not supported on Web.');
    }

    String? tempPickedCopyPath;
    final String sourcePath;
    final String displayName;

    if (sourceFilePathOverride != null) {
      sourcePath = sourceFilePathOverride;
      displayName = p.basename(sourceFilePathOverride);
    } else {
      final XFile? picked = await openFile(
        acceptedTypeGroups: buildSqliteImportTypeGroups(),
      );
      if (picked == null) return null;

      displayName = picked.name.isNotEmpty
          ? picked.name
          : picked.path.split(RegExp(r'[/\\]')).last;

      if (picked.path.isNotEmpty && await File(picked.path).exists()) {
        sourcePath = picked.path;
      } else {
        final bytes = await picked.readAsBytes();
        tempPickedCopyPath = p.join(
          Directory.systemTemp.path,
          'pkscope_import_${DateTime.now().microsecondsSinceEpoch}.sqlite',
        );
        await File(tempPickedCopyPath).writeAsBytes(bytes, flush: true);
        sourcePath = tempPickedCopyPath;
      }
    }

    try {
      await DatabaseService.instance.replaceUserDatabaseFromFile(
        sourcePath,
        targetDbPathOverride: targetDbPathOverride,
        reopenOverride: reopenOverride,
      );
      if (showNotifications) {
        NotificationHelper.showSuccess(t.recovery_import_sqlite_success);
      }
      return displayName;
    } finally {
      if (tempPickedCopyPath != null) {
        try {
          final tempFile = File(tempPickedCopyPath);
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        } catch (_) {}
      }
    }
  }

  /// Builds a clean, self-contained [DexBundleExportData] containing only the items
  /// in [selectedItemIds] and their descendants — excluding unrelated folders and Shiny Hunts.
  static DexBundleExportData buildDexBundleFromSelection(
    DexProvider provider,
    Set<String> selectedItemIds,
  ) {
    if (selectedItemIds.isEmpty) {
      return const DexBundleExportData(
        dexes: [],
        folders: [],
        structure: {'root': []},
      );
    }

    final dexById = {for (final d in provider.userDexes) d.id: d};
    final folderById = {for (final f in provider.folders) f.id: f};

    // Build child -> parent lookup to detect whether an item's ancestor is already selected.
    final Map<String, String> parentOf = {};
    provider.structure.forEach((parentId, children) {
      for (final childId in children) {
        parentOf[childId] = parentId;
      }
    });

    bool hasSelectedAncestor(String itemId) {
      final Set<String> seen = {itemId};
      String? current = parentOf[itemId];
      while (current != null && current != 'root' && seen.add(current)) {
        if (selectedItemIds.contains(current)) return true;
        current = parentOf[current];
      }
      return false;
    }

    final List<String> topLevelIds = [];
    for (final id in selectedItemIds) {
      if (!hasSelectedAncestor(id)) {
        topLevelIds.add(id);
      }
    }

    final List<UserDex> exportedDexes = [];
    final List<DexFolder> exportedFolders = [];
    final Set<String> addedDexIds = {};
    final Set<String> addedFolderIds = {};
    final Map<String, List<String>> exportedStructure = {'root': []};
    final Set<String> visitedNodes = {};

    void collectSubtree(String id, List<String> parentChildrenList) {
      if (!visitedNodes.add(id)) return;

      if (id.startsWith('folder_')) {
        final folder = folderById[id];
        if (folder == null) return;
        parentChildrenList.add(id);
        if (addedFolderIds.add(id)) {
          exportedFolders.add(folder);
        }
        final childList = <String>[];
        exportedStructure[id] = childList;
        for (final childId in (provider.structure[id] ?? const <String>[])) {
          collectSubtree(childId, childList);
        }
      } else {
        final dex = dexById[id];
        if (dex == null) return;
        parentChildrenList.add(id);
        if (addedDexIds.add(id)) {
          exportedDexes.add(dex);
        }
      }
    }

    for (final id in topLevelIds) {
      collectSubtree(id, exportedStructure['root']!);
    }

    return DexBundleExportData(
      dexes: exportedDexes,
      folders: exportedFolders,
      structure: exportedStructure,
    );
  }

  /// Serializes [bundle] into the portable `dex_bundle` JSON payload (without `shiny_hunts`).
  static Map<String, dynamic> buildDexBundlePayload(DexBundleExportData bundle) {
    return {
      'export_type': 'dex_bundle',
      'format_version': 2,
      'dexes': bundle.dexes.map((d) => d.toJson()).toList(),
      'folders': bundle.folders.map((f) => f.toJson()).toList(),
      'structure': bundle.structure,
    };
  }

  /// Exports a selective [bundle] of Dexes/folders to a JSON file.
  ///
  /// Returns `true` when the file was written or shared successfully.
  static Future<bool> exportDexBundle(
    DexBundleExportData bundle, {
    String? fileNamePrefix,
  }) async {
    try {
      final Map<String, dynamic> payload = buildDexBundlePayload(bundle);
      final String jsonString = await compute(_encodeJsonTask, payload);

      final String prefix = fileNamePrefix ?? _resolveBundlePrefix(bundle);
      final String dateString = DateTime.now().toIso8601String().split('T')[0];
      final String timestamp = DateTime.now().millisecondsSinceEpoch.toString();
      final String fileName = '${prefix}_${dateString}_$timestamp.json';

      await _writeOrShareJson(
        jsonString,
        fileName,
        successMessage: t.dex_export_success,
        androidSuccessMessage: t.dex_export_success,
      );
      return true;
    } catch (e) {
      NotificationHelper.showError("${t.error_export} $e");
      return false;
    }
  }

  static String _resolveBundlePrefix(DexBundleExportData bundle) {
    final rootItems = bundle.structure['root'] ?? const <String>[];
    if (bundle.folders.isEmpty && bundle.dexes.length == 1) {
      return 'pkscope_dex_${_sanitizeFilenamePart(bundle.dexes.first.title)}';
    }
    if (rootItems.length == 1 && rootItems.first.startsWith('folder_')) {
      final rootFolder = bundle.folders
          .where((f) => f.id == rootItems.first)
          .firstOrNull;
      if (rootFolder != null) {
        return 'pkscope_folder_${_sanitizeFilenamePart(rootFolder.title)}';
      }
    }
    return 'pkscope_dexes_${bundle.dexes.length}';
  }

  static String _sanitizeFilenamePart(String input) {
    final normalized = input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (normalized.isEmpty) return 'export';
    return normalized.length > 40 ? normalized.substring(0, 40) : normalized;
  }

  static Future<String?> _writeOrShareJson(
    String jsonString,
    String fileName, {
    required String successMessage,
    required String androidSuccessMessage,
    bool showNotifications = true,
    bool useDesktopSaveDialog = false,
  }) async {
    if (kIsWeb) {
      final bytes = utf8.encode(jsonString);
      final xFile = XFile.fromData(
        Uint8List.fromList(bytes),
        name: fileName,
        mimeType: 'application/json',
      );

      await SharePlus.instance.share(
        ShareParams(files: [xFile], text: t.share_text),
      );
      if (showNotifications) {
        NotificationHelper.showSuccess(successMessage);
      }
      return fileName;
    }

    final bool isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;

    if (isDesktop) {
      if (useDesktopSaveDialog) {
        final saveLocation = await getSaveLocation(
          suggestedName: fileName,
          acceptedTypeGroups: const [
            XTypeGroup(label: 'JSON Backup', extensions: ['json']),
          ],
        );
        if (saveLocation == null) {
          return null;
        }
        final file = File(saveLocation.path);
        await file.writeAsString(jsonString);
        if (showNotifications) {
          NotificationHelper.showSuccess('$successMessage\n${file.path}');
        }
        return file.path;
      }

      Directory? directory = await getDownloadsDirectory();
      directory ??= await getApplicationDocumentsDirectory();
      final file = File(p.join(directory.path, fileName));
      await file.writeAsString(jsonString);

      if (showNotifications) {
        NotificationHelper.showSuccess('$successMessage\n${file.path}');
      }
      return file.path;
    }

    return _writeMobileOrShare(
      fileName,
      (file) => file.writeAsString(jsonString),
      successMessage: successMessage,
      androidSuccessMessage: androidSuccessMessage,
      showNotifications: showNotifications,
    );
  }

  static Future<String?> _copyOrShareFile(
    String sourceFilePath,
    String fileName, {
    required String typeGroupLabel,
    required List<String> extensions,
    required String successMessage,
    required String androidSuccessMessage,
    bool showNotifications = true,
  }) async {
    final bool isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;

    if (isDesktop) {
      final saveLocation = await getSaveLocation(
        suggestedName: fileName,
        acceptedTypeGroups: [
          XTypeGroup(label: typeGroupLabel, extensions: extensions),
        ],
      );
      if (saveLocation == null) {
        return null;
      }
      final targetFile = await File(sourceFilePath).copy(saveLocation.path);
      if (showNotifications) {
        NotificationHelper.showSuccess('$successMessage\n${targetFile.path}');
      }
      return targetFile.path;
    }

    return _writeMobileOrShare(
      fileName,
      (file) async {
        await File(sourceFilePath).copy(file.path);
      },
      successMessage: successMessage,
      androidSuccessMessage: androidSuccessMessage,
      showNotifications: showNotifications,
    );
  }

  static Future<String?> _writeMobileOrShare(
    String fileName,
    Future<void> Function(File file) writeFile, {
    required String successMessage,
    required String androidSuccessMessage,
    required bool showNotifications,
  }) async {
    if (Platform.isAndroid) {
      try {
        final directory = Directory('/storage/emulated/0/Download');
        if (!await directory.exists()) {
          try {
            await directory.create();
          } catch (e) {
            debugPrint('Konnte Download-Ordner nicht erstellen: $e');
          }
        }
        final file = File(p.join(directory.path, fileName));
        await writeFile(file);
        if (showNotifications) {
          NotificationHelper.showSuccess('$androidSuccessMessage\n${file.path}');
        }
        return file.path;
      } catch (e) {
        if (showNotifications) {
          NotificationHelper.showWarning('${t.backup_fallback_android}\n$e');
        }
        final directory = await getTemporaryDirectory();
        final file = File(p.join(directory.path, fileName));
        await writeFile(file);
        await SharePlus.instance.share(
          ShareParams(files: [XFile(file.path)], text: t.share_text),
        );
        return file.path;
      }
    }

    final directory = await getTemporaryDirectory();
    final file = File(p.join(directory.path, fileName));
    await writeFile(file);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], text: t.share_text),
    );
    return file.path;
  }

  /// Opens a file picker for the user to select a JSON backup file and decodes its payload.
  ///
  /// Returns the parsed [Map] containing exported Dexes and data, or `null` if cancelled or invalid.
  static Future<Map<String, dynamic>?> importDexes(DexProvider provider) async {
    final picked = await pickImportJsonFile();
    return picked?.data;
  }

  /// Opens a JSON file picker and returns both the decoded map and the picked file name.
  static Future<({Map<String, dynamic> data, String fileName})?>
      pickImportJsonFile() async {
    try {
      final XTypeGroup typeGroup = XTypeGroup(
        label: t.json_files,
        extensions: const <String>['json'],
      );

      final XFile? file = await openFile(
        acceptedTypeGroups: <XTypeGroup>[typeGroup],
      );

      if (file == null) return null;

      final String jsonString = await file.readAsString();
      final dynamic decoded = jsonDecode(jsonString);
      if (decoded is Map<String, dynamic>) {
        final fileName = file.name.isNotEmpty
            ? file.name
            : file.path.split(RegExp(r'[/\\]')).last;
        return (data: decoded, fileName: fileName);
      } else {
        NotificationHelper.showError(t.error_import);
        return null;
      }
    } catch (e) {
      NotificationHelper.showError("${t.error_import} $e");
      return null;
    }
  }

  /// Normalizes any supported PKScope JSON export (`dex_bundle`, legacy full backup,
  /// single raw [UserDex] JSON, or Cloud-Sync v2 JSON) into a [ParsedDexImportBundle].
  ///
  /// Returns `null` when [raw] does not contain any valid Dexes.
  static ParsedDexImportBundle? parseImportPayload(
    Map<String, dynamic> raw, {
    String? fileName,
  }) {
    // 1. Standard dex_bundle or full backup format (`dexes` list)
    if (raw['dexes'] is List) {
      final rawDexes = raw['dexes'] as List;
      final List<UserDex> dexes = [];
      for (final item in rawDexes) {
        if (item is! Map) continue;
        try {
          final map = Map<String, dynamic>.from(item);
          if (map['title'] != null || map['region'] != null) {
            final parsed = UserDex.fromJson(map);
            final effectiveId = parsed.id.isNotEmpty
                ? parsed.id
                : 'import_dex_${dexes.length}';
            dexes.add(
              parsed.id == effectiveId ? parsed : parsed.copyWith(id: effectiveId),
            );
          }
        } catch (_) {
          continue;
        }
      }
      if (dexes.isEmpty) return null;

      final List<DexFolder> folders = [];
      if (raw['folders'] is List) {
        for (final item in (raw['folders'] as List)) {
          if (item is! Map) continue;
          try {
            final f = DexFolder.fromJson(Map<String, dynamic>.from(item));
            if (f.id.isNotEmpty) folders.add(f);
          } catch (_) {
            continue;
          }
        }
      }

      final Map<String, List<String>> structure = {};
      if (raw['structure'] is Map) {
        (raw['structure'] as Map).forEach((key, value) {
          if (value is List) {
            structure[key.toString()] =
                value.map((e) => e.toString()).toList();
          }
        });
      } else {
        structure['root'] = dexes.map((d) => d.id).toList();
      }

      final bool hasShinyHunts =
          raw['shiny_hunts'] is List && (raw['shiny_hunts'] as List).isNotEmpty;
      final String exportType = raw['export_type']?.toString() ??
          (hasShinyHunts ? 'full_backup' : 'dex_bundle');

      return ParsedDexImportBundle(
        dexes: dexes,
        folders: folders,
        structure: structure,
        exportType: exportType,
        hasShinyHunts: hasShinyHunts,
        sourceFileName: fileName,
      );
    }

    // 2. Cloud Sync v2 format (`user_dexes`, `user_pokemon`, `folders`, `folder_structure`)
    if (raw['user_dexes'] is List) {
      final List<DexFolder> folders = [];
      if (raw['folders'] is List) {
        for (final item in (raw['folders'] as List)) {
          if (item is! Map) continue;
          try {
            final map = Map<String, dynamic>.from(item);
            if (((map['deleted_at'] as num?)?.toInt() ?? 0) != 0) continue;
            final folder = DexFolder.fromMap(map);
            if (folder.id.isNotEmpty) folders.add(folder);
          } catch (_) {
            continue;
          }
        }
      }

      final List<UserDex> dexes = [];
      final Map<String, UserDex> dexById = {};
      for (final item in (raw['user_dexes'] as List)) {
        if (item is! Map) continue;
        try {
          final map = Map<String, dynamic>.from(item);
          if (((map['deleted_at'] as num?)?.toInt() ?? 0) != 0) continue;
          final dex = UserDex.fromMap(map);
          if (dex.id.isNotEmpty) {
            dexes.add(dex);
            dexById[dex.id] = dex;
          }
        } catch (_) {
          continue;
        }
      }
      if (dexes.isEmpty) return null;

      if (raw['user_pokemon'] is List) {
        for (final item in (raw['user_pokemon'] as List)) {
          if (item is! Map) continue;
          final p = Map<String, dynamic>.from(item);
          if (((p['deleted_at'] as num?)?.toInt() ?? 0) != 0) continue;
          final dex = dexById[p['dex_id']?.toString()];
          final uId = p['unique_id']?.toString() ?? '';
          if (dex == null || uId.isEmpty) continue;

          if ((p['is_caught'] as num?)?.toInt() == 1) dex.caughtIds.add(uId);
          if ((p['is_shiny'] as num?)?.toInt() == 1) dex.shinyIds.add(uId);
          if ((p['is_ignored'] as num?)?.toInt() == 1) dex.ignoredIds.add(uId);
          if ((p['is_alpha'] as num?)?.toInt() == 1) dex.alphaIds.add(uId);

          final rStr = p['caught_ribbons']?.toString() ?? '';
          if (rStr.isNotEmpty) dex.caughtRibbons[uId] = rStr.split(',');

          final tStr = p['caught_tera_types']?.toString() ?? '';
          if (tStr.isNotEmpty) dex.caughtTeraTypes[uId] = tStr.split(',');

          final lStr = p['caught_languages']?.toString() ?? '';
          if (lStr.isNotEmpty) dex.caughtLanguages[uId] = lStr.split(',');

          final meta = PokemonEntryMetadata(
            ball: p['caught_ball']?.toString(),
            caughtDate: p['caught_date']?.toString(),
            originGame: p['origin_game']?.toString(),
            notes: p['notes']?.toString(),
          );
          if (meta.isNotEmpty) dex.entryMetadata[uId] = meta;
        }
      }

      final Map<String, List<String>> structure = {'root': []};
      if (raw['folder_structure'] is List) {
        final rows = (raw['folder_structure'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where((m) => ((m['deleted_at'] as num?)?.toInt() ?? 0) == 0)
            .toList()
          ..sort(
            (a, b) => ((a['order_index'] as num?)?.toInt() ?? 0)
                .compareTo((b['order_index'] as num?)?.toInt() ?? 0),
          );
        for (final row in rows) {
          final pId = row['parent_id']?.toString() ?? 'root';
          final cId = row['child_id']?.toString() ?? '';
          if (cId.isNotEmpty) {
            structure.putIfAbsent(pId, () => []).add(cId);
          }
        }
      } else {
        structure['root'] = [
          ...folders.map((f) => f.id),
          ...dexes.map((d) => d.id),
        ];
      }

      final bool hasShinyHunts =
          raw['shiny_hunts'] is List && (raw['shiny_hunts'] as List).isNotEmpty;

      return ParsedDexImportBundle(
        dexes: dexes,
        folders: folders,
        structure: structure,
        exportType: 'cloud_sync_v2',
        hasShinyHunts: hasShinyHunts,
        sourceFileName: fileName,
      );
    }

    // 3. Single raw UserDex JSON object
    if (raw['title'] != null && raw['region'] != null) {
      try {
        final parsed = UserDex.fromJson(raw);
        final effectiveId =
            parsed.id.isNotEmpty ? parsed.id : 'single_dex_0';
        final dex =
            parsed.id == effectiveId ? parsed : parsed.copyWith(id: effectiveId);
        return ParsedDexImportBundle(
          dexes: [dex],
          folders: const [],
          structure: {
            'root': [dex.id],
          },
          exportType: 'single_dex',
          hasShinyHunts: false,
          sourceFileName: fileName,
        );
      } catch (_) {
        return null;
      }
    }

    return null;
  }

  /// Packs [backupData] (`backup.json`) and optionally `<databaseDirectory>/proofs/` into a ZIP archive.
  static Future<List<int>> exportFullBackupZipBytes({
    required Map<String, dynamic> backupData,
    required String databaseDirectory,
    bool includeProofs = true,
  }) async {
    final archive = Archive();
    final jsonBytes = utf8.encode(jsonEncode(backupData));
    archive.addFile(ArchiveFile('backup.json', jsonBytes.length, jsonBytes));

    if (includeProofs) {
      final proofsDir = Directory(p.join(databaseDirectory, 'proofs'));
      if (proofsDir.existsSync()) {
        await for (final entity in proofsDir.list(recursive: true, followLinks: false)) {
          if (entity is! File) continue;
          final rel = p
              .relative(entity.path, from: databaseDirectory)
              .replaceAll('\\', '/');
          if (!rel.startsWith('proofs/') || rel.contains('..')) continue;
          final data = await entity.readAsBytes();
          archive.addFile(ArchiveFile(rel, data.length, data));
        }
      }
    }

    final encoded = ZipEncoder().encode(archive);
    return encoded;
  }

  /// Extracts a backup ZIP archive with strict Zip-Slip protection and SHA-256 verification.
  static Future<({Map<String, dynamic> backupData, int restoredProofCount})>
      importFullBackupZipBytes({
    required List<int> zipBytes,
    required String targetDatabaseDirectory,
  }) async {
    final archive = ZipDecoder().decodeBytes(zipBytes);
    Map<String, dynamic>? backupData;
    final stagedProofs = <String, List<int>>{};

    for (final file in archive) {
      final rawName = file.name.replaceAll('\\', '/');
      if (rawName.contains('..') ||
          rawName.startsWith('/') ||
          rawName.contains(':')) {
        throw FormatException('Unsafe ZIP entry path rejected (Zip-Slip): $rawName');
      }
      if (!file.isFile) continue;

      final content = file.content;
      if (rawName == 'backup.json') {
        final decoded = jsonDecode(utf8.decode(content));
        if (decoded is Map) {
          backupData = Map<String, dynamic>.from(decoded);
        }
      } else if (rawName.startsWith('proofs/')) {
        stagedProofs[rawName] = content;
      }
    }

    if (backupData == null) {
      throw const FormatException('ZIP backup missing backup.json');
    }

    final expectedHashes = <String, String>{};
    final rawInstances = backupData['event_instances'];
    if (rawInstances is List) {
      for (final item in rawInstances.whereType<Map>()) {
        final inst = EventInstance.fromMap(Map<String, dynamic>.from(item));
        for (final ref in inst.mediaRefs) {
          if (ref.relativePath.isNotEmpty && ref.sha256.isNotEmpty) {
            expectedHashes[ref.relativePath.replaceAll('\\', '/')] =
                ref.sha256.toLowerCase();
          }
        }
      }
    }

    int restored = 0;
    for (final entry in stagedProofs.entries) {
      final expected = expectedHashes[entry.key];
      if (expected == null) {
        continue; // Skip unreferenced proof files not declared in backup.json
      }
      final actual = sha256.convert(entry.value).toString().toLowerCase();
      if (actual != expected) {
        continue; // Skip corrupted media payload
      }
      final dest = File(p.joinAll([targetDatabaseDirectory, ...entry.key.split('/')]));
      final rootAbs = p.normalize(p.absolute(targetDatabaseDirectory));
      final destAbs = p.normalize(p.absolute(dest.path));
      if (!p.isWithin(rootAbs, destAbs)) {
        throw FormatException('ZIP proof entry escapes target directory: ${entry.key}');
      }
      if (!dest.parent.existsSync()) {
        await dest.parent.create(recursive: true);
      }
      await dest.writeAsBytes(entry.value, flush: true);
      restored++;
    }

    return (backupData: backupData, restoredProofCount: restored);
  }

  /// Exports full backup + optional `<database_dir>/proofs/` as a `.zip` file via file picker/share.
  static Future<String?> exportFullBackupZip(
    DexProvider provider, {
    bool includeProofs = true,
  }) async {
    if (kIsWeb) return null;
    try {
      final dbDir = await DatabasePathHelper.resolveDatabaseDirectory();
      final dexes = provider.userDexes;
      final shinyHunts = await provider.db.getAllShinyHunts();
      List<Map<String, dynamic>> scannerTemplates = [];
      try {
        scannerTemplates = await provider.db.getScannerTemplates();
      } catch (_) {}
      final eventInstances = provider.eventInstances
          .where((i) => !i.isDeleted)
          .map((i) => i.toMap())
          .toList();

      final backupData = <String, dynamic>{
        'dexes': dexes.map((d) => d.toJson()).toList(),
        'folders': provider.folders.map((f) => f.toJson()).toList(),
        'structure': provider.structure,
        'shiny_hunts': shinyHunts.map((h) => h.toMap()).toList(),
        if (scannerTemplates.isNotEmpty) 'scanner_templates': scannerTemplates,
        if (eventInstances.isNotEmpty) 'event_instances': eventInstances,
      };

      final zipBytes = await exportFullBackupZipBytes(
        backupData: backupData,
        databaseDirectory: dbDir,
        includeProofs: includeProofs,
      );

      final dateString = DateTime.now().toIso8601String().split('T')[0];
      final fileName = 'pkscope_backup_$dateString.zip';

      if (Platform.isAndroid || Platform.isIOS) {
        final tempDir = await getTemporaryDirectory();
        final file = File(p.join(tempDir.path, fileName));
        await file.writeAsBytes(zipBytes, flush: true);
        await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
        NotificationHelper.showSuccess(t.backup_success_android);
        return file.path;
      }

      final saveLocation = await getSaveLocation(
        suggestedName: fileName,
        acceptedTypeGroups: [
          const XTypeGroup(label: 'ZIP', extensions: ['zip']),
        ],
      );
      if (saveLocation == null) return null;
      final file = File(saveLocation.path);
      await file.writeAsBytes(zipBytes, flush: true);
      NotificationHelper.showSuccess(t.backup_success);
      return saveLocation.path;
    } catch (e) {
      NotificationHelper.showError('${t.error_export} $e');
      return null;
    }
  }

  /// Picks and decodes a full `.zip` backup (restoring proof media files with SHA-256 checks).
  static Future<Map<String, dynamic>?> importFullBackupZipData() async {
    if (kIsWeb) return null;
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(label: 'ZIP', extensions: ['zip']),
        ],
      );
      if (file == null) return null;
      final bytes = await file.readAsBytes();
      final dbDir = await DatabasePathHelper.resolveDatabaseDirectory();
      final result = await importFullBackupZipBytes(
        zipBytes: bytes,
        targetDatabaseDirectory: dbDir,
      );
      return result.backupData;
    } catch (e) {
      NotificationHelper.showError('${t.error} $e');
      return null;
    }
  }
}
