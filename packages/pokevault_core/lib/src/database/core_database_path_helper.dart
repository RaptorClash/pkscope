import 'package:path/path.dart' as p;
import 'package:universal_io/io.dart';
import '../identity/app_identity.dart';

/// Pure-Dart portable database directory resolution for CLI, TUI, and core services.
///
/// Resolution priority:
/// 1. Explicit override or `<envPrefix>_DB_DIR` environment variable.
/// 2. Development workspace (`<cwd_or_ancestor>/database` when `pubspec.yaml` & `assets/db` exist).
/// 3. Portable executable directory (`<exe_dir>/database` if writable or `pokedex.sqlite` exists).
/// 4. OS user application-support fallback (`%APPDATA%/pokevault/database`, `$XDG_DATA_HOME/pokevault/database`, etc.).
class CoreDatabasePathHelper {
  CoreDatabasePathHelper._();

  static String resolveDatabaseDirectory({
    String? overrideDirectory,
    Map<String, String>? environment,
    String? currentDirectory,
    String? executablePath,
  }) {
    if (overrideDirectory != null && overrideDirectory.trim().isNotEmpty) {
      return _ensureDir(overrideDirectory.trim());
    }

    final env = environment ?? Platform.environment;
    final envDir = env[AppIdentity.dbDirEnvVar];
    if (envDir != null && envDir.trim().isNotEmpty) {
      return _ensureDir(envDir.trim());
    }

    // Check current directory or its ancestors for a PokéVault dev workspace
    final cwd = Directory(currentDirectory ?? Directory.current.path);
    final devRoot = _findWorkspaceRoot(cwd);
    if (devRoot != null) {
      final devDbDir = p.join(devRoot.path, 'database');
      if (_isDirectoryWritable(devDbDir)) {
        return devDbDir;
      }
    }

    // Portable mode next to executable (or parent directory when exe resides in bin/)
    final exe = executablePath ?? Platform.resolvedExecutable;
    final exeDir = File(exe).parent.path;
    if (p.basename(exeDir).toLowerCase() == 'bin') {
      final parentDir = Directory(exeDir).parent.path;
      final parentDbDir = p.join(parentDir, 'database');
      if (_isDirectoryWritable(parentDbDir)) {
        return parentDbDir;
      }
    }
    final portableDbDir = p.join(exeDir, 'database');
    if (_isDirectoryWritable(portableDbDir)) {
      return portableDbDir;
    }

    // OS AppSupport fallback
    final fallback = _resolveAppSupportDatabaseDir(env);
    return _ensureDir(fallback);
  }

  /// Resolves the path to the reference `pokedex.sqlite` file, checking the active
  /// database directory, workspace `assets/db/pokedex.sqlite`, and executable-adjacent paths.
  static String? resolveReferencePokedexPath(
    String databaseDirectory, {
    String? currentDirectory,
    String? executablePath,
  }) {
    final inDbDir = File(p.join(databaseDirectory, 'pokedex.sqlite'));
    if (inDbDir.existsSync()) return inDbDir.path;

    final exeDir = File(executablePath ?? Platform.resolvedExecutable).parent.path;
    if (p.basename(exeDir).toLowerCase() == 'bin') {
      final parentDir = Directory(exeDir).parent.path;
      final nearParentFlutterAsset = File(
        p.join(parentDir, 'data', 'flutter_assets', 'assets', 'db', 'pokedex.sqlite'),
      );
      if (nearParentFlutterAsset.existsSync()) return nearParentFlutterAsset.path;

      final nearParentDb = File(p.join(parentDir, 'database', 'pokedex.sqlite'));
      if (nearParentDb.existsSync()) return nearParentDb.path;
    }

    final nearExe = File(p.join(exeDir, 'data', 'flutter_assets', 'assets', 'db', 'pokedex.sqlite'));
    if (nearExe.existsSync()) return nearExe.path;

    final nearExeFlat = File(p.join(exeDir, 'database', 'pokedex.sqlite'));
    if (nearExeFlat.existsSync()) return nearExeFlat.path;

    final cwd = Directory(currentDirectory ?? Directory.current.path);
    final devRoot = _findWorkspaceRoot(cwd);
    if (devRoot != null) {
      final devAsset = File(p.join(devRoot.path, 'assets', 'db', 'pokedex.sqlite'));
      if (devAsset.existsSync()) return devAsset.path;
    }

    return null;
  }

  static Directory? _findWorkspaceRoot(Directory start) {
    var cursor = start;
    for (var i = 0; i < 6; i++) {
      final pubspec = File(p.join(cursor.path, 'pubspec.yaml'));
      final assetsDb = Directory(p.join(cursor.path, 'assets', 'db'));
      if (pubspec.existsSync() && assetsDb.existsSync()) {
        return cursor;
      }
      final parent = cursor.parent;
      if (parent.path == cursor.path) break;
      cursor = parent;
    }
    return null;
  }

  static String _resolveAppSupportDatabaseDir(Map<String, String> env) {
    if (Platform.isWindows) {
      final appData = env['APPDATA'] ?? env['LOCALAPPDATA'] ?? Directory.systemTemp.path;
      return p.join(appData, AppIdentity.appSlug, 'database');
    }
    if (Platform.isMacOS) {
      final home = env['HOME'] ?? Directory.systemTemp.path;
      return p.join(home, 'Library', 'Application Support', AppIdentity.appSlug, 'database');
    }
    final xdg = env['XDG_DATA_HOME'];
    if (xdg != null && xdg.trim().isNotEmpty) {
      return p.join(xdg, AppIdentity.appSlug, 'database');
    }
    final home = env['HOME'] ?? Directory.systemTemp.path;
    return p.join(home, '.local', 'share', AppIdentity.appSlug, 'database');
  }

  static bool _isDirectoryWritable(String path) {
    try {
      final dir = Directory(path);
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      final probe = File(
        p.join(path, '.probe_${DateTime.now().microsecondsSinceEpoch}_$pid'),
      );
      probe.writeAsStringSync('ok');
      try {
        probe.deleteSync();
      } catch (_) {}
      return true;
    } catch (_) {
      return false;
    }
  }

  static String _ensureDir(String path) {
    final dir = Directory(path);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir.path;
  }
}
