import 'dart:convert';

class Ribbon {
  final String id;
  final String nameEn;
  final String nameDe;
  final String descEn;
  final String descDe;
  final String titleDe;
  final String locationDe;
  final String imageUrl;
  final int isMark;
  final int minGen;
  final List<String> availableGames;
  final Map<String, String> names;
  final Map<String, String> descs;

  static const Map<String, List<String>> _languageAliases = {
    'zh': ['zh-hans'],
    'zh-cn': ['zh-hans'],
    'zh-sg': ['zh-hans'],
    'zh-cmn-hans': ['zh-hans'],
    'zh-tw': ['zh-hant'],
    'zh-hk': ['zh-hant'],
    'zh-mo': ['zh-hant'],
    'zh-cmn-hant': ['zh-hant'],
    'es': ['es-es', 'es-419'],
    'es-es': ['es', 'es-419'],
    'es-419': ['es', 'es-es'],
  };

  Ribbon({
    required this.id,
    required this.nameEn,
    required this.nameDe,
    required this.descEn,
    required this.descDe,
    required this.titleDe,
    required this.locationDe,
    required this.imageUrl,
    required this.isMark,
    required this.minGen,
    required this.availableGames,
    this.names = const {},
    this.descs = const {},
  });

  static Map<String, String> _parseLocalizedMap(dynamic raw) {
    if (raw == null) return const {};
    final str = raw.toString().trim();
    if (str.isEmpty) return const {};
    try {
      final decoded = jsonDecode(str);
      if (decoded is! Map) return const {};
      final result = <String, String>{};
      for (final entry in decoded.entries) {
        final key = entry.key.toString().trim().toLowerCase().replaceAll('_', '-');
        final value = entry.value?.toString().trim() ?? '';
        if (key.isNotEmpty && value.isNotEmpty) {
          result[key] = value;
        }
      }
      return result;
    } catch (_) {
      return const {};
    }
  }

  factory Ribbon.fromMap(Map<String, dynamic> map) {
    final availableStr = map['available_games']?.toString() ?? '';
    final nameEn = map['name_en']?.toString() ?? '';
    final nameDe = map['name_de']?.toString() ?? '';
    final descEn = map['desc_en']?.toString() ?? '';
    final descDe = map['desc_de']?.toString() ?? '';

    final names = Map<String, String>.from(_parseLocalizedMap(map['names_json']));
    final descs = Map<String, String>.from(_parseLocalizedMap(map['descs_json']));
    if (nameEn.trim().isNotEmpty && (names['en']?.isEmpty ?? true)) {
      names['en'] = nameEn;
    }
    if (nameDe.trim().isNotEmpty && (names['de']?.isEmpty ?? true)) {
      names['de'] = nameDe;
    }
    if (descEn.trim().isNotEmpty && (descs['en']?.isEmpty ?? true)) {
      descs['en'] = descEn;
    }
    if (descDe.trim().isNotEmpty && (descs['de']?.isEmpty ?? true)) {
      descs['de'] = descDe;
    }

    return Ribbon(
      id: map['id']?.toString() ?? '',
      nameEn: nameEn,
      nameDe: nameDe,
      descEn: descEn,
      descDe: descDe,
      titleDe: map['title_de']?.toString() ?? '',
      locationDe: map['location_de']?.toString() ?? '',
      imageUrl: map['image_url']?.toString() ?? '',
      isMark: (map['is_mark'] as num?)?.toInt() ?? 0,
      minGen: (map['min_gen'] as num?)?.toInt() ?? 3,
      availableGames: availableStr
          .split(',')
          .map((g) => g.trim())
          .where((g) => g.isNotEmpty)
          .toList(),
      names: names,
      descs: descs,
    );
  }

  static String _resolveLocalized(
    Map<String, String> map,
    String lang,
    String enFallback,
    String deFallback,
  ) {
    final normalized = lang.trim().toLowerCase().replaceAll('_', '-');

    // 1. Direct normalized lookup
    final direct = map[normalized];
    if (direct != null && direct.trim().isNotEmpty) {
      return direct;
    }

    // 2. Known language aliases (e.g. zh-cn -> zh-hans, es -> es-es/es-419)
    final aliases = _languageAliases[normalized];
    if (aliases != null) {
      for (final alias in aliases) {
        final aliased = map[alias];
        if (aliased != null && aliased.trim().isNotEmpty) {
          return aliased;
        }
      }
    }

    // 3. Base language prefix (e.g. fr-ca -> fr)
    final dashIdx = normalized.indexOf('-');
    if (dashIdx > 0) {
      final base = normalized.substring(0, dashIdx);
      final baseVal = map[base];
      if (baseVal != null && baseVal.trim().isNotEmpty) {
        return baseVal;
      }
    }

    // 4. Direct legacy de/en fallback for instances constructed without maps
    if (normalized == 'de' || normalized.startsWith('de-')) {
      if (deFallback.trim().isNotEmpty) return deFallback;
    }
    if (enFallback.trim().isNotEmpty) {
      return enFallback;
    }
    return map['en'] ?? deFallback;
  }

  String getName(String lang) => _resolveLocalized(names, lang, nameEn, nameDe);
  String getDesc(String lang) => _resolveLocalized(descs, lang, descEn, descDe);
}
