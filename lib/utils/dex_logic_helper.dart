import 'package:flutter/foundation.dart';
import 'package:pkscope_core/models.dart' as core;
import '../models/pokemon.dart';
import '../models/user_dex.dart';
import '../models/dex_view_models.dart';
import '../i18n/strings.g.dart';
import 'isolate_translator.dart';
import 'notification_helper.dart';
import '../services/database_service.dart';
import '../services/shiny_lock_service.dart';
import 'box_sequence_manager.dart';
import 'dex_box_packer.dart';
import 'dex_entry_builder.dart';
export 'dex_box_packer.dart';
export 'dex_entry_builder.dart';

/// Progress metrics calculated specifically for tracker progress display.
class TrackerDexProgress {
  final int caughtCount;
  final int totalCount;
  final double percent;

  const TrackerDexProgress({
    required this.caughtCount,
    required this.totalCount,
    required this.percent,
  });
}

class _StatusLookup {
  final Set<String> exactIds = <String>{};
  final Set<String> underscorePrefixes = <String>{};
  final Set<String> instanceBaseIds = <String>{};

  _StatusLookup.fromIds(Iterable<String> ids) {
    for (final id in ids) {
      exactIds.add(id);
      final underscoreIdx = id.indexOf('_');
      if (underscoreIdx != -1) {
        underscorePrefixes.add(id.substring(0, underscoreIdx));
      }
      final instanceIdx = id.indexOf('__');
      if (instanceIdx != -1) {
        instanceBaseIds.add(id.substring(0, instanceIdx));
      }
    }
  }

  bool contains(String id) => exactIds.contains(id);

  bool matchesExactOrUnderscorePrefix(String prefix) =>
      exactIds.contains(prefix) || underscorePrefixes.contains(prefix);

  bool hasInstanceWithPrefix(String prefix) => instanceBaseIds.contains(prefix);
}

/// Precomputed O(1) lookup index for a [UserDex]'s caught, shiny, alpha,
/// ignored, and custom-box primary-instance state.
///
/// Build once per frame/rebuild via [DexStatusIndex.fromDex] and pass to
/// [DexLogicHelper] status checks to avoid repeated O(N × M) list scans.
class DexStatusIndex {
  final _StatusLookup _caught;
  final _StatusLookup _shiny;
  final _StatusLookup _alpha;
  final Set<String> _ignoredExact;
  final Set<String> _ignoredCanonical;
  final Map<String, String> _firstCustomInstanceByExactBase;
  final Map<String, String> _firstCustomInstanceByCanonicalRaw;
  final bool _hasCustomBoxes;

  DexStatusIndex._({
    required this._caught,
    required this._shiny,
    required this._alpha,
    required this._ignoredExact,
    required this._ignoredCanonical,
    required this._firstCustomInstanceByExactBase,
    required this._firstCustomInstanceByCanonicalRaw,
    required this._hasCustomBoxes,
  });

  /// Builds an index in a single O(M) pass over [dex]'s status lists and custom boxes.
  factory DexStatusIndex.fromDex(UserDex dex) {
    final ignoredExact = <String>{};
    final ignoredCanonical = <String>{};
    for (final id in dex.ignoredIds) {
      ignoredExact.add(id);
      ignoredCanonical.add(DexLogicHelper.normalizeCanonicalId(id));
    }

    final firstByExactBase = <String, String>{};
    final firstByCanonicalRaw = <String, String>{};
    final hasCustomBoxes = dex.customBoxes.isNotEmpty;
    if (hasCustomBoxes) {
      for (final box in dex.customBoxes) {
        for (final id in box.pokemonIds) {
          if (DexLogicHelper.isPlaceholder(id)) continue;
          final base = DexLogicHelper.getBaseId(id);
          firstByExactBase.putIfAbsent(base, () => id);
          final isGender = base.endsWith('_m') || base.endsWith('_f');
          if (!DexLogicHelper.isSecondaryForm(base) && !isGender) {
            final raw = base.split('_').first;
            firstByCanonicalRaw.putIfAbsent(raw, () => id);
          }
        }
      }
    }

    return DexStatusIndex._(
      caught: _StatusLookup.fromIds(dex.caughtIds),
      shiny: _StatusLookup.fromIds(dex.shinyIds),
      alpha: _StatusLookup.fromIds(dex.alphaIds),
      ignoredExact: ignoredExact,
      ignoredCanonical: ignoredCanonical,
      firstCustomInstanceByExactBase: firstByExactBase,
      firstCustomInstanceByCanonicalRaw: firstByCanonicalRaw,
      hasCustomBoxes: hasCustomBoxes,
    );
  }

  bool _evaluateStatus(
    _StatusLookup lookup,
    String uniqueId, {
    required bool treatShinyPrefixAsTrue,
  }) {
    if (uniqueId.isEmpty || DexLogicHelper.isPlaceholder(uniqueId)) return false;
    if (treatShinyPrefixAsTrue && uniqueId.startsWith('shiny:')) return true;
    if (lookup.contains(uniqueId)) return true;
    final cleanId =
        uniqueId.startsWith('shiny:') ? uniqueId.substring(6) : uniqueId;
    if (lookup.contains(cleanId)) return true;

    final isComposite = cleanId.contains('__');
    final baseId = DexLogicHelper.getBaseId(cleanId);
    final rawNumber = cleanId.split('_').first;
    final isGenderVariant = cleanId.endsWith('_m') || cleanId.endsWith('_f');

    if (!isComposite) {
      if (!DexLogicHelper.isSecondaryForm(cleanId) &&
          !isGenderVariant &&
          (lookup.contains(rawNumber) ||
              lookup.contains('${rawNumber}_normal'))) {
        return true;
      }
      if (!cleanId.contains('_') &&
          lookup.matchesExactOrUnderscorePrefix(cleanId)) {
        return true;
      }
      if (lookup.hasInstanceWithPrefix(cleanId)) {
        return true;
      }
      if (!DexLogicHelper.isSecondaryForm(cleanId) &&
          !isGenderVariant &&
          lookup.hasInstanceWithPrefix(rawNumber)) {
        return true;
      }
      return false;
    }

    final rawBaseNumber = baseId.split('_').first;
    final isBaseGenderVariant = baseId.endsWith('_m') || baseId.endsWith('_f');
    final isBaseSecondary = DexLogicHelper.isSecondaryForm(baseId);
    final hasBaseStatus = lookup.contains(baseId) ||
        (!isBaseSecondary &&
            !isBaseGenderVariant &&
            (lookup.contains(rawBaseNumber) ||
                lookup.contains('${rawBaseNumber}_normal'))) ||
        (!baseId.contains('_') &&
            lookup.matchesExactOrUnderscorePrefix(baseId));

    if (!hasBaseStatus) {
      return false;
    }

    if (lookup.hasInstanceWithPrefix(baseId)) {
      return false;
    }
    if (!isBaseSecondary &&
        !isBaseGenderVariant &&
        lookup.hasInstanceWithPrefix(rawBaseNumber)) {
      return false;
    }

    if (_hasCustomBoxes) {
      final firstInstance = (!isBaseSecondary && !isBaseGenderVariant)
          ? _firstCustomInstanceByCanonicalRaw[rawBaseNumber]
          : _firstCustomInstanceByExactBase[baseId];
      if (firstInstance != null) {
        return firstInstance == cleanId;
      }
    }

    return true;
  }

  bool isCaught(String uniqueId) =>
      _evaluateStatus(_caught, uniqueId, treatShinyPrefixAsTrue: false);

  bool isShiny(String uniqueId) =>
      _evaluateStatus(_shiny, uniqueId, treatShinyPrefixAsTrue: true);

  bool isAlpha(String uniqueId) =>
      _evaluateStatus(_alpha, uniqueId, treatShinyPrefixAsTrue: false);

