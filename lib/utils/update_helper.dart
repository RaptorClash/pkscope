import 'dart:convert';
import 'package:universal_io/io.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';

/// Encapsulates metadata and download URLs for an application release.
class UpdateInfo {
  /// Git tag or version string (e.g. 'v1.4.0').
  final String version;

  /// Human-readable release title.
  final String title;

  /// Markdown release notes and changelog text.
  final String releaseNotes;

  /// Direct HTTP download URL for the target platform binary.
  final String downloadUrl;

  /// File extension of the release asset (e.g. '.apk', '.zip', '.appimage').
  final String extension;

  /// ISO-8601 publication timestamp reported by GitHub Releases.
  final String publishedAt;

  /// Whether this GitHub release is marked as a pre-release.
  final bool isPrerelease;

  /// Creates an [UpdateInfo] container.
  UpdateInfo({
    required this.version,
    required this.title,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.extension,
    this.publishedAt = '',
    this.isPrerelease = false,
  });
}

/// Checks for updates against GitHub Releases, downloads installers, and executes updates.
class UpdateHelper {
  static const String _repoOwner = 'RaptorClash';
  static const String _repoName = 'pkscope';

  @visibleForTesting
  static HttpClient Function()? httpClientFactoryForTesting;

  @visibleForTesting
  static Future<Directory> Function()? tempDirProviderForTesting;

  @visibleForTesting
  static Duration? retryDelayForTesting;

  @visibleForTesting
  static void resetForTesting() {
    httpClientFactoryForTesting = null;
    tempDirProviderForTesting = null;
    retryDelayForTesting = null;
  }

  /// Returns `true` for non-app rolling release tags (such as `data-latest`)
  /// that must never be offered as an app binary update or downgrade.
  static bool isIgnoredReleaseTag(String tagName) =>
      tagName.trim().toLowerCase() == 'data-latest';

  /// Selects the matching GUI installer/package asset for the target platform,
  /// ignoring headless CLI/TUI archives (`*_CLI_TUI_*`) and foreign OS builds.
  @visibleForTesting
  static ({String downloadUrl, String extension})? selectReleaseAsset(
    List<dynamic> assets, {
    String? platformOverride,
  }) {
    final platform = platformOverride?.trim().toLowerCase() ??
        (Platform.isAndroid
            ? 'android'
            : Platform.isWindows
                ? 'windows'
                : Platform.isLinux
                    ? 'linux'
                    : '');
    if (platform.isEmpty) return null;

    final candidates = <({String lowerName, String url})>[];
    for (final raw in assets) {
      if (raw is! Map) continue;
      final name = raw['name']?.toString().trim() ?? '';
      final url = raw['browser_download_url']?.toString().trim() ?? '';
      if (name.isEmpty || url.isEmpty) continue;
      final lowerName = name.toLowerCase();
      if (lowerName.contains('cli_tui') ||
          lowerName.contains('cli-tui') ||
          lowerName.contains('headless')) {
        continue;
      }
      candidates.add((lowerName: lowerName, url: url));
    }

    if (platform == 'android') {
      for (final asset in candidates) {
        if (asset.lowerName.endsWith('.apk')) {
          return (downloadUrl: asset.url, extension: '.apk');
        }
      }
      return null;
    }

    if (platform == 'windows') {
      ({String downloadUrl, String extension})? fallback;
      for (final asset in candidates) {
        final name = asset.lowerName;
        if (name.contains('linux') ||
            name.endsWith('.appimage') ||
            name.endsWith('.tar.gz') ||
            name.endsWith('.apk')) {
          continue;
        }
        String? ext;
        if (name.endsWith('.zip')) {
          ext = '.zip';
        } else if (name.endsWith('.exe')) {
          ext = '.exe';
        } else if (name.endsWith('.msix')) {
          ext = '.msix';
        }
        if (ext == null) continue;
        if (name.contains('windows')) {
          return (downloadUrl: asset.url, extension: ext);
        }
        fallback ??= (downloadUrl: asset.url, extension: ext);
      }
      return fallback;
    }

    if (platform == 'linux') {
      ({String downloadUrl, String extension})? tarGzFallback;
      for (final asset in candidates) {
        final name = asset.lowerName;
        if (name.contains('windows') ||
            name.endsWith('.apk') ||
            name.endsWith('.exe') ||
            name.endsWith('.msix') ||
            name.endsWith('.zip')) {
          continue;
        }
        if (name.endsWith('.appimage')) {
          return (downloadUrl: asset.url, extension: '.appimage');
        }
        if (name.endsWith('.tar.gz')) {
          tarGzFallback ??= (downloadUrl: asset.url, extension: '.tar.gz');
        }
      }
      return tarGzFallback;
    }

    return null;
  }

