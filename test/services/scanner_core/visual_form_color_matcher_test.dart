import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/desktop_tracker/screen_region.dart';
import 'package:pkscope/services/scanner_core/media/visual_form_color_matcher.dart';

CapturedFrame _makeSolidFrame({
  required int width,
  required int height,
  required int r,
  required int g,
  required int b,
  int? spriteR,
  int? spriteG,
  int? spriteB,
}) {
  final bytes = Uint8List(width * height * 4);
  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final idx = (y * width + x) * 4;
      final inOpponentRegion =
          x >= (width * 0.55) &&
          x <= (width * 0.85) &&
          y >= (height * 0.15) &&
          y <= (height * 0.55);
      final useSprite = spriteR != null && inOpponentRegion;
      bytes[idx] = useSprite ? spriteB! : b;
      bytes[idx + 1] = useSprite ? spriteG! : g;
      bytes[idx + 2] = useSprite ? spriteR : r;
      bytes[idx + 3] = 255;
    }
  }
  return CapturedFrame(
    width: width,
    height: height,
    bytes: bytes,
    pixelFormat: 'bgra8888',
  );
}

List<double> _singleHueHist(int hueBin) {
  final hist = List<double>.filled(16, 0.0);
  hist[hueBin] = 1.0;
  return hist;
}

void main() {
  group('VisualFormColorMatcher TDD', () {
    late VisualFormColorMatcher matcher;

    setUp(() {
      // Synthetic profiles:
      // 585 (Deerling): spring ~ pink/magenta (bin 10-11), summer ~ green (bin 4), autumn ~ orange (bin 1), winter ~ brown/gray (bin 13)
      // 422 (Shellos): west ~ pink (bin 11), east ~ cyan/blue (bin 6)
      matcher = VisualFormColorMatcher.fromProfiles({
        585: {
          'spring': _singleHueHist(11),
          'summer': _singleHueHist(4),
          'autumn': _singleHueHist(1),
          'winter': _singleHueHist(13),
        },
        422: {
          'west': _singleHueHist(11),
          'east': _singleHueHist(6),
        },
        201: {
          'a': _singleHueHist(13),
          'b': _singleHueHist(13),
        },
      });
    });

    test('identifies Deerling seasons accurately from opponent region even with colored battle background', () {
      // Background is light blue sky/water, opponent sprite is green (Summer)
      final summerFrame = _makeSolidFrame(
        width: 200,
        height: 150,
        r: 230,
        g: 240,
        b: 250,
        spriteR: 40,
        spriteG: 190,
        spriteB: 50,
      );
      final summerRes = matcher.matchForm(
        pokemonId: 585,
        frame: summerFrame,
        candidateForms: const ['spring', 'summer', 'autumn', 'winter'],
      );
      expect(summerRes, isNotNull);
      expect(summerRes!.formName, 'summer');
      expect(summerRes.confidence, greaterThanOrEqualTo(0.62));

      // Background is neutral cream, opponent sprite is orange (Autumn, hue ~36 -> bin 1)
      final autumnFrame = _makeSolidFrame(
        width: 200,
        height: 150,
        r: 245,
        g: 245,
        b: 240,
        spriteR: 235,
        spriteG: 150,
        spriteB: 25,
      );
      final autumnRes = matcher.matchForm(
        pokemonId: 585,
        frame: autumnFrame,
        candidateForms: const ['spring', 'summer', 'autumn', 'winter'],
      );
      expect(autumnRes, isNotNull);
      expect(autumnRes!.formName, 'autumn');
    });

    test('supports explicit custom spriteZone crop over default opponent region', () {
      // Put blue East Shellos in top-left corner and pink in default top-right
      final bytes = Uint8List(200 * 100 * 4);
      for (int y = 0; y < 100; y++) {
        for (int x = 0; x < 200; x++) {
          final idx = (y * 200 + x) * 4;
          if (x < 60 && y < 60) {
            bytes[idx] = 220;
            bytes[idx + 1] = 190;
            bytes[idx + 2] = 30; // Cyan/blue (hue ~190 -> bin 6)
          } else {
            bytes[idx] = 240;
            bytes[idx + 1] = 240;
            bytes[idx + 2] = 240;
          }
          bytes[idx + 3] = 255;
        }
      }
      final frame = CapturedFrame(
        width: 200,
        height: 100,
        bytes: bytes,
        pixelFormat: 'bgra8888',
      );

      final res = matcher.matchForm(
        pokemonId: 422,
        frame: frame,
        candidateForms: const ['west', 'east'],
        normalizedSpriteZone: ScreenRegion(x: 0.0, y: 0.0, width: 60.0, height: 60.0),
      );
      expect(res, isNotNull);
      expect(res!.formName, 'east');
    });

    test('adversarial: returns null when confidence or separation margin is too low or frame is invalid', () {
      // Empty / corrupt frames
      expect(
        matcher.matchForm(
          pokemonId: 585,
          frame: CapturedFrame(width: 0, height: 0, bytes: Uint8List(0)),
          candidateForms: const ['spring', 'summer'],
        ),
        isNull,
      );
      expect(
        matcher.matchForm(
          pokemonId: 585,
          frame: CapturedFrame(width: 100, height: 100, bytes: Uint8List(10)),
          candidateForms: const ['spring', 'summer'],
        ),
        isNull,
      );

      // Identical profiles (e.g. monochrome Unown) -> margin is 0.0 -> returns null
      final grayFrame = _makeSolidFrame(
        width: 120,
        height: 120,
        r: 128,
        g: 128,
        b: 128,
      );
      expect(
        matcher.matchForm(
          pokemonId: 201,
          frame: grayFrame,
          candidateForms: const ['a', 'b'],
        ),
        isNull,
      );

      // Unknown species -> null
      expect(
        matcher.matchForm(
          pokemonId: 9999,
          frame: grayFrame,
          candidateForms: const ['normal', 'other'],
        ),
        isNull,
      );

      // Single candidate -> null
      expect(
        matcher.matchForm(
          pokemonId: 585,
          frame: grayFrame,
          candidateForms: const ['spring'],
        ),
        isNull,
      );
    });

    test('useFullFrame evaluates entire pre-cropped frame instead of default upper-right zone', () {
      // Place green Summer sprite in bottom-left only; upper-right is pure neutral white
      final bytes = Uint8List(200 * 150 * 4);
      for (int y = 0; y < 150; y++) {
        for (int x = 0; x < 200; x++) {
          final idx = (y * 200 + x) * 4;
          final inBottomLeft = x < 90 && y >= 80;
          bytes[idx] = inBottomLeft ? 50 : 245;
          bytes[idx + 1] = inBottomLeft ? 190 : 245;
          bytes[idx + 2] = inBottomLeft ? 40 : 245;
          bytes[idx + 3] = 255;
        }
      }
      final frame = CapturedFrame(
        width: 200,
        height: 150,
        bytes: bytes,
        pixelFormat: 'bgra8888',
      );

      // Default auto-crop (upper-right) sees only neutral background -> no match
      final defaultCropRes = matcher.matchForm(
        pokemonId: 585,
        frame: frame,
        candidateForms: const ['spring', 'summer', 'autumn', 'winter'],
      );
      expect(defaultCropRes, isNull);

      // Pre-cropped full-frame mode sees the green sprite -> matches summer
      final fullFrameRes = matcher.matchForm(
        pokemonId: 585,
        frame: frame,
        candidateForms: const ['spring', 'summer', 'autumn', 'winter'],
        useFullFrame: true,
      );
      expect(fullFrameRes, isNotNull);
      expect(fullFrameRes!.formName, 'summer');
    });
  });
}