  bool isIgnored(String uniqueId) {
    if (uniqueId.isEmpty || _ignoredExact.isEmpty) return false;
    final baseId = DexLogicHelper.getBaseId(uniqueId);
    if (_ignoredExact.contains(uniqueId) || _ignoredExact.contains(baseId)) {
      return true;
    }
    final isGenderVariant = baseId.endsWith('_m') || baseId.endsWith('_f');
    if (!DexLogicHelper.isSecondaryForm(baseId) &&
        !isGenderVariant &&
        !baseId.startsWith('move_') &&
        !baseId.startsWith('ability_') &&
        !baseId.contains('_special_')) {
      final canonical = DexLogicHelper.normalizeCanonicalId(baseId);
      if (_ignoredCanonical.contains(canonical)) {
        return true;
      }
    }
    return false;
  }
}

class BuildEntriesArgs {
  /// The user's Pokédex configuration and status tracking.
  final UserDex liveDex;

  /// The master list of Pokémon definitions.
  final List<Pokemon> pokemonList;

  /// Active application language code (e.g. 'de', 'en').
  final String language;

  /// List of special obtainability entries from database.
  final List<Map<String, dynamic>> specialObtainables;

  /// List of official Event Dex distributions from `pokedex.sqlite` + live overlay.
  final List<core.EventDistribution> eventDistributions;

  /// Creates a [BuildEntriesArgs] isolate payload.
  BuildEntriesArgs(
    this.liveDex,
    this.pokemonList,
    this.language,
    this.specialObtainables, {
    this.eventDistributions = const [],
  });
}

/// Arguments bundle passed to background isolate for generating box layouts.
class GenerateBoxesArgs {
  /// Prepared list of display entries to distribute across boxes.
  final List<DexDisplayEntry> entries;

  /// Whether regional/alternate forms should be placed in distinct boxes.
  final bool separateForms;

  /// The user's Pokédex configuration.
  final UserDex liveDex;

  /// Active application language code.
  final String language;

  /// Creates a [GenerateBoxesArgs] isolate payload.
  GenerateBoxesArgs(
    this.entries,
    this.separateForms,
    this.liveDex,
    this.language,
  );
}

class _ParsedBoxName {
  final String prefix;
  final int? index;
  final String? suffix;
  
  _ParsedBoxName(this.prefix, this.index, this.suffix);
  
  String get groupKey {
    if (suffix != null && !RegExp(r'^\(\s*\d+\s*-\s*\d+\s*\)$').hasMatch(suffix!)) {
      return '$prefix $suffix'.trim();
    }
    return prefix.trim();
  }
}

_ParsedBoxName _parseBoxName(String title) {
  final reg = RegExp(r'^(.*?)(?:\s+(\d+))?(?:\s*(\(.*?\)))?$');
  final match = reg.firstMatch(title);
  if (match != null) {
    String prefix = match.group(1)?.trim() ?? title;
    int? index = match.group(2) != null ? int.tryParse(match.group(2)!) : null;
    String? suffix = match.group(3)?.trim();
    return _ParsedBoxName(prefix, index, suffix);
  }
  return _ParsedBoxName(title, null, null);
}

/// Provides business logic for Pokédex filtering, box layout calculation,
/// caught status resolution, and instance migration.
class DexLogicHelper {
  static List<int> get useHomeSpritesIds => DexEntryBuilder.useHomeSpritesIds;

  /// Asynchronously compiles the display entries for a given Pokédex configuration
  /// on a background isolate, catching and notifying of any errors.
  static Future<List<DexDisplayEntry>> buildEntriesInBackground(
    UserDex liveDex,
    List<Pokemon> pokemonList,
    String language,
    List<Map<String, dynamic>> specialObtainables, {
    List<core.EventDistribution> eventDistributions = const [],
  }) async {
    try {
      return await compute(
        _buildEntriesTask,
        BuildEntriesArgs(
          liveDex,
          pokemonList,
          language,
          specialObtainables,
          eventDistributions: eventDistributions,
        ),
      );
    } catch (e) {
      NotificationHelper.showError(
        "${t.error_build_display_entries} $e",
      );
      return [];
    }
  }

  static List<DexDisplayEntry> _buildEntriesTask(BuildEntriesArgs args) =>
      DexEntryBuilder.buildEntriesIsolateTask(args);

  /// Initializes a list of [CustomBoxState] boxes from the given [entries],
  /// assigning unique instance IDs (`__<timestamp>_<index>`) to each item.
  static List<CustomBoxState> initializeCustomBoxesFromEntries(
    UserDex dex,
    List<DexDisplayEntry> entries, {
    int boxCapacity = 30,
    List<BoxData>? boxes,
  }) {
    int c = 0;
    if (boxes != null && boxes.isNotEmpty) {
      return boxes.map((b) => CustomBoxState(
        title: b.title,
        pokemonIds: b.entries.map((e) {
          if (e.uniqueId.isEmpty) return '';
          if (e.uniqueId.contains('__')) return e.uniqueId;
          final instanceId = '${e.uniqueId}__${DateTime.now().millisecondsSinceEpoch}_${c++}';
          if (dex.caughtIds.contains(e.uniqueId) && !dex.caughtIds.contains(instanceId)) {
            dex.caughtIds.add(instanceId);
            DatabaseService.instance.savePokemonStatus(dex.id, instanceId, isCaught: true);
          }
          if (dex.shinyIds.contains(e.uniqueId) && !dex.shinyIds.contains(instanceId)) {
            dex.shinyIds.add(instanceId);
            DatabaseService.instance.savePokemonStatus(dex.id, instanceId, isShiny: true);
          }
          if (dex.alphaIds.contains(e.uniqueId) && !dex.alphaIds.contains(instanceId)) {
            dex.alphaIds.add(instanceId);
            DatabaseService.instance.savePokemonStatus(dex.id, instanceId, isAlpha: true);
          }
          return instanceId;
        }).toList(),
        regionKey: b.regionKey,
        columns: b.crossAxisCount,
        rows: (b.entries.isNotEmpty &&
                b.entries.length % b.crossAxisCount == 0 &&
                b.entries.length ~/ b.crossAxisCount > 0)
            ? b.entries.length ~/ b.crossAxisCount
            : 5,
      )).toList();
    }

    List<CustomBoxState> result = [];
    int boxNumber = 1;
    for (int i = 0; i < entries.length; i += boxCapacity) {
      final chunk = entries.sublist(
        i,
        (i + boxCapacity > entries.length) ? entries.length : i + boxCapacity,
      );
      final pIds = chunk.map((e) {
        if (e.uniqueId.isEmpty) return '';
        if (e.uniqueId.contains('__')) return e.uniqueId;
        final instanceId = '${e.uniqueId}__${DateTime.now().millisecondsSinceEpoch}_${c++}';
        if (dex.caughtIds.contains(e.uniqueId) && !dex.caughtIds.contains(instanceId)) {
          dex.caughtIds.add(instanceId);
          DatabaseService.instance.savePokemonStatus(dex.id, instanceId, isCaught: true);
        }
        if (dex.shinyIds.contains(e.uniqueId) && !dex.shinyIds.contains(instanceId)) {
          dex.shinyIds.add(instanceId);
          DatabaseService.instance.savePokemonStatus(dex.id, instanceId, isShiny: true);
        }
        if (dex.alphaIds.contains(e.uniqueId) && !dex.alphaIds.contains(instanceId)) {
          dex.alphaIds.add(instanceId);
          DatabaseService.instance.savePokemonStatus(dex.id, instanceId, isAlpha: true);
        }
        return instanceId;
      }).toList();
      result.add(CustomBoxState(
        title: 'Box $boxNumber',
        pokemonIds: pIds,
        regionKey: dex.region,
        columns: (boxCapacity == 20) ? 4 : 6,
        rows: 5,
      ));
      boxNumber++;
    }
    return result;
  }

  /// Migrates legacy 30-capacity custom boxes (columns: 5, rows: 6) to standard 6x5 dimensions.
  static bool migrateCustomBoxesDefaultDimensions(UserDex dex) {
    if (dex.customBoxes.isEmpty) return false;
    bool migrated = false;
    for (var box in dex.customBoxes) {
      if (box.columns == 5 && box.rows == 6) {
        box.columns = 6;
        box.rows = 5;
        migrated = true;
      }
    }
    return migrated;
  }