  /// Fetches all GitHub releases and matches available assets for the current platform.
  static Future<List<UpdateInfo>> getAllReleases() async {
    if (kIsWeb) return [];
    try {
      final response = await http.get(
        Uri.parse(
          'https://api.github.com/repos/$_repoOwner/$_repoName/releases',
        ),
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        List<UpdateInfo> releases = [];

        for (var release in data) {
          String tagName = release['tag_name'] ?? '';
          if (isIgnoredReleaseTag(tagName)) continue;
          final selected = selectReleaseAsset(release['assets'] ?? const []);
          if (selected != null) {
            releases.add(
              UpdateInfo(
                version: tagName,
                title: release['name'] ?? tagName,
                releaseNotes: release['body'] ?? '',
                downloadUrl: selected.downloadUrl,
                extension: selected.extension,
                publishedAt: release['published_at']?.toString() ?? '',
                isPrerelease: release['prerelease'] == true,
              ),
            );
          }
        }
        return releases;
      }
    } catch (e) {
      debugPrint('Error fetching all releases: $e');
    }
    return [];
  }

  /// Checks GitHub for the latest release and compares semantic versions to detect updates.
  static Future<UpdateInfo?> checkForUpdate() async {
    if (kIsWeb) return null;
    try {
      final response = await http.get(
        Uri.parse(
          'https://api.github.com/repos/$_repoOwner/$_repoName/releases/latest',
        ),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        String tagName = data['tag_name'] ?? '';
        if (isIgnoredReleaseTag(tagName)) return null;
        String latestVersion = tagName.replaceAll(RegExp(r'[^0-9.]'), '');

        PackageInfo packageInfo = await PackageInfo.fromPlatform();
        String currentVersion = packageInfo.version;

        if (_isNewerVersion(currentVersion, latestVersion)) {
          final selected = selectReleaseAsset(data['assets'] ?? const []);
          if (selected != null) {
            return UpdateInfo(
              version: tagName,
              title: data['name'] ?? tagName,
              releaseNotes: data['body'] ?? '',
              downloadUrl: selected.downloadUrl,
              extension: selected.extension,
              publishedAt: data['published_at']?.toString() ?? '',
              isPrerelease: data['prerelease'] == true,
            );
          }
        }
      }
    } catch (e) {
      debugPrint('Update check failed: $e');
    }
    return null;
  }

  static bool _isNewerVersion(String current, String latest) {
    String c = current.split('+')[0];
    String l = latest.split('+')[0];

    List<int> currentParts = c
        .split('.')
        .map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    List<int> latestParts = l
        .split('.')
        .map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();

    for (int i = 0; i < 3; i++) {
      int curr = i < currentParts.length ? currentParts[i] : 0;
      int lat = i < latestParts.length ? latestParts[i] : 0;
      if (lat > curr) return true;
      if (lat < curr) return false;
    }
    return false;
  }

