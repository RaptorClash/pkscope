import 'package:path/path.dart' as p;
import 'package:universal_io/io.dart';
import '../identity/app_identity.dart';

/// Result of a PATH installation or removal operation.
class PathInstallResult {
  final bool success;
  final bool alreadyPresent;
  final String directory;
  final String message;

  const PathInstallResult({
    required this.success,
    required this.alreadyPresent,
    required this.directory,
    required this.message,
  });
}

/// Cross-platform user-level PATH installer shared by CLI (`install-path`) and GUI Settings.
class PathInstaller {
  PathInstaller._();

  /// Resolves the directory containing the CLI/TUI executables.
  /// When invoked from a GUI executable placed next to a `bin/` subfolder, prefers `<exeDir>/bin`.
  static String defaultBinDirectory({String? executablePath}) {
    final exe = executablePath ?? Platform.resolvedExecutable;
    final exeDir = File(exe).parent.path;
    final subBin = p.join(exeDir, 'bin');
    if (Directory(subBin).existsSync()) {
      const candidates = [
        AppIdentity.cliCommand,
        '${AppIdentity.cliCommand}.exe',
        AppIdentity.tuiCommand,
        '${AppIdentity.tuiCommand}.exe',
      ];
      for (final name in candidates) {
        if (File(p.join(subBin, name)).existsSync()) {
          return subBin;
        }
      }
    }
    return exeDir;
  }

  /// Adds [directory] to the current user's PATH cleanly without elevating privileges.
  static Future<PathInstallResult> installToUserPath(
    String directory, {
    bool dryRun = false,
  }) async {
    final normalized = p.normalize(directory);
    if (Platform.isWindows) {
      return _installWindows(normalized, dryRun: dryRun);
    }
    if (Platform.isLinux || Platform.isMacOS) {
      return _installPosix(normalized, dryRun: dryRun);
    }
    return PathInstallResult(
      success: false,
      alreadyPresent: false,
      directory: normalized,
      message: 'PATH installation is only supported on desktop platforms.',
    );
  }

  /// Removes [directory] from the current user's PATH.
  static Future<PathInstallResult> uninstallFromUserPath(
    String directory, {
    bool dryRun = false,
  }) async {
    final normalized = p.normalize(directory);
    if (Platform.isWindows) {
      return _uninstallWindows(normalized, dryRun: dryRun);
    }
    if (Platform.isLinux || Platform.isMacOS) {
      return _uninstallPosix(normalized, dryRun: dryRun);
    }
    return PathInstallResult(
      success: false,
      alreadyPresent: false,
      directory: normalized,
      message: 'PATH removal is only supported on desktop platforms.',
    );
  }

  static Future<PathInstallResult> _installWindows(
    String dir, {
    required bool dryRun,
  }) async {
    if (dryRun) {
      return PathInstallResult(
        success: true,
        alreadyPresent: false,
        directory: dir,
        message: 'Dry-run: would add "$dir" to Windows HKCU User PATH.',
      );
    }
    const script = r'''
$target = $env:PKSCOPE_PATH_TARGET
if ([string]::IsNullOrWhiteSpace($target)) { exit 1 }
$target = $target.Trim().TrimEnd('\')
if ([string]::IsNullOrWhiteSpace($target)) { exit 1 }
$current = [Environment]::GetEnvironmentVariable('Path', 'User')
if ($null -eq $current) { $current = '' }
$parts = @($current -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
if ($parts | Where-Object { $_.TrimEnd('\') -ieq $target }) {
  Write-Output 'ALREADY_PRESENT'
  exit 0
}
$newPath = ($parts + $target) -join ';'
if ([string]::IsNullOrWhiteSpace($newPath)) { exit 1 }
[Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
Write-Output 'UPDATED'
''';
    final res = await Process.run(
      'powershell',
      ['-NoProfile', '-NonInteractive', '-Command', script],
      environment: {'PKSCOPE_PATH_TARGET': dir},
    );
    if (res.exitCode != 0) {
      return PathInstallResult(
        success: false,
        alreadyPresent: false,
        directory: dir,
        message: 'Failed to update Windows User PATH: ${res.stderr}',
      );
    }
    final out = res.stdout.toString().trim();
    final already = out.contains('ALREADY_PRESENT');
    return PathInstallResult(
      success: true,
      alreadyPresent: already,
      directory: dir,
      message: already
          ? '"$dir" is already in your Windows User PATH.'
          : 'Added "$dir" to your Windows User PATH. Open a new terminal to use "${AppIdentity.cliCommand}".',
    );
  }

