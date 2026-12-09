import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'tui_theme.dart';

class HalfBlockCell {
  final RgbColor? top;
  final RgbColor? bottom;

  const HalfBlockCell({this.top, this.bottom});

  String get glyph {
    if (top == null && bottom == null) return ' ';
    if (top != null && bottom == null) return '▀';
    if (top == null && bottom != null) return '▄';
    if (top == bottom) return '█';
    return '▀';
  }

  RgbColor? get fg {
    if (top != null) return top;
    return bottom;
  }

  RgbColor? get bg {
    if (top != null && bottom != null && top != bottom) return bottom;
    return null;
  }
}

/// Pure-Dart PNG decoder & nearest-neighbor half-block sprite converter.
class SpritePixelDecoder {
  SpritePixelDecoder._();

  static final Set<String> _inFlight = {};

  static String cachePathFor(String dbDir, int pokemonId, {bool shiny = false}) {
    final suffix = shiny ? '_shiny' : '';
    return p.join(dbDir, 'sprite_cache', '$pokemonId$suffix.png');
  }

  static List<List<HalfBlockCell>>? loadCachedSprite(
    String dbDir,
    int pokemonId, {
    bool shiny = false,
    int targetWidth = 16,
    int targetHeight = 7,
  }) {
    final file = File(cachePathFor(dbDir, pokemonId, shiny: shiny));
    if (!file.existsSync()) return null;
    try {
      final bytes = file.readAsBytesSync();
      return decodePng(
        bytes,
        targetWidth: targetWidth,
        targetHeight: targetHeight,
      );
    } catch (_) {
      return null;
    }
  }

