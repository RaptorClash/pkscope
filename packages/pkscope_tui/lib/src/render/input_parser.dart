import 'dart:convert';
import 'package:universal_io/io.dart';

enum TuiKey {
  none,
  char,
  up,
  down,
  left,
  right,
  enter,
  tab,
  shiftTab,
  backspace,
  escape,
  ctrlC,
  pageUp,
  pageDown,
  home,
  end,
  delete,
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
/// Buffers incomplete escape/scan sequences cleanly across chunk boundaries.
class InputParser {
  final bool enableWindowsScanCodes;
  final List<int> _pending = [];

  InputParser({bool? enableWindowsScanCodes})
    : enableWindowsScanCodes = enableWindowsScanCodes ?? Platform.isWindows;

  bool get hasPending => _pending.isNotEmpty;

  List<TuiInputEvent> flushPending() {
    if (_pending.isEmpty) return const [];
    final hadEsc = _pending.first == 27;
    _pending.clear();
    if (hadEsc) {
      return const [TuiInputEvent.key(TuiKey.escape)];
    }
    return const [];
  }

  List<TuiInputEvent> parseBytes(List<int> incoming) {
    if (incoming.isEmpty && _pending.isEmpty) return const [];
    final bytes = _pending.isEmpty ? incoming : [..._pending, ...incoming];
    _pending.clear();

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
      if (enableWindowsScanCodes && (b == 0x00 || b == 0xE0)) {
        if (i + 1 >= bytes.length) {
          _pending.add(b);
          break;
        }
        final scan = bytes[i + 1];
        // A 0xE0 byte followed by 0xA0..0xBF is a valid 3-byte UTF-8 lead sequence.
        final isUtf8LeadE0 = b == 0xE0 && scan >= 0xA0 && scan <= 0xBF;
        if (!isUtf8LeadE0) {
          final mapped = switch (scan) {
            72 => TuiKey.up,
            80 => TuiKey.down,
            75 => TuiKey.left,
            77 => TuiKey.right,
            73 => TuiKey.pageUp,
            81 => TuiKey.pageDown,
            71 => TuiKey.home,
            79 => TuiKey.end,
            83 => TuiKey.delete,
            _ => TuiKey.none,
          };
          if (mapped != TuiKey.none) {
            events.add(TuiInputEvent.key(mapped));
            i += 2;
            continue;
          }
        }
      }

      if (b == 27) {
        if (i + 1 >= bytes.length) {
          _pending.add(27);
          break;
        }

        final next = bytes[i + 1];
        // SS3 sequences (ESC O A/B/C/D/H/F)
        if (next == 79) {
          if (i + 2 >= bytes.length) {
            _pending.addAll(bytes.sublist(i));
            break;
          }
          final ss3 = switch (bytes[i + 2]) {
            65 => TuiKey.up,
            66 => TuiKey.down,
            67 => TuiKey.right,
            68 => TuiKey.left,
            72 => TuiKey.home,
            70 => TuiKey.end,
            _ => TuiKey.none,
          };
          if (ss3 != TuiKey.none) {
            events.add(TuiInputEvent.key(ss3));
            i += 3;
            continue;
          }
          events.add(const TuiInputEvent.key(TuiKey.escape));
          i++;
          continue;
        }

        // CSI sequences: ESC [ ...
        if (next == 91) {
          if (i + 2 >= bytes.length) {
            _pending.addAll(bytes.sublist(i));
            break;
          }

          // SGR Mouse sequence: ESC [ < btn ; x ; y M/m
          if (bytes[i + 2] == 60) {
            final endIdx = _findMouseTerminator(bytes, i + 3);
            if (endIdx == -1) {
              if (bytes.length - i < 32) {
                _pending.addAll(bytes.sublist(i));
                break;
              }
              events.add(const TuiInputEvent.key(TuiKey.escape));
              i++;
              continue;
            }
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

          // General CSI sequence ends with a byte in 0x40..0x7E
          final finalIdx = _findCsiFinalByte(bytes, i + 2);
          if (finalIdx == -1) {
            if (bytes.length - i < 24) {
              _pending.addAll(bytes.sublist(i));
              break;
            }
            events.add(const TuiInputEvent.key(TuiKey.escape));
            i++;
            continue;
          }

          final params = ascii.decode(
            bytes.sublist(i + 2, finalIdx),
            allowInvalid: true,
          );
          final finalByte = bytes[finalIdx];
          final mapped = _mapCsi(params, finalByte);
          if (mapped != TuiKey.none) {
            events.add(TuiInputEvent.key(mapped));
          }
          i = finalIdx + 1;
          continue;
        }

        events.add(const TuiInputEvent.key(TuiKey.escape));
        i++;
        continue;
      }

      // Decode UTF-8 sequence cleanly (buffering incomplete multi-byte sequences)
      final utf8Len = _utf8CharLength(b);
      if (utf8Len > 1 && i + utf8Len > bytes.length) {
        var validContinuationPrefix = true;
        for (var j = i + 1; j < bytes.length; j++) {
          if ((bytes[j] & 0xC0) != 0x80) {
            validContinuationPrefix = false;
            break;
          }
        }
        if (validContinuationPrefix) {
          _pending.addAll(bytes.sublist(i));
          break;
        }
        final ch = utf8.decode(bytes.sublist(i, i + 1), allowMalformed: true);
        if (ch.isNotEmpty) {
          events.add(TuiInputEvent.char(ch));
        }
        i += 1;
        continue;
      }
      final end = (i + utf8Len).clamp(i + 1, bytes.length);
      final ch = utf8.decode(bytes.sublist(i, end), allowMalformed: true);
      if (ch.isNotEmpty) {
        events.add(TuiInputEvent.char(ch));
      }
      i = end;
    }

    return events;
  }

