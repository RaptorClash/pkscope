import 'dart:convert';

/// Canonical filter constants and domain model for official Pokémon event distributions.
class EventDistribution {
  static const List<String> allRegions = [
    'GLOBAL',
    'EU',
    'NA',
    'JP',
    'KR',
    'TW_HK',
    'IN_LIFE',
  ];

  static const List<String> allCategories = [
    'MAIN_GEN1',
    'MAIN_GEN2',
    'MAIN_GEN3',
    'MAIN_GEN4',
    'MAIN_GEN5',
    'MAIN_GEN6',
    'MAIN_GEN7',
    'MAIN_GEN8',
    'MAIN_GEN9',
    'HOME',
    'SPINOFF',
  ];

  static const List<String> allDistributionTypes = [
    'WIFI',
    'SERIAL_CODE',
    'LOCAL_IN_LIFE',
    'QR_CODE',
    'HOME_GIFT',
    'SPINOFF_TRANSFER',
  ];

  static const List<String> allLifecycleStatuses = [
    'upcoming',
    'active',
    'permanent',
    'expired',
  ];

  static const List<String> allShinyTypes = [
    'guaranteed_shiny',
    'shiny_locked',
    'shiny_possible',
  ];

  static const String eventsGalleryRepoBase =
      'https://github.com/projectpokemon/EventsGallery/blob/master/';
  static const String eventsGalleryRawBase =
      'https://raw.githubusercontent.com/projectpokemon/EventsGallery/master/';

  final String eventId;
  final int pokemonId;
  final String form;
  final int generation;
  final String gameVersions;
  final String category;
  final String regionCode;
  final String distributionType;
  final String titleEn;
  final String titleDe;
  final String otName;
  final String trainerId;
  final String secretId;
  final int level;
  final String pokeball;
  final String ribbonsJson;
  final String movesJson;
  final String ability;
  final String nature;
  final String ivsJson;
  final String evsJson;
  final String heldItem;
  final String teraType;
  final String gender;
  final String shinyType;
  final String languageLock;
  final String startDate;
  final String endDate;
  final String lifecycleStatus;
  final String redeemInstructionsDe;
  final String redeemInstructionsEn;
  final String serialCode;
  final String qrCodePayload;
  final String eventsGalleryPath;

  const EventDistribution({
    required this.eventId,
    required this.pokemonId,
    this.form = 'normal',
    required this.generation,
    this.gameVersions = '',
    required this.category,
    this.regionCode = 'GLOBAL',
    this.distributionType = 'WIFI',
    this.titleEn = '',
    this.titleDe = '',
    this.otName = '',
    this.trainerId = '',
    this.secretId = '',
    this.level = 0,
    this.pokeball = 'cherish',
    this.ribbonsJson = '[]',
    this.movesJson = '{}',
    this.ability = '',
    this.nature = '',
    this.ivsJson = '{}',
    this.evsJson = '{}',
    this.heldItem = '',
    this.teraType = '',
    this.gender = '',
    this.shinyType = 'shiny_locked',
    this.languageLock = 'ANY_GAME_LANG',
    this.startDate = '',
    this.endDate = '',
    this.lifecycleStatus = 'expired',
    this.redeemInstructionsDe = '',
    this.redeemInstructionsEn = '',
    this.serialCode = '',
    this.qrCodePayload = '',
    this.eventsGalleryPath = '',
  });

  /// Canonical unique ID used inside `UserDex.caughtIds` and `DexEntryBuilder`.
  String get dexUniqueId => 'event_$eventId';

  /// True when this distribution is a Gen-7 QR Code event with a scannable payload.
  bool get isQrCodeEvent =>
      distributionType == 'QR_CODE' && qrCodePayload.trim().isNotEmpty;

  /// True when the event is locked to one fixed language (`FIXED:<LANG>`).
  bool get hasFixedLanguageLock => languageLock.startsWith('FIXED:');

