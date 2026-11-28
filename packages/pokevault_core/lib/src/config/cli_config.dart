import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:universal_io/io.dart';
import '../identity/app_identity.dart';

/// Visual rendering profiles supported by the TUI.
enum TuiStyle {
  modern('modern'),
  purist('purist'),
  classic('classic'),
  highContrast('high-contrast');

  final String id;
  const TuiStyle(this.id);

  static TuiStyle fromId(String? value) {
    final normalized = (value ?? '').trim().toLowerCase();
    for (final style in TuiStyle.values) {
      if (style.id == normalized || style.name.toLowerCase() == normalized) {
        return style;
      }
    }
    return TuiStyle.modern;
  }
}

/// Detail-panel visual preview mode for the TUI.
enum TuiPixelArtMode {
  off('off'),
  emblem('emblem'),
  sprites('sprites');

  final String id;
  const TuiPixelArtMode(this.id);

  static TuiPixelArtMode fromId(String? value) {
    final normalized = (value ?? '').trim().toLowerCase();
    for (final mode in TuiPixelArtMode.values) {
      if (mode.id == normalized || mode.name.toLowerCase() == normalized) {
        return mode;
      }
    }
    return TuiPixelArtMode.emblem;
  }
}

/// Persistent CLI/TUI configuration stored alongside portable app data (`cli_config.json`).
class CliConfig {
  TuiStyle tuiStyle;
  bool tuiMouseEnabled;
  TuiPixelArtMode tuiPixelArtMode;
  bool defaultOutputJson;
  String uiLanguage;
  String pokemonLanguage;
  final Map<String, String> aliases;

  CliConfig({
    this.tuiStyle = TuiStyle.modern,
    this.tuiMouseEnabled = true,
    TuiPixelArtMode? tuiPixelArtMode,
    bool? tuiPixelArtEnabled,
    this.defaultOutputJson = false,
    this.uiLanguage = 'de',
    this.pokemonLanguage = 'auto',
    Map<String, String>? aliases,
  }) : tuiPixelArtMode =
           tuiPixelArtMode ??
           (tuiPixelArtEnabled == false
               ? TuiPixelArtMode.off
               : TuiPixelArtMode.emblem),
       aliases = Map<String, String>.from(aliases ?? const {});

  bool get tuiPixelArtEnabled => tuiPixelArtMode != TuiPixelArtMode.off;

  set tuiPixelArtEnabled(bool enabled) {
    tuiPixelArtMode = enabled
        ? (tuiPixelArtMode == TuiPixelArtMode.off
              ? TuiPixelArtMode.emblem
              : tuiPixelArtMode)
        : TuiPixelArtMode.off;
  }

  factory CliConfig.defaults() => CliConfig();

  factory CliConfig.fromJson(Map<String, dynamic> json) {
    final rawAliases = json['aliases'];
    final parsedAliases = <String, String>{};
    if (rawAliases is Map) {
      for (final entry in rawAliases.entries) {
        final k = entry.key.toString().trim();
        final v = entry.value.toString().trim();
        if (k.isNotEmpty && v.isNotEmpty) {
          parsedAliases[k] = v;
        }
      }
    }

    final rawMode = json['tuiPixelArtMode']?.toString();
    final legacyEnabled = json['tuiPixelArtEnabled'] as bool?;
    final resolvedMode = rawMode != null && rawMode.trim().isNotEmpty
        ? TuiPixelArtMode.fromId(rawMode)
        : (legacyEnabled == false
              ? TuiPixelArtMode.off
              : TuiPixelArtMode.emblem);

    return CliConfig(
      tuiStyle: TuiStyle.fromId(json['tuiStyle']?.toString()),
      tuiMouseEnabled: (json['tuiMouseEnabled'] as bool?) ?? true,
      tuiPixelArtMode: resolvedMode,
      defaultOutputJson: (json['defaultOutputJson'] as bool?) ?? false,
      uiLanguage: json['uiLanguage']?.toString() ?? 'de',
      pokemonLanguage: json['pokemonLanguage']?.toString() ?? 'auto',
      aliases: parsedAliases,
    );
  }

  Map<String, dynamic> toJson() => {
    'tuiStyle': tuiStyle.id,
    'tuiMouseEnabled': tuiMouseEnabled,
    'tuiPixelArtMode': tuiPixelArtMode.id,
    'tuiPixelArtEnabled': tuiPixelArtEnabled,
    'defaultOutputJson': defaultOutputJson,
    'uiLanguage': uiLanguage,
    'pokemonLanguage': pokemonLanguage,
    'aliases': Map<String, String>.from(aliases),
  };

