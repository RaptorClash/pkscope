import 'dart:convert';
import 'dex_sync_link.dart';
import 'pokemon_entry_metadata.dart';
class CustomBoxState {
  String title;
  List<String> pokemonIds;
  String regionKey;
  int columns;
  int rows;
  bool autoFlow;
  bool autoShift;
  bool strictLimits;
  bool patternAutoCreate;
  bool autoDeleteEmpty;

  CustomBoxState({
    required this.title,
    required this.pokemonIds,
    this.regionKey = 'custom',
    this.columns = 6,
    this.rows = 5,
    this.autoFlow = false,
    this.autoShift = true,
    this.strictLimits = true,
    this.patternAutoCreate = true,
    this.autoDeleteEmpty = true,
  });

  /// Computed grid capacity for the box.
  int get capacity => columns * rows;

  /// Creates a copy of this box state with optional overrides.
  CustomBoxState copyWith({
    String? title,
    List<String>? pokemonIds,
    String? regionKey,
    int? columns,
    int? rows,
    bool? autoFlow,
    bool? autoShift,
    bool? strictLimits,
    bool? patternAutoCreate,
    bool? autoDeleteEmpty,
  }) {
    return CustomBoxState(
      title: title ?? this.title,
      pokemonIds: pokemonIds ?? List<String>.from(this.pokemonIds),
      regionKey: regionKey ?? this.regionKey,
      columns: columns ?? this.columns,
      rows: rows ?? this.rows,
      autoFlow: autoFlow ?? this.autoFlow,
      autoShift: autoShift ?? this.autoShift,
      strictLimits: strictLimits ?? this.strictLimits,
      patternAutoCreate: patternAutoCreate ?? this.patternAutoCreate,
      autoDeleteEmpty: autoDeleteEmpty ?? this.autoDeleteEmpty,
    );
  }

  Map<String, dynamic> toMap() => {
    'title': title,
    'pokemonIds': pokemonIds,
    'regionKey': regionKey,
    'columns': columns,
    'rows': rows,
    'autoFlow': autoFlow,
    'autoShift': autoShift,
    'strictLimits': strictLimits,
    'patternAutoCreate': patternAutoCreate,
    'autoDeleteEmpty': autoDeleteEmpty,
  };

  factory CustomBoxState.fromMap(Map<String, dynamic> map) => CustomBoxState(
    title: map['title']?.toString() ?? 'Box',
    pokemonIds: List<String>.from(map['pokemonIds'] ?? []),
    regionKey: map['regionKey']?.toString() ?? 'custom',
    columns: (map['columns'] as int?) ?? 6,
    rows: (map['rows'] as int?) ?? 5,
    autoFlow: (map['autoFlow'] as bool?) ?? false,
    autoShift: (map['autoShift'] as bool?) ?? true,
    strictLimits: (map['strictLimits'] as bool?) ?? true,
    patternAutoCreate: (map['patternAutoCreate'] as bool?) ?? true,
    autoDeleteEmpty: (map['autoDeleteEmpty'] as bool?) ?? true,
  );
}

class UserDex {
  final String id;
  final String title;
  final String region;
  final bool includeGenders;
  final bool includeRegional;
  final bool includeMega;
  final bool includeGMax;
  final bool includeOther;
  final bool includeTrades;
  final bool includeGifts;
  final bool includeGlitch;
  final bool includeEvents;
  final bool includeUnderleveled;
  List<String> eventRegions;
  List<String> eventCategories;
  List<String> eventTypes;
  String eventViewMode;
  List<String> specialGames;
  final bool isShinyDex;
  List<String> caughtIds;
  List<String> shinyIds;
  List<String> ignoredIds;
  List<String> alphaIds;
  String viewMode;
  String sortMode;
  String megaSort;
  String gmaxSort;
  String regionalSort;
  Map<String, List<String>> caughtRibbons = {};
  Map<String, List<String>> caughtTeraTypes = {};
  Map<String, List<String>> caughtLanguages = {};
  Map<String, PokemonEntryMetadata> entryMetadata = {};
  List<CustomBoxState> customBoxes = [];
  List<DexSyncLink> syncLinks = [];

