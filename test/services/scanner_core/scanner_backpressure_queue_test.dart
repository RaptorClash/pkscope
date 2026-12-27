import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/scanner_backpressure_queue.dart';

ScannerEvent _ev(int id, String name) => ScannerEvent(
      type: ScannerEventType.encounter,
      pokemonId: id,
      rawText: name,
      matchedName: name,
      timestamp: DateTime(2026),
    );

PendingScanRequest _req(String text, {int? instanceIndex}) => PendingScanRequest(
      rawText: text,
      encounterOnly: false,
      allowMultiEncounter: true,
      instanceIndex: instanceIndex,
      instanceColorHex: null,
      slotKey: instanceIndex ?? 0,
    );

void main() {
  group('ScannerBackpressureQueue', () {
    test('processes enqueued requests strictly in FIFO order', () async {
      final queue = ScannerBackpressureQueue(maxPendingPerSlot: 4);
      final order = <String>[];
      final gate = Completer<void>();

      final f1 = queue.enqueue(_req('first'), (req) async {
        order.add('start:${req.rawText}');
        await gate.future;
        order.add('end:${req.rawText}');
        return [_ev(1, req.rawText)];
      });
      final f2 = queue.enqueue(_req('second'), (req) async {
        order.add('start:${req.rawText}');
        order.add('end:${req.rawText}');
        return [_ev(2, req.rawText)];
      });
      final f3 = queue.enqueue(_req('third'), (req) async {
        order.add('start:${req.rawText}');
        order.add('end:${req.rawText}');
        return [_ev(3, req.rawText)];
      });

      gate.complete();
      final results = await Future.wait([f1, f2, f3]);

      expect(order, [
        'start:first',
        'end:first',
        'start:second',
        'end:second',
        'start:third',
        'end:third',
      ]);
      expect(results[0].single.matchedName, 'first');
      expect(results[1].single.matchedName, 'second');
      expect(results[2].single.matchedName, 'third');
      expect(queue.droppedFramesCount, 0);
      expect(queue.isProcessing, isFalse);
    });

    test('drops oldest pending frame per slot when over capacity', () async {
      final queue = ScannerBackpressureQueue(maxPendingPerSlot: 2);
      final gate = Completer<void>();
      final processed = <String>[];

      final f1 = queue.enqueue(_req('active', instanceIndex: 1), (req) async {
        await gate.future;
        processed.add(req.rawText);
        return [_ev(1, req.rawText)];
      });
      // Pending slots: [p1, p2]
      final f2 = queue.enqueue(_req('p1', instanceIndex: 1), (req) async {
        processed.add(req.rawText);
        return [_ev(2, req.rawText)];
      });
      final f3 = queue.enqueue(_req('p2', instanceIndex: 1), (req) async {
        processed.add(req.rawText);
        return [_ev(3, req.rawText)];
      });
      // Overflow -> drops p1
      final f4 = queue.enqueue(_req('p3', instanceIndex: 1), (req) async {
        processed.add(req.rawText);
        return [_ev(4, req.rawText)];
      });
      // Independent slot 2 is untouched
      final fOther = queue.enqueue(_req('slot2', instanceIndex: 2), (req) async {
        processed.add(req.rawText);
        return [_ev(9, req.rawText)];
      });

      gate.complete();
      final r2 = await f2;
      await Future.wait([f1, f3, f4, fOther]);

      expect(r2, isEmpty);
      expect(processed, ['active', 'p2', 'p3', 'slot2']);
      expect(queue.droppedFramesCount, 1);
    });

    test('propagates errors without stalling subsequent requests', () async {
      final queue = ScannerBackpressureQueue(maxPendingPerSlot: 4);
      final gate = Completer<void>();

      final f1 = queue.enqueue(_req('boom'), (req) async {
        await gate.future;
        throw StateError('boom');
      });
      final f2 = queue.enqueue(_req('ok'), (req) async {
        return [_ev(25, 'Pikachu')];
      });

      gate.complete();
      await expectLater(f1, throwsA(isA<StateError>()));
      final r2 = await f2;
      expect(r2.single.pokemonId, 25);
      expect(queue.isProcessing, isFalse);
    });

    test('clearPending completes waiting requests with empty lists', () async {
      final queue = ScannerBackpressureQueue(maxPendingPerSlot: 4);
      final gate = Completer<void>();

      final f1 = queue.enqueue(_req('running'), (req) async {
        await gate.future;
        return [_ev(1, 'A')];
      });
      final f2 = queue.enqueue(_req('waiting'), (req) async {
        return [_ev(2, 'B')];
      });

      queue.clearPending();
      expect(await f2, isEmpty);

      gate.complete();
      expect((await f1).single.pokemonId, 1);
    });
  });
}
