import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/models/scanner_template.dart';
import 'package:pkscope/services/scanner_core/scanner_template_service.dart';
import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;
  late ScannerTemplateDao dao;
  late int syncCallCount;
  late ScannerTemplateService service;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    syncCallCount = 0;
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 14,
        onCreate: DatabaseMigrator.createUserDataTables,
        onOpen: (db) async {
          await DatabaseMigrator.ensureUserDataIndexes(db);
        },
      ),
    );
    dao = ScannerTemplateDao(() async => db);
    service = ScannerTemplateService(
      dao: dao,
      onMutated: () => syncCallCount++,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('save, update, rename, duplicate, and soft-delete templates trigger sync callback', () async {
    expect(
      () => service.saveNewTemplate(
        name: '   ',
        kind: ScannerTemplateKind.desktop,
        settings: ScannerSettings.defaults(),
      ),
      throwsArgumentError,
    );

    final created = await service.saveNewTemplate(
      name: '  MelonDS Platin  ',
      kind: ScannerTemplateKind.desktop,
      settings: ScannerSettings.defaults().copyWith(ocrLanguage: 'de'),
      scanRegionPreset: ScanRegionPreset.dsBottomScreen,
    );
    expect(created.name, 'MelonDS Platin');
    expect(created.id, isNotEmpty);
    expect(syncCallCount, 1);

    final updated = await service.updateTemplate(
      created.copyWith(
        settings: created.settings.copyWith(scanIntervalMs: 750),
      ),
    );
    expect(updated.settings.scanIntervalMs, 750);
    expect(updated.updatedAt, greaterThanOrEqualTo(created.updatedAt));
    expect(syncCallCount, 2);

    final renamed = await service.renameTemplate(created.id, 'MelonDS HGSS');
    expect(renamed, isNotNull);
    expect(renamed!.name, 'MelonDS HGSS');
    expect(syncCallCount, 3);

    final dup = await service.duplicateTemplate(renamed, copySuffix: ' (Kopie)');
    expect(dup.id, isNot(equals(renamed.id)));
    expect(dup.name, 'MelonDS HGSS (Kopie)');
    expect(dup.settings.scanIntervalMs, 750);
    expect(syncCallCount, 4);

    await service.deleteTemplate(renamed.id);
    expect(syncCallCount, 5);

    final remaining = await service.loadTemplates(kind: ScannerTemplateKind.desktop);
    expect(remaining.length, 1);
    expect(remaining.first.id, dup.id);
  });

  test('encodeTemplatesToJson and parseTemplatesFromJson handle bundle, single, backup, and corrupt JSON', () async {
    final t1 = await service.saveNewTemplate(
      name: 'T1',
      kind: ScannerTemplateKind.desktop,
      settings: ScannerSettings.defaults(),
    );
    final t2 = await service.saveNewTemplate(
      name: 'T2',
      kind: ScannerTemplateKind.camera,
      settings: ScannerSettings.defaults(),
    );

    // 1. Standalone bundle
    final bundleJson = service.encodeTemplatesToJson([t1, t2]);
    final parsedBundle = service.parseTemplatesFromJson(bundleJson);
    expect(parsedBundle.length, 2);
    expect(parsedBundle.map((e) => e.id).toSet(), {t1.id, t2.id});

    // 2. Single template JSON
    final singleJson = jsonEncode(t1.toExportMap());
    final parsedSingle = service.parseTemplatesFromJson(singleJson);
    expect(parsedSingle.length, 1);
    expect(parsedSingle.first.name, 'T1');

    // 3. Full PKScope backup payload containing scanner_templates DB rows
    final backupJson = jsonEncode({
      'dexes': [],
      'scanner_templates': [t1.toDbRow(), t2.toDbRow()],
    });
    final parsedBackup = service.parseTemplatesFromJson(backupJson);
    expect(parsedBackup.length, 2);

    // 4. Corrupt / empty / wrong kind
    expect(service.parseTemplatesFromJson(''), isEmpty);
    expect(service.parseTemplatesFromJson('{bad json'), isEmpty);
    expect(
      service.parseTemplatesFromJson(
        jsonEncode({
          'format': 'pkscope_scanner_templates',
          'templates': [
            {'id': 'x', 'name': 'BadKind', 'kind': 'unknown', 'payload': {}},
          ],
        }),
      ),
      isEmpty,
    );
  });

  test('importTemplatesFromFile catches read/decoding errors and returns 0', () async {
    final failingService = ScannerTemplateService(
      dao: dao,
      onMutated: () => syncCallCount++,
      pickFileJsonOverride: () async =>
          throw const FormatException('Invalid UTF-8'),
    );

    final result = await failingService.importTemplatesFromFile();
    expect(result, 0);
    expect(syncCallCount, 0);

    final cancelledService = ScannerTemplateService(
      dao: dao,
      onMutated: () => syncCallCount++,
      pickFileJsonOverride: () async => null,
    );
    expect(await cancelledService.importTemplatesFromFile(), isNull);
  });
}