  /// Migrates legacy custom box items to unique composite instance IDs (`__<ts>_<hash>_<idx>`),
  /// preserving existing caught, shiny, and alpha statuses in SQLite.
  static bool migrateCustomBoxInstances(UserDex dex) {
    if (dex.customBoxes.isEmpty) return false;
    bool migrated = migrateCustomBoxesDefaultDimensions(dex);
    for (var box in dex.customBoxes) {
      for (int i = 0; i < box.pokemonIds.length; i++) {
        String id = box.pokemonIds[i];
        if (id.isNotEmpty && !DexLogicHelper.isPlaceholder(id)) {
          String newId = id;
          if (!id.contains('__')) {
            newId = '${id}__${DateTime.now().millisecondsSinceEpoch}_${UniqueKey().hashCode}_$i';
            box.pokemonIds[i] = newId;
            migrated = true;
          }
          final baseId = DexLogicHelper.getBaseId(newId);
          final prefix = '${baseId}__';
          if (dex.caughtIds.contains(baseId) &&
              !dex.caughtIds.any((cid) => cid.startsWith(prefix))) {
            dex.caughtIds.add(newId);
            DatabaseService.instance.savePokemonStatus(dex.id, newId, isCaught: true);
            migrated = true;
          }
          if (dex.shinyIds.contains(baseId) &&
              !dex.shinyIds.any((sid) => sid.startsWith(prefix))) {
            dex.shinyIds.add(newId);
            DatabaseService.instance.savePokemonStatus(dex.id, newId, isShiny: true);
            migrated = true;
          }
          if (dex.alphaIds.contains(baseId) &&
              !dex.alphaIds.any((aid) => aid.startsWith(prefix))) {
            dex.alphaIds.add(newId);
            DatabaseService.instance.savePokemonStatus(dex.id, newId, isAlpha: true);
            migrated = true;
          }
        }
      }
    }
    final packed = BoxSequenceManager.packSpecialBoxes(dex);
    if (packed) migrated = true;
    return migrated;
  }

  /// Prunes in-memory collections of [dex] to remove any duplicate instances
  /// (IDs containing '__') that are not present in [activeUniqueIds].
  static void pruneOrphanedInstances(UserDex dex, Set<String> activeUniqueIds) {
    dex.caughtIds.removeWhere(
        (id) => id.contains('__') && !activeUniqueIds.contains(id));
    dex.shinyIds.removeWhere(
        (id) => id.contains('__') && !activeUniqueIds.contains(id));
    dex.alphaIds.removeWhere(
        (id) => id.contains('__') && !activeUniqueIds.contains(id));
    dex.caughtRibbons.removeWhere(
        (id, _) => id.contains('__') && !activeUniqueIds.contains(id));
    dex.caughtTeraTypes.removeWhere(
        (id, _) => id.contains('__') && !activeUniqueIds.contains(id));
    dex.caughtLanguages.removeWhere(
        (id, _) => id.contains('__') && !activeUniqueIds.contains(id));
  }

  /// Compresses and redistributes Pokémon across sequentially linked boxes when auto-flow is active.
  static void enforceAutoFlow(UserDex dex) {
    if (dex.customBoxes.isEmpty) return;
    
    // Check if autoFlow is enabled globally (stored in first box)
    bool isAutoFlow = dex.customBoxes.first.autoFlow;
    if (!isAutoFlow) return;

    Map<String, List<CustomBoxState>> groups = {};
    for (var box in dex.customBoxes) {
      final parsed = _parseBoxName(box.title);
      groups.putIfAbsent(parsed.groupKey, () => []).add(box);
    }
    
    List<CustomBoxState> newBoxes = [];
    Set<String> processedGroups = {};
    
    for (var originalBox in dex.customBoxes) {
      final parsed = _parseBoxName(originalBox.title);
      final key = parsed.groupKey;
      
      if (processedGroups.contains(key)) continue;
      processedGroups.add(key);
      
      List<CustomBoxState> groupBoxes = groups[key]!;
      List<String> allIds = [];
      for (var b in groupBoxes) {
        allIds.addAll(b.pokemonIds.where((id) => id.isNotEmpty));
      }
      
      bool usesRange = false;
      bool originallyHadIndex = false;
      if (groupBoxes.isNotEmpty) {
        final firstParsed = _parseBoxName(groupBoxes.first.title);
        if (firstParsed.suffix != null && RegExp(r'^\(\s*\d+\s*-\s*\d+\s*\)$').hasMatch(firstParsed.suffix!)) {
          usesRange = true;
        }
        if (firstParsed.index != null) {
          originallyHadIndex = true;
        }
      }
      
      int currentIdIdx = 0;
      int boxIdx = 0;
      
      while (currentIdIdx < allIds.length || boxIdx < groupBoxes.length) {
        CustomBoxState currentBox;
        if (boxIdx < groupBoxes.length) {
          currentBox = groupBoxes[boxIdx];
        } else {
          currentBox = CustomBoxState(
            title: '', // will be set below
            pokemonIds: [],
            columns: groupBoxes.last.columns,
            rows: groupBoxes.last.rows,
            autoFlow: true,
            regionKey: groupBoxes.last.regionKey,
          );
        }
        
        int capacity = currentBox.columns * currentBox.rows;
        int take = capacity;
        if (currentIdIdx + take > allIds.length) {
          take = allIds.length - currentIdIdx;
        }
        
        List<String> newIds = allIds.sublist(currentIdIdx, currentIdIdx + take);
        while (newIds.length < capacity) {
          newIds.add("");
        }
        currentBox.pokemonIds = newIds;
        
        int displayIndex = boxIdx + 1;
        
        if (boxIdx == 0 && currentIdIdx + take >= allIds.length && !usesRange && !originallyHadIndex && groupBoxes.length == 1) {
           currentBox.title = groupBoxes[0].title;
        } else {
           String newTitle = key;
           if (originallyHadIndex || groupBoxes.length > 1 || boxIdx > 0) {
             newTitle += ' $displayIndex';
           }
           
           if (usesRange) {
             int start = currentIdIdx + 1;
             int end = currentIdIdx + capacity;
             newTitle += ' ($start-$end)';
           }
           currentBox.title = newTitle;
        }
        
        newBoxes.add(currentBox);
        currentIdIdx += take;
        boxIdx++;
      }
    }
    
    dex.customBoxes = newBoxes;
  }

  /// Asynchronously generates standard box layouts for given entries on a background isolate.
  static Future<List<BoxData>> generateBoxesInBackground(
    List<DexDisplayEntry> entries,
    bool separateForms,
    UserDex liveDex,
    String language,
  ) async {
    try {
      return await compute(
        _generateBoxesTask,
        GenerateBoxesArgs(entries, separateForms, liveDex, language),
      );
    } catch (e) {
      NotificationHelper.showError("Fehler beim Boxen-Generieren: $e");
      return [];
    }
  }

  static List<BoxData> _generateBoxesTask(GenerateBoxesArgs args) =>
      DexBoxPacker.generateBoxesIsolateTask(args);

  /// Translates or capitalizes a Pokémon form identifier for localized user display.
  static String getFormDisplayName(String form, {String? language}) {
    final lang = language ?? (LocaleSettings.currentLocale == AppLocale.de ? 'de' : 'en');
    return IsolateTranslator(lang).getFormDisplayName(form);
  }

  /// Returns the origin generation for a special Pokémon entry based on its uniqueId.
  static double? getOriginGeneration(String uniqueId) {
    if (!uniqueId.contains('_special_')) {
      return null;
    }
    final parts = uniqueId.split('_');
    final specialIdx = parts.indexOf('special');
    if (specialIdx != -1 && parts.length > specialIdx + 3) {
      final region = parts[specialIdx + 3].toLowerCase();
      switch (region) {
        case 'kanto':
          return 1.0;
        case 'johto':
          return 2.0;
        case 'hoenn':
          return 3.0;
        case 'sinnoh':
          return 4.0;
        case 'unova':
          return 5.0;
        case 'kalos':
          return 6.0;
        case 'alola':
          return 7.0;
        case 'galar':
        case 'hisui':
          return 8.0;
        case 'paldea':
          return 9.0;
      }
    }
    return null;
  }

