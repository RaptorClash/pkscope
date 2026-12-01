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

/// Manages `<db_dir>/.runtime/server_session.json` with restrictive file permissions
/// so local CLI & TUI processes authenticate transparently without exposing the token.
class ServerSessionStore {
  final String databaseDirectory;

  ServerSessionStore({required this.databaseDirectory});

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
    if (!runtimeDir.existsSync()) {
      runtimeDir.createSync(recursive: true);
    }
    await _restrictDirPermissions(runtimeDir.path);
    const encoder = JsonEncoder.withIndent('  ');
    await sessionFile.writeAsString('${encoder.convert(info.toJson())}\n');
    await _restrictPermissions(sessionFile.path);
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
    if (!runtimeDir.existsSync()) {
      runtimeDir.createSync(recursive: true);
    }
    await _restrictDirPermissions(runtimeDir.path);
    await customTokenFile.writeAsString('$trimmed\n');
    await _restrictPermissions(customTokenFile.path);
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

  static Future<void> _restrictDirPermissions(String dirPath) async {
    try {
      if (Platform.isLinux || Platform.isMacOS) {
        await Process.run('chmod', ['700', dirPath]);
      }
    } catch (_) {
      // Best-effort OS ACL hardening; ignore on constrained sandboxes
    }
  }

  static Future<void> _restrictPermissions(String filePath) async {
    try {
      if (Platform.isLinux || Platform.isMacOS) {
        await Process.run('chmod', ['600', filePath]);
      } else if (Platform.isWindows) {
        final user = Platform.environment['USERNAME'];
        if (user != null && user.isNotEmpty) {
          await Process.run('icacls', [
            filePath,
            '/inheritance:r',
            '/grant:r',
            '$user:(R,W)',
          ]);
        }
      }
    } catch (_) {
      // Best-effort OS ACL hardening; ignore on constrained sandboxes
    }
  }
}