  /// Extracted language code for `FIXED:<LANG>` events, or `null`.
  String? get fixedLanguageCode =>
      hasFixedLanguageLock ? languageLock.substring('FIXED:'.length).trim() : null;

  /// Computes the effective lifecycle status (`upcoming`, `active`, `permanent`, `expired`).
  String effectiveLifecycleStatus([DateTime? now]) {
    final stored = lifecycleStatus.trim().toLowerCase();
    if (stored == 'permanent') return 'permanent';

    final ref = now != null
        ? DateTime.utc(now.year, now.month, now.day)
        : DateTime.now().toUtc();
    final refDay = DateTime.utc(ref.year, ref.month, ref.day);
    final start = _tryParseDate(startDate);
    final end = _tryParseDate(endDate);

    if (start != null && start.isAfter(refDay)) return 'upcoming';
    if (end != null && end.isBefore(refDay)) return 'expired';
    if (start != null && end != null && !refDay.isBefore(start) && !refDay.isAfter(end)) {
      return 'active';
    }
    if (allLifecycleStatuses.contains(stored)) return stored;
    if (end == null) return 'permanent';
    return 'expired';
  }

  /// True ONLY when this distribution has expired.
  /// EventsGallery links must strictly be gated behind this check.
  bool isExpired([DateTime? now]) => effectiveLifecycleStatus(now) == 'expired';

  /// Safe sanitized relative path inside `projectpokemon/EventsGallery`, or `null`.
  String? get _safeGalleryPath {
    final raw = eventsGalleryPath.trim().replaceAll('\\', '/');
    if (raw.isEmpty) return null;
    if (raw.startsWith('/') || raw.contains('://') || raw.contains('..')) {
      return null;
    }
    return raw;
  }

  /// GitHub blob URL for expired EventsGallery WonderCard/PKM files.
  /// Always returns `null` if the event is NOT expired or the path is unsafe.
  String? get eventsGalleryGithubUrl {
    if (!isExpired()) return null;
    final safe = _safeGalleryPath;
    if (safe == null) return null;
    final encoded = safe.split('/').map(Uri.encodeComponent).join('/');
    return '$eventsGalleryRepoBase$encoded';
  }

  /// GitHub raw download URL for expired EventsGallery WonderCard/PKM files.
  /// Always returns `null` if the event is NOT expired or the path is unsafe.
  String? get eventsGalleryRawUrl {
    if (!isExpired()) return null;
    final safe = _safeGalleryPath;
    if (safe == null) return null;
    final encoded = safe.split('/').map(Uri.encodeComponent).join('/');
    return '$eventsGalleryRawBase$encoded';
  }

  /// Returns localized event title (`de` or fallback `en`).
  String localizedTitle(String languageCode) {
    final isDe = languageCode.toLowerCase().startsWith('de');
    if (isDe && titleDe.trim().isNotEmpty) return titleDe.trim();
    if (titleEn.trim().isNotEmpty) return titleEn.trim();
    return titleDe.trim().isNotEmpty ? titleDe.trim() : eventId;
  }

  /// Returns localized redeem instructions (`de` or fallback `en`).
  String localizedRedeemInstructions(String languageCode) {
    final isDe = languageCode.toLowerCase().startsWith('de');
    if (isDe && redeemInstructionsDe.trim().isNotEmpty) {
      return redeemInstructionsDe.trim();
    }
    if (redeemInstructionsEn.trim().isNotEmpty) {
      return redeemInstructionsEn.trim();
    }
    return redeemInstructionsDe.trim();
  }

  /// Parses primary moves from [movesJson].
  List<String> parseMoves() {
    final decoded = _tryDecodeMap(movesJson);
    final raw = decoded['moves'];
    if (raw is List) {
      return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
    }
    return const [];
  }

  /// Parses relearn moves from [movesJson].
  List<String> parseRelearnMoves() {
    final decoded = _tryDecodeMap(movesJson);
    final raw = decoded['relearn_moves'];
    if (raw is List) {
      return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
    }
    return const [];
  }