  /// Returns true when [region] represents a cross-generation Pokédex without a fixed game generation.
  static bool isCrossGenDex(String region) =>
      core.CoreDexEntryBuilder.isCrossGenDex(region);

  /// Resolves the active types for [form] in [region], using historical types in older regional dexes.
  static List<String> getTypesForDex(PokemonForm? form, String region) =>
      core.CoreDexEntryBuilder.getTypesForDex(form, region);

  /// Returns the highest Pokémon generation number associated with a Pokédex region.
  static int getMaxGenForDex(String region) =>
      core.CoreDexEntryBuilder.getMaxGenForDex(region);

  /// Maps an event distribution generation (1–9) to its canonical region section key.
  static String getRegionKeyForGeneration(int generation) => switch (generation) {
    1 => 'kanto',
    2 => 'johto',
    3 => 'hoenn',
    4 => 'sinnoh',
    5 => 'unova',
    6 => 'kalos',
    7 => 'alola',
    8 => 'galar',
    9 => 'paldea',
    _ => 'events',
  };

  static Set<String> _extractGameTokens(String raw) {
    final lower = raw.toLowerCase().trim();
    if (lower.isEmpty) return const {};
    final tokens = <String>{};
    final parts = lower.split(RegExp(r'[,;\s]+'));
    for (final p in parts) {
      if (p.isEmpty) continue;
      if (p == 'x/y' || p == 'xy' || p.contains('x/y/or/as')) tokens.add('xy');
      if (p == 'or/as' || p == 'oras' || p.contains('x/y/or/as')) tokens.add('oras');
      if (p == 's/m' || p == 'sm') tokens.add('sm');
      if (p == 'us/um' || p == 'usum') tokens.add('usum');
      if (p == 'lgpe' || p.contains("let's")) tokens.add('lgpe');
      if (p == 'sw/sh' || p == 'swsh') tokens.add('swsh');
      if (p == 'bd/sp' || p == 'bdsp') tokens.add('bdsp');
      if (p == 'la' || p == 'pla') tokens.add('la');
      if (p == 's/v' || p == 'sv') tokens.add('sv');
      if (p == 'z-a' || p == 'za') tokens.add('za');
      if (p == 'hg/ss' || p == 'hgss') tokens.add('hgss');
      if (p == 'd/p/pt' || p == 'dppt') tokens.addAll({'dp', 'pt'});
      if (p == 'd/p' || p == 'dp') tokens.add('dp');
      if (p == 'pt') tokens.add('pt');
      if (p == 'b/w' || p == 'bw') tokens.add('bw');
      if (p == 'b2/w2' || p == 'b2w2') tokens.add('b2w2');
      if (p == 'r/s/e' || p == 'rse') tokens.add('rse');
      if (p == 'fr/lg' || p == 'frlg') tokens.add('frlg');
      if (p == 'g/s/c' || p == 'gsc') tokens.add('gsc');
      if (p == 'r/b/y' || p == 'rby') tokens.add('rby');
      if (p == 'home') tokens.add('home');
    }
    return tokens;
  }

  static Set<String>? _expectedGameTokensForDex(String dexRegion) {
    final r = dexRegion.toLowerCase();
    if (r == 'national_overall' || r == 'custom_empty' || r == 'event_dex') {
      return null;
    }
    if (r.contains('lgpe') || r.contains('lets_go')) return {'lgpe'};
    if (r.contains('kanto')) return {'rby', 'frlg'};
    if (r.contains('updated_johto') || r.contains('hgss')) return {'hgss'};
    if (r.contains('johto')) return {'gsc'};
    if (r.contains('updated_hoenn') || r.contains('oras')) return {'oras'};
    if (r.contains('hoenn')) return {'rse'};
    if (r.contains('bdsp')) return {'bdsp'};
    if (r.contains('sinnoh') || r.contains('platinum')) return {'dp', 'pt'};
    if (r.contains('updated_unova') || r.contains('b2w2')) return {'b2w2'};
    if (r.contains('unova')) return {'bw'};
    if (r.contains('lumiose') || r.contains('z-a') || r.contains('plza')) return {'za'};
    if (r.contains('kalos')) return {'xy'};
    if (r.contains('updated_alola') ||
        r.contains('usum') ||
        r.contains('ultra')) {
      return {'usum'};
    }
    if (r.contains('alola') ||
        r.contains('melemele') ||
        r.contains('akala') ||
        r.contains('ulaula') ||
        r.contains('poni')) {
      return {'sm'};
    }
    if (r.contains('hisui')) return {'la'};
    if (r.contains('galar') ||
        r.contains('isle_of_armor') ||
        r.contains('crown_tundra')) {
      return {'swsh'};
    }
    if (r.contains('paldea') ||
        r.contains('kitakami') ||
        r.contains('blueberry')) {
      return {'sv'};
    }
    return null;
  }

  /// Returns the canonical generation number (1–9) for a regional dex key, or `null` if global.
  static int? getExactGenerationForRegionalDex(String dexRegion) {
    final r = dexRegion.toLowerCase();
    if (r == 'national_overall' || r == 'custom_empty' || r == 'event_dex') {
      return null;
    }
    if (r.contains('kanto')) return 1;
    if (r.contains('johto')) return 2;
    if (r.contains('hoenn')) return 3;
    if (r.contains('sinnoh')) return 4;
    if (r.contains('unova')) return 5;
    if (r.contains('kalos') || r.contains('lumiose')) return 6;
    if (r.contains('alola') ||
        r.contains('melemele') ||
        r.contains('akala') ||
        r.contains('ulaula') ||
        r.contains('poni')) {
      return 7;
    }
    if (r.contains('galar') ||
        r.contains('isle_of_armor') ||
        r.contains('crown_tundra') ||
        r.contains('hisui')) {
      return 8;
    }
    if (r.contains('paldea') || r.contains('kitakami') || r.contains('blueberry')) {
      return 9;
    }
    return null;
  }

  /// Checks whether [event] belongs in the given [dexRegion] when `includeEvents` is enabled.
  ///
  /// Game/regional dexes match edition-specifically against `event.gameVersions` (falling back
  /// to canonical generation only when `gameVersions` is empty/unparseable). Global/National
  /// dexes include all events.
  static bool doesEventMatchDexRegion(
    core.EventDistribution event,
    String dexRegion,
  ) {
    final expectedGames = _expectedGameTokensForDex(dexRegion);
    if (expectedGames == null) return true;

    final eventGames = _extractGameTokens(event.gameVersions);
    if (eventGames.isNotEmpty) {
      return eventGames.any(expectedGames.contains);
    }

    final targetGen = getExactGenerationForRegionalDex(dexRegion);
    if (targetGen == null) return true;
    return event.generation == targetGen;
  }

