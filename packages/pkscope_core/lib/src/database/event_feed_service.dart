import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:universal_io/io.dart';
import '../models/event_distribution.dart';

/// Pure-Dart service managing the optional `events_updates.json` OTA overlay
/// published alongside `pokedex.sqlite` on GitHub Release `data-latest`.
class EventFeedService {
  static const String defaultFeedUrl =
      'https://github.com/RaptorClash/pkscope/releases/download/data-latest/events_updates.json';
  static const String cacheFileName = 'events_updates_cache.json';
  static const Duration defaultAutoRefreshInterval = Duration(hours: 24);

  final String databaseDirectory;
  final String feedUrl;
  final http.Client _client;
  final bool _ownsClient;

  EventFeedService({
    required this.databaseDirectory,
    this.feedUrl = defaultFeedUrl,
    http.Client? httpClient,
  }) : _client = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  String get cacheFilePath => p.join(databaseDirectory, cacheFileName);

  /// Rejects insecure schemes (only HTTPS or loopback HTTP for local testing).
  static void validateFeedUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https') return;
    final host = uri.host.toLowerCase();
    if (scheme == 'http' &&
        (host == 'localhost' || host == '127.0.0.1' || host == '::1')) {
      return;
    }
    throw FormatException('Insecure event feed URL scheme: ${uri.toString()}');
  }

  /// Parses an `events_updates.json` payload into [EventDistribution] records.
  static List<EventDistribution> parseFeedPayload(String rawJson) {
    final decoded = jsonDecode(rawJson);
    final List<dynamic> items;
    if (decoded is Map && decoded['events'] is List) {
      items = decoded['events'] as List<dynamic>;
    } else if (decoded is List) {
      items = decoded;
    } else {
      return const [];
    }
    return items
        .whereType<Map>()
        .map((m) => EventDistribution.fromMap(Map<String, dynamic>.from(m)))
        .where((e) => e.eventId.isNotEmpty && e.pokemonId > 0)
        .toList(growable: false);
  }

  /// Loads cached overlay events from `<database_dir>/events_updates_cache.json`.
  Future<List<EventDistribution>> loadCachedEvents() async {
    try {
      final file = File(cacheFilePath);
      if (!file.existsSync()) return const [];
      final raw = await file.readAsString();
      return parseFeedPayload(raw);
    } catch (_) {
      return const [];
    }
  }

  /// Saves validated raw overlay JSON atomically to local cache.
  Future<List<EventDistribution>> saveCacheRaw(String rawJson) async {
    final parsed = parseFeedPayload(rawJson);
    final dir = Directory(databaseDirectory);
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    final tmp = File('$cacheFilePath.tmp');
    await tmp.writeAsString(rawJson, encoding: utf8);
    await tmp.rename(cacheFilePath);
    return parsed;
  }

  /// Fetches the latest `events_updates.json` from [feedUrl] and updates local cache.
  Future<List<EventDistribution>> fetchAndCacheLatest({
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final uri = Uri.parse(feedUrl);
    validateFeedUri(uri);
    final response = await _client.get(uri).timeout(timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException(
        'Failed to fetch event feed (${response.statusCode})',
        uri: uri,
      );
    }
    return saveCacheRaw(utf8.decode(response.bodyBytes));
  }

  /// Deletes the cached live overlay (e.g. on OTA database downgrade or manual reset).
  Future<void> clearCache() async {
    final file = File(cacheFilePath);
    if (file.existsSync()) {
      await file.delete();
    }
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
