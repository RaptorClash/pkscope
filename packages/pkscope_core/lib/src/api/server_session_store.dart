import 'dart:convert';
import 'dart:math';
import 'package:path/path.dart' as p;
import 'package:universal_io/io.dart';
import '../identity/app_identity.dart';

/// Metadata describing a running local GUI API server session.
class ServerSessionInfo {
  final String host;
  final int port;
  final String token;
  final int pid;
  final DateTime startedAt;

  const ServerSessionInfo({
    required this.host,
    required this.port,
    required this.token,
    required this.pid,
    required this.startedAt,
  });

  Uri get baseUri => Uri(scheme: 'http', host: host, port: port);

  Uri get webSocketUri => Uri(scheme: 'ws', host: host, port: port, path: '/ws');

  Map<String, dynamic> toJson() => {
    'host': host,
    'port': port,
    'token': token,
    'pid': pid,
    'startedAt': startedAt.toUtc().toIso8601String(),
  };

  factory ServerSessionInfo.fromJson(Map<String, dynamic> json) {
    return ServerSessionInfo(
      host: json['host']?.toString() ?? AppIdentity.defaultApiHost,
      port: (json['port'] as num?)?.toInt() ?? AppIdentity.defaultApiPort,
      token: json['token']?.toString() ?? '',
      pid: (json['pid'] as num?)?.toInt() ?? 0,
      startedAt:
          DateTime.tryParse(json['startedAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

/// Function signature for executing OS commands such as `chmod` or `icacls`.
typedef ProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

/// Manages `<db_dir>/.runtime/server_session.json` with restrictive file permissions
/// so local CLI & TUI processes authenticate transparently without exposing the token.
class ServerSessionStore {
  final String databaseDirectory;
  final ProcessRunner _processRunner;
  final bool _isWindows;
  final bool _isPosix;
  final Map<String, String> _environment;

  ServerSessionStore({
    required this.databaseDirectory,
    ProcessRunner? processRunner,
    bool? isWindowsOverride,
    bool? isPosixOverride,
    Map<String, String>? environmentOverride,
  }) : _processRunner = processRunner ?? Process.run,
       _isWindows = isWindowsOverride ?? Platform.isWindows,
       _isPosix = isPosixOverride ?? (Platform.isLinux || Platform.isMacOS),
       _environment = environmentOverride ?? Platform.environment;

  Directory get runtimeDir =>
      Directory(p.join(databaseDirectory, AppIdentity.runtimeSubdir));

  File get sessionFile =>
      File(p.join(runtimeDir.path, AppIdentity.sessionFileName));

  File get customTokenFile =>
      File(p.join(runtimeDir.path, AppIdentity.customTokenFileName));

  /// Generates a 256-bit URL-safe random token.
  static String generateSecureToken() {
    final rng = Random.secure();
    final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  Future<void> writeSession(ServerSessionInfo info) async {
    const encoder = JsonEncoder.withIndent('  ');
    await _writeSecretAtomically(
      sessionFile,
      '${encoder.convert(info.toJson())}\n',
    );
  }

  Future<ServerSessionInfo?> readSession() async {
    if (!sessionFile.existsSync()) return null;
    try {
      final raw = await sessionFile.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final info = ServerSessionInfo.fromJson(
          Map<String, dynamic>.from(decoded),
        );
        if (info.token.isEmpty || info.port <= 0) return null;
        return info;
      }
    } catch (_) {}
    return null;
  }

  Future<void> clearSession({int? expectedPid}) async {
    if (!sessionFile.existsSync()) return;
    if (expectedPid != null) {
      final current = await readSession();
      if (current != null && current.pid != expectedPid) {
        return;
      }
    }
    try {
      await sessionFile.delete();
    } catch (_) {}
  }

  /// Persists the user-configured custom API token in a permission-restricted file
  /// inside `.runtime/` instead of plaintext app preferences.
  Future<void> writeCustomToken(String token) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty) {
      await clearCustomToken();
      return;
    }
    await _writeSecretAtomically(customTokenFile, '$trimmed\n');
  }

  /// Reads the stored custom API token, or `null` if none is configured.
  Future<String?> readCustomToken() async {
    if (!customTokenFile.existsSync()) return null;
    try {
      final raw = (await customTokenFile.readAsString()).trim();
      return raw.isEmpty ? null : raw;
    } catch (_) {
      return null;
    }
  }

  /// Removes the custom API token secret file if present.
  Future<void> clearCustomToken() async {
    if (!customTokenFile.existsSync()) return;
    try {
      await customTokenFile.delete();
    } catch (_) {}
  }

  Future<void> _writeSecretAtomically(File targetFile, String content) async {
    if (!runtimeDir.existsSync()) {
      runtimeDir.createSync(recursive: true);
    }
    await _restrictDirPermissions(runtimeDir.path);
    final tempFile = File(
      '${targetFile.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await tempFile.writeAsString(content, flush: true);
      await _restrictPermissions(tempFile.path);
      await tempFile.rename(targetFile.path);
      await _restrictPermissions(targetFile.path);
    } catch (_) {
      if (tempFile.existsSync()) {
        try {
          await tempFile.delete();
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
      // Best-effort OS ACL hardening; ignore on non-NTFS (e.g. FAT32/exFAT) or constrained sandboxes
    }
  }

  Future<void> _restrictPermissions(String filePath) async {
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
      // Best-effort OS ACL hardening; ignore on non-NTFS (e.g. FAT32/exFAT) or constrained sandboxes
    }
  }
}