  static Future<PathInstallResult> _uninstallWindows(
    String dir, {
    required bool dryRun,
  }) async {
    if (dryRun) {
      return PathInstallResult(
        success: true,
        alreadyPresent: false,
        directory: dir,
        message: 'Dry-run: would remove "$dir" from Windows HKCU User PATH.',
      );
    }
    const script = r'''
$target = $env:PKSCOPE_PATH_TARGET
if ([string]::IsNullOrWhiteSpace($target)) { exit 1 }
$target = $target.Trim().TrimEnd('\')
if ([string]::IsNullOrWhiteSpace($target)) { exit 1 }
$current = [Environment]::GetEnvironmentVariable('Path', 'User')
if ($null -eq $current) { $current = '' }
$parts = @($current -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and ($_.TrimEnd('\') -ine $target) })
$newPath = $parts -join ';'
[Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
''';
    final res = await Process.run(
      'powershell',
      ['-NoProfile', '-NonInteractive', '-Command', script],
      environment: {'PKSCOPE_PATH_TARGET': dir},
    );
    return PathInstallResult(
      success: res.exitCode == 0,
      alreadyPresent: false,
      directory: dir,
      message: res.exitCode == 0
          ? 'Removed "$dir" from Windows User PATH.'
          : 'Failed to remove "$dir" from Windows User PATH: ${res.stderr}',
    );
  }

  static Future<PathInstallResult> _installPosix(
    String dir, {
    required bool dryRun,
  }) async {
    final home = Platform.environment['HOME'] ?? '';
    final localBin = p.join(home, '.local', 'bin');
    final cliLink = p.join(localBin, AppIdentity.cliCommand);
    final tuiLink = p.join(localBin, AppIdentity.tuiCommand);
    if (dryRun) {
      return PathInstallResult(
        success: true,
        alreadyPresent: false,
        directory: localBin,
        message: 'Dry-run: would symlink binaries into $localBin.',
      );
    }

    Directory(localBin).createSync(recursive: true);
    for (final entry in {
      cliLink: p.join(dir, AppIdentity.cliCommand),
      tuiLink: p.join(dir, AppIdentity.tuiCommand),
    }.entries) {
      if (File(entry.value).existsSync()) {
        final link = Link(entry.key);
        if (link.existsSync()) link.deleteSync();
        link.createSync(entry.value);
      }
    }
    var profileUpdated = false;
    String? updatedProfileName;
    if (home.isNotEmpty) {
      if (Platform.isMacOS) {
        updatedProfileName = '~/.zshrc';
        profileUpdated = ensureShellProfileExportsLocalBin(
          profileFile: File(p.join(home, '.zshrc')),
          localBinDir: localBin,
          currentPathEnv: Platform.environment['PATH'],
        );
      } else if (Platform.isLinux) {
        final bashrc = File(p.join(home, '.bashrc'));
        final profile = File(p.join(home, '.profile'));
        final targetProfile = bashrc.existsSync() ? bashrc : profile;
        updatedProfileName = bashrc.existsSync() ? '~/.bashrc' : '~/.profile';
        profileUpdated = ensureShellProfileExportsLocalBin(
          profileFile: targetProfile,
          localBinDir: localBin,
          currentPathEnv: Platform.environment['PATH'],
        );
      }
    }
    return PathInstallResult(
      success: true,
      alreadyPresent: false,
      directory: localBin,
      message: profileUpdated
          ? 'Linked commands into "$localBin" and added it to $updatedProfileName PATH.'
          : 'Linked commands into "$localBin". Ensure "$localBin" is in your shell PATH.',
    );
  }

  /// Idempotently appends `export PATH="$HOME/.local/bin:$PATH"` to [profileFile]
  /// when [localBinDir] is missing from [currentPathEnv].
  static bool ensureShellProfileExportsLocalBin({
    required File profileFile,
    required String localBinDir,
    String? currentPathEnv,
  }) {
    final pathParts = (currentPathEnv ?? '')
        .split(':')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    if (pathParts.contains(localBinDir)) {
      return false;
    }

    const exportLine = r'export PATH="$HOME/.local/bin:$PATH"';
    const marker = '# Added by PKScope CLI';
    const legacyMarker = '# Added by PokéVault CLI';
    final existing = profileFile.existsSync() ? profileFile.readAsStringSync() : '';
    final hasActiveExport = existing.split('\n').any((rawLine) {
      final line = rawLine.trim();
      if (line == marker || line == legacyMarker) return true;
      if (line.isEmpty || line.startsWith('#')) return false;
      return line.contains(r'$HOME/.local/bin') || line.contains(localBinDir);
    });
    if (hasActiveExport) {
      return false;
    }

    profileFile.parent.createSync(recursive: true);
    final prefix = existing.isEmpty || existing.endsWith('\n') ? '' : '\n';
    profileFile.writeAsStringSync(
      '$existing$prefix$marker\n$exportLine\n',
    );
    return true;
  }

  static Future<PathInstallResult> _uninstallPosix(
    String dir, {
    required bool dryRun,
  }) async {
    final home = Platform.environment['HOME'] ?? '';
    final localBin = p.join(home, '.local', 'bin');
    if (dryRun) {
      return PathInstallResult(
        success: true,
        alreadyPresent: false,
        directory: localBin,
        message: 'Dry-run: would remove symlinks from $localBin.',
      );
    }
    for (final name in [AppIdentity.cliCommand, AppIdentity.tuiCommand]) {
      final link = Link(p.join(localBin, name));
      if (link.existsSync()) link.deleteSync();
    }
    return PathInstallResult(
      success: true,
      alreadyPresent: false,
      directory: localBin,
      message: 'Removed command symlinks from "$localBin".',
    );
  }
}