  UserDex({
    required this.id,
    required this.title,
    required this.region,
    required this.includeGenders,
    required this.includeRegional,
    required this.includeMega,
    required this.includeGMax,
    required this.includeOther,
    this.includeTrades = false,
    this.includeGifts = false,
    this.includeGlitch = false,
    this.includeEvents = false,
    this.includeUnderleveled = false,
    List<String>? eventRegions,
    List<String>? eventCategories,
    List<String>? eventTypes,
    this.eventViewMode = 'by_event',
    List<String>? specialGames,
    required this.isShinyDex,
    List<String>? caughtIds,
    List<String>? shinyIds,
    List<String>? ignoredIds,
    List<String>? alphaIds,
    this.viewMode = 'list',
    List<CustomBoxState>? customBoxes,
    this.sortMode = 'dex',
    this.megaSort = 'origin',
    this.gmaxSort = 'origin',
    this.regionalSort = 'mechanic',
    Map<String, List<String>>? caughtRibbons,
    Map<String, List<String>>? caughtTeraTypes,
    Map<String, List<String>>? caughtLanguages,
    Map<String, PokemonEntryMetadata>? entryMetadata,
    List<DexSyncLink>? syncLinks,
  })  : eventRegions = eventRegions != null ? List.from(eventRegions) : [],
        eventCategories = eventCategories != null ? List.from(eventCategories) : [],
        eventTypes = eventTypes != null ? List.from(eventTypes) : [],
        specialGames = specialGames != null ? List.from(specialGames) : [],
        caughtIds = caughtIds != null ? List.from(caughtIds) : [],
        shinyIds = shinyIds != null ? List.from(shinyIds) : [],
        ignoredIds = ignoredIds != null ? List.from(ignoredIds) : [],
        alphaIds = alphaIds != null ? List.from(alphaIds) : [],
        customBoxes = customBoxes != null ? List.from(customBoxes) : [],
        caughtRibbons = caughtRibbons != null ? Map.from(caughtRibbons) : {},
        caughtTeraTypes = caughtTeraTypes != null ? Map.from(caughtTeraTypes) : {},
        caughtLanguages = caughtLanguages != null ? Map.from(caughtLanguages) : {},
        entryMetadata = entryMetadata != null ? Map.from(entryMetadata) : {},
        syncLinks = syncLinks != null ? List.from(syncLinks) : [];

  factory UserDex.fallback([String id = '']) => UserDex(
    id: id,
    title: '',
    region: 'kanto',
    includeGenders: false,
    includeRegional: false,
    includeMega: false,
    includeGMax: false,
    includeOther: false,
    includeTrades: false,
    includeGifts: false,
    includeGlitch: false,
    isShinyDex: false,
    customBoxes: [],
  );

  /// Returns a deep-enough copy of this [UserDex] preserving all flags, tracking lists, and metadata maps.
  UserDex copyWith({
    String? id,
    String? title,
    String? region,
    bool? includeGenders,
    bool? includeRegional,
    bool? includeMega,
    bool? includeGMax,
    bool? includeOther,
    bool? includeTrades,
    bool? includeGifts,
    bool? includeGlitch,
    bool? includeEvents,
    bool? includeUnderleveled,
    List<String>? eventRegions,
    List<String>? eventCategories,
    List<String>? eventTypes,
    String? eventViewMode,
    List<String>? specialGames,
    bool? isShinyDex,
    List<String>? caughtIds,
    List<String>? shinyIds,
    List<String>? ignoredIds,
    List<String>? alphaIds,
    String? viewMode,
    String? sortMode,
    String? megaSort,
    String? gmaxSort,
    String? regionalSort,
    Map<String, List<String>>? caughtRibbons,
    Map<String, List<String>>? caughtTeraTypes,
    Map<String, List<String>>? caughtLanguages,
    Map<String, PokemonEntryMetadata>? entryMetadata,
    List<CustomBoxState>? customBoxes,
    List<DexSyncLink>? syncLinks,
  }) {
    Map<String, List<String>> cloneListMap(Map<String, List<String>> source) => {
      for (final e in source.entries) e.key: List<String>.from(e.value),
    };
    Map<String, PokemonEntryMetadata> cloneMetaMap(
      Map<String, PokemonEntryMetadata> source,
    ) => {for (final e in source.entries) e.key: e.value};

    return UserDex(
      id: id ?? this.id,
      title: title ?? this.title,
      region: region ?? this.region,
      includeGenders: includeGenders ?? this.includeGenders,
      includeRegional: includeRegional ?? this.includeRegional,
      includeMega: includeMega ?? this.includeMega,
      includeGMax: includeGMax ?? this.includeGMax,
      includeOther: includeOther ?? this.includeOther,
      includeTrades: includeTrades ?? this.includeTrades,
      includeGifts: includeGifts ?? this.includeGifts,
      includeGlitch: includeGlitch ?? this.includeGlitch,
      includeEvents: includeEvents ?? this.includeEvents,
      includeUnderleveled: includeUnderleveled ?? this.includeUnderleveled,
      eventRegions: eventRegions ?? List<String>.from(this.eventRegions),
      eventCategories: eventCategories ?? List<String>.from(this.eventCategories),
      eventTypes: eventTypes ?? List<String>.from(this.eventTypes),
      eventViewMode: eventViewMode ?? this.eventViewMode,
      specialGames: specialGames ?? List<String>.from(this.specialGames),
      isShinyDex: isShinyDex ?? this.isShinyDex,
      caughtIds: caughtIds ?? this.caughtIds,
      shinyIds: shinyIds ?? this.shinyIds,
      ignoredIds: ignoredIds ?? this.ignoredIds,
      alphaIds: alphaIds ?? this.alphaIds,
      viewMode: viewMode ?? this.viewMode,
      sortMode: sortMode ?? this.sortMode,
      megaSort: megaSort ?? this.megaSort,
      gmaxSort: gmaxSort ?? this.gmaxSort,
      regionalSort: regionalSort ?? this.regionalSort,
      caughtRibbons: caughtRibbons != null ? cloneListMap(caughtRibbons) : cloneListMap(this.caughtRibbons),
      caughtTeraTypes: caughtTeraTypes != null ? cloneListMap(caughtTeraTypes) : cloneListMap(this.caughtTeraTypes),
      caughtLanguages: caughtLanguages != null ? cloneListMap(caughtLanguages) : cloneListMap(this.caughtLanguages),
      entryMetadata: entryMetadata != null ? cloneMetaMap(entryMetadata) : cloneMetaMap(this.entryMetadata),
      customBoxes: customBoxes ?? this.customBoxes.map((b) => b.copyWith()).toList(),
      syncLinks: syncLinks ?? List<DexSyncLink>.from(this.syncLinks),
    );
  }

