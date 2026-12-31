import 'dart:convert';

import '../../../utils/shiny_hunt_sprite_helper.dart';
import '../../offline_image_store.dart';
import '../local_api_server.dart';
import 'overlay_models.dart';

/// Builds a sanitized, read-only JSON snapshot for the OBS Browser-Source overlay.
///
/// Never includes private API tokens, local file system paths, or user credentials.
class OverlaySnapshotBuilder {
  OverlaySnapshotBuilder._();

  static Future<Map<String, dynamic>> build({
    required LocalApiBackend backend,
    required List<OverlayProfile> profiles,
    required String overlayToken,
    String? spriteStyleOverride,
    int obsClientTotal = 0,
    Map<String, int> obsClientsByProfile = const {},
    List<Map<String, dynamic>> obsClientDetails = const [],
  }) async {
    final status = await backend.getStatus();
    final rawHunts = await backend.listShinyHunts();
    final rawDexes = await backend.listDexes();
    final trackerStatus = await backend.getTrackerStatus();

    final useArtwork = spriteStyleOverride == 'artwork';
    final hunts = rawHunts.map((h) => _mapHunt(h, overlayToken, useArtwork: useArtwork)).toList();
    final dexes = rawDexes.map(_mapDex).toList();
    final trackerFocus = _mapTrackerFocus(trackerStatus['focusEnemies'], overlayToken);

    return {
      'generatedAt': DateTime.now().toUtc().toIso8601String(),
      'app': status['app'] ?? 'PKScope',
      'version': status['version'] ?? '',
      'uiLanguage': status['uiLanguage'] ?? 'en',
      'hunts': hunts,
      'dexes': dexes,
      'trackerRunning': trackerStatus['running'] == true,
      'trackerPaused': trackerStatus['paused'] == true,
      'trackerFocus': trackerFocus,
      'obsClients': {
        'total': obsClientTotal,
        'byProfile': obsClientsByProfile,
        'clients': obsClientDetails,
      },
      'profiles': profiles.map((p) => {
        'id': p.id,
        'name': p.name,
        'canvasWidth': p.canvasWidth,
        'canvasHeight': p.canvasHeight,
        'canvasMode': p.canvasMode.wireName,
        'updatedAt': p.updatedAt.toIso8601String(),
      }).toList(),
    };
  }

  static List<Map<String, dynamic>> _mapTrackerFocus(
    dynamic rawFocus,
    String overlayToken,
  ) {
    final decoded = _decodeJsonList(rawFocus);
    if (decoded.isEmpty) return const [];
    final out = <Map<String, dynamic>>[];
    for (final item in decoded.take(5)) {
      if (item is! Map) continue;
      final pid = _asInt(item['pokemonId'] ?? item['pokemon_id']);
      if (pid == null || pid <= 0) continue;
      final isShiny = _asBool(item['shiny'] ?? item['isShiny'] ?? item['is_shiny']);
      final isInactive = _asBool(item['inactive'] ?? item['isInactive'] ?? item['is_inactive']);
      final sprites = _resolveSpritesForSpecies(pid, overlayToken, isShiny: isShiny);
      final rawTypes = _decodeJsonList(item['types'])
          .map((e) => e.toString().trim().toLowerCase())
          .where((s) => s.isNotEmpty)
          .toList();
      final rawWeak = item['weaknesses'];
      final weaknesses = rawWeak is Map
          ? {
              '4x': _decodeJsonList(rawWeak['4x']).map((e) => e.toString()).toList(),
              '2x': _decodeJsonList(rawWeak['2x']).map((e) => e.toString()).toList(),
            }
          : const {'4x': <String>[], '2x': <String>[]};
      out.add({
        'pokemonId': pid,
        'pokemonName': item['pokemonName']?.toString() ??
            item['pokemon_name']?.toString() ??
            '#$pid',
        'shiny': isShiny,
        'inactive': isInactive,
        'types': rawTypes,
        'weaknesses': weaknesses,
        'captureRate': _asInt(item['captureRate'] ?? item['capture_rate']),
        'isCaught': _asBool(item['isCaught'] ?? item['is_caught']),
        'spriteUrl': sprites['pixel'] ?? sprites['home'] ?? sprites['artwork'] ?? '',
        'sprites': sprites,
      });
    }
    return out;
  }

  static String _rewriteSpriteUrl(String pokeApiUrl, String overlayToken) {
    final rel = OfflineImageStore.urlToRelativePath(pokeApiUrl);
    if (rel == null) return pokeApiUrl;
    return '/overlay/sprite/$rel?token=${Uri.encodeQueryComponent(overlayToken)}';
  }