  static void prefetchSpriteIfNeeded({
    required String dbDir,
    required int pokemonId,
    required bool shiny,
    required bool forceOffline,
    void Function()? onReady,
  }) {
    if (forceOffline || pokemonId <= 0) return;
    final path = cachePathFor(dbDir, pokemonId, shiny: shiny);
    if (File(path).existsSync() || !_inFlight.add(path)) return;

    final url = shiny
        ? 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/shiny/$pokemonId.png'
        : 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/$pokemonId.png';

    unawaited(() async {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
      try {
        final req = await client.getUrl(Uri.parse(url));
        final res = await req.close().timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final builder = BytesBuilder();
          await for (final chunk in res) {
            builder.add(chunk);
          }
          final bytes = builder.takeBytes();
          if (decodePng(bytes) != null) {
            final file = File(path);
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes, flush: true);
            onReady?.call();
          }
        }
      } catch (_) {
        // Offline / unreachable: emblem fallback stays active silently.
      } finally {
        client.close(force: true);
        _inFlight.remove(path);
      }
    }());
  }

  static List<List<HalfBlockCell>>? decodePng(
    Uint8List bytes, {
    int targetWidth = 16,
    int targetHeight = 7,
  }) {
    if (bytes.length < 33) return null;
    const magic = [137, 80, 78, 71, 13, 10, 26, 10];
    for (var i = 0; i < 8; i++) {
      if (bytes[i] != magic[i]) return null;
    }

    int? width;
    int? height;
    int? bitDepth;
    int? colorType;
    final idat = BytesBuilder();
    Uint8List? palette;
    Uint8List? trns;

    var offset = 8;
    final bd = ByteData.sublistView(bytes);
    while (offset + 12 <= bytes.length) {
      final len = bd.getUint32(offset);
      final type = String.fromCharCodes(bytes.sublist(offset + 4, offset + 8));
      final dataStart = offset + 8;
      final dataEnd = dataStart + len;
      if (dataEnd + 4 > bytes.length) return null;

      if (type == 'IHDR' && len >= 13) {
        width = bd.getUint32(dataStart);
        height = bd.getUint32(dataStart + 4);
        bitDepth = bytes[dataStart + 8];
        colorType = bytes[dataStart + 9];
        final interlace = bytes[dataStart + 12];
        if (interlace != 0 || bitDepth != 8) return null;
      } else if (type == 'PLTE') {
        palette = bytes.sublist(dataStart, dataEnd);
      } else if (type == 'tRNS') {
        trns = bytes.sublist(dataStart, dataEnd);
      } else if (type == 'IDAT') {
        idat.add(bytes.sublist(dataStart, dataEnd));
      } else if (type == 'IEND') {
        break;
      }
      offset = dataEnd + 4;
    }

    if (width == null ||
        height == null ||
        width <= 0 ||
        height <= 0 ||
        colorType == null) {
      return null;
    }

    final bpp = switch (colorType) {
      0 => 1,
      2 => 3,
      3 => 1,
      4 => 2,
      6 => 4,
      _ => 0,
    };
    if (bpp == 0) return null;

    List<int> raw;
    try {
      raw = zlib.decode(idat.takeBytes());
    } catch (_) {
      return null;
    }

    final stride = width * bpp;
    if (raw.length < height * (stride + 1)) return null;

    final recon = Uint8List(height * stride);
    for (var y = 0; y < height; y++) {
      final filter = raw[y * (stride + 1)];
      final srcRow = y * (stride + 1) + 1;
      final dstRow = y * stride;
      for (var x = 0; x < stride; x++) {
        final xVal = raw[srcRow + x];
        final a = x >= bpp ? recon[dstRow + x - bpp] : 0;
        final b = y > 0 ? recon[dstRow - stride + x] : 0;
        final c = (x >= bpp && y > 0) ? recon[dstRow - stride + x - bpp] : 0;
        final out = switch (filter) {
          0 => xVal,
          1 => (xVal + a) & 0xff,
          2 => (xVal + b) & 0xff,
          3 => (xVal + ((a + b) >> 1)) & 0xff,
          4 => (xVal + _paeth(a, b, c)) & 0xff,
          _ => xVal,
        };
        recon[dstRow + x] = out;
      }
    }

    final rgba = Uint8List(width * height * 4);
    var minX = width;
    var minY = height;
    var maxX = -1;
    var maxY = -1;

    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final s = (y * width + x) * bpp;
        final d = (y * width + x) * 4;
        int r = 0, g = 0, b = 0, a = 255;
        switch (colorType) {
          case 6:
            r = recon[s];
            g = recon[s + 1];
            b = recon[s + 2];
            a = recon[s + 3];
          case 2:
            r = recon[s];
            g = recon[s + 1];
            b = recon[s + 2];
          case 3:
            final idx = recon[s];
            if (palette != null && idx * 3 + 2 < palette.length) {
              r = palette[idx * 3];
              g = palette[idx * 3 + 1];
              b = palette[idx * 3 + 2];
            }
            if (trns != null && idx < trns.length) {
              a = trns[idx];
            }
          case 4:
            r = g = b = recon[s];
            a = recon[s + 1];
          case 0:
            r = g = b = recon[s];
        }
        rgba[d] = r;
        rgba[d + 1] = g;
        rgba[d + 2] = b;
        rgba[d + 3] = a;
        if (a >= 128) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }

    if (maxX < minX || maxY < minY) {
      minX = 0;
      minY = 0;
      maxX = width - 1;
      maxY = height - 1;
    }

    final cropW = maxX - minX + 1;
    final cropH = maxY - minY + 1;
    final pxH = targetHeight * 2;

    RgbColor? sampleAt(int tx, int ty) {
      final sx = minX + ((tx + 0.5) * cropW / targetWidth).floor().clamp(0, cropW - 1);
      final sy = minY + ((ty + 0.5) * cropH / pxH).floor().clamp(0, cropH - 1);
      final d = (sy * width! + sx) * 4;
      if (rgba[d + 3] < 128) return null;
      return RgbColor(rgba[d], rgba[d + 1], rgba[d + 2]);
    }

    return List.generate(targetHeight, (row) {
      return List.generate(targetWidth, (col) {
        return HalfBlockCell(
          top: sampleAt(col, row * 2),
          bottom: sampleAt(col, row * 2 + 1),
        );
      });
    });
  }

  static int _paeth(int a, int b, int c) {
    final p = a + b - c;
    final pa = (p - a).abs();
    final pb = (p - b).abs();
    final pc = (p - c).abs();
    if (pa <= pb && pa <= pc) return a;
    if (pb <= pc) return b;
    return c;
  }
}