  static String getRegionFromGame(String gameVer) {
    String g = gameVer.toLowerCase();
    if (g.contains('red') ||
        g.contains('blue') ||
        g.contains('yellow') ||
        g.contains('rot') ||
        g.contains('blau') ||
        g.contains('gelb') ||
        g.contains('feuerrot') ||
        g.contains('blattgrün') ||
        g.contains('let\'s go') ||
        g.contains('pikachu') ||
        g.contains('evoli')) {
      return 'kanto';
    }
    if (g.contains('gold') ||
        g.contains('silver') ||
        g.contains('crystal') ||
        g.contains('silber') ||
        g.contains('kristall') ||
        g.contains('heartgold') ||
        g.contains('soulsilver')) {
      return 'johto';
    }
    if (g.contains('ruby') ||
        g.contains('sapphire') ||
        g.contains('emerald') ||
        g.contains('rubin') ||
        g.contains('saphir') ||
        g.contains('smaragd') ||
        g.contains('omega') ||
        g.contains('alpha') ||
        g.contains('colosseum') ||
        g.contains('xd') ||
        g.contains('gale of darkness')) {
      return 'hoenn';
    }
    if (g.contains('diamond') ||
        g.contains('pearl') ||
        g.contains('platinum') ||
        g.contains('diamant') ||
        g.contains('platin') ||
        g.contains('strahlender') ||
        g.contains('leuchtende')) {
      return 'sinnoh';
    }
    if (g.contains('black') ||
        g.contains('white') ||
        g.contains('schwarz') ||
        g.contains('weiß') ||
        g.contains('weiss')) {
      return 'unova';
    }
    if (g.contains('x') || g.contains('y')) return 'kalos';
    if (g.contains('sun') ||
        g.contains('moon') ||
        g.contains('sonne') ||
        g.contains('mond')) {
      return 'alola';
    }
    if (g.contains('sword') ||
        g.contains('shield') ||
        g.contains('schwert') ||
        g.contains('schild')) {
      return 'galar';
    }
    if (g.contains('arceus') || g.contains('hisui')) return 'hisui';
    if (g.contains('scarlet') ||
        g.contains('violet') ||
        g.contains('karmesin') ||
        g.contains('purpur')) {
      return 'paldea';
    }
    if (g.contains('z-a')) return 'lumiose';
    return 'unknown';
  }

  static String getPokemonRegionId(Pokemon p, PokemonForm? f, UserDex liveDex) {
    if (f != null) {
      if (p.id == 25 && f.name.contains('cap')) return 'kanto';

      if (f.formType == 'gmax') {
        return liveDex.gmaxSort == 'mechanic' ? 'galar' : _getBaseRegion(p.id);
      }

      if (f.formType == 'mega') {
        if (liveDex.megaSort == 'mechanic') {
          List<int> orasMegas = [
            15,
            18,
            80,
            208,
            254,
            302,
            319,
            323,
            334,
            362,
            373,
            376,
            380,
            381,
            384,
            428,
            475,
            531,
            719,
          ];
          return orasMegas.contains(p.id) ? 'hoenn' : 'kalos';
        }
        return _getBaseRegion(p.id);
      }

      if (f.formType == 'regional') {
        if (liveDex.regionalSort == 'origin') return _getBaseRegion(p.id);

        if (f.name.contains('alola') || f.name.contains('totem')) {
          return 'alola';
        }
        if (f.name.contains('galar')) return 'galar';
        if (f.name.contains('hisui')) return 'hisui';
        if (f.name.contains('paldea')) return 'paldea';
      }
    }
    return _getBaseRegion(p.id);
  }

  static String _getBaseRegion(int id) {
    if (id <= 151) return 'kanto';
    if (id <= 251) return 'johto';
    if (id <= 386) return 'hoenn';
    if (id <= 493) return 'sinnoh';
    if (id <= 649) return 'unova';
    if (id <= 721) return 'kalos';
    if (id <= 807) return 'alola';
    if (id <= 809) return 'unknown';
    if (id <= 898) return 'galar';
    if (id <= 905) return 'hisui';
    return 'paldea';
  }

  static String getEntryCategoryId(DexDisplayEntry entry, String region) {
    final id = entry.pokemon.id;
    final uniqueId = getBaseId(entry.uniqueId).toLowerCase();

    if (entry.isEventEntry || uniqueId.startsWith('event_')) {
      return 'events';
    }

    if (uniqueId.contains('_special_')) {
      if (uniqueId.contains('_n_')) return 'n_pokemon';
      if (uniqueId.contains('_trade_')) return 'trades';
      if (uniqueId.contains('_colosseum_') || uniqueId.contains('_xd_')) {
        return 'orre';
      }
      if (uniqueId.contains('_gift_')) return 'gifts';
      return 'special';
    }

    bool isNativeReg(String formName) {
      if (region.contains('alola') && formName.contains('alola')) return true;
      if (region.contains('galar') && formName.contains('galar')) return true;
      if (region.contains('hisui') && formName.contains('hisui')) return true;
      if (region.contains('paldea') && formName.contains('paldea')) return true;
      return false;
    }

    bool hasNativeRegional = false;
    for (var f in entry.pokemon.forms) {
      if (f.formType == 'regional' && isNativeReg(f.name.toLowerCase())) {
        hasNativeRegional = true;
        break;
      }
    }

    String formName = uniqueId.contains('_')
        ? uniqueId.substring(uniqueId.indexOf('_') + 1)
        : 'normal';
    bool isBaseForm = false;

    if (hasNativeRegional) {
      if (isNativeReg(formName)) {
        isBaseForm = true;
      }
    } else {
      if (!uniqueId.contains('_')) {
        isBaseForm = true;
      } else {
        if (formName == 'normal' ||
            formName == 'male' ||
            (formName == 'm' && id != 201)) {
          isBaseForm = true;
        } else if (entry.pokemon.forms.isNotEmpty &&
            formName == entry.pokemon.forms.first.name.toLowerCase()) {
          isBaseForm = true;
        }
      }
    }

    if (isBaseForm) return 'base';
    if (id == 25 && uniqueId.contains('cap')) return 'cap';
    if (id == 201) return 'unown';
    if (id == 493) return 'arceus';
    if (id == 666) return 'vivillon';
    if (id == 676) return 'furfrou';
    if (id == 773) return 'silvally';
    if (id == 869) return 'alcremie';

    if ((uniqueId.endsWith('_f') || uniqueId.endsWith('_female')) &&
        id != 201) {
      return 'females';
    }

    if (uniqueId.contains('_')) {
      try {
        final form = entry.pokemon.forms.firstWhere(
          (f) => f.name.toLowerCase() == formName,
        );
        if (form.formType == 'gmax') return 'gmax';
        if (form.formType == 'regional') return 'regional';
        if (form.formType == 'mega') return 'mega';
        if (form.formType == 'normal') return 'alternate';
      } catch (_) {}
    }

    return 'alternate';
  }

  static List<List<T>> chunkList<T>(List<T> list, int chunkSize) {
    List<List<T>> chunks = [];
    for (var i = 0; i < list.length; i += chunkSize) {
      chunks.add(
        list.sublist(
          i,
          i + chunkSize > list.length ? list.length : i + chunkSize,
        ),
      );
    }
    return chunks;
  }

  /// Checks whether a box title denotes a special collection box (trades, gifts, forms, etc.).
  static bool isSpecialBoxTitle(String title) {
    final lower = title.toLowerCase();
    return lower.contains('tausch') ||
        lower.contains('trade') ||
        lower.contains('geschenk') ||
        lower.contains('gift') ||
        lower.contains("n's pokémon") ||
        lower.contains("n's pokemon") ||
        lower.contains('forme') ||
        lower.contains('form') ||
        lower.contains('orre');
  }

  /// Extracts the base ID from a potentially composite instance ID.
  /// E.g. '1_normal__1728412345_0' -> '1_normal', '1_normal' -> '1_normal',
  /// 'shiny:1_normal' -> '1_normal'.
  static String getBaseId(String uniqueId) {
    if (uniqueId.isEmpty) return '';
    var clean = uniqueId;
    if (clean.startsWith('shiny:')) {
      clean = clean.substring(6);
    }
    final separatorIndex = clean.indexOf('__');
    if (separatorIndex != -1) {
      return clean.substring(0, separatorIndex);
    }
    return clean;
  }

