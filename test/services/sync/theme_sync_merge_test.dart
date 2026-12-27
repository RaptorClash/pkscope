import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/google_drive_sync_service.dart';

void main() {
  group('GoogleDriveSyncService theme_prefs patch merge', () {
    test('merges custom_presets by id and updatedAt without losing remote presets', () {
      final remote = <String, dynamic>{
        'format_version': 2,
        'theme_prefs': {
          'custom_presets': [
            {
              'id': 'p_remote_only',
              'name': 'Remote Only',
              'updatedAt': '2026-12-27T10:00:00.000Z',
              'isDeleted': false,
            },
            {
              'id': 'p_shared',
              'name': 'Old Name',
              'updatedAt': '2026-12-27T10:00:00.000Z',
              'isDeleted': false,
            },
          ],
          'active_theme': {
            'updatedAt': '2026-12-27T12:00:00.000Z',
            'dark': {'primary': 0xFF42A5F5},
          },
        },
      };

      final local = <String, dynamic>{
        'format_version': 2,
        'theme_prefs': {
          'custom_presets': [
            {
              'id': 'p_local_only',
              'name': 'Local Only',
              'updatedAt': '2026-12-27T11:00:00.000Z',
              'isDeleted': false,
            },
            {
              'id': 'p_shared',
              'name': 'New Name',
              'updatedAt': '2026-12-27T13:00:00.000Z',
              'isDeleted': false,
            },
          ],
          // Omitted active_theme simulates syncActiveTheme == false
        },
      };

      final merged = GoogleDriveSyncService.mergeForUpload(local, remote);
      final prefs = merged['theme_prefs'] as Map<String, dynamic>;
      final presets = (prefs['custom_presets'] as List)
          .cast<Map<String, dynamic>>();

      expect(presets.length, 3);
      final byId = {for (final p in presets) p['id'] as String: p};
      expect(byId['p_remote_only']?['name'], 'Remote Only');
      expect(byId['p_local_only']?['name'], 'Local Only');
      expect(byId['p_shared']?['name'], 'New Name');

      // Remote active_theme MUST be preserved when local omits active_theme
      expect(prefs['active_theme'], isNotNull);
      expect(
        (prefs['active_theme'] as Map)['dark']['primary'],
        0xFF42A5F5,
      );
    });

    test('updates active_theme only when local updatedAt is newer or equal', () {
      final remote = <String, dynamic>{
        'format_version': 2,
        'theme_prefs': {
          'custom_presets': [],
          'active_theme': {
            'updatedAt': '2026-12-27T15:00:00.000Z',
            'dark': {'primary': 0xFF42A5F5},
          },
        },
      };

      final olderLocal = <String, dynamic>{
        'format_version': 2,
        'theme_prefs': {
          'custom_presets': [],
          'active_theme': {
            'updatedAt': '2026-12-27T14:00:00.000Z',
            'dark': {'primary': 0xFFE53935},
          },
        },
      };

      final mergedOlder =
          GoogleDriveSyncService.mergeForUpload(olderLocal, remote);
      expect(
        ((mergedOlder['theme_prefs'] as Map)['active_theme'] as Map)['dark']
            ['primary'],
        0xFF42A5F5,
      );

      final newerLocal = <String, dynamic>{
        'format_version': 2,
        'theme_prefs': {
          'custom_presets': [],
          'active_theme': {
            'updatedAt': '2026-12-27T16:00:00.000Z',
            'dark': {'primary': 0xFF26C6DA},
          },
        },
      };

      final mergedNewer =
          GoogleDriveSyncService.mergeForUpload(newerLocal, remote);
      expect(
        ((mergedNewer['theme_prefs'] as Map)['active_theme'] as Map)['dark']
            ['primary'],
        0xFF26C6DA,
      );
    });
  });
}