  /// Downloads the release artifact from [url] with retry logic and progress reporting.
  static Future<String> downloadOnly(
    String url,
    String version,
    String extension,
    Function(double) onProgress,
  ) async {
    if (kIsWeb) throw Exception("Nicht im Web unterstützt");

    int maxRetries = 3;
    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      HttpClient? client;
      IOSink? sink;
      File? partialFile;
      bool completed = false;
      bool shouldRetry = false;
      try {
        client = httpClientFactoryForTesting?.call() ?? HttpClient();
        var request = await client.getUrl(Uri.parse(url));
        var response = await request.close();

        if (response.statusCode == 200) {
          Directory tempDir =
              await (tempDirProviderForTesting?.call() ??
                  getTemporaryDirectory());
          String savePath = '';

          if (Platform.isAndroid && extension == '.apk') {
            Directory downloadDir = Directory('/storage/emulated/0/Download');
            if (await downloadDir.exists()) {
              savePath = '${downloadDir.path}/PKScope_$version$extension';
            } else {
              savePath = '${tempDir.path}/PKScope_$version$extension';
            }
          } else {
            savePath = '${tempDir.path}/PKScope_$version$extension';
          }

          File file = File(savePath);
          partialFile = file;
          sink = file.openWrite();
          int downloaded = 0;
          int contentLength = response.contentLength;

          await for (var chunk in response) {
            sink.add(chunk);
            downloaded += chunk.length;
            if (contentLength > 0) {
              onProgress(downloaded / contentLength);
            }
          }

          await sink.flush();
          await sink.close();
          sink = null;
          completed = true;
          return savePath;
        } else {
          throw Exception('HTTP Status Code: ${response.statusCode}');
        }
      } catch (e) {
        debugPrint('Download attempt $attempt failed: $e');
        if (attempt == maxRetries) {
          throw Exception("Fehler nach $maxRetries Versuchen: $e");
        }
        shouldRetry = true;
      } finally {
        if (sink != null) {
          try {
            await sink.close();
          } catch (_) {}
        }
        client?.close(force: !completed);
        if (!completed && partialFile != null) {
          try {
            if (await partialFile.exists()) {
              await partialFile.delete();
            }
          } catch (_) {}
        }
      }
      if (shouldRetry) {
        await Future.delayed(
          retryDelayForTesting ?? const Duration(seconds: 2),
        );
      }
    }
    throw Exception('Download fehlgeschlagen.');
  }

  /// Downloads the update artifact and triggers the OS installer or self-extraction script.
  static Future<void> downloadAndInstallUpdate(
    String url,
    String version,
    String extension,
    Function(double) onProgress,
  ) async {
    if (kIsWeb) return;

    String savePath = await downloadOnly(url, version, extension, onProgress);
    if (Platform.isWindows && extension.toLowerCase() == '.zip') {
      await _installWindowsUpdate(savePath);
    } else if (Platform.isLinux && extension.toLowerCase() == '.appimage') {
      await _installLinuxUpdate(savePath);
    } else {
      await OpenFilex.open(savePath);
    }
  }

  /// Builds the Windows self-updating batch script that extracts [zipPath] into
  /// [appDir], detects rebranded root executables (`PKScope.exe` ↔ `PokeVault.exe`),
  /// removes stale binaries when switching names, and launches the updated binary.
  @visibleForTesting
  static String buildWindowsUpdateBatchScript({
    required String zipPath,
    required String appDir,
    required String currentExePath,
    required String vbsPath,
    String? targetExeFilePath,
  }) {
    String normalizeWin(String path) => path.replaceAll('/', '\\');
    String escapePsSingleQuote(String value) => value.replaceAll("'", "''");

    final zipW = normalizeWin(zipPath);
    final appW = normalizeWin(appDir);
    final exeW = normalizeWin(currentExePath);
    final vbsW = normalizeWin(vbsPath);

    final lastSep = vbsW.lastIndexOf('\\');
    final fallbackTempDir = lastSep >= 0 ? vbsW.substring(0, lastSep) : '.';
    final targetFileW = normalizeWin(
      (targetExeFilePath != null && targetExeFilePath.trim().isNotEmpty)
          ? targetExeFilePath
          : '$fallbackTempDir\\update_pkscope_target.txt',
    );

    final zipPs = escapePsSingleQuote(zipW);
    final appPs = escapePsSingleQuote(appW);
    final exePs = escapePsSingleQuote(exeW);
    final targetFilePs = escapePsSingleQuote(targetFileW);

    final psScript = [
      'try {',
      'Add-Type -AssemblyName System.IO.Compression.FileSystem;',
      "\$zip = [System.IO.Compression.ZipFile]::OpenRead('$zipPs');",
      'try {',
      r"$rootExes = @($zip.Entries | Where-Object { $_.FullName -notmatch '[/\\]' -and $_.FullName -match '\.exe$' } | ForEach-Object { $_.FullName })",
      r'} finally { $zip.Dispose() };',
      "Expand-Archive -LiteralPath '$zipPs' -DestinationPath '$appPs' -Force;",
      r"$hasPk = $rootExes -contains 'PKScope.exe';",
      r"$hasPv = $rootExes -contains 'PokeVault.exe';",
      "\$nextExe = '$exePs';",
      'if (\$hasPk) {',
      "  \$nextExe = Join-Path '$appPs' 'PKScope.exe';",
      '  if (-not \$hasPv) {',
      "    \$stale = Join-Path '$appPs' 'PokeVault.exe';",
      '    if (Test-Path -LiteralPath \$stale) { Remove-Item -LiteralPath \$stale -Force -ErrorAction SilentlyContinue }',
      '  }',
      '} elseif (\$hasPv) {',
      "  \$nextExe = Join-Path '$appPs' 'PokeVault.exe';",
      '  if (-not \$hasPk) {',
      "    \$stale = Join-Path '$appPs' 'PKScope.exe';",
      '    if (Test-Path -LiteralPath \$stale) { Remove-Item -LiteralPath \$stale -Force -ErrorAction SilentlyContinue }',
      '  }',
      '};',
      "[System.IO.File]::WriteAllText('$targetFilePs', \$nextExe, [System.Text.Encoding]::Default)",
      '} catch { exit 1 }',
    ].join(' ');

    return '''
@echo off
set RETRIES=0
set "TARGET_EXE=$exeW"
:Extract
timeout /t 2 /nobreak > NUL
powershell -NoProfile -Command "$psScript" > NUL 2>&1
if %errorlevel% equ 0 goto Success
set /a RETRIES+=1
if %RETRIES% lss 5 goto Extract
:Success
if exist "$targetFileW" (
  for /f "usebackq delims=" %%I in ("$targetFileW") do set "TARGET_EXE=%%I"
  del "$targetFileW" > NUL 2>&1
)
start "" "%TARGET_EXE%"
del "$zipW" > NUL 2>&1
del "$vbsW" > NUL 2>&1
del "%~f0"
''';
  }

  static Future<void> _installWindowsUpdate(String zipPath) async {
    String exePath = Platform.resolvedExecutable;
    String appDir = File(exePath).parent.path;

    Directory tempDir = await getTemporaryDirectory();
    String batPath = '${tempDir.path}\\update_pkscope.bat';
    String vbsPath = '${tempDir.path}\\run_hidden.vbs';
    String targetExeFilePath = '${tempDir.path}\\update_pkscope_target.txt';

    String batContent = buildWindowsUpdateBatchScript(
      zipPath: zipPath,
      appDir: appDir,
      currentExePath: exePath,
      vbsPath: vbsPath,
      targetExeFilePath: targetExeFilePath,
    );

    File batFile = File(batPath);
    await batFile.writeAsString(batContent);

    String vbsContent =
        '''
Set WshShell = CreateObject("WScript.Shell")
WshShell.Run chr(34) & "$batPath" & chr(34), 0, False
Set WshShell = Nothing
''';

    File vbsFile = File(vbsPath);
    await vbsFile.writeAsString(vbsContent);

    await Process.start('wscript', [vbsPath], mode: ProcessStartMode.detached);
    exit(0);
  }

  static Future<void> _installLinuxUpdate(
    String newFilePath,
  ) async {
    String currentExe = Platform.resolvedExecutable;
    Directory tempDir = await getTemporaryDirectory();
    String shPath = '${tempDir.path}/update_pkscope.sh';

    await Process.run('chmod', ['+x', newFilePath]);

    String appImagePath = Platform.environment['APPIMAGE'] ?? currentExe;

    String shContent =
        '''
#!/bin/sh
sleep 1
cp -f "$newFilePath" "$appImagePath"
chmod +x "$appImagePath"
rm -f "$newFilePath"
nohup "$appImagePath" >/dev/null 2>&1 &
rm -f "$shPath"
''';

    File shFile = File(shPath);
    await shFile.writeAsString(shContent);
    await Process.run('chmod', ['+x', shPath]);

    await Process.start('sh', [shPath], mode: ProcessStartMode.detached);
    exit(0);
  }

  /// Filters the release notes by language.
  /// If the release notes contain language-specific sections (e.g. `## 🇬🇧 English`, `## 🇩🇪 Deutsch`),
  /// only the section matching [targetLang] is shown.
  /// If [targetLang] is not found, it falls back to 'en' (English).
  /// If neither is found or no language headers exist, the original notes are returned.
  static String filterReleaseNotes(String notes, String targetLang) {
    if (notes.trim().isEmpty) return notes;

    var normalizedNotes = notes.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    normalizedNotes = normalizedNotes.replaceAllMapped(
      RegExp(
        r'<\s*summary([^>]*)>([\s\S]*?)<\s*/\s*summary\s*>',
        caseSensitive: false,
      ),
      (m) {
        final attrs = m.group(1) ?? '';
        final inner = (m.group(2) ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
        return '<summary$attrs>$inner</summary>';
      },
    );

    final lines = normalizedNotes.split('\n');
    final headerRegex = RegExp(r'^\s*(#{1,6})\s+(.+)$');
    final summaryRegex = RegExp(
      r'<\s*summary[^>]*>(.*?)<\s*/\s*summary\s*>',
      caseSensitive: false,
    );

    // First pass: find all language headers and determine language header level
    int? langHeaderLevel;
    final List<int> langHeaderIndices = [];
    final List<String> langHeaderLangs = [];
    final List<bool> langHeaderIsDetails = [];

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final headerMatch = headerRegex.firstMatch(line);
      final summaryMatch = summaryRegex.firstMatch(line);

      String? title;
      int level = 2;
      bool isDetails = false;

      if (headerMatch != null) {
        level = headerMatch.group(1)!.length;
        title = headerMatch.group(2)!.trim();
      } else if (summaryMatch != null) {
        title = summaryMatch.group(1)!.replaceAll(RegExp(r'<[^>]+>'), '').trim();
        isDetails = true;
      }

      if (title != null) {
        final lang = _detectLanguage(title);

        if (lang != null) {
          if (langHeaderLevel == null) {
            langHeaderLevel = level;
            langHeaderIndices.add(i);
            langHeaderLangs.add(lang);
            langHeaderIsDetails.add(isDetails);
          } else if (level <= langHeaderLevel) {
            langHeaderIndices.add(i);
            langHeaderLangs.add(lang);
            langHeaderIsDetails.add(isDetails);
          }
        }
      }
    }

    // If no language headers were found, return normalized markdown directly
    if (langHeaderIndices.isEmpty) {
      return _normalizeInlineHtmlToMarkdown(normalizedNotes);
    }

    // Preamble: lines before the first language header
    var preambleLines = lines.sublist(0, langHeaderIndices.first);
    while (preambleLines.isNotEmpty &&
        (preambleLines.last.trim().isEmpty ||
            RegExp(r'<\s*details[^>]*>', caseSensitive: false).hasMatch(preambleLines.last.trim()))) {
      preambleLines = preambleLines.sublist(0, preambleLines.length - 1);
    }
    final preamble = preambleLines.join('\n').trim();

    // Parse sections
    final Map<String, String> sections = {};
    String? commonFooter;

    for (int k = 0; k < langHeaderIndices.length; k++) {
      final startIndex = langHeaderIndices[k];
      final currentLang = langHeaderLangs[k];
      final isDetailsBlock = langHeaderIsDetails[k];
      int endIndex = lines.length;

      if (k + 1 < langHeaderIndices.length) {
        endIndex = langHeaderIndices[k + 1];
      } else if (isDetailsBlock) {
        // Collapsible <details> block ends at its closing </details> tag;
        // anything after it (e.g. Full Changelog) is the shared footer.
        for (int j = startIndex + 1; j < lines.length; j++) {
          if (RegExp(r'<\s*/\s*details\s*>', caseSensitive: false).hasMatch(lines[j])) {
            endIndex = j;
            final afterDetails = lines.sublist(j + 1).join('\n').trim();
            if (afterDetails.isNotEmpty) {
              commonFooter = afterDetails;
            }
            break;
          }
        }
      } else {
        // Last markdown-heading language section: check if there's a common footer after it
        for (int j = startIndex + 1; j < lines.length; j++) {
          final line = lines[j];
          final match = headerRegex.firstMatch(line);
          final isFooterHeader =
              match != null && match.group(1)!.length <= langHeaderLevel!;
          final isGithubChangelog =
              line.trim().startsWith('**Full Changelog**:');
          if (isFooterHeader || isGithubChangelog) {
            endIndex = j;
            commonFooter = lines.sublist(j).join('\n').trim();
            break;
          }
        }
      }

      var sectionLines = lines.sublist(startIndex, endIndex);
      // Remove trailing details closing tags, horizontal rules / dividers and empty lines
      while (sectionLines.isNotEmpty &&
          (sectionLines.last.trim().isEmpty ||
              RegExp(r'^[-*_]{3,}$').hasMatch(sectionLines.last.trim()) ||
              RegExp(r'<\s*/\s*details\s*>', caseSensitive: false).hasMatch(sectionLines.last.trim()) ||
              RegExp(r'<\s*details[^>]*>', caseSensitive: false).hasMatch(sectionLines.last.trim()))) {
        sectionLines = sectionLines.sublist(0, sectionLines.length - 1);
      }
      // Remove leading details/summary opening tags
      while (sectionLines.isNotEmpty &&
          (sectionLines.first.trim().isEmpty ||
              RegExp(r'<\s*/?\s*(?:details|summary)[^>]*>', caseSensitive: false).hasMatch(sectionLines.first.trim()))) {
        sectionLines = sectionLines.sublist(1);
      }
      var sectionText = sectionLines.join('\n').trim();
      sectionText = sectionText.replaceAll(RegExp(r'</?(?:details|summary)[^>]*>', caseSensitive: false), '').trim();
      sections[currentLang] = sectionText;
    }

    // Select the best matching section:
    // 1. Target language exact (e.g. 'zh-hans', 'de') or base code ('de' for 'de_DE')
    // 2. Bare 'zh' falls back to 'zh-hans' then 'zh-hant'
    // 3. English ('en')
    // 4. First available language section
    String selectedSection = '';
    final normalizedTarget = targetLang.toLowerCase().trim().replaceAll('_', '-');
    final cleanTarget = normalizedTarget.split('-').first;

    if (sections.containsKey(normalizedTarget)) {
      selectedSection = sections[normalizedTarget]!;
    } else if (sections.containsKey(cleanTarget)) {
      selectedSection = sections[cleanTarget]!;
    } else if (cleanTarget == 'zh' && sections.containsKey('zh-hans')) {
      selectedSection = sections['zh-hans']!;
    } else if (cleanTarget == 'zh' && sections.containsKey('zh-hant')) {
      selectedSection = sections['zh-hant']!;
    } else if (sections.containsKey('en')) {
      selectedSection = sections['en']!;
    } else if (sections.isNotEmpty) {
      selectedSection = sections.values.first;
    }

    // Build final output
    final parts = <String>[];
    if (preamble.isNotEmpty) {
      parts.add(preamble);
    }
    if (selectedSection.isNotEmpty) {
      parts.add(selectedSection);
    }
    if (commonFooter != null && commonFooter.isNotEmpty) {
      parts.add(commonFooter);
    }

    return _normalizeInlineHtmlToMarkdown(parts.join('\n\n'));
  }

  /// Converts common GitHub inline HTML tags (`<br>`, `<b>`, `<strong>`, `<i>`, `<em>`, `<code>`)
  /// into standard Markdown and removes stray `<details>`/`<summary>` wrapper tags.
  static String _normalizeInlineHtmlToMarkdown(String text) {
    return text
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAllMapped(
          RegExp(
            r'<(?:b|strong)\b[^>]*>(.*?)</(?:b|strong)>',
            caseSensitive: false,
            dotAll: true,
          ),
          (m) => '**${m.group(1)!.trim()}**',
        )
        .replaceAllMapped(
          RegExp(
            r'<(?:i|em)\b[^>]*>(.*?)</(?:i|em)>',
            caseSensitive: false,
            dotAll: true,
          ),
          (m) => '*${m.group(1)!.trim()}*',
        )
        .replaceAllMapped(
          RegExp(
            r'<code\b[^>]*>(.*?)</code>',
            caseSensitive: false,
            dotAll: true,
          ),
          (m) => '`${m.group(1)!.trim()}`',
        )
        .replaceAll(
          RegExp(r'</?(?:details|summary)[^>]*>', caseSensitive: false),
          '',
        );
  }

  static bool _hasLangTag(String title, String code) {
    final lower = title.toLowerCase().trim();
    if (lower == code) return true;
    if (RegExp(r'[\[\(\{]' + code + r'[\]\)\}]').hasMatch(lower)) return true;
    if (RegExp(r'^' + code + r'\s*[:\-\–\|\/]').hasMatch(lower)) return true;
    if (RegExp(r'[:\-\–\|\/]\s*' + code + r'$').hasMatch(lower)) return true;
    if (RegExp(r'^' + code + r'\s+').hasMatch(lower)) return true;
    return false;
  }

  static String? _detectLanguage(String title) {
    final lower = title.toLowerCase();

    // German
    if (title.contains('🇩🇪') ||
        title.contains('🇦🇹') ||
        title.contains('🇨🇭') ||
        lower.contains('deutsch') ||
        lower.contains('german') ||
        _hasLangTag(title, 'de')) {
      return 'de';
    }

    // English
    if (title.contains('🇬🇧') ||
        title.contains('🇺🇸') ||
        lower.contains('english') ||
        lower.contains('englisch') ||
        _hasLangTag(title, 'en')) {
      return 'en';
    }

    // Spanish
    if (title.contains('🇪🇸') ||
        title.contains('🇲🇽') ||
        lower.contains('español') ||
        lower.contains('espanol') ||
        lower.contains('spanish') ||
        lower.contains('spanisch') ||
        _hasLangTag(title, 'es')) {
      return 'es';
    }

    // French
    if (title.contains('🇫🇷') ||
        lower.contains('français') ||
        lower.contains('francais') ||
        lower.contains('french') ||
        lower.contains('französisch') ||
        _hasLangTag(title, 'fr')) {
      return 'fr';
    }

    // Italian
    if (title.contains('🇮🇹') ||
        lower.contains('italiano') ||
        lower.contains('italian') ||
        lower.contains('italienisch') ||
        _hasLangTag(title, 'it')) {
      return 'it';
    }

    // Japanese
    if (title.contains('🇯🇵') ||
        lower.contains('japanese') ||
        lower.contains('japanisch') ||
        title.contains('日本語') ||
        _hasLangTag(title, 'ja')) {
      return 'ja';
    }

    // Korean
    if (title.contains('🇰🇷') ||
        lower.contains('korean') ||
        lower.contains('koreanisch') ||
        title.contains('한국어') ||
        _hasLangTag(title, 'ko')) {
      return 'ko';
    }

    // Traditional Chinese (check before generic/simplified Chinese)
    if (title.contains('🇹🇼') ||
        title.contains('🇭🇰') ||
        title.contains('繁體中文') ||
        title.contains('繁体中文') ||
        lower.contains('traditional chinese') ||
        _hasLangTag(title, 'zh-hant') ||
        _hasLangTag(title, 'zh_hant')) {
      return 'zh-hant';
    }

    // Simplified Chinese
    if (title.contains('🇨🇳') ||
        title.contains('简体中文') ||
        lower.contains('simplified chinese') ||
        lower.contains('chinese') ||
        lower.contains('chinesisch') ||
        title.contains('中文') ||
        _hasLangTag(title, 'zh-hans') ||
        _hasLangTag(title, 'zh_hans') ||
        _hasLangTag(title, 'zh')) {
      return 'zh-hans';
    }

    // Portuguese
    if (title.contains('🇵🇹') ||
        title.contains('🇧🇷') ||
        lower.contains('português') ||
        lower.contains('portugues') ||
        lower.contains('portuguese') ||
        lower.contains('portugiesisch') ||
        _hasLangTag(title, 'pt')) {
      return 'pt';
    }

    // Dutch
    if (title.contains('🇳🇱') ||
        lower.contains('nederlands') ||
        lower.contains('dutch') ||
        lower.contains('niederländisch') ||
        _hasLangTag(title, 'nl')) {
      return 'nl';
    }

    // Polish
    if (title.contains('🇵🇱') ||
        lower.contains('polski') ||
        lower.contains('polish') ||
        lower.contains('polnisch') ||
        _hasLangTag(title, 'pl')) {
      return 'pl';
    }

    // Russian
    if (title.contains('🇷🇺') ||
        lower.contains('русский') ||
        lower.contains('russian') ||
        lower.contains('russisch') ||
        _hasLangTag(title, 'ru')) {
      return 'ru';
    }

    return null;
  }
}
