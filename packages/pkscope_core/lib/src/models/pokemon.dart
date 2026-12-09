import 'dart:convert';

class Pokemon {
  final int id;
  final String nameDe;
  final String nameEn;
  final Map<String, String> names;
  final bool hasGenderDifferences;
  final int genderRate;
  final int captureRate;
  final int evolutionChainId;
  final List<String> eggGroups;
  final double weight;
  final int speed;
  final List<PokemonForm> forms;
  final List<String> catchRateTags;

  static const Map<String, String> _languageAliases = {
    'zh': 'zh-hans',
    'zh-cn': 'zh-hans',
    'zh-sg': 'zh-hans',
    'zh-cmn-hans': 'zh-hans',
    'zh-tw': 'zh-hant',
    'zh-hk': 'zh-hant',
    'zh-mo': 'zh-hant',
    'zh-cmn-hant': 'zh-hant',
  };

  Pokemon({
    required this.id,
    required this.nameDe,
    required this.nameEn,
    Map<String, String>? names,
    required this.hasGenderDifferences,
    required this.genderRate,
    required this.captureRate,
    required this.evolutionChainId,
    required this.eggGroups,
    required this.weight,
    required this.speed,
    required this.forms,
    this.catchRateTags = const [],
  }) : names = _normalizeNamesMap(names, nameDe, nameEn);

  static Map<String, String> _normalizeNamesMap(
    Map<String, String>? rawNames,
    String defaultDe,
    String defaultEn,
  ) {
    final result = <String, String>{};
    if (rawNames != null) {
      for (final entry in rawNames.entries) {
        result[entry.key.toLowerCase().replaceAll('_', '-')] = entry.value;
      }
    }
    if (!result.containsKey('de') && defaultDe != 'Unknown') {
      result['de'] = defaultDe;
    }
    if (!result.containsKey('en') && defaultEn != 'Unknown') {
      result['en'] = defaultEn;
    }
    return result;
  }

  factory Pokemon.fromMap(
    Map<String, dynamic> map, [
    List<PokemonForm> forms = const [],
  ]) {
    final names = <String, String>{};
    for (final key in map.keys) {
      if (key.startsWith('name_')) {
        final langKey = key.substring(5).toLowerCase().replaceAll('_', '-');
        final val = map[key]?.toString();
        if (val != null && val.isNotEmpty) {
          names[langKey] = val;
        }
      }
    }

    final de = names['de'] ?? map['name_de']?.toString() ?? 'Unknown';
    final en = names['en'] ?? map['name_en']?.toString() ?? 'Unknown';
    names['de'] = de;
    names['en'] = en;

    return Pokemon(
      id: (map['id'] as num?)?.toInt() ?? 0,
      nameDe: de,
      nameEn: en,
      names: names,
      hasGenderDifferences:
          (map['has_gender_differences'] as num?)?.toInt() == 1,
      genderRate: (map['gender_rate'] as num?)?.toInt() ?? -1,
      captureRate: (map['capture_rate'] as num?)?.toInt() ?? 255,
      evolutionChainId: (map['evolution_chain_id'] as num?)?.toInt() ?? -1,
      eggGroups: (map['egg_groups']?.toString() ?? '')
          .split(',')
          .where((e) => e.isNotEmpty)
          .toList(),
      weight: (map['weight'] as num?)?.toDouble() ?? 0.0,
      speed: (map['speed'] as num?)?.toInt() ?? 0,
      forms: forms,
      catchRateTags: (map['catch_rate_tags']?.toString() ?? '')
          .split(',')
          .where((e) => e.isNotEmpty)
          .toList(),
    );
  }