  factory UserDex.fromMap(Map<String, dynamic> map) {
    return UserDex(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      region: map['region']?.toString() ?? '',
      includeGenders: (map['include_genders'] as num?)?.toInt() == 1,
      includeRegional: (map['include_regional'] as num?)?.toInt() == 1,
      includeMega: (map['include_mega'] as num?)?.toInt() == 1,
      includeGMax: (map['include_gmax'] as num?)?.toInt() == 1,
      includeOther: (map['include_other'] as num?)?.toInt() == 1,
      includeTrades: (map['include_trades'] as num?)?.toInt() == 1,
      includeGifts: (map['include_gifts'] as num?)?.toInt() == 1,
      includeGlitch: (map['include_glitch'] as num?)?.toInt() == 1,
      includeEvents: (map['include_events'] as num?)?.toInt() == 1,
      includeUnderleveled: (map['include_underleveled'] as num?)?.toInt() == 1,
      eventRegions: _decodeStringList(map['event_regions']),
      eventCategories: _decodeStringList(map['event_categories']),
      eventTypes: _decodeStringList(map['event_types']),
      eventViewMode: map['event_view_mode']?.toString().isNotEmpty == true
          ? map['event_view_mode'].toString()
          : 'by_event',
      specialGames: _decodeStringList(map['special_games']),
      isShinyDex: (map['is_shiny_dex'] as num?)?.toInt() == 1,
      viewMode: map['view_mode']?.toString() ?? 'list',
      sortMode: map['sort_mode']?.toString() ?? 'dex',
      alphaIds: [],
      caughtIds: [],
      shinyIds: [],
      ignoredIds: [],
      megaSort: map['mega_sort']?.toString() ?? 'origin',
      gmaxSort: map['gmax_sort']?.toString() ?? 'origin',
      regionalSort: map['regional_sort']?.toString() ?? 'mechanic',
      customBoxes: _decodeCustomBoxes(map['custom_boxes']),
      syncLinks: _decodeSyncLinks(map['sync_links']),
      caughtRibbons: {},
      caughtTeraTypes: {},
      caughtLanguages: {},
      entryMetadata: {},
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'region': region,
      'include_genders': includeGenders ? 1 : 0,
      'include_regional': includeRegional ? 1 : 0,
      'include_mega': includeMega ? 1 : 0,
      'include_gmax': includeGMax ? 1 : 0,
      'include_other': includeOther ? 1 : 0,
      'include_trades': includeTrades ? 1 : 0,
      'include_gifts': includeGifts ? 1 : 0,
      'include_glitch': includeGlitch ? 1 : 0,
      'include_events': includeEvents ? 1 : 0,
      'include_underleveled': includeUnderleveled ? 1 : 0,
      'event_regions': jsonEncode(eventRegions),
      'event_categories': jsonEncode(eventCategories),
      'event_types': jsonEncode(eventTypes),
      'event_view_mode': eventViewMode,
      'special_games': jsonEncode(specialGames),
      'is_shiny_dex': isShinyDex ? 1 : 0,
      'view_mode': viewMode,
      'sort_mode': sortMode,
      'mega_sort': megaSort,
      'gmax_sort': gmaxSort,
      'regional_sort': regionalSort,
      'custom_boxes': jsonEncode(customBoxes.map((e) => e.toMap()).toList()),
      'sync_links': jsonEncode(syncLinks.map((e) => e.toJson()).toList()),
      'caught_ids': caughtIds.join(','),
      'shiny_ids': shinyIds.join(','),
      'alpha_ids': alphaIds.join(','),
      'caught_languages': caughtLanguages.map(
        (key, value) => MapEntry(key, value.join(',')),
      ),
      'caught_ribbons': caughtRibbons.map(
        (key, value) => MapEntry(key, value.join(',')),
      ),
      'caught_tera_types': caughtTeraTypes.map(
        (key, value) => MapEntry(key, value.join(',')),
      ),
    };
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'region': region,
      'includeGenders': includeGenders,
      'includeRegional': includeRegional,
      'includeMega': includeMega,
      'includeGMax': includeGMax,
      'includeOther': includeOther,
      'includeTrades': includeTrades,
      'includeGifts': includeGifts,
      'includeGlitch': includeGlitch,
      'includeEvents': includeEvents,
      'includeUnderleveled': includeUnderleveled,
      'eventRegions': eventRegions,
      'eventCategories': eventCategories,
      'eventTypes': eventTypes,
      'eventViewMode': eventViewMode,
      'specialGames': specialGames,
      'isShinyDex': isShinyDex,
      'viewMode': viewMode,
      'sortMode': sortMode,
      'megaSort': megaSort,
      'gmaxSort': gmaxSort,
      'regionalSort': regionalSort,
      'customBoxes': customBoxes.map((e) => e.toMap()).toList(),
      'syncLinks': syncLinks.map((e) => e.toJson()).toList(),
      'alphaIds': alphaIds,
      'caughtIds': caughtIds,
      'shinyIds': shinyIds,
      'ignoredIds': ignoredIds,
      'caughtRibbons': caughtRibbons,
      'caughtTeraTypes': caughtTeraTypes,
      'caughtLanguages': caughtLanguages,
      'entryMetadata': {
        for (final entry in entryMetadata.entries)
          if (entry.value.isNotEmpty) entry.key: entry.value.toJson(),
      },
    };
  }

  factory UserDex.fromJson(Map<String, dynamic> json) {
    return UserDex(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      region: json['region']?.toString() ?? '',
      includeGenders: json['includeGenders'] ?? false,
      includeRegional: json['includeRegional'] ?? false,
      includeMega: json['includeMega'] ?? false,
      includeGMax: json['includeGMax'] ?? false,
      includeOther: json['includeOther'] ?? false,
      includeTrades: json['includeTrades'] ?? false,
      includeGifts: json['includeGifts'] ?? false,
      includeGlitch: json['includeGlitch'] ?? false,
      includeEvents: json['includeEvents'] ?? false,
      includeUnderleveled: json['includeUnderleveled'] ?? false,
      eventRegions: _decodeStringList(json['eventRegions']),
      eventCategories: _decodeStringList(json['eventCategories']),
      eventTypes: _decodeStringList(json['eventTypes']),
      eventViewMode: json['eventViewMode']?.toString().isNotEmpty == true
          ? json['eventViewMode'].toString()
          : 'by_event',
      specialGames: _decodeStringList(json['specialGames']),
      isShinyDex: json['isShinyDex'] ?? false,
      viewMode: json['viewMode']?.toString() ?? 'list',
      sortMode: json['sortMode']?.toString() ?? 'dex',
      megaSort: json['megaSort']?.toString() ?? 'origin',
      gmaxSort: json['gmaxSort']?.toString() ?? 'origin',
      regionalSort: json['regionalSort']?.toString() ?? 'mechanic',
      customBoxes: json['customBoxes'] != null
          ? List<CustomBoxState>.from((json['customBoxes'] as List).map((x) => CustomBoxState.fromMap(x)))
          : [],
      syncLinks: _decodeSyncLinks(json['syncLinks']),
      alphaIds: List<String>.from(json['alphaIds'] ?? []),
      caughtIds: List<String>.from(json['caughtIds'] ?? []),
      shinyIds: List<String>.from(json['shinyIds'] ?? []),
      ignoredIds: List<String>.from(json['ignoredIds'] ?? []),
      caughtRibbons: Map<String, List<String>>.from(
        (json['caughtRibbons'] ?? {}).map(
          (key, value) => MapEntry(key.toString(), List<String>.from(value)),
        ),
      ),
      caughtTeraTypes: Map<String, List<String>>.from(
        (json['caughtTeraTypes'] ?? {}).map(
          (key, value) => MapEntry(key.toString(), List<String>.from(value)),
        ),
      ),
      caughtLanguages: Map<String, List<String>>.from(
        (json['caughtLanguages'] ?? {}).map(
          (key, value) => MapEntry(key.toString(), List<String>.from(value)),
        ),
      ),
      entryMetadata: _decodeEntryMetadata(json['entryMetadata']),
    );
  }

  static Map<String, PokemonEntryMetadata> _decodeEntryMetadata(Object? raw) {
    if (raw is! Map) return {};
    final out = <String, PokemonEntryMetadata>{};
    for (final entry in raw.entries) {
      final value = entry.value;
      if (value is Map<String, dynamic>) {
        final parsed = PokemonEntryMetadata.fromJson(value);
        if (parsed.isNotEmpty) out[entry.key.toString()] = parsed;
      } else if (value is Map) {
        final parsed = PokemonEntryMetadata.fromJson(
          Map<String, dynamic>.from(value),
        );
        if (parsed.isNotEmpty) out[entry.key.toString()] = parsed;
      }
    }
    return out;
  }

  static List<DexSyncLink> _decodeSyncLinks(Object? raw) {
    if (raw == null) return [];
    List<dynamic>? list;
    if (raw is List) {
      list = raw;
    } else {
      final str = raw.toString().trim();
      if (str.isEmpty) return [];
      try {
        final decoded = jsonDecode(str);
        if (decoded is List) list = decoded;
      } catch (_) {}
    }
    if (list == null) return [];
    final links = <DexSyncLink>[];
    for (final item in list) {
      if (item is Map<String, dynamic>) {
        final parsed = DexSyncLink.fromJson(item);
        if (parsed.targetDexId.isNotEmpty) links.add(parsed);
      } else if (item is Map) {
        final parsed = DexSyncLink.fromJson(Map<String, dynamic>.from(item));
        if (parsed.targetDexId.isNotEmpty) links.add(parsed);
      }
    }
    return links;
  }

  static List<CustomBoxState> _decodeCustomBoxes(Object? raw) {
    if (raw == null) return [];
    List<dynamic>? list;
    if (raw is List) {
      list = raw;
    } else {
      final str = raw.toString().trim();
      if (str.isEmpty) return [];
      try {
        final decoded = jsonDecode(str);
        if (decoded is List) list = decoded;
      } catch (_) {}
    }
    if (list == null) return [];
    final boxes = <CustomBoxState>[];
    for (final item in list) {
      try {
        if (item is Map<String, dynamic>) {
          boxes.add(CustomBoxState.fromMap(item));
        } else if (item is Map) {
          boxes.add(CustomBoxState.fromMap(Map<String, dynamic>.from(item)));
        }
      } catch (_) {
        // Skip malformed custom box entries instead of crashing startup.
      }
    }
    return boxes;
  }

  static List<String> _decodeStringList(Object? raw) {
    if (raw == null) return [];
    if (raw is List) {
      return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
    }
    final str = raw.toString().trim();
    if (str.isEmpty) return [];
    try {
      final decoded = jsonDecode(str);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
      }
    } catch (_) {}
    return [];
  }
}

class DexFolder {
  final String id;
  final String title;

  DexFolder({required this.id, required this.title});

  factory DexFolder.fromMap(Map<String, dynamic> map) {
    return DexFolder(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {'id': id, 'title': title};
  }

  Map<String, dynamic> toJson() {
    return {'id': id, 'title': title};
  }

  factory DexFolder.fromJson(Map<String, dynamic> json) {
    return DexFolder(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
    );
  }
}


