import 'dart:convert';

/// Real-time mutation event types pushed over the local `/ws` channel.
enum ApiEventType {
  dexUpdated('dex_updated'),
  folderUpdated('folder_updated'),
  pokemonMarked('pokemon_marked'),
  huntUpdated('hunt_updated'),
  huntPhaseAdded('hunt_phase_added'),
  settingsChanged('settings_changed'),
  syncCompleted('sync_completed'),
  trackerEvent('tracker_event'),
  eventInstancesUpdated('event_instances_updated'),
  eventsFeedUpdated('events_feed_updated'),
  overlayConfigUpdated('overlay_config_updated');

  final String wireName;
  const ApiEventType(this.wireName);

  static ApiEventType fromWireName(String? value) {
    for (final type in ApiEventType.values) {
      if (type.wireName == value || type.name == value) {
        return type;
      }
    }
    return ApiEventType.dexUpdated;
  }
}

/// Structured WebSocket event frame exchanged between the GUI server and CLI/TUI clients.
class ApiEvent {
  final ApiEventType type;
  final DateTime timestamp;
  final Map<String, dynamic> payload;

  const ApiEvent({
    required this.type,
    required this.timestamp,
    this.payload = const {},
  });

  Map<String, dynamic> toJson() => {
    'type': type.wireName,
    'timestamp': timestamp.toUtc().toIso8601String(),
    'payload': payload,
  };

  String toJsonString() => jsonEncode(toJson());

  factory ApiEvent.fromJson(Map<String, dynamic> json) {
    final rawPayload = json['payload'];
    return ApiEvent(
      type: ApiEventType.fromWireName(json['type']?.toString()),
      timestamp:
          DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      payload: rawPayload is Map
          ? Map<String, dynamic>.from(rawPayload)
          : const {},
    );
  }

  factory ApiEvent.fromJsonString(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is Map) {
      return ApiEvent.fromJson(Map<String, dynamic>.from(decoded));
    }
    throw const FormatException('Invalid ApiEvent JSON frame');
  }
}