  /// Parses ribbon identifiers from [ribbonsJson].
  List<String> parseRibbons() {
    try {
      final decoded = jsonDecode(ribbonsJson);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
      }
    } catch (_) {}
    return const [];
  }

  /// Parses fixed/minimum IVs from [ivsJson].
  Map<String, int> parseIvs() => _tryDecodeIntMap(ivsJson);

  /// Parses EVs from [evsJson].
  Map<String, int> parseEvs() => _tryDecodeIntMap(evsJson);

  /// Whether this distribution is shiny-locked (never obtainable as shiny).
  bool get isShinyLocked => shinyType == 'shiny_locked';

  /// Whether this distribution can be shiny (`guaranteed_shiny` or `shiny_possible`).
  bool get isShinyEligible =>
      shinyType == 'guaranteed_shiny' || shinyType == 'shiny_possible';

  /// Checks whether this distribution matches the supplied filter sets.
  /// Empty lists mean "all allowed".
  bool matchesFilters({
    List<String>? regions,
    List<String>? categories,
    List<String>? types,
    List<String>? lifecycles,
    int? generationFilter,
    int? pokemonIdFilter,
    bool? shinyOnly,
    String? searchQuery,
    DateTime? now,
  }) {
    if (shinyOnly == true && !isShinyEligible) {
      return false;
    }
    if (regions != null && regions.isNotEmpty && !regions.contains(regionCode)) {
      return false;
    }
    if (categories != null &&
        categories.isNotEmpty &&
        !categories.contains(category)) {
      return false;
    }
    if (types != null &&
        types.isNotEmpty &&
        !types.contains(distributionType)) {
      return false;
    }
    if (lifecycles != null &&
        lifecycles.isNotEmpty &&
        !lifecycles.contains(effectiveLifecycleStatus(now))) {
      return false;
    }
    if (generationFilter != null && generation != generationFilter) {
      return false;
    }
    if (pokemonIdFilter != null && pokemonId != pokemonIdFilter) {
      return false;
    }
    final q = searchQuery?.trim().toLowerCase() ?? '';
    if (q.isNotEmpty) {
      final haystack = [
        eventId,
        titleEn,
        titleDe,
        otName,
        trainerId,
        serialCode,
        gameVersions,
        category,
        regionCode,
      ].join(' ').toLowerCase();
      if (!haystack.contains(q)) return false;
    }
    return true;
  }

  factory EventDistribution.fromMap(Map<String, dynamic> map) {
    return EventDistribution(
      eventId: map['event_id']?.toString() ?? map['eventId']?.toString() ?? '',
      pokemonId: (map['pokemon_id'] as num?)?.toInt() ??
          (map['pokemonId'] as num?)?.toInt() ??
          0,
      form: map['form']?.toString() ?? 'normal',
      generation: (map['generation'] as num?)?.toInt() ?? 0,
      gameVersions: map['game_versions']?.toString() ??
          map['gameVersions']?.toString() ??
          '',
      category: map['category']?.toString() ?? 'MAIN_GEN9',
      regionCode: map['region_code']?.toString() ??
          map['regionCode']?.toString() ??
          'GLOBAL',
      distributionType: map['distribution_type']?.toString() ??
          map['distributionType']?.toString() ??
          'WIFI',
      titleEn: map['title_en']?.toString() ?? map['titleEn']?.toString() ?? '',
      titleDe: map['title_de']?.toString() ?? map['titleDe']?.toString() ?? '',
      otName: map['ot_name']?.toString() ?? map['otName']?.toString() ?? '',
      trainerId:
          map['trainer_id']?.toString() ?? map['trainerId']?.toString() ?? '',
      secretId:
          map['secret_id']?.toString() ?? map['secretId']?.toString() ?? '',
      level: (map['level'] as num?)?.toInt() ?? 0,
      pokeball: map['pokeball']?.toString() ?? 'cherish',
      ribbonsJson:
          map['ribbons_json']?.toString() ?? map['ribbonsJson']?.toString() ?? '[]',
      movesJson:
          map['moves_json']?.toString() ?? map['movesJson']?.toString() ?? '{}',
      ability: map['ability']?.toString() ?? '',
      nature: map['nature']?.toString() ?? '',
      ivsJson: map['ivs_json']?.toString() ?? map['ivsJson']?.toString() ?? '{}',
      evsJson: map['evs_json']?.toString() ?? map['evsJson']?.toString() ?? '{}',
      heldItem:
          map['held_item']?.toString() ?? map['heldItem']?.toString() ?? '',
      teraType:
          map['tera_type']?.toString() ?? map['teraType']?.toString() ?? '',
      gender: map['gender']?.toString() ?? '',
      shinyType: map['shiny_type']?.toString() ??
          map['shinyType']?.toString() ??
          'shiny_locked',
      languageLock: map['language_lock']?.toString() ??
          map['languageLock']?.toString() ??
          'ANY_GAME_LANG',
      startDate:
          map['start_date']?.toString() ?? map['startDate']?.toString() ?? '',
      endDate: map['end_date']?.toString() ?? map['endDate']?.toString() ?? '',
      lifecycleStatus: map['lifecycle_status']?.toString() ??
          map['lifecycleStatus']?.toString() ??
          'expired',
      redeemInstructionsDe: map['redeem_instructions_de']?.toString() ??
          map['redeemInstructionsDe']?.toString() ??
          '',
      redeemInstructionsEn: map['redeem_instructions_en']?.toString() ??
          map['redeemInstructionsEn']?.toString() ??
          '',
      serialCode:
          map['serial_code']?.toString() ?? map['serialCode']?.toString() ?? '',
      qrCodePayload: map['qr_code_payload']?.toString() ??
          map['qrCodePayload']?.toString() ??
          '',
      eventsGalleryPath: map['events_gallery_path']?.toString() ??
          map['eventsGalleryPath']?.toString() ??
          '',
    );
  }

  Map<String, dynamic> toMap() => {
    'event_id': eventId,
    'pokemon_id': pokemonId,
    'form': form,
    'generation': generation,
    'game_versions': gameVersions,
    'category': category,
    'region_code': regionCode,
    'distribution_type': distributionType,
    'title_en': titleEn,
    'title_de': titleDe,
    'ot_name': otName,
    'trainer_id': trainerId,
    'secret_id': secretId,
    'level': level,
    'pokeball': pokeball,
    'ribbons_json': ribbonsJson,
    'moves_json': movesJson,
    'ability': ability,
    'nature': nature,
    'ivs_json': ivsJson,
    'evs_json': evsJson,
    'held_item': heldItem,
    'tera_type': teraType,
    'gender': gender,
    'shiny_type': shinyType,
    'language_lock': languageLock,
    'start_date': startDate,
    'end_date': endDate,
    'lifecycle_status': lifecycleStatus,
    'redeem_instructions_de': redeemInstructionsDe,
    'redeem_instructions_en': redeemInstructionsEn,
    'serial_code': serialCode,
    'qr_code_payload': qrCodePayload,
    'events_gallery_path': eventsGalleryPath,
  };

  factory EventDistribution.fromJson(Map<String, dynamic> json) =>
      EventDistribution.fromMap(json);

  Map<String, dynamic> toJson() => toMap();

  static DateTime? _tryParseDate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final datePart = trimmed.length >= 10 ? trimmed.substring(0, 10) : trimmed;
    final parsed = DateTime.tryParse(datePart);
    if (parsed == null) return null;
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }

  static Map<String, dynamic> _tryDecodeMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return const {};
  }

  static Map<String, int> _tryDecodeIntMap(String raw) {
    final map = _tryDecodeMap(raw);
    final result = <String, int>{};
    for (final entry in map.entries) {
      final val = entry.value;
      if (val is num) {
        result[entry.key] = val.toInt();
      }
    }
    return result;
  }
}
