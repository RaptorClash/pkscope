import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pkscope_core/pkscope_core.dart' show ScannerTemplateDao;
import 'package:share_plus/share_plus.dart';
import 'package:universal_io/io.dart';
import 'package:uuid/uuid.dart';

import '../database_service.dart';
import '../mobile_scanner/camera_scan_region.dart';
import 'models/scanner_settings.dart';
import 'models/scanner_template.dart';

/// Orchestrates persistence, CRUD, Cloud Sync notification, and standalone
/// `.json` export/import for OCR-Scanner templates.
class ScannerTemplateService {
  static const String bundleFormat = 'pkscope_scanner_templates';
  static const int bundleVersion = 1;
  static const Uuid _uuid = Uuid();

  final ScannerTemplateDao? _daoOverride;
  final VoidCallback? onMutated;
  final Future<String?> Function(String fileName, String jsonContent)?
      saveFileOverride;
  final Future<String?> Function()? pickFileJsonOverride;

  ScannerTemplateService({
    ScannerTemplateDao? dao,
    this.onMutated,
    this.saveFileOverride,
    this.pickFileJsonOverride,
  }) : _daoOverride = dao;

  ScannerTemplateDao get _dao =>
      _daoOverride ?? DatabaseService.instance.scannerTemplateDao;

  void _notifyMutated() {
    onMutated?.call();
  }

  /// Loads active (non-deleted) templates, optionally filtered by [kind].
  /// Returns an empty list gracefully if the database cannot be opened in headless tests.
  Future<List<ScannerTemplate>> loadTemplates({
    ScannerTemplateKind? kind,
  }) async {
    try {
      final rows = await _dao.getTemplates(kind: kind?.name);
      final parsed = <ScannerTemplate>[];
      for (final row in rows) {
        final tpl = ScannerTemplate.fromDbRow(row);
        if (tpl != null) parsed.add(tpl);
      }
      return parsed;
    } catch (_) {
      return const [];
    }
  }

  /// Creates and persists a new template with a fresh UUID.
  Future<ScannerTemplate> saveNewTemplate({
    required String name,
    required ScannerTemplateKind kind,
    required ScannerSettings settings,
    ScanRegionPreset scanRegionPreset = ScanRegionPreset.fullWindow,
    AnchoredScreenRegion? customZoneA,
    AnchoredScreenRegion? customZoneB,
    List<AnchoredScreenRegion> extraFocusRegions = const [],
    AnchoredScreenRegion? spriteZoneRegion,
    List<AnchoredMultiInstanceSlot> multiInstanceSlots = const [],
    RouteZonePreset routeZonePreset = RouteZonePreset.disabled,
    AnchoredScreenRegion? routeZoneRegion,
    List<String> routeSelectedGames = const [],
    MobileCameraScanMode cameraScanMode = MobileCameraScanMode.autoFull,
    ScanRegionPreset cameraAutoPreset = ScanRegionPreset.fullWindow,
    List<NormalizedScanRect> cameraRegions = const [],
    List<int> cameraMultiSlotIds = const [],
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Template name must not be empty');
    }

    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final template = ScannerTemplate(
      id: _uuid.v4(),
      name: trimmed,
      kind: kind,
      createdAt: now,
      updatedAt: now,
      settings: settings,
      scanRegionPreset: scanRegionPreset,
      customZoneA: customZoneA,
      customZoneB: customZoneB,
      extraFocusRegions: extraFocusRegions,
      spriteZoneRegion: spriteZoneRegion,
      multiInstanceSlots: multiInstanceSlots,
      routeZonePreset: routeZonePreset,
      routeZoneRegion: routeZoneRegion,
      routeSelectedGames: routeSelectedGames,
      cameraScanMode: cameraScanMode,
      cameraAutoPreset: cameraAutoPreset,
      cameraRegions: cameraRegions,
      cameraMultiSlotIds: cameraMultiSlotIds,
    );

    await _dao.upsertTemplate(template.toDbRow());
    _notifyMutated();
    return template;
  }