  /// Adds or updates a command alias after checking for invalid syntax, built-in
  /// command collisions, duplicate definitions, and cyclic alias chains.
  void addAlias(
    String rawName,
    String rawExpansion,
    Set<String> builtInCommands, {
    bool overwrite = false,
  }) {
    final name = rawName.trim();
    final expansion = rawExpansion.trim();

    if (name.isEmpty || RegExp(r'\s').hasMatch(name)) {
      throw ArgumentError('Alias name must be a single non-empty token.');
    }
    if (expansion.isEmpty) {
      throw ArgumentError('Alias target command must not be empty.');
    }

    final lowerName = name.toLowerCase();
    final lowerBuiltIns = builtInCommands.map((e) => e.toLowerCase()).toSet();
    if (lowerBuiltIns.contains(lowerName)) {
      throw ArgumentError('Alias "$name" collides with a built-in command.');
    }

    final existingKey = aliases.keys
        .where((k) => k.toLowerCase() == lowerName)
        .firstOrNull;
    if (existingKey != null && !overwrite) {
      throw StateError('Alias "$existingKey" already exists.');
    }

    final tokens = splitCommandTokens(expansion);
    if (tokens.isEmpty) {
      throw ArgumentError('Alias target command must not be empty.');
    }

    // Detect direct or transitive cycles against existing aliases
    final simulated = Map<String, String>.from(aliases);
    if (existingKey != null && existingKey != name) {
      simulated.remove(existingKey);
    }
    simulated[name] = expansion;
    if (_hasAliasCycle(name, simulated)) {
      throw ArgumentError('Alias "$name" creates a cyclic alias reference.');
    }

    if (existingKey != null && existingKey != name) {
      aliases.remove(existingKey);
    }
    aliases[name] = expansion;
  }

  bool removeAlias(String name) {
    final lower = name.trim().toLowerCase();
    final match = aliases.keys
        .where((k) => k.toLowerCase() == lower)
        .firstOrNull;
    if (match == null) return false;
    aliases.remove(match);
    return true;
  }

  /// Expands leading alias tokens recursively (up to a safe depth) while
  /// preserving all user-supplied trailing arguments and flags.
  List<String> resolveCommandArgs(List<String> rawArgs) {
    if (rawArgs.isEmpty) return const [];
    var current = List<String>.from(rawArgs);
    final visited = <String>{};

    for (var depth = 0; depth < 8 && current.isNotEmpty; depth++) {
      final head = current.first;
      if (head.startsWith('-')) break;

      final matchKey = aliases.keys
          .where((k) => k.toLowerCase() == head.toLowerCase())
          .firstOrNull;
      if (matchKey == null) break;
      if (!visited.add(matchKey.toLowerCase())) break;

      final expandedTokens = splitCommandTokens(aliases[matchKey]!);
      if (expandedTokens.isEmpty) break;
      current = [...expandedTokens, ...current.sublist(1)];
    }
    return current;
  }

  static bool _hasAliasCycle(String startKey, Map<String, String> map) {
    var cursor = startKey.toLowerCase();
    final seen = <String>{cursor};
    for (var i = 0; i < 16; i++) {
      final entry = map.entries
          .where((e) => e.key.toLowerCase() == cursor)
          .firstOrNull;
      if (entry == null) return false;
      final tokens = splitCommandTokens(entry.value);
      if (tokens.isEmpty) return false;
      final next = tokens.first.toLowerCase();
      if (!seen.add(next)) return true;
      cursor = next;
    }
    return true;
  }

  /// Splits a shell command line into tokens respecting single/double quotes.
  static List<String> splitCommandTokens(String input) {
    final tokens = <String>[];
    final current = StringBuffer();
    String? quoteChar;
    var escaping = false;
    var hasToken = false;

    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (escaping) {
        current.write(ch);
        escaping = false;
        hasToken = true;
        continue;
      }
      if (ch == r'\' && quoteChar != "'") {
        escaping = true;
        hasToken = true;
        continue;
      }
      if (quoteChar != null) {
        if (ch == quoteChar) {
          quoteChar = null;
        } else {
          current.write(ch);
        }
        hasToken = true;
        continue;
      }
      if (ch == '"' || ch == "'") {
        quoteChar = ch;
        hasToken = true;
        continue;
      }
      if (RegExp(r'\s').hasMatch(ch)) {
        if (hasToken) {
          tokens.add(current.toString());
          current.clear();
          hasToken = false;
        }
        continue;
      }
      current.write(ch);
      hasToken = true;
    }
    if (hasToken) {
      tokens.add(current.toString());
    }
    return tokens;
  }

  static File configFileForDir(String databaseDirectory) =>
      File(p.join(databaseDirectory, AppIdentity.configFileName));

  static Future<CliConfig> loadFromDirectory(String databaseDirectory) async {
    final file = configFileForDir(databaseDirectory);
    if (!file.existsSync()) {
      return CliConfig.defaults();
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        return CliConfig.fromJson(decoded);
      }
      if (decoded is Map) {
        return CliConfig.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return CliConfig.defaults();
  }

  Future<void> saveToDirectory(String databaseDirectory) async {
    final dir = Directory(databaseDirectory);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final file = configFileForDir(databaseDirectory);
    const encoder = JsonEncoder.withIndent('  ');
    await file.writeAsString('${encoder.convert(toJson())}\n');
  }
}
