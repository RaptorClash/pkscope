import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/google_drive_sync_service.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/models/scanner_template.dart';
import 'package:pkscope/services/dex_storage_service.dart';

void main() {
  test('GoogleDriveSyncService.mergeForUpload patch-merges scanner_templates preserving unknown future fields', () {
    final localTpl = ScannerTemplate(
      id: 'tpl_shared',
      name: 'Local Updated',
      kind: ScannerTemplateKind.desktop,
      createdAt: 100,
      updatedAt: 500,
      settings: ScannerSettings.defaults(),
    ).toDbRow();

    final remoteData = {
      'format_version': 2,
      'scanner_templates': [
        {
          'id': 'tpl_shared',
          'name': 'Remote Old',
          'kind': 'desktop',
          'payload_json': '{}',
          'created_at': 100,
          'updated_at': 300,
          'deleted_at': 0,
          'future_flag': 'keep_me',
        },
        {
          'id': 'tpl_remote_only',
          'name': 'Remote Only',
          'kind': 'camera',
          'payload_json': '{}',
          'created_at': 200,
          'updated_at': 400,
          'deleted_at': 0,
        },
      ],
    };

    final merged = GoogleDriveSyncService.mergeForUpload(
      {
        'format_version': 2,
        'scanner_templates': [localTpl],
      },
      remoteData,
    );

    final list = (merged['scanner_templates'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    expect(list.length, 2);

    final shared = list.firstWhere((e) => e['id'] == 'tpl_shared');
    expect(shared['name'], 'Local Updated');
    expect(shared['updated_at'], 500);
    expect(shared['future_flag'], 'keep_me');

    final remoteOnly = list.firstWhere((e) => e['id'] == 'tpl_remote_only');
    expect(remoteOnly['name'], 'Remote Only');
  });

  test('DexStorageService backup payload preserves scanner_templates list', () {
    final tpl = ScannerTemplate(
      id: 'tpl_backup_1',
      name: 'Backup Template',
      kind: ScannerTemplateKind.desktop,
      createdAt: 100,
      updatedAt: 100,
      settings: ScannerSettings.defaults(),
    );
    final raw = jsonDecode(
      jsonEncode({
        'dexes': [
          {
            'id': 'dex_1',
            'title': 'Test',
            'region': 'national',
          },
        ],
        'scanner_templates': [tpl.toDbRow()],
      }),
    ) as Map<String, dynamic>;

    final bundle = DexStorageService.parseImportPayload(raw);
    expect(bundle, isNotNull);
    expect(bundle!.dexes.length, 1);
    expect((raw['scanner_templates'] as List).length, 1);
  });
}