  String getName(String languageCode) {
    final normalized = languageCode.toLowerCase().replaceAll('_', '-');

    // 1. Direct O(1) hash map lookup
    final direct = names[normalized];
    if (direct != null && direct.isNotEmpty) {
      return direct;
    }

    // 2. Regional / generic alias lookup (e.g. zh, zh-cn -> zh-hans)
    final alias = _languageAliases[normalized];
    if (alias != null) {
      final aliased = names[alias];
      if (aliased != null && aliased.isNotEmpty) {
        return aliased;
      }
    }

    // 3. Fallbacks
    if (normalized == 'de') {
      return nameDe != 'Unknown' ? nameDe : nameEn;
    }
    return nameEn != 'Unknown'
        ? nameEn
        : (nameDe != 'Unknown' ? nameDe : 'Unknown');
  }

  bool get isUltraBeast => catchRateTags.contains('ultra_beast');
  bool get isMoonBallTarget => catchRateTags.contains('moon_ball');
  bool get isFastBallGen2Target => catchRateTags.contains('fast_ball_gen2');
}

class PastTypeEntry {
  final int maxGen;
  final List<String> types;

  const PastTypeEntry({required this.maxGen, required this.types});

  factory PastTypeEntry.fromJson(Map<String, dynamic> json) {
    final maxGen = (json['max_gen'] as num?)?.toInt() ?? 0;
    final rawTypes = json['types'];
    final types = rawTypes is List
        ? rawTypes.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
        : const <String>[];
    return PastTypeEntry(maxGen: maxGen, types: types);
  }

  Map<String, dynamic> toJson() => {
    'max_gen': maxGen,
    'types': types,
  };
}

class PokemonForm {
  final String name;
  final String formType;
  final int minGen;
  final int imageId;
  final List<String> types;
  final List<PastTypeEntry> pastTypes;
  final List<String> exclusiveRegions;
  final String? forcedTeraType;

  PokemonForm({
    required this.name,
    required this.formType,
    required this.minGen,
    required this.imageId,
    required this.types,
    this.pastTypes = const [],
    required this.exclusiveRegions,
    this.forcedTeraType,
  });

  /// Returns the types active in [generation], or current [types] if [generation] is null or unaffected.
  List<String> getTypesForGeneration(int? generation) {
    if (generation == null || pastTypes.isEmpty) return types;
    for (final entry in pastTypes) {
      if (generation <= entry.maxGen) {
        return entry.types;
      }
    }
    return types;
  }

  static List<PastTypeEntry> _parsePastTypes(dynamic raw) {
    if (raw == null) return const [];
    final str = raw.toString().trim();
    if (str.isEmpty) return const [];
    try {
      final decoded = jsonDecode(str);
      if (decoded is! List) return const [];
      final entries = <PastTypeEntry>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final entry = PastTypeEntry.fromJson(item);
          if (entry.maxGen > 0 && entry.types.isNotEmpty) {
            entries.add(entry);
          }
        } else if (item is Map) {
          final entry = PastTypeEntry.fromJson(Map<String, dynamic>.from(item));
          if (entry.maxGen > 0 && entry.types.isNotEmpty) {
            entries.add(entry);
          }
        }
      }
      entries.sort((a, b) => a.maxGen.compareTo(b.maxGen));
      return entries;
    } catch (_) {
      return const [];
    }
  }

  factory PokemonForm.fromMap(Map<String, dynamic> map) {
    return PokemonForm(
      name: map['name']?.toString() ?? 'normal',
      formType: map['form_type']?.toString() ?? 'other',
      minGen: (map['min_gen'] as num?)?.toInt() ?? 9,
      imageId: (map['image_id'] as num?)?.toInt() ?? 0,
      types: (map['types']?.toString() ?? '')
          .split(',')
          .where((e) => e.isNotEmpty)
          .toList(),
      pastTypes: _parsePastTypes(map['past_types']),
      exclusiveRegions: (map['exclusive_regions']?.toString() ?? '')
          .split(',')
          .where((e) => e.isNotEmpty)
          .toList(),
      forcedTeraType: map['forced_tera_type'] as String?,
    );
  }
}
