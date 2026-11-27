import 'dart:convert';

enum TuiKey {
  none,
  char,
  up,
  down,
  left,
  right,
  enter,
  tab,
  backspace,
  escape,
  ctrlC,
  pageUp,
  pageDown,
}

enum TuiMouseAction { none, leftDown, wheelUp, wheelDown }

class TuiInputEvent {
  final TuiKey key;
  final String? char;
  final TuiMouseAction mouseAction;
  final int x;
  final int y;

  const TuiInputEvent.key(this.key)
    : char = null,
      mouseAction = TuiMouseAction.none,
      x = 0,
      y = 0;

  const TuiInputEvent.char(this.char)
    : key = TuiKey.char,
      mouseAction = TuiMouseAction.none,
      x = 0,
      y = 0;

  const TuiInputEvent.mouse({
    required this.mouseAction,
    required this.x,
    required this.y,
  }) : key = TuiKey.none,
       char = null;

  @override
  bool operator ==(Object other) =>
      other is TuiInputEvent &&
      other.key == key &&
      other.char == char &&
      other.mouseAction == mouseAction &&
      other.x == x &&
      other.y == y;

  @override
  int get hashCode => Object.hash(key, char, mouseAction, x, y);
}

/// Parses raw terminal stdin byte streams into structured keyboard & SGR mouse events.
class InputParser {
  List<TuiInputEvent> parseBytes(List<int> bytes) {
    if (bytes.isEmpty) return const [];
    final events = <TuiInputEvent>[];
    var i = 0;

    while (i < bytes.length) {
      final b = bytes[i];

      if (b == 3) {
        events.add(const TuiInputEvent.key(TuiKey.ctrlC));
        i++;
        continue;
      }
      if (b == 9) {
        events.add(const TuiInputEvent.key(TuiKey.tab));
        i++;
        continue;
      }
      if (b == 13 || b == 10) {
        events.add(const TuiInputEvent.key(TuiKey.enter));
        i++;
        continue;
      }
      if (b == 127 || b == 8) {
        events.add(const TuiInputEvent.key(TuiKey.backspace));
        i++;
        continue;
      }

      // Windows console raw scan code prefix (0x00 or 0xE0 followed by scan code)
      if ((b == 0x00 || b == 0xE0) && i + 1 < bytes.length) {
        final scan = bytes[i + 1];
        final mapped = switch (scan) {
          72 => TuiKey.up,
          80 => TuiKey.down,
          75 => TuiKey.left,
          77 => TuiKey.right,
          73 => TuiKey.pageUp,
          81 => TuiKey.pageDown,
          _ => TuiKey.none,
        };
        if (mapped != TuiKey.none) {
          events.add(TuiInputEvent.key(mapped));
          i += 2;
          continue;
        }
      }

      if (b == 27) {
        if (i + 1 >= bytes.length) {
          events.add(const TuiInputEvent.key(TuiKey.escape));
          i++;
          continue;
        }
        // SS3 sequences (ESC O A/B/C/D) used by Windows cmd.exe / application cursor mode
        if (bytes[i + 1] == 79 && i + 2 < bytes.length) {
          final ss3 = switch (bytes[i + 2]) {
            65 => TuiKey.up,
            66 => TuiKey.down,
            67 => TuiKey.right,
            68 => TuiKey.left,
            _ => TuiKey.none,
          };
          if (ss3 != TuiKey.none) {
            events.add(TuiInputEvent.key(ss3));
            i += 3;
            continue;
          }
        }
        if (bytes[i + 1] == 91 && i + 2 < bytes.length) {
          // SGR Mouse sequence: ESC [ < btn ; x ; y M/m
          if (bytes[i + 2] == 60) {
            final endIdx = _findMouseTerminator(bytes, i + 3);
            if (endIdx != -1) {
              final raw = ascii.decode(
                bytes.sublist(i + 3, endIdx),
                allowInvalid: true,
              );
              final isPress = bytes[endIdx] == 77; // 'M'
              final parsed = _parseSgrMouse(raw, isPress);
              if (parsed != null) events.add(parsed);
              i = endIdx + 1;
              continue;
            }
          }

          final code = bytes[i + 2];
          if (code == 65) {
            events.add(const TuiInputEvent.key(TuiKey.up));
            i += 3;
            continue;
          }
          if (code == 66) {
            events.add(const TuiInputEvent.key(TuiKey.down));
            i += 3;
            continue;
          }
          if (code == 67) {
            events.add(const TuiInputEvent.key(TuiKey.right));
            i += 3;
            continue;
          }
          if (code == 68) {
            events.add(const TuiInputEvent.key(TuiKey.left));
            i += 3;
            continue;
          }
          if (code == 53 && i + 3 < bytes.length && bytes[i + 3] == 126) {
            events.add(const TuiInputEvent.key(TuiKey.pageUp));
            i += 4;
            continue;
          }
          if (code == 54 && i + 3 < bytes.length && bytes[i + 3] == 126) {
            events.add(const TuiInputEvent.key(TuiKey.pageDown));
            i += 4;
            continue;
          }
        }
        events.add(const TuiInputEvent.key(TuiKey.escape));
        i++;
        continue;
      }

      // Decode UTF-8 sequence cleanly
      final utf8Len = _utf8CharLength(b);
      final end = (i + utf8Len).clamp(i + 1, bytes.length);
      final ch = utf8.decode(bytes.sublist(i, end), allowMalformed: true);
      if (ch.isNotEmpty) {
        events.add(TuiInputEvent.char(ch));
      }
      i = end;
    }

    return events;
  }

  static int _findMouseTerminator(List<int> bytes, int start) {
    for (var j = start; j < bytes.length; j++) {
      if (bytes[j] == 77 || bytes[j] == 109) return j;
    }
    return -1;
  }

  static TuiInputEvent? _parseSgrMouse(String body, bool isPress) {
    final parts = body.split(';');
    if (parts.length != 3) return null;
    final btn = int.tryParse(parts[0]);
    final col = int.tryParse(parts[1]);
    final row = int.tryParse(parts[2]);
    if (btn == null || col == null || row == null) return null;

    if (btn == 64) {
      return TuiInputEvent.mouse(
        mouseAction: TuiMouseAction.wheelUp,
        x: (col - 1).clamp(0, 9999),
        y: (row - 1).clamp(0, 9999),
      );
    }
    if (btn == 65) {
      return TuiInputEvent.mouse(
        mouseAction: TuiMouseAction.wheelDown,
        x: (col - 1).clamp(0, 9999),
        y: (row - 1).clamp(0, 9999),
      );
    }
    if (isPress && btn == 0) {
      return TuiInputEvent.mouse(
        mouseAction: TuiMouseAction.leftDown,
        x: (col - 1).clamp(0, 9999),
        y: (row - 1).clamp(0, 9999),
      );
    }
    return null;
  }

  static int _utf8CharLength(int firstByte) {
    if ((firstByte & 0x80) == 0) return 1;
    if ((firstByte & 0xE0) == 0xC0) return 2;
    if ((firstByte & 0xF0) == 0xE0) return 3;
    if ((firstByte & 0xF8) == 0xF0) return 4;
    return 1;
  }
}
