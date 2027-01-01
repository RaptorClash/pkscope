import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../models/route_detection_event.dart';
import 'location_fuzzy_matcher.dart';

/// Persistent background-isolate worker for [LocationFuzzyMatcher].
///
/// Transfers the indexed location dictionary to a worker isolate once and
/// handles repeated passive OCR route-matching requests without blocking the
/// UI thread. On Flutter Web (`kIsWeb`) or if isolate spawn fails, falls back
/// transparently to the synchronous pre-filtered [LocationFuzzyMatcher.match].
class LocationFuzzyMatcherWorker {
  final LocationFuzzyMatcher _syncMatcher;
  Isolate? _isolate;
  ReceivePort? _receivePort;
  SendPort? _workerSendPort;
  Future<void>? _initFuture;
  Completer<SendPort?>? _readyCompleter;
  bool _disposed = false;
  bool _spawnFailed = false;
  int _nextRequestId = 1;
  final Map<int, Completer<RouteMatchResult?>> _pending = {};

  LocationFuzzyMatcherWorker(this._syncMatcher);

  /// Whether this worker has been disposed.
  bool get isDisposed => _disposed;

  Future<void> _ensureStarted() {
    if (_disposed || kIsWeb || _spawnFailed || _workerSendPort != null) {
      return Future.value();
    }
    return _initFuture ??= _spawnWorker();
  }

  Future<void> _spawnWorker() async {
    final readyCompleter = Completer<SendPort?>();
    _readyCompleter = readyCompleter;
    final port = ReceivePort();
    _receivePort = port;

    port.listen((message) {
      if (message is SendPort) {
        if (!readyCompleter.isCompleted) {
          readyCompleter.complete(message);
        }
        return;
      }
      if (message is Map) {
        final id = message['id'] as int?;
        if (id == null) return;
        final completer = _pending.remove(id);
        if (completer == null || completer.isCompleted) return;
        final matched = message['match'] as Map?;
        if (matched == null) {
          completer.complete(null);
        } else {
          completer.complete(
            RouteMatchResult(
              canonicalLocation: matched['canonicalLocation'] as String,
              displayName: matched['displayName'] as String,
              matchedLanguage: matched['matchedLanguage'] as String,
              confidence: (matched['confidence'] as num).toDouble(),
              rawText: matched['rawText'] as String,
            ),
          );
        }
      }
    });

    try {
      final isolate = await Isolate.spawn(
        _workerEntryPoint,
        <String, Object?>{
          'replyPort': port.sendPort,
          'languageMap': _syncMatcher.languageMapSnapshot,
        },
        debugName: 'LocationFuzzyMatcherWorker',
      );
      if (_disposed) {
        isolate.kill(priority: Isolate.immediate);
        port.close();
        _receivePort = null;
        return;
      }
      _isolate = isolate;
      final sendPort = await readyCompleter.future.timeout(
        const Duration(seconds: 5),
      );
      if (_disposed || sendPort == null) {
        isolate.kill(priority: Isolate.immediate);
        _isolate = null;
        port.close();
        _receivePort = null;
        return;
      }
      _workerSendPort = sendPort;
    } catch (_) {
      if (!_disposed) {
        _spawnFailed = true;
      }
      _isolate?.kill(priority: Isolate.immediate);
      _isolate = null;
      _receivePort?.close();
      _receivePort = null;
      _workerSendPort = null;
    } finally {
      if (identical(_readyCompleter, readyCompleter)) {
        _readyCompleter = null;
      }
    }
  }

  /// Matches [rawText] off the main isolate (with automatic sync fallback on Web).
  ///
  /// Returns `null` immediately if this worker has been disposed.
  Future<RouteMatchResult?> matchAsync(
    String rawText, {
    String? activeLanguage,
    Set<String>? allowedCanonicalKeys,
    bool passiveMode = false,
  }) async {
    if (_disposed || _syncMatcher.isEmpty || rawText.trim().isEmpty) {
      return null;
    }
    if (kIsWeb || _spawnFailed) {
      return _syncMatcher.match(
        rawText,
        activeLanguage: activeLanguage,
        allowedCanonicalKeys: allowedCanonicalKeys,
        passiveMode: passiveMode,
      );
    }

    await _ensureStarted();
    if (_disposed) return null;

    final sendPort = _workerSendPort;
    if (sendPort == null) {
      return _syncMatcher.match(
        rawText,
        activeLanguage: activeLanguage,
        allowedCanonicalKeys: allowedCanonicalKeys,
        passiveMode: passiveMode,
      );
    }

    final id = _nextRequestId++;
    final completer = Completer<RouteMatchResult?>();
    _pending[id] = completer;

    sendPort.send(<String, Object?>{
      'id': id,
      'rawText': rawText,
      'activeLanguage': activeLanguage,
      'allowedCanonicalKeys': allowedCanonicalKeys?.toList(),
      'passiveMode': passiveMode,
    });

    return completer.future;
  }

  /// Terminates the worker isolate and resolves any pending calls with `null`.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final readyCompleter = _readyCompleter;
    _readyCompleter = null;
    if (readyCompleter != null && !readyCompleter.isCompleted) {
      readyCompleter.complete(null);
    }
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }
    _pending.clear();
    _workerSendPort = null;
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _receivePort?.close();
    _receivePort = null;
  }
}

void _workerEntryPoint(Map<String, Object?> init) {
  final replyPort = init['replyPort']! as SendPort;
  final rawMap = init['languageMap']! as Map;
  final languageMap = <String, Map<String, String>>{
    for (final entry in rawMap.entries)
      entry.key as String: Map<String, String>.from(entry.value as Map),
  };

  final matcher = LocationFuzzyMatcher.fromLanguageMap(languageMap);
  final commandPort = ReceivePort();
  replyPort.send(commandPort.sendPort);

  commandPort.listen((message) {
    if (message is! Map) return;
    final id = message['id'] as int;
    final rawText = message['rawText'] as String;
    final activeLanguage = message['activeLanguage'] as String?;
    final rawAllowed = message['allowedCanonicalKeys'] as List?;
    final allowed = rawAllowed?.cast<String>().toSet();
    final passiveMode = message['passiveMode'] as bool? ?? false;

    final result = matcher.match(
      rawText,
      activeLanguage: activeLanguage,
      allowedCanonicalKeys: allowed,
      passiveMode: passiveMode,
    );

    replyPort.send(<String, Object?>{
      'id': id,
      'match': result == null
          ? null
          : <String, Object?>{
              'canonicalLocation': result.canonicalLocation,
              'displayName': result.displayName,
              'matchedLanguage': result.matchedLanguage,
              'confidence': result.confidence,
              'rawText': result.rawText,
            },
    });
  });
}