  /// Resolves the matching [PokemonForm] for a given [uniqueId] and [pokemon].
  static PokemonForm? getEntryForm(Pokemon pokemon, String uniqueId) {
    if (pokemon.forms.isEmpty) return null;
    if (pokemon.forms.length == 1) return pokemon.forms.first;

    final baseId = getBaseId(uniqueId);
    if (baseId.contains('_special_')) {
      final parts = baseId.split('_special_')[1].split('_');
      if (parts.isNotEmpty) {
        final formName = parts.last.toLowerCase();
        final matched = pokemon.forms.where(
          (f) => f.name.toLowerCase() == formName,
        ).firstOrNull;
        if (matched != null) return matched;
      }
      return pokemon.forms.first;
    }

    final firstUnderscore = baseId.indexOf('_');
    if (firstUnderscore != -1) {
      final rawFormName = baseId.substring(firstUnderscore + 1).toLowerCase();
      if (rawFormName == 'm' || rawFormName == 'f') {
        return pokemon.forms.firstWhere(
          (f) => f.formType == 'normal',
          orElse: () => pokemon.forms.first,
        );
      }
      final exact = pokemon.forms.where(
        (f) => f.name.toLowerCase() == rawFormName,
      ).firstOrNull;
      if (exact != null) return exact;

      final fuzzy = pokemon.forms.where(
        (f) =>
            f.name.toLowerCase().startsWith(rawFormName) ||
            rawFormName.startsWith(f.name.toLowerCase()),
      ).firstOrNull;
      if (fuzzy != null) return fuzzy;
    }

    return pokemon.forms.firstWhere(
      (f) => f.formType == 'normal',
      orElse: () => pokemon.forms.first,
    );
  }

  /// Centralized check whether a [uniqueId] represents a fixed placeholder slot.
  static bool isPlaceholder(String? uniqueId) {
    if (uniqueId == null || uniqueId.isEmpty) return false;
    var clean = uniqueId;
    if (clean.startsWith('shiny:')) {
      clean = clean.substring(6);
    }
    return clean == 'placeholder' ||
        clean.startsWith('placeholder__') ||
        clean.startsWith('placeholder') ||
        clean == 'empty_placeholder' ||
        clean.startsWith('empty_placeholder');
  }

  /// Canonical single-base form names that couple with bare species IDs
  /// (e.g. '1_normal' <-> '1', '487_altered' <-> '487') for legacy compatibility.
  /// Every other named form (seasonal, cosmetic, regional, mega, gmax, gender,
  /// alternate forms) is tracked independently.
  static const Set<String> canonicalBaseFormNames = core.canonicalBaseFormNames;

  /// Checks whether the form suffix in [uniqueId] represents an independent
  /// non-default form rather than a canonical base form.
  static bool isSecondaryForm(String uniqueId) =>
      core.isSecondaryPokemonForm(uniqueId);

  /// Standardizes caught evaluation across the entire app by handling both
  /// canonical base IDs (e.g. '1_normal') and custom box instance IDs
  /// (e.g. '1_normal__1728412345_0').
  static bool isPokemonCaught(
    UserDex dex,
    String uniqueId, {
    DexStatusIndex? statusIndex,
  }) {
    if (statusIndex != null) return statusIndex.isCaught(uniqueId);
    if (uniqueId.isEmpty || isPlaceholder(uniqueId)) return false;
    if (dex.caughtIds.contains(uniqueId)) return true;
    final cleanId = uniqueId.startsWith('shiny:') ? uniqueId.substring(6) : uniqueId;
    if (dex.caughtIds.contains(cleanId)) return true;

    final isComposite = cleanId.contains('__');
    final baseId = getBaseId(cleanId);
    final rawNumber = cleanId.split('_').first;
    final isGenderVariant = cleanId.endsWith('_m') || cleanId.endsWith('_f');

    if (!isComposite) {
      if (!isSecondaryForm(cleanId) && !isGenderVariant &&
          (dex.caughtIds.contains(rawNumber) || dex.caughtIds.contains('${rawNumber}_normal'))) {
        return true;
      }
      if (!cleanId.contains('_') &&
          dex.caughtIds.any((id) => id == cleanId || id.startsWith('${cleanId}_'))) {
        return true;
      }
      final prefix = '${cleanId}__';
      if (dex.caughtIds.any((id) => id.startsWith(prefix))) {
        return true;
      }
      if (!isSecondaryForm(cleanId) && !isGenderVariant) {
        final legacyPrefix = '${rawNumber}__';
        if (dex.caughtIds.any((id) => id.startsWith(legacyPrefix))) {
          return true;
        }
      }
      return false;
    }

    final rawBaseNumber = baseId.split('_').first;
    final isBaseGenderVariant = baseId.endsWith('_m') || baseId.endsWith('_f');
    final bool hasBaseCaught = dex.caughtIds.contains(baseId) ||
        (!isSecondaryForm(baseId) && !isBaseGenderVariant &&
            (dex.caughtIds.contains(rawBaseNumber) || dex.caughtIds.contains('${rawBaseNumber}_normal'))) ||
        (!baseId.contains('_') &&
            dex.caughtIds.any((id) => id == baseId || id.startsWith('${baseId}_')));

    if (!hasBaseCaught) {
      return false;
    }

    // baseId is in caughtIds.
    // If instance-level tracking is active for this baseId (at least one instance is explicitly in caughtIds),
    // then only the instances explicitly in caughtIds are considered caught.
    final prefix = '${baseId}__';
    if (dex.caughtIds.any((id) => id.startsWith(prefix))) {
      return false;
    }
    if (!isSecondaryForm(baseId) && !isBaseGenderVariant) {
      final legacyPrefix = '${rawBaseNumber}__';
      if (dex.caughtIds.any((id) => id.startsWith(legacyPrefix))) {
        return false;
      }
    }

    // If no instance of baseId is explicitly in caughtIds, check customBoxes:
    if (dex.customBoxes.isNotEmpty) {
      final allInstancesOfBase = dex.customBoxes
          .expand((b) => b.pokemonIds)
          .where((id) {
            if (isPlaceholder(id)) return false;
            final b = getBaseId(id);
            final rawB = b.split('_').first;
            return b == baseId ||
                (rawB == rawBaseNumber &&
                    !isSecondaryForm(baseId) &&
                    !isSecondaryForm(b) &&
                    !isBaseGenderVariant &&
                    !(b.endsWith('_m') || b.endsWith('_f')));
          })
          .toList();

      if (allInstancesOfBase.isNotEmpty) {
        // The first/primary instance inherits caught status from baseId.
        // Duplicate/subsequent instances in custom boxes remain uncaught.
        return allInstancesOfBase.first == cleanId;
      }
    }

    // Default/standard boxes (or single instance outside customBoxes):
    return true;
  }

  /// Centralized helper to check if a Pokémon is marked as shiny in [dex].
  static bool isPokemonShiny(
    UserDex dex,
    String uniqueId, {
    DexStatusIndex? statusIndex,
  }) {
    if (statusIndex != null) return statusIndex.isShiny(uniqueId);
    if (uniqueId.isEmpty || isPlaceholder(uniqueId)) return false;
    if (uniqueId.startsWith('shiny:')) return true;
    if (dex.shinyIds.contains(uniqueId)) return true;
    final cleanId = uniqueId.startsWith('shiny:') ? uniqueId.substring(6) : uniqueId;
    if (dex.shinyIds.contains(cleanId)) return true;

    final isComposite = cleanId.contains('__');
    final baseId = getBaseId(cleanId);
    final rawNumber = cleanId.split('_').first;
    final isGenderVariant = cleanId.endsWith('_m') || cleanId.endsWith('_f');

    if (!isComposite) {
      if (!isSecondaryForm(cleanId) && !isGenderVariant &&
          (dex.shinyIds.contains(rawNumber) || dex.shinyIds.contains('${rawNumber}_normal'))) {
        return true;
      }
      if (!cleanId.contains('_') &&
          dex.shinyIds.any((id) => id == cleanId || id.startsWith('${cleanId}_'))) {
        return true;
      }
      final prefix = '${cleanId}__';
      if (dex.shinyIds.any((id) => id.startsWith(prefix))) {
        return true;
      }
      if (!isSecondaryForm(cleanId) && !isGenderVariant) {
        final legacyPrefix = '${rawNumber}__';
        if (dex.shinyIds.any((id) => id.startsWith(legacyPrefix))) {
          return true;
        }
      }
      return false;
    }

    final rawBaseNumber = baseId.split('_').first;
    final isBaseGenderVariant = baseId.endsWith('_m') || baseId.endsWith('_f');
    final bool hasBaseShiny = dex.shinyIds.contains(baseId) ||
        (!isSecondaryForm(baseId) && !isBaseGenderVariant &&
            (dex.shinyIds.contains(rawBaseNumber) || dex.shinyIds.contains('${rawBaseNumber}_normal'))) ||
        (!baseId.contains('_') &&
            dex.shinyIds.any((id) => id == baseId || id.startsWith('${baseId}_')));

    if (!hasBaseShiny) {
      return false;
    }

    final prefix = '${baseId}__';
    if (dex.shinyIds.any((id) => id.startsWith(prefix))) {
      return false;
    }
    if (!isSecondaryForm(baseId) && !isBaseGenderVariant) {
      final legacyPrefix = '${rawBaseNumber}__';
      if (dex.shinyIds.any((id) => id.startsWith(legacyPrefix))) {
        return false;
      }
    }

    if (dex.customBoxes.isNotEmpty) {
      final allInstancesOfBase = dex.customBoxes
          .expand((b) => b.pokemonIds)
          .where((id) {
            if (isPlaceholder(id)) return false;
            final b = getBaseId(id);
            final rawB = b.split('_').first;
            return b == baseId ||
                (rawB == rawBaseNumber &&
                    !isSecondaryForm(baseId) &&
                    !isSecondaryForm(b) &&
                    !isBaseGenderVariant &&
                    !(b.endsWith('_m') || b.endsWith('_f')));
          })
          .toList();

      if (allInstancesOfBase.isNotEmpty) {
        return allInstancesOfBase.first == cleanId;
      }
    }

    return true;
  }