  /// Explicitly updates an existing template and bumps `updatedAt`.
  Future<ScannerTemplate> updateTemplate(ScannerTemplate template) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final updated = template.copyWith(
      name: template.name.trim(),
      updatedAt: now > template.updatedAt ? now : template.updatedAt + 1,
      deletedAt: 0,
    );
    await _dao.upsertTemplate(updated.toDbRow());
    _notifyMutated();
    return updated;
  }

  /// Renames an existing template by [id]. Returns the updated template or `null`.
  Future<ScannerTemplate?> renameTemplate(String id, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(
        newName,
        'newName',
        'Template name must not be empty',
      );
    }
    final existingRow = await _dao.getTemplateById(id);
    if (existingRow == null) return null;
    final existing = ScannerTemplate.fromDbRow(existingRow);
    if (existing == null) return null;
    return updateTemplate(existing.copyWith(name: trimmed));
  }

  /// Duplicates [source] under a fresh UUID with an optional [copySuffix].
  Future<ScannerTemplate> duplicateTemplate(
    ScannerTemplate source, {
    String copySuffix = ' (Copy)',
  }) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    final dup = source.copyWith(
      id: _uuid.v4(),
      name: '${source.name.trim()}$copySuffix',
      createdAt: now,
      updatedAt: now,
      deletedAt: 0,
    );
    await _dao.upsertTemplate(dup.toDbRow());
    _notifyMutated();
    return dup;
  }

  /// Soft-deletes a template (tombstone timestamp propagates via Cloud Sync).
  Future<void> deleteTemplate(String id) async {
    await _dao.softDeleteTemplate(id);
    _notifyMutated();
  }

  /// Encodes one or more templates into a standalone shareable JSON bundle.
  String encodeTemplatesToJson(List<ScannerTemplate> templates) {
    final payload = {
      'format': bundleFormat,
      'version': bundleVersion,
      'exported_at': DateTime.now().toUtc().millisecondsSinceEpoch,
      'templates': templates.map((t) => t.toExportMap()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Resiliently parses templates from:
  /// 1. Standalone bundle (`{ "format": "pkscope_scanner_templates", "templates": [...] }`)
  /// 2. Full PKScope backup / Cloud Sync payload (`{ "scanner_templates": [...] }`)
  /// 3. Single exported template object (`{ "id": ..., "name": ..., "kind": ..., "payload": ... }`)
  List<ScannerTemplate> parseTemplatesFromJson(String rawJson) {
    if (rawJson.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map) return const [];
      final map = Map<String, dynamic>.from(decoded);
      final results = <ScannerTemplate>[];

      if (map['templates'] is List) {
        for (final item in map['templates'] as List) {
          if (item is Map) {
            final parsed =
                ScannerTemplate.fromExportMap(Map<String, dynamic>.from(item));
            if (parsed != null) results.add(parsed);
          }
        }
        return results;
      }

      if (map['scanner_templates'] is List) {
        for (final item in map['scanner_templates'] as List) {
          if (item is Map) {
            final row = Map<String, dynamic>.from(item);
            if (((row['deleted_at'] as num?)?.toInt() ?? 0) != 0) continue;
            final parsed = ScannerTemplate.fromDbRow(row) ??
                ScannerTemplate.fromExportMap(row);
            if (parsed != null) results.add(parsed);
          }
        }
        return results;
      }

      final single = ScannerTemplate.fromExportMap(map);
      if (single != null) return [single];
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// Merges parsed templates into SQLite and triggers Cloud Sync.
  Future<int> importTemplates(List<ScannerTemplate> templates) async {
    if (templates.isEmpty) return 0;
    final count = await _dao.mergeImportedTemplates(
      templates.map((t) => t.toDbRow()).toList(),
    );
    if (count > 0) _notifyMutated();
    return count;
  }

  /// Exports [templates] to a standalone `.json` file using the platform save/share dialog.
  Future<String?> exportTemplatesToFile(
    List<ScannerTemplate> templates, {
    String? suggestedName,
  }) async {
    if (templates.isEmpty) return null;
    final jsonContent = encodeTemplatesToJson(templates);
    final dateStr = DateTime.now().toIso8601String().split('T').first;
    final fileName = suggestedName ??
        (templates.length == 1
            ? 'pkscope_template_${_sanitizeFileName(templates.first.name)}_$dateStr.json'
            : 'pkscope_scanner_templates_$dateStr.json');

    if (saveFileOverride != null) {
      return saveFileOverride!(fileName, jsonContent);
    }

    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      final location = await getSaveLocation(
        suggestedName: fileName,
        acceptedTypeGroups: const [
          XTypeGroup(label: 'JSON', extensions: ['json']),
        ],
      );
      if (location == null) return null;
      await File(location.path).writeAsString(jsonContent, flush: true);
      return location.path;
    }

    if (kIsWeb) {
      final bytes = Uint8List.fromList(utf8.encode(jsonContent));
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, name: fileName, mimeType: 'application/json'),
          ],
        ),
      );
      return fileName;
    }

    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsString(jsonContent, flush: true);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)]),
    );
    return file.path;
  }

  /// Opens a `.json` file picker, parses templates, and merges them into SQLite.
  /// Returns the count of imported/updated templates, or `null` if cancelled.
  Future<int?> importTemplatesFromFile() async {
    String? rawJson;
    try {
      if (pickFileJsonOverride != null) {
        rawJson = await pickFileJsonOverride!();
      } else {
        final file = await openFile(
          acceptedTypeGroups: const [
            XTypeGroup(label: 'JSON', extensions: ['json']),
          ],
        );
        if (file == null) return null;
        rawJson = await file.readAsString();
      }
    } catch (_) {
      return 0;
    }
    if (rawJson == null) return null;
    final parsed = parseTemplatesFromJson(rawJson);
    if (parsed.isEmpty) return 0;
    return importTemplates(parsed);
  }

  static String _sanitizeFileName(String name) {
    final cleaned = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'template' : cleaned;
  }
}