  static Map<String, dynamic> _resolveSpritesForSpecies(
    int pokemonId,
    String overlayToken, {
    int? formId,
    String? targetGender,
    List<String> targetForms = const [],
    bool isShiny = true,
  }) {
    final id = (formId != null && formId > 0) ? formId : pokemonId;
    final homeUrl =
        '${OfflineImageStore.pokeApiSpritesPrefix}pokemon/other/home/${isShiny ? 'shiny/' : ''}$id.png';
    final artworkDesc = ShinyHuntSpriteHelper.resolveSprites(
      pokemonId: pokemonId,
      pokemonFormId: formId,
      targetGender: targetGender,
      targetForms: targetForms,
      isShiny: isShiny,
      useArtwork: true,
    ).first;
    final pixelDesc = ShinyHuntSpriteHelper.resolveSprites(
      pokemonId: pokemonId,
      pokemonFormId: formId,
      targetGender: targetGender,
      targetForms: targetForms,
      isShiny: isShiny,
      useArtwork: false,
    ).first;

    final localHome = _rewriteSpriteUrl(homeUrl, overlayToken);
    final localArtwork = _rewriteSpriteUrl(artworkDesc.primaryUrl, overlayToken);
    final localPixel = _rewriteSpriteUrl(pixelDesc.primaryUrl, overlayToken);

    final fallbackChain = <String>[];
    void addUnique(String? url) {
      if (url != null && url.isNotEmpty && !fallbackChain.contains(url)) {
        fallbackChain.add(url);
      }
    }

    // Offline-first local proxy URLs before external CDN URLs.
    addUnique(localArtwork);
    addUnique(localPixel);
    addUnique(artworkDesc.primaryUrl);
    addUnique(pixelDesc.primaryUrl);
    addUnique(artworkDesc.fallbackUrl);
    addUnique(pixelDesc.fallbackUrl);

    return {
      'home': localHome,
      'artwork': localArtwork,
      'pixel': localPixel,
      'fallback': fallbackChain.isNotEmpty ? fallbackChain.first : artworkDesc.primaryUrl,
      'fallbackChain': fallbackChain,
    };
  }