  /// Centralized helper to check if a Pokémon is marked as alpha in [dex].
  static bool isPokemonAlpha(
    UserDex dex,
    String uniqueId, {
    DexStatusIndex? statusIndex,
  }) {
    if (statusIndex != null) return statusIndex.isAlpha(uniqueId);
    if (uniqueId.isEmpty || isPlaceholder(uniqueId)) return false;
    if (dex.alphaIds.contains(uniqueId)) return true;
    final cleanId = uniqueId.startsWith('shiny:') ? uniqueId.substring(6) : uniqueId;
    if (dex.alphaIds.contains(cleanId)) return true;

    final isComposite = cleanId.contains('__');
    final baseId = getBaseId(cleanId);
    final rawNumber = cleanId.split('_').first;
    final isGenderVariant = cleanId.endsWith('_m') || cleanId.endsWith('_f');

    if (!isComposite) {
      if (!isSecondaryForm(cleanId) && !isGenderVariant &&
          (dex.alphaIds.contains(rawNumber) || dex.alphaIds.contains('${rawNumber}_normal'))) {
        return true;
      }
      if (!cleanId.contains('_') &&
          dex.alphaIds.any((id) => id == cleanId || id.startsWith('${cleanId}_'))) {
        return true;
      }
      final prefix = '${cleanId}__';
      if (dex.alphaIds.any((id) => id.startsWith(prefix))) {
        return true;
      }
      if (!isSecondaryForm(cleanId) && !isGenderVariant) {
        final legacyPrefix = '${rawNumber}__';
        if (dex.alphaIds.any((id) => id.startsWith(legacyPrefix))) {
          return true;
        }
      }
      return false;
    }

    final rawBaseNumber = baseId.split('_').first;
    final isBaseGenderVariant = baseId.endsWith('_m') || baseId.endsWith('_f');
    final bool hasBaseAlpha = dex.alphaIds.contains(baseId) ||
        (!isSecondaryForm(baseId) && !isBaseGenderVariant &&
            (dex.alphaIds.contains(rawBaseNumber) || dex.alphaIds.contains('${rawBaseNumber}_normal'))) ||
        (!baseId.contains('_') &&
            dex.alphaIds.any((id) => id == baseId || id.startsWith('${baseId}_')));

    if (!hasBaseAlpha) {
      return false;
    }

    final prefix = '${baseId}__';
    if (dex.alphaIds.any((id) => id.startsWith(prefix))) {
      return false;
    }
    if (!isSecondaryForm(baseId) && !isBaseGenderVariant) {
      final legacyPrefix = '${rawBaseNumber}__';
      if (dex.alphaIds.any((id) => id.startsWith(legacyPrefix))) {
        return false;
      }
    }

    if (dex.customBoxes.isNotEmpty) {
      final allInstancesOfBase = dex.customBoxes
          .expand((b) => b.pokemonIds)
          .where((id) {
            if (isPlaceholder(id)) return false;
            final b = getBaseId(id);
            final rawB = b.split('_').first;
            return b == baseId ||
                (rawB == rawBaseNumber &&
                    !isSecondaryForm(baseId) &&
                    !isSecondaryForm(b) &&
                    !isBaseGenderVariant &&
                    !(b.endsWith('_m') || b.endsWith('_f')));
          })
          .toList();

      if (allInstancesOfBase.isNotEmpty) {
        return allInstancesOfBase.first == cleanId;
      }
    }

    return true;
  }

  /// Ensures that if [baseId] is caught in [dex] (in legacy format without instance-level IDs),
  /// the existing primary instance in [dex.customBoxes] is explicitly recorded in [caughtIds]
  /// (and [shinyIds], [alphaIds]) before a new instance of [baseId] is inserted.
  static void ensurePrimaryInstancePersisted(UserDex dex, String baseId, [DatabaseService? databaseService]) {
    if (dex.customBoxes.isEmpty || baseId.isEmpty) return;
    final allInstances = dex.customBoxes
        .expand((b) => b.pokemonIds)
        .where((id) => !isPlaceholder(id) && getBaseId(id) == baseId)
        .toList();
    if (allInstances.isEmpty) return;
    final primary = allInstances.first;
    final prefix = '${baseId}__';
    final db = databaseService ?? DatabaseService.instance;

    if (dex.caughtIds.contains(baseId) && !dex.caughtIds.any((id) => id.startsWith(prefix))) {
      if (!dex.caughtIds.contains(primary)) {
        dex.caughtIds.add(primary);
        try {
          db.savePokemonStatus(dex.id, primary, isCaught: true).catchError((_) {});
        } catch (_) {}
      }
    }
    if (dex.shinyIds.contains(baseId) && !dex.shinyIds.any((id) => id.startsWith(prefix))) {
      if (!dex.shinyIds.contains(primary)) {
        dex.shinyIds.add(primary);
        try {
          db.savePokemonStatus(dex.id, primary, isShiny: true).catchError((_) {});
        } catch (_) {}
      }
    }
    if (dex.alphaIds.contains(baseId) && !dex.alphaIds.any((id) => id.startsWith(prefix))) {
      if (!dex.alphaIds.contains(primary)) {
        dex.alphaIds.add(primary);
        try {
          db.savePokemonStatus(dex.id, primary, isAlpha: true).catchError((_) {});
        } catch (_) {}
      }
    }
  }

  /// Normalizes [uniqueId] to its canonical tracking key so dual representations
  /// of the same base species (e.g. `'1_normal'` and `'1'`, or `'487_altered'`
  /// and `'487'`) deduplicate to a single entry while secondary, gender, special,
  /// move, and ability IDs remain distinct.
  static String normalizeCanonicalId(String uniqueId) =>
      core.normalizeCanonicalPokemonId(uniqueId);

  /// Returns whether [uniqueId] is ignored in [dex], matching canonical base
  /// aliases (e.g. `'1_normal'` <-> `'1'`) without ignoring secondary forms.
  static bool isEntryIgnored(
    UserDex dex,
    String uniqueId, {
    DexStatusIndex? statusIndex,
  }) =>
      statusIndex != null
          ? statusIndex.isIgnored(uniqueId)
          : core.isCanonicalEntryIgnored(dex, uniqueId);

