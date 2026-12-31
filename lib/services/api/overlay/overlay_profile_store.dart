import 'dart:async';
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
  final ProcessRunner _processRunner;
  final bool _isWindows;
  final bool _isPosix;
  final Map<String, String> _environment;
  Future<void> _writeChain = Future<void>.value();

  OverlayProfileStore({
    required this.databaseDirectory,
    ProcessRunner? processRunner,
    bool? isWindowsOverride,
    bool? isPosixOverride,
    Map<String, String>? environmentOverride,
  }) : _processRunner = processRunner ?? Process.run,
       _isWindows = isWindowsOverride ?? Platform.isWindows,
       _isPosix = isPosixOverride ?? (Platform.isLinux || Platform.isMacOS),
       _environment = environmentOverride ?? Platform.environment;

  File get profilesFile => File(p.join(databaseDirectory, profilesFileName));

  Directory get runtimeDir =>
      Directory(p.join(databaseDirectory, AppIdentity.runtimeSubdir));

  File get overlayTokenFile =>
      File(p.join(runtimeDir.path, overlayTokenFileName));

  Future<({List<OverlayProfile> profiles, Set<String> deletedBuiltinIds})>
      _readStoreState() async {
    if (!profilesFile.existsSync()) {
      final defaults = OverlayPresets.defaults();
      await _writeStoreStateAtomically(defaults, const {});
      return (profiles: defaults, deletedBuiltinIds: <String>{});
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
      final rawDeleted = decoded['deletedBuiltinIds'];
      final deletedBuiltins = rawDeleted is List
          ? rawDeleted.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toSet()
          : <String>{};

      // Auto-merge newly shipped built-in presets without overwriting user edits
      // or resurrecting presets explicitly deleted by the user.
      final existingIds = profiles.map((p) => p.id).toSet();
      var addedAny = false;
      for (final preset in OverlayPresets.defaults()) {
        if (!existingIds.contains(preset.id) && !deletedBuiltins.contains(preset.id)) {
          profiles.add(preset);
          addedAny = true;
        }
      }
      if (addedAny) {
        await _writeStoreStateAtomically(profiles, deletedBuiltins);
      }
      return (profiles: profiles, deletedBuiltinIds: deletedBuiltins);
    } catch (_) {
      final defaults = OverlayPresets.defaults();
      await _writeStoreStateAtomically(defaults, const {});
      return (profiles: defaults, deletedBuiltinIds: <String>{});
    }
  }

  Future<List<OverlayProfile>> loadProfiles() async {
    return _enqueueWrite(() async => (await _readStoreState()).profiles);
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

  Future<T> _enqueueWrite<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _writeChain = _writeChain.then((_) async {
      try {
        completer.complete(await action());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<OverlayProfile> saveProfile(OverlayProfile profile) async {
    if (!OverlayProfile.isValidProfileId(profile.id)) {
      throw ArgumentError('Invalid overlay profile id "${profile.id}".');
    }
    return _enqueueWrite(() async {
      final state = await _readStoreState();
      final profiles = List<OverlayProfile>.from(state.profiles);
      final deletedBuiltins = Set<String>.from(state.deletedBuiltinIds)
        ..remove(profile.id);
      final updated = profile.copyWith(updatedAt: DateTime.now().toUtc());
      final idx = profiles.indexWhere((p) => p.id == updated.id);
      if (idx >= 0) {
        profiles[idx] = updated;
      } else {
        profiles.add(updated);
      }
      await _writeStoreStateAtomically(profiles, deletedBuiltins);
      return updated;
    });
  }

  Future<bool> deleteProfile(String id) async {
    final trimmed = id.trim();
    if (!OverlayProfile.isValidProfileId(trimmed)) {
      throw ArgumentError('Invalid overlay profile id "$id".');
    }
    return _enqueueWrite(() async {
      final state = await _readStoreState();
      final profiles = List<OverlayProfile>.from(state.profiles);
      final beforeLen = profiles.length;
      profiles.removeWhere((p) => p.id == trimmed);
      if (profiles.length == beforeLen) return false;
      final builtinIds = OverlayPresets.defaults().map((p) => p.id).toSet();
      final deletedBuiltins = Set<String>.from(state.deletedBuiltinIds);
      if (builtinIds.contains(trimmed)) {
        deletedBuiltins.add(trimmed);
      }
      if (profiles.isEmpty) {
        await _writeStoreStateAtomically(OverlayPresets.defaults(), const {});
      } else {
        await _writeStoreStateAtomically(profiles, deletedBuiltins);
      }
      return true;
    });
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

    return _enqueueWrite(() async {
      final state = await _readStoreState();
      final byId = <String, OverlayProfile>{for (final p in state.profiles) p.id: p};
      final deletedBuiltins = Set<String>.from(state.deletedBuiltinIds);
      for (final p in parsed) {
        byId[p.id] = p;
        deletedBuiltins.remove(p.id);
      }
      final merged = byId.values.toList();
      await _writeStoreStateAtomically(merged, deletedBuiltins);
      return merged;
    });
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
    return _enqueueWrite(() async {
      final token = '$overlayTokenPrefix${ServerSessionStore.generateSecureToken()}';
      await _writeFileAtomically(overlayTokenFile, '$token\n', restrictAcl: true);
      return token;
    });
  }

  Future<void> _writeStoreStateAtomically(
    List<OverlayProfile> profiles,
    Set<String> deletedBuiltinIds,
  ) async {
    const encoder = JsonEncoder.withIndent('  ');
    final payload = <String, dynamic>{
      'schemaVersion': schemaVersion,
      if (deletedBuiltinIds.isNotEmpty)
        'deletedBuiltinIds': (deletedBuiltinIds.toList()..sort()),
      'profiles': profiles.map((p) => p.toJson()).toList(),
    };
    final content = '${encoder.convert(payload)}\n';
    await _writeFileAtomically(profilesFile, content);
  }

  Future<void> _writeFileAtomically(
    File targetFile,
    String content, {
    bool restrictAcl = false,
  }) async {
    final parent = targetFile.parent;
    if (!parent.existsSync()) {
      parent.createSync(recursive: true);
    }
    if (restrictAcl) {
      await _restrictDirPermissions(parent.path);
    }
    final tmpFile = File(
      '${targetFile.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await tmpFile.writeAsString(content, flush: true);
      if (restrictAcl) {
        await _restrictFilePermissions(tmpFile.path);
      }
      try {
        await tmpFile.rename(targetFile.path);
      } on FileSystemException {
        if (targetFile.existsSync()) {
          await targetFile.delete();
        }
        await tmpFile.rename(targetFile.path);
      }
      if (restrictAcl) {
        await _restrictFilePermissions(targetFile.path);
      }
    } catch (_) {
      if (tmpFile.existsSync()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  String? _resolveWindowsPrincipal() {
    final user = _environment['USERNAME']?.trim();
    if (user == null || user.isEmpty) return null;
    final domain = _environment['USERDOMAIN']?.trim();
    if (domain != null && domain.isNotEmpty) {
      return '$domain\\$user';
    }
    return user;
  }

  Future<void> _restrictDirPermissions(String dirPath) async {
    try {
      final dir = Directory(dirPath);
      if (!dir.existsSync()) dir.createSync(recursive: true);
      if (_isPosix) {
        await _processRunner('chmod', ['700', dirPath]);
      } else if (_isWindows) {
        final principal = _resolveWindowsPrincipal();
        if (principal != null) {
          await _processRunner('icacls', [
            dirPath,
            '/inheritance:r',
            '/grant:r',
            '$principal:(OI)(CI)F',
          ]);
        }
      }
    } catch (_) {
      // Best-effort OS ACL hardening; ignore on non-NTFS / constrained sandboxes.
    }
  }

  Future<void> _restrictFilePermissions(String filePath) async {
    try {
      if (_isPosix) {
        await _processRunner('chmod', ['600', filePath]);
      } else if (_isWindows) {
        final principal = _resolveWindowsPrincipal();
        if (principal != null) {
          await _processRunner('icacls', [
            filePath,
            '/inheritance:r',
            '/grant:r',
            '$principal:(R,W)',
          ]);
        }
      }
    } catch (_) {
      // Best-effort OS ACL hardening; ignore on non-NTFS / constrained sandboxes.
    }
  }
}
