import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pkscope_core/pkscope_core.dart';

import 'overlay_models.dart';
import 'overlay_presets.dart';

/// Portable persistence store for OBS overlay profiles (`database/overlay_profiles.json`)
/// and the dedicated read-only overlay token (`database/.runtime/overlay_token`).
class OverlayProfileStore {
  static const String profilesFileName = 'overlay_profiles.json';
  static const String overlayTokenFileName = 'overlay_token';
  static const String overlayTokenPrefix = 'ovl_';
  static const int schemaVersion = 1;

  final String databaseDirectory;

  OverlayProfileStore({required this.databaseDirectory});

  File get profilesFile => File(p.join(databaseDirectory, profilesFileName));

  Directory get runtimeDir =>
      Directory(p.join(databaseDirectory, AppIdentity.runtimeSubdir));

  File get overlayTokenFile =>
      File(p.join(runtimeDir.path, overlayTokenFileName));

  Future<List<OverlayProfile>> loadProfiles() async {
    if (!profilesFile.existsSync()) {
      final defaults = OverlayPresets.defaults();
      await _writeProfilesAtomically(defaults);
      return defaults;
    }

    try {
      final raw = await profilesFile.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        throw const FormatException('Overlay profiles root must be an object');
      }
      final rawList = decoded['profiles'];
      if (rawList is! List || rawList.isEmpty) {
        throw const FormatException('Overlay profiles list is empty');
      }
      final profiles = <OverlayProfile>[];
      for (final item in rawList) {
        if (item is Map) {
          final parsed = OverlayProfile.fromJson(Map<String, dynamic>.from(item));
          if (OverlayProfile.isValidProfileId(parsed.id)) {
            profiles.add(parsed);
          }
        }
      }
      if (profiles.isEmpty) {
        throw const FormatException('No valid overlay profiles found');
      }
      return profiles;
    } catch (_) {
      final defaults = OverlayPresets.defaults();
      await _writeProfilesAtomically(defaults);
      return defaults;
    }
  }

  Future<OverlayProfile?> getProfile(String id) async {
    final trimmed = id.trim();
    if (!OverlayProfile.isValidProfileId(trimmed)) {
      throw ArgumentError('Invalid overlay profile id "$id".');
    }
    final profiles = await loadProfiles();
    for (final profile in profiles) {
      if (profile.id == trimmed) return profile;
    }
    return null;
  }

  Future<OverlayProfile> saveProfile(OverlayProfile profile) async {
    if (!OverlayProfile.isValidProfileId(profile.id)) {
      throw ArgumentError('Invalid overlay profile id "${profile.id}".');
    }
    final profiles = await loadProfiles();
    final updated = profile.copyWith(updatedAt: DateTime.now().toUtc());
    final idx = profiles.indexWhere((p) => p.id == updated.id);
    if (idx >= 0) {
      profiles[idx] = updated;
    } else {
      profiles.add(updated);
    }
    await _writeProfilesAtomically(profiles);
    return updated;
  }

  Future<bool> deleteProfile(String id) async {
    final trimmed = id.trim();
    if (!OverlayProfile.isValidProfileId(trimmed)) {
      throw ArgumentError('Invalid overlay profile id "$id".');
    }
    final profiles = await loadProfiles();
    final beforeLen = profiles.length;
    profiles.removeWhere((p) => p.id == trimmed);
    if (profiles.length == beforeLen) return false;
    final toPersist = profiles.isEmpty ? OverlayPresets.defaults() : profiles;
    await _writeProfilesAtomically(toPersist);
    return true;
  }

  Future<String> exportProfilesJson() async {
    final profiles = await loadProfiles();
    const encoder = JsonEncoder.withIndent('  ');
    return '${encoder.convert({
      'schemaVersion': schemaVersion,
      'profiles': profiles.map((p) => p.toJson()).toList(),
    })}\n';
  }

  Future<List<OverlayProfile>> importProfilesJson(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    final List<dynamic> rawList;
    if (decoded is Map && decoded['profiles'] is List) {
      rawList = decoded['profiles'] as List<dynamic>;
    } else if (decoded is Map && decoded.containsKey('id')) {
      rawList = [decoded];
    } else {
      throw const FormatException('Invalid overlay profiles JSON format.');
    }

    final parsed = <OverlayProfile>[];
    for (final item in rawList) {
      if (item is Map) {
        final profile = OverlayProfile.fromJson(Map<String, dynamic>.from(item));
        if (!OverlayProfile.isValidProfileId(profile.id)) {
          throw ArgumentError('Invalid overlay profile id "${profile.id}".');
        }
        parsed.add(profile.copyWith(updatedAt: DateTime.now().toUtc()));
      }
    }
    if (parsed.isEmpty) {
      throw const FormatException('Overlay import contains no valid profiles.');
    }

    final existing = await loadProfiles();
    final byId = <String, OverlayProfile>{for (final p in existing) p.id: p};
    for (final p in parsed) {
      byId[p.id] = p;
    }
    final merged = byId.values.toList();
    await _writeProfilesAtomically(merged);
    return merged;
  }

  Future<String> loadOrCreateOverlayToken() async {
    if (overlayTokenFile.existsSync()) {
      try {
        final raw = (await overlayTokenFile.readAsString()).trim();
        if (raw.startsWith(overlayTokenPrefix) && raw.length >= 24) {
          return raw;
        }
      } catch (_) {}
    }
    return rotateOverlayToken();
  }

  Future<String> rotateOverlayToken() async {
    final token = '$overlayTokenPrefix${ServerSessionStore.generateSecureToken()}';
    await _writeFileAtomically(overlayTokenFile, '$token\n');
    return token;
  }

  Future<void> _writeProfilesAtomically(List<OverlayProfile> profiles) async {
    const encoder = JsonEncoder.withIndent('  ');
    final content = '${encoder.convert({
      'schemaVersion': schemaVersion,
      'profiles': profiles.map((p) => p.toJson()).toList(),
    })}\n';
    await _writeFileAtomically(profilesFile, content);
  }

  Future<void> _writeFileAtomically(File targetFile, String content) async {
    final parent = targetFile.parent;
    if (!parent.existsSync()) {
      parent.createSync(recursive: true);
    }
    final tmpFile = File('${targetFile.path}.tmp');
    await tmpFile.writeAsString(content, flush: true);
    if (targetFile.existsSync()) {
      try {
        await targetFile.delete();
      } catch (_) {}
    }
    await tmpFile.rename(targetFile.path);
  }
}