  static bool _matchesActiveBoxEntry(
    String slotId,
    Set<String> activeBaseIds,
    List<DexDisplayEntry> activeEntries,
  ) {
    final baseId = getBaseId(slotId);
    if (activeBaseIds.contains(baseId)) return true;
    if (baseId.contains('_special_')) {
      final parts = baseId.split('_special_');
      final pid = int.tryParse(parts[0]);
      if (pid != null) {
        final specParts = parts[1].split('_');
        final specType = specParts.length > 1 ? specParts[1] : '';
        final specRegion = specParts.length > 2 ? specParts[2] : '';
        return activeEntries.any((e) {
          if (e.pokemon.id != pid) return false;
          if (!e.uniqueId.contains('_special_')) return false;
          final eSpecParts = e.uniqueId.split('_special_')[1].split('_');
          final eType = eSpecParts.length > 1 ? eSpecParts[1] : '';
          final eRegion = eSpecParts.length > 2 ? eSpecParts[2] : '';
          return (specType.isEmpty || eType == specType) &&
              (specRegion.isEmpty || eRegion == specRegion);
        });
      }
    }
    return false;
  }

  /// Returns the total count of caught Pokémon in [dex].
  /// Accurately counts caught box slots if custom boxes exist, or caught unique species.
  static int getCaughtCount(UserDex dex) => core.countUniqueDexCaught(dex);

  /// Calculates accurate progress stats (total entries, caught count, percent)
  /// respecting custom boxes, ignored IDs, and whether forms, trades, or gifts are enabled.
  /// Guarantees that caughtCount will NEVER exceed totalCount.
  static TrackerDexProgress computeDexProgress(
    UserDex dex, {
    List<Pokemon>? allPokemon,
    List<Map<String, dynamic>>? specialObtainables,
    int? totalMovesCount,
    int? totalAbilitiesCount,
  }) {
    if (dex.region == 'moves_dex') {
      final caught = getCaughtCount(dex);
      final total = totalMovesCount ?? 0;
      final effectiveTotal = total >= caught ? total : caught;
      return TrackerDexProgress(
        caughtCount: caught,
        totalCount: effectiveTotal,
        percent: effectiveTotal > 0 ? (caught / effectiveTotal).clamp(0.0, 1.0) : 0.0,
      );
    }
    if (dex.region == 'abilities_dex') {
      final caught = getCaughtCount(dex);
      final total = totalAbilitiesCount ?? 0;
      final effectiveTotal = total >= caught ? total : caught;
      return TrackerDexProgress(
        caughtCount: caught,
        totalCount: effectiveTotal,
        percent: effectiveTotal > 0 ? (caught / effectiveTotal).clamp(0.0, 1.0) : 0.0,
      );
    }

    final statusIndex = DexStatusIndex.fromDex(dex);

    if (dex.customBoxes.isNotEmpty) {
      var occupied = dex.customBoxes
          .expand((b) => b.pokemonIds)
          .where((id) =>
              id.isNotEmpty &&
              !isPlaceholder(id) &&
              !isEntryIgnored(dex, id, statusIndex: statusIndex))
          .toList();

      if (allPokemon != null && allPokemon.isNotEmpty) {
        final activeEntries = buildDisplayEntries(
          dex,
          allPokemon,
          specialObtainables ?? const [],
        ).where((e) =>
            e.uniqueId.isNotEmpty &&
            !e.isPlaceholder &&
            !isEntryIgnored(dex, e.uniqueId, statusIndex: statusIndex)).toList();

        if (activeEntries.isNotEmpty || dex.region != 'custom_empty') {
          final activeBaseIds = activeEntries.map((e) => e.uniqueId).toSet();
          occupied = occupied
              .where((id) => _matchesActiveBoxEntry(id, activeBaseIds, activeEntries))
              .toList();
        }
      }

      final total = occupied.length;
      final caught = occupied
          .where((id) => isPokemonCaught(dex, id, statusIndex: statusIndex))
          .length;
      final percent = total > 0 ? (caught / total).clamp(0.0, 1.0) : 0.0;
      return TrackerDexProgress(
        caughtCount: caught,
        totalCount: total,
        percent: percent,
      );
    }

    if (allPokemon != null && allPokemon.isNotEmpty) {
      final entries = buildDisplayEntries(
        dex,
        allPokemon,
        specialObtainables ?? const [],
      );
      final validEntries = entries.where((e) {
        if (e.uniqueId.isEmpty || e.isPlaceholder) return false;
        if (isEntryIgnored(dex, e.uniqueId, statusIndex: statusIndex)) {
          return false;
        }
        return true;
      }).toList();
      final total = validEntries.length;
      final caught = validEntries
          .where(
            (e) => isPokemonCaught(dex, e.uniqueId, statusIndex: statusIndex),
          )
          .length;
      final percent = total > 0 ? (caught / total).clamp(0.0, 1.0) : 0.0;
      return TrackerDexProgress(
        caughtCount: caught,
        totalCount: total,
        percent: percent,
      );
    }

    int caught = getCaughtCount(dex);
    int fallbackTotal = (dex.region == 'national' || dex.region == 'national_overall')
        ? 1025
        : (caught > 151 ? caught : 151);

    if (caught > fallbackTotal) {
      caught = fallbackTotal;
    }
    final percent = fallbackTotal > 0 ? (caught / fallbackTotal).clamp(0.0, 1.0) : 0.0;
    return TrackerDexProgress(
      caughtCount: caught,
      totalCount: fallbackTotal,
      percent: percent,
    );
  }

  /// Groups [entries] into a list of [BoxData] representations,
  /// honoring custom box configurations or falling back to standard regional bucketing.
  static List<BoxData> generateBoxes(
    List<DexDisplayEntry> entries,
    bool separateForms,
    UserDex liveDex, {
    String? language,
  }) =>
      DexBoxPacker.generateBoxes(
        entries,
        separateForms,
        liveDex,
        language: language,
      );

  /// Constructs the flat list of [DexDisplayEntry] items for the current [liveDex],
  /// including base Pok\u00e9mon, enabled regional/cosmetic forms, and special obtainables.
  static List<DexDisplayEntry> buildDisplayEntries(
    UserDex liveDex,
    List<Pokemon> pokemonList,
    List<Map<String, dynamic>> specialObtainables, {
    String? language,
  }) =>
      DexEntryBuilder.buildDisplayEntries(
        liveDex,
        pokemonList,
        specialObtainables,
        language: language,
      );

  static Future<bool> isAlphaEligible(DexDisplayEntry entry) async {
    if (entry.uniqueId.contains('_special_')) {
      return false;
    }

    final uidLower = entry.uniqueId.toLowerCase();
    final formName = entry.resolvedForm?.name.toLowerCase() ?? '';
    if (entry.pokemon.id == 25 &&
        (formName.contains('cap') ||
            uidLower.contains('cap') ||
            ShinyLockService.isCosplayPikachuForm(formName, uidLower) ||
            formName == 'starter' ||
            uidLower.contains('starter'))) {
      return false;
    }
    if (entry.pokemon.id == 172 &&
        (formName == 'spiky-eared' ||
            uidLower.contains('spiky-eared') ||
            uidLower.contains('spiky_eared'))) {
      return false;
    }
    if (entry.pokemon.id == 133 &&
        (formName == 'starter' || uidLower.contains('starter'))) {
      return false;
    }

    final db = await DatabaseService.instance.appDatabase;
    final specialCheck = await db.query(
      'special_dexes',
      columns: ['pokemon_id'],
      where: 'pokemon_id = ? AND (dex_name = ? OR dex_name = ?)',
      whereArgs: [entry.pokemon.id, 'legendary-dex', 'mythical-dex'],
      limit: 1,
    );
    if (specialCheck.isNotEmpty) return false;

    final regionCheck = await db.query(
      'dex_orders',
      columns: ['pokemon_id'],
      where:
          'pokemon_id = ? AND (dex_name = ? OR dex_name = ? OR dex_name = ?)',
      whereArgs: [
        entry.pokemon.id,
        'hisui_regional',
        'lumiose_regional',
        'lumiose_dimensions_regional',
      ],
      limit: 1,
    );
    return regionCheck.isNotEmpty;
  }
}