  static Map<String, dynamic> _mapHunt(
    Map<String, dynamic> raw,
    String overlayToken, {
    bool useArtwork = false,
  }) {
    final pokemonId = _asInt(raw['pokemon_id'] ?? raw['pokemonId']) ?? 0;
    final formId = _asInt(raw['pokemon_form_id'] ?? raw['pokemonFormId']);
    final rawGender = (raw['target_gender'] ?? raw['targetGender'])?.toString().trim().toLowerCase();
    final targetGender = (rawGender == 'male' || rawGender == 'female') ? rawGender : null;
    final targetForms = _decodeJsonList(raw['target_forms'] ?? raw['targetForms'])
        .map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final currentEncounters = _asInt(raw['current_encounters'] ?? raw['currentEncounters']) ?? 0;
    final priorPhaseEncounters = _asInt(raw['prior_phase_encounters'] ?? raw['priorPhaseEncounters']) ?? 0;
    final totalEncounters = priorPhaseEncounters + currentEncounters;
    final baseOdds = _asDouble(raw['base_odds'] ?? raw['baseOdds']) ?? 4096.0;
    final effectiveOdds =
        _asDouble(raw['effective_target_odds'] ?? raw['effectiveTargetOdds']) ?? baseOdds;
    final spawnsPerEncounter = _asInt(raw['spawns_per_encounter'] ?? raw['spawnsPerEncounter']) ?? 1;
    final sprites = pokemonId > 0
        ? _resolveSpritesForSpecies(
            pokemonId,
            overlayToken,
            formId: formId,
            targetGender: targetGender,
            targetForms: targetForms,
            isShiny: true,
          )
        : const <String, dynamic>{};
    final preferredSpriteUrl = useArtwork
        ? (sprites['artwork']?.toString() ?? sprites['home']?.toString() ?? '')
        : (sprites['home']?.toString() ?? sprites['artwork']?.toString() ?? '');

    final rawHistory = _decodeJsonList(raw['phase_history'] ?? raw['phaseHistory']);
    final phaseHistory = <Map<String, dynamic>>[];
    for (final item in rawHistory) {
      if (item is Map) {
        final phPokeId = _asInt(item['caught_pokemon_id'] ?? item['caughtPokemonId']);
        final phForm = (item['caught_form_name'] ?? item['caughtFormName'])?.toString().trim();
        final phGender = (item['caught_gender'] ?? item['caughtGender'])?.toString().trim().toLowerCase();
        phaseHistory.add({
          'phaseNumber': _asInt(item['phase_number'] ?? item['phaseNumber']) ?? 1,
          'encounters': _asInt(item['encounters']) ?? 0,
          'caughtPokemonId': phPokeId,
          'caughtPokemonName': item['caught_pokemon_name']?.toString() ??
              item['caughtPokemonName']?.toString() ??
              '',
          'spriteUrl': (phPokeId != null && phPokeId > 0)
              ? _resolveSpritesForSpecies(
                  phPokeId,
                  overlayToken,
                  targetGender: (phGender == 'male' || phGender == 'female') ? phGender : null,
                  targetForms: (phForm != null && phForm.isNotEmpty) ? [phForm] : const [],
                )['pixel']?.toString() ?? ''
              : '',
          'completedAt': _asInt(item['completed_at'] ?? item['completedAt']) ?? 0,
        });
      }
    }

    final timerStartedAtMs = _asTimestampMs(raw['timer_started_at'] ?? raw['timerStartedAt']);
    final lastInteractionAtMs =
        _asTimestampMs(raw['last_interaction_at'] ?? raw['lastInteractionAt']);
    final updatedAtMs = _asTimestampMs(raw['updated_at'] ?? raw['updatedAt']);

    return {
      'id': raw['id']?.toString() ?? '',
      'title': raw['title']?.toString() ?? '',
      'pokemonId': pokemonId,
      'pokemonName': raw['pokemon_name']?.toString() ?? raw['pokemonName']?.toString() ?? '',
      'game': raw['game']?.toString() ?? '',
      'method': raw['method']?.toString() ?? '',
      'hasShinyCharm': _asBool(raw['has_shiny_charm'] ?? raw['hasShinyCharm']),
      'targetGender': targetGender,
      'targetForms': targetForms,
      'status': raw['status']?.toString() ?? 'active',
      'baseOdds': baseOdds,
      'effectiveTargetOdds': effectiveOdds,
      'spawnsPerEncounter': spawnsPerEncounter < 1 ? 1 : spawnsPerEncounter,
      'currentEncounters': currentEncounters,
      'priorPhaseEncounters': priorPhaseEncounters,
      'totalEncounters': totalEncounters,
      'phase': _asInt(raw['phase']) ?? 1,
      'phaseHistory': phaseHistory,
      'totalTimeSeconds': _asInt(raw['total_time_seconds'] ?? raw['totalTimeSeconds']) ?? 0,
      'timerStartedAtMs': timerStartedAtMs,
      'lastInteractionAtMs': lastInteractionAtMs,
      'updatedAtMs': updatedAtMs,
      'spriteUrl': preferredSpriteUrl,
      'sprites': sprites,
    };
  }

  static Map<String, dynamic> _mapDex(Map<String, dynamic> raw) {
    final isShinyDex = raw['isShinyDex'] == true || raw['is_shiny_dex'] == true;
    final caughtList = raw['caughtIds'] ?? raw['caught_ids'];
    final shinyList = raw['shinyIds'] ?? raw['shiny_ids'];
    final caughtCountRaw = _asInt(raw['caughtCount'] ?? raw['caught_count']);
    final shinyCountRaw = _asInt(raw['shinyCount'] ?? raw['shiny_count']);
    final caughtCount = caughtCountRaw ?? (caughtList is List ? caughtList.length : 0);
    final shinyCount = shinyCountRaw ?? (shinyList is List ? shinyList.length : 0);
    final totalCount = _asInt(raw['totalCount'] ?? raw['total_count']) ?? 0;

    return {
      'id': raw['id']?.toString() ?? '',
      'title': raw['title']?.toString() ?? '',
      'region': raw['region']?.toString() ?? '',
      'isShinyDex': isShinyDex,
      'caughtCount': caughtCount,
      'shinyCount': shinyCount,
      'totalCount': totalCount,
      'displayCaught': isShinyDex ? shinyCount : caughtCount,
    };
  }

  static List<dynamic> _decodeJsonList(dynamic raw) {
    if (raw is List) return raw;
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) return decoded;
      } catch (_) {}
    }
    return const [];
  }

  static bool _asBool(dynamic v) {
    if (v is bool) return v;
    if (v is num) return v != 0;
    final s = v?.toString().trim().toLowerCase();
    return s == 'true' || s == '1';
  }

  static int? _asTimestampMs(dynamic raw) {
    if (raw is num) return raw.toInt();
    if (raw is String && raw.trim().isNotEmpty) {
      return DateTime.tryParse(raw.trim())?.toUtc().millisecondsSinceEpoch;
    }
    return null;
  }

  static int? _asInt(dynamic v) => v is num ? v.toInt() : int.tryParse(v?.toString() ?? '');
  static double? _asDouble(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '');
}