  static int _findCsiFinalByte(List<int> bytes, int start) {
    for (var j = start; j < bytes.length; j++) {
      final b = bytes[j];
      if (b >= 0x40 && b <= 0x7E) return j;
      if (b < 0x20 || b > 0x3F) return -1;
    }
    return -1;
  }

  static TuiKey _mapCsi(String params, int finalByte) {
    switch (finalByte) {
      case 65: // A
        return TuiKey.up;
      case 66: // B
        return TuiKey.down;
      case 67: // C
        return TuiKey.right;
      case 68: // D
        return TuiKey.left;
      case 72: // H
        return TuiKey.home;
      case 70: // F
        return TuiKey.end;
      case 90: // Z (Shift+Tab)
        return TuiKey.shiftTab;
      case 126: // ~
        final code = params.split(';').first;
        return switch (code) {
          '1' || '7' => TuiKey.home,
          '3' => TuiKey.delete,
          '4' || '8' => TuiKey.end,
          '5' => TuiKey.pageUp,
          '6' => TuiKey.pageDown,
          _ => TuiKey.none,
        };
      default:
        return TuiKey.none;
    }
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

    final px = (col - 1).clamp(0, 9999);
    final py = (row - 1).clamp(0, 9999);

    // Wheel up/down (bit 64 set, bit 0 differentiates up vs down; ignore modifier bits 4/8/16)
    if ((btn & 64) != 0) {
      return TuiInputEvent.mouse(
        mouseAction: (btn & 1) == 0 ? TuiMouseAction.wheelUp : TuiMouseAction.wheelDown,
        x: px,
        y: py,
      );
    }
    // Left mouse press (button bits 0..1 == 0, not motion bit 32; allow modifier bits 4/8/16)
    if (isPress && (btn & 3) == 0 && (btn & 32) == 0) {
      return TuiInputEvent.mouse(
        mouseAction: TuiMouseAction.leftDown,
        x: px,
        y: py,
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
