import 'dart:async';

import 'models/scanner_event.dart';

/// Queued OCR frame request managed by [ScannerBackpressureQueue].
class PendingScanRequest {
  final String rawText;
  final bool encounterOnly;
  final bool allowMultiEncounter;
  final int? instanceIndex;
  final int? instanceColorHex;
  final int slotKey;
  final Completer<List<ScannerEvent>> completer =
      Completer<List<ScannerEvent>>();

  PendingScanRequest({
    required this.rawText,
    required this.encounterOnly,
    required this.allowMultiEncounter,
    required this.instanceIndex,
    required this.instanceColorHex,
    required this.slotKey,
  });
}

typedef ScanRequestProcessor = Future<List<ScannerEvent>> Function(
  PendingScanRequest request,
);

/// Serializes incoming OCR frame requests with bounded per-slot FIFO
/// backpressure so slow frames drop stale queued entries instead of building
/// unbounded latency.
class ScannerBackpressureQueue {
  final int maxPendingPerSlot;
  final List<({PendingScanRequest request, ScanRequestProcessor processor})>
      _pendingQueue = [];
  bool _isProcessing = false;
  int _droppedFramesCount = 0;

  ScannerBackpressureQueue({this.maxPendingPerSlot = 6});

  /// Whether a request is currently executing inside the drain loop.
  bool get isProcessing => _isProcessing;

  /// Number of stale intermediate frames dropped by per-slot backpressure.
  int get droppedFramesCount => _droppedFramesCount;

  /// Enqueues [request] and processes requests strictly one at a time via
  /// [processor]. When a slot reaches [maxPendingPerSlot] queued entries, the
  /// oldest pending entry for that slot is dropped and completed with `const []`.
  Future<List<ScannerEvent>> enqueue(
    PendingScanRequest request,
    ScanRequestProcessor processor,
  ) {
    final entry = (request: request, processor: processor);
    if (_isProcessing) {
      int slotPendingCount = 0;
      for (final item in _pendingQueue) {
        if (item.request.slotKey == request.slotKey) slotPendingCount++;
      }
      while (slotPendingCount >= maxPendingPerSlot) {
        final oldestIdx = _pendingQueue
            .indexWhere((item) => item.request.slotKey == request.slotKey);
        if (oldestIdx < 0) break;
        final dropped = _pendingQueue.removeAt(oldestIdx);
        slotPendingCount--;
        _droppedFramesCount++;
        if (!dropped.request.completer.isCompleted) {
          dropped.request.completer.complete(const []);
        }
      }
      _pendingQueue.add(entry);
      return request.completer.future;
    }

    _isProcessing = true;
    _drainQueueWithInitial(entry);
    return request.completer.future;
  }

  Future<void> _drainQueueWithInitial(
    ({PendingScanRequest request, ScanRequestProcessor processor}) initial,
  ) async {
    ({PendingScanRequest request, ScanRequestProcessor processor})? current =
        initial;
    try {
      while (current != null) {
        try {
          final result = await current.processor(current.request);
          if (!current.request.completer.isCompleted) {
            current.request.completer.complete(result);
          }
        } catch (e, st) {
          if (!current.request.completer.isCompleted) {
            current.request.completer.completeError(e, st);
          }
        }
        current = _pendingQueue.isNotEmpty ? _pendingQueue.removeAt(0) : null;
      }
    } finally {
      _isProcessing = false;
    }
  }

  /// Completes all waiting requests with an empty list and clears the queue.
  void clearPending() {
    for (final pending in _pendingQueue) {
      if (!pending.request.completer.isCompleted) {
        pending.request.completer.complete(const []);
      }
    }
    _pendingQueue.clear();
  }
}
