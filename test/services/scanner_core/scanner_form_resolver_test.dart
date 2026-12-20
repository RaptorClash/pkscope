import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/models/pokemon.dart';
import 'package:pkscope/models/user_dex.dart';
import 'package:pkscope/services/desktop_tracker/desktop_capture_driver.dart';
import 'package:pkscope/services/scanner_core/engine/form_detection_strategy.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_detection_engine.dart';
import 'package:pkscope/services/scanner_core/engine/pokemon_fuzzy_matcher.dart';
import 'package:pkscope/services/scanner_core/media/visual_form_color_matcher.dart';
import 'package:pkscope/services/scanner_core/models/scanner_event.dart';
import 'package:pkscope/services/scanner_core/models/scanner_settings.dart';
import 'package:pkscope/services/scanner_core/scanner_coordinator.dart';

class _CountingFakeStrategy implements FormDetectionStrategy {
  int callCount = 0;
  final ResolvedFormResult? result;

  _CountingFakeStrategy(this.result);

  @override
  ResolvedFormResult? detect(FormDetectionContext context) {
    callCount++;
    return result;
  }
}

Pokemon _makePokemon({
  required int id,
  required String nameEn,
  bool hasGenderDifferences = false,
  List<PokemonForm> forms = const [],
}) {
  return Pokemon(
    id: id,
    nameDe: nameEn,
    nameEn: nameEn,
    hasGenderDifferences: hasGenderDifferences,
    genderRate: 4,
    captureRate: 190,
    evolutionChainId: id,
    eggGroups: const ['field'],
    weight: 10.0,
    speed: 60,
    forms: forms,
  );
}

List<double> _hueHist(int bin) {
  final h = List<double>.filled(16, 0.0);
  h[bin] = 1.0;
  return h;
}

CapturedFrame _makeBgAndSpriteFrame({
  required int spriteR,
  required int spriteG,
  required int spriteB,
}) {
  const w = 160;
  const h = 120;
  final bytes = Uint8List(w * h * 4);
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      final idx = (y * w + x) * 4;
      final inOpp = x >= 88 && x <= 136 && y >= 18 && y <= 66;
      bytes[idx] = inOpp ? spriteB : 245;
      bytes[idx + 1] = inOpp ? spriteG : 245;
      bytes[idx + 2] = inOpp ? spriteR : 245;
      bytes[idx + 3] = 255;
    }
  }
  return CapturedFrame(
    width: w,
    height: h,
    bytes: bytes,
    pixelFormat: 'bgra8888',
  );
}

void main() {
  group('ScannerFormResolver 4-Stage Cascade TDD', () {
    late Pokemon charmander;
    late Pokemon pikachu;
    late Pokemon vulpix;
    late Pokemon deerling;
    late Pokemon charizard;
    late VisualFormColorMatcher visualMatcher;

    setUp(() {
      charmander = _makePokemon(
        id: 4,
        nameEn: 'Charmander',
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 1,
            imageId: 4,
            types: const ['fire'],
            exclusiveRegions: const [],
          ),
        ],
      );
      pikachu = _makePokemon(
        id: 25,
        nameEn: 'Pikachu',
        hasGenderDifferences: true,
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 1,
            imageId: 25,
            types: const ['electric'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'gmax',
            formType: 'gmax',
            minGen: 8,
            imageId: 10199,
            types: const ['electric'],
            exclusiveRegions: const [],
          ),
        ],
      );
      vulpix = _makePokemon(
        id: 37,
        nameEn: 'Vulpix',
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 1,
            imageId: 37,
            types: const ['fire'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'alola',
            formType: 'regional',
            minGen: 7,
            imageId: 10103,
            types: const ['ice'],
            exclusiveRegions: const [],
          ),
        ],
      );
      deerling = _makePokemon(
        id: 585,
        nameEn: 'Deerling',
        forms: [
          PokemonForm(
            name: 'spring',
            formType: 'other',
            minGen: 5,
            imageId: 585,
            types: const ['normal', 'grass'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'summer',
            formType: 'other',
            minGen: 5,
            imageId: 585,
            types: const ['normal', 'grass'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'autumn',
            formType: 'other',
            minGen: 5,
            imageId: 585,
            types: const ['normal', 'grass'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'winter',
            formType: 'other',
            minGen: 5,
            imageId: 585,
            types: const ['normal', 'grass'],
            exclusiveRegions: const [],
          ),
        ],
      );
      charizard = _makePokemon(
        id: 6,
        nameEn: 'Charizard',
        forms: [
          PokemonForm(
            name: 'normal',
            formType: 'normal',
            minGen: 1,
            imageId: 6,
            types: const ['fire', 'flying'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'mega-x',
            formType: 'mega',
            minGen: 6,
            imageId: 10034,
            types: const ['fire', 'dragon'],
            exclusiveRegions: const [],
          ),
          PokemonForm(
            name: 'mega-y',
            formType: 'mega',
            minGen: 6,
            imageId: 10035,
            types: const ['fire', 'flying'],
            exclusiveRegions: const [],
          ),
        ],
      );

      visualMatcher = VisualFormColorMatcher.fromProfiles({
        585: {
          'spring': _hueHist(11),
          'summer': _hueHist(4),
          'autumn': _hueHist(1),
          'winter': _hueHist(13),
        },
        37: {
          'normal': _hueHist(0),
          'alola': _hueHist(6),
        },
      });
    });

    test('early-exits with null for single-form Pokemon without invoking strategies', () {
      final spy = _CountingFakeStrategy(
        const ResolvedFormResult(
          formName: 'alola',
          source: FormDetectionSource.manual,
        ),
      );
      final resolver = ScannerFormResolver(strategies: [spy]);

      final res = resolver.resolve(
        FormDetectionContext(
          pokemon: charmander,
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Charmander',
            gender: 'female',
            formHint: 'alola',
          ),
          settings: ScannerSettings.defaults(),
        ),
      );

      expect(res, isNull);
      expect(spy.callCount, 0);
    });

    test('Stage 1 (OCR formHint) takes priority over gender and dex context', () {
      final resolver = ScannerFormResolver(visualMatcher: visualMatcher);

      final resVulpix = resolver.resolve(
        FormDetectionContext(
          pokemon: vulpix,
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Vulpix',
            formHint: 'alola',
          ),
          targetDex: UserDex.fallback().copyWith(region: 'kanto'),
          settings: ScannerSettings.defaults(),
        ),
      );
      expect(resVulpix, isNotNull);
      expect(resVulpix!.formName, 'alola');
      expect(resVulpix.imageId, 10103);
      expect(resVulpix.source, FormDetectionSource.ocrText);

      final resCharizard = resolver.resolve(
        FormDetectionContext(
          pokemon: charizard,
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Charizard',
            formHint: 'mega-x',
          ),
          settings: ScannerSettings.defaults(),
        ),
      );
      expect(resCharizard, isNotNull);
      expect(resCharizard!.formName, 'mega-x');
      expect(resCharizard.imageId, 10034);
    });

    test('Stage 2 resolves gender differences when hasGenderDifferences is true', () {
      final resolver = ScannerFormResolver(visualMatcher: visualMatcher);

      final pikachuFemale = resolver.resolve(
        FormDetectionContext(
          pokemon: pikachu,
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Pikachu',
            gender: 'female',
          ),
          settings: ScannerSettings.defaults(),
        ),
      );
      expect(pikachuFemale, isNotNull);
      expect(pikachuFemale!.formName, 'female');
      expect(pikachuFemale.imageId, 25);
      expect(pikachuFemale.source, FormDetectionSource.ocrGender);

      // Species WITHOUT gender differences must ignore gender for form resolution
      final vulpixFemale = resolver.resolve(
        FormDetectionContext(
          pokemon: vulpix,
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Vulpix',
            gender: 'female',
          ),
          settings: ScannerSettings.defaults(),
        ),
      );
      expect(vulpixFemale, isNull);
    });

    test('Stage 3 resolves unambiguous native regional form from target Dex region', () {
      final resolver = ScannerFormResolver(visualMatcher: visualMatcher);

      // In an Alola Dex with includeRegional: false, Vulpix unambiguously means Alolan Vulpix
      final alolaDexRes = resolver.resolve(
        FormDetectionContext(
          pokemon: vulpix,
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Vulpix',
          ),
          targetDex: UserDex(
            id: 'd1',
            title: 'Alola',
            region: 'alola',
            includeGenders: false,
            includeRegional: false,
            includeMega: false,
            includeGMax: false,
            includeOther: false,
            isShinyDex: false,
          ),
          settings: ScannerSettings.defaults(),
        ),
      );
      expect(alolaDexRes, isNotNull);
      expect(alolaDexRes!.formName, 'alola');
      expect(alolaDexRes.imageId, 10103);
      expect(alolaDexRes.source, FormDetectionSource.dexContext);

      // In National Dex with includeRegional: true, both normal & alola are valid -> Stage 3 skips!
      final nationalDexRes = resolver.resolve(
        FormDetectionContext(
          pokemon: vulpix,
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Vulpix',
          ),
          targetDex: UserDex(
            id: 'd2',
            title: 'National',
            region: 'national_overall',
            includeGenders: false,
            includeRegional: true,
            includeMega: false,
            includeGMax: false,
            includeOther: false,
            isShinyDex: false,
          ),
          settings: ScannerSettings.defaults(),
        ),
      );
      expect(nationalDexRes, isNull);
    });

    test('Stage 4 resolves visual HSV form only when enabled and frame is provided', () {
      final resolver = ScannerFormResolver(visualMatcher: visualMatcher);
      final summerFrame = _makeBgAndSpriteFrame(
        spriteR: 40,
        spriteG: 190,
        spriteB: 50,
      );

      final enabledRes = resolver.resolve(
        FormDetectionContext(
          pokemon: deerling,
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Deerling',
          ),
          frame: summerFrame,
          settings: const ScannerSettings(enableVisualFormDetection: true),
        ),
      );
      expect(enabledRes, isNotNull);
      expect(enabledRes!.formName, 'summer');
      expect(enabledRes.imageId, 585);
      expect(enabledRes.source, FormDetectionSource.visualColor);

      // Disabled in settings -> does not run visual matching
      final disabledRes = resolver.resolve(
        FormDetectionContext(
          pokemon: deerling,
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Deerling',
          ),
          frame: summerFrame,
          settings: const ScannerSettings(enableVisualFormDetection: false),
        ),
      );
      expect(disabledRes, isNull);
    });

    test('supports custom FormDetectionStrategy extension (future ML hook)', () {
      final customStrategy = _CountingFakeStrategy(
        const ResolvedFormResult(
          formName: 'winter',
          imageId: 585,
          source: FormDetectionSource.visualColor,
        ),
      );
      final resolver = ScannerFormResolver(
        strategies: [
          OcrTextFormStrategy(),
          const OcrGenderFormStrategy(),
          DexContextFormStrategy(),
          customStrategy,
        ],
      );

      final res = resolver.resolve(
        FormDetectionContext(
          pokemon: deerling,
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Deerling',
          ),
          settings: ScannerSettings.defaults(),
        ),
      );
      expect(res, isNotNull);
      expect(res!.formName, 'winter');
      expect(customStrategy.callCount, 1);
    });

    test('ScannerCoordinator end-to-end resolves Alolan Vulpix and Female Pikachu', () async {
      final matcher = PokemonFuzzyMatcher.withEntries([
        const PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'de'),
        const PokemonMatcherEntry(id: 37, name: 'Vulpix', language: 'de'),
      ]);
      final lookup = {25: pikachu, 37: vulpix};
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: matcher,
        formResolver: ScannerFormResolver(visualMatcher: visualMatcher),
        pokemonLookup: (id) => lookup[id],
      );

      final emitted = await coordinator.processText('Ein wildes Alola-Vulpix erscheint!');
      expect(emitted, isNotNull);
      expect(emitted!.pokemonId, 37);
      expect(emitted.formName, 'alola');
      expect(emitted.formImageId, 10103);
      expect(emitted.formDetectionSource, FormDetectionSource.ocrText);

      final emittedPika = await coordinator.processText('Pikachu ♀ wurde gefangen!');
      expect(emittedPika, isNotNull);
      expect(emittedPika!.pokemonId, 25);
      expect(emittedPika.formName, 'female');
      expect(emittedPika.formDetectionSource, FormDetectionSource.ocrGender);

      await coordinator.dispose();
    });

    test('resolveAsync invokes captureFrameOnDemand only when Stage 4 needs a frame and supports pre-cropped frames', () async {
      final resolver = ScannerFormResolver(visualMatcher: visualMatcher);

      // Build a full pre-cropped green frame (entire frame is green, as returned by desktop sprite-zone crop)
      final fullGreenBytes = Uint8List(80 * 80 * 4);
      for (int i = 0; i < fullGreenBytes.length; i += 4) {
        fullGreenBytes[i] = 50;
        fullGreenBytes[i + 1] = 190;
        fullGreenBytes[i + 2] = 40;
        fullGreenBytes[i + 3] = 255;
      }
      final preCroppedGreenFrame = CapturedFrame(
        width: 80,
        height: 80,
        bytes: fullGreenBytes,
        pixelFormat: 'bgra8888',
      );

      int captureCalls = 0;
      Future<CapturedFrame?> onDemand() async {
        captureCalls++;
        return preCroppedGreenFrame;
      }

      // 1. Single-form Pokemon -> 0 capture calls
      final singleRes = await resolver.resolveAsync(
        FormDetectionContext(
          pokemon: charmander,
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Charmander',
          ),
          settings: const ScannerSettings(enableVisualFormDetection: true),
          captureFrameOnDemand: onDemand,
          frameIsPreCropped: true,
        ),
      );
      expect(singleRes, isNull);
      expect(captureCalls, 0);

      // 2. Stage 1 already resolved -> 0 capture calls
      final stage1Res = await resolver.resolveAsync(
        FormDetectionContext(
          pokemon: vulpix,
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Vulpix',
            formHint: 'alola',
          ),
          settings: const ScannerSettings(enableVisualFormDetection: true),
          captureFrameOnDemand: onDemand,
          frameIsPreCropped: true,
        ),
      );
      expect(stage1Res?.formName, 'alola');
      expect(captureCalls, 0);

      // 3. Visual detection disabled -> 0 capture calls
      final disabledRes = await resolver.resolveAsync(
        FormDetectionContext(
          pokemon: deerling,
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Deerling',
          ),
          settings: const ScannerSettings(enableVisualFormDetection: false),
          captureFrameOnDemand: onDemand,
          frameIsPreCropped: true,
        ),
      );
      expect(disabledRes, isNull);
      expect(captureCalls, 0);

      // 4. Multi-form Pokemon with profile reaches Stage 4 -> captures once and resolves summer
      final stage4Res = await resolver.resolveAsync(
        FormDetectionContext(
          pokemon: deerling,
          parseResult: const OcrParseResult(
            type: ScannerEventType.encounter,
            extractedPokemonName: 'Deerling',
          ),
          settings: const ScannerSettings(enableVisualFormDetection: true),
          captureFrameOnDemand: onDemand,
          frameIsPreCropped: true,
        ),
      );
      expect(captureCalls, 1);
      expect(stage4Res, isNotNull);
      expect(stage4Res!.formName, 'summer');
      expect(stage4Res.source, FormDetectionSource.visualColor);
    });

    test('ScannerCoordinator end-to-end uses onDemandFrameProvider for Stage 4 visual detection', () async {
      final fullGreenBytes = Uint8List(80 * 80 * 4);
      for (int i = 0; i < fullGreenBytes.length; i += 4) {
        fullGreenBytes[i] = 50;
        fullGreenBytes[i + 1] = 190;
        fullGreenBytes[i + 2] = 40;
        fullGreenBytes[i + 3] = 255;
      }
      final preCroppedGreenFrame = CapturedFrame(
        width: 80,
        height: 80,
        bytes: fullGreenBytes,
        pixelFormat: 'bgra8888',
      );
      int onDemandCalls = 0;

      final matcher = PokemonFuzzyMatcher.withEntries([
        const PokemonMatcherEntry(id: 585, name: 'Sesokitz', language: 'de'),
      ]);
      final coordinator = ScannerCoordinator(
        engine: OcrDetectionEngine(),
        matcher: matcher,
        formResolver: ScannerFormResolver(visualMatcher: visualMatcher),
        pokemonLookup: (id) => id == 585 ? deerling : null,
        onDemandFrameProvider: () async {
          onDemandCalls++;
          return preCroppedGreenFrame;
        },
        onDemandFrameIsPreCropped: true,
      );

      final emitted = await coordinator.processText('Ein wildes Sesokitz erscheint!');
      expect(onDemandCalls, 1);
      expect(emitted, isNotNull);
      expect(emitted!.pokemonId, 585);
      expect(emitted.formName, 'summer');
      expect(emitted.formDetectionSource, FormDetectionSource.visualColor);

      await coordinator.dispose();
    });

    group('Gender + Regional overlap priority', () {
      late Pokemon rattata;
      late Pokemon wooper;
      late Pokemon meowstic;
      late VisualFormColorMatcher overlapMatcher;

      setUp(() {
        rattata = _makePokemon(
          id: 19,
          nameEn: 'Rattata',
          hasGenderDifferences: true,
          forms: [
            PokemonForm(
              name: 'normal',
              formType: 'normal',
              minGen: 1,
              imageId: 19,
              types: const ['normal'],
              exclusiveRegions: const [],
            ),
            PokemonForm(
              name: 'alola',
              formType: 'regional',
              minGen: 7,
              imageId: 10091,
              types: const ['dark', 'normal'],
              exclusiveRegions: const [],
            ),
          ],
        );
        wooper = _makePokemon(
          id: 194,
          nameEn: 'Wooper',
          hasGenderDifferences: true,
          forms: [
            PokemonForm(
              name: 'normal',
              formType: 'normal',
              minGen: 2,
              imageId: 194,
              types: const ['water', 'ground'],
              exclusiveRegions: const [],
            ),
            PokemonForm(
              name: 'paldea',
              formType: 'regional',
              minGen: 9,
              imageId: 10253,
              types: const ['poison', 'ground'],
              exclusiveRegions: const [],
            ),
          ],
        );
        meowstic = _makePokemon(
          id: 678,
          nameEn: 'Meowstic',
          hasGenderDifferences: false,
          forms: [
            PokemonForm(
              name: 'male',
              formType: 'other',
              minGen: 6,
              imageId: 678,
              types: const ['psychic'],
              exclusiveRegions: const [],
            ),
            PokemonForm(
              name: 'female',
              formType: 'other',
              minGen: 6,
              imageId: 10025,
              types: const ['psychic'],
              exclusiveRegions: const [],
            ),
          ],
        );
        overlapMatcher = VisualFormColorMatcher.fromProfiles({
          194: {
            'normal': _hueHist(6), // cyan/blue Johto Wooper
            'paldea': _hueHist(14), // brown/gray Paldean Wooper (V ~ 0.55)
          },
          678: {
            'male': _hueHist(7),
            'female': _hueHist(15),
          },
        });
      });

      test('Rattata female in Alola Dex resolves to alola instead of synthetic female', () {
        final resolver = ScannerFormResolver(visualMatcher: overlapMatcher);
        final res = resolver.resolve(
          FormDetectionContext(
            pokemon: rattata,
            parseResult: const OcrParseResult(
              type: ScannerEventType.encounter,
              extractedPokemonName: 'Rattata',
              gender: 'female',
            ),
            targetDex: UserDex(
              id: 'alola_dex',
              title: 'Alola',
              region: 'alola',
              includeGenders: false,
              includeRegional: false,
              includeMega: false,
              includeGMax: false,
              includeOther: false,
              isShinyDex: false,
            ),
            settings: ScannerSettings.defaults(),
          ),
        );
        expect(res, isNotNull);
        expect(res!.formName, 'alola');
        expect(res.imageId, 10091);
        expect(res.source, FormDetectionSource.dexContext);
      });

      test('Wooper male in National Dex (includeGenders: false) resolves Paldean frame via visualColor', () {
        final resolver = ScannerFormResolver(visualMatcher: overlapMatcher);
        // Dark brown/gray achromatic pixel -> V ~ 0.55 -> bin 14 (matches paldea)
        final paldeaFrame = _makeBgAndSpriteFrame(
          spriteR: 140,
          spriteG: 135,
          spriteB: 130,
        );
        final res = resolver.resolve(
          FormDetectionContext(
            pokemon: wooper,
            parseResult: const OcrParseResult(
              type: ScannerEventType.encounter,
              extractedPokemonName: 'Wooper',
              gender: 'male',
            ),
            targetDex: UserDex(
              id: 'nat_no_genders',
              title: 'National',
              region: 'national_overall',
              includeGenders: false,
              includeRegional: true,
              includeMega: false,
              includeGMax: false,
              includeOther: false,
              isShinyDex: false,
            ),
            frame: paldeaFrame,
            settings: const ScannerSettings(enableVisualFormDetection: true),
          ),
        );
        expect(res, isNotNull);
        expect(res!.formName, 'paldea');
        expect(res.imageId, 10253);
        expect(res.source, FormDetectionSource.visualColor);
      });

      test('Wooper male in National Dex (includeGenders: true) distinguishes Paldean vs Johto visually', () {
        final resolver = ScannerFormResolver(visualMatcher: overlapMatcher);
        final natWithGenders = UserDex(
          id: 'nat_genders',
          title: 'National Living',
          region: 'national_overall',
          includeGenders: true,
          includeRegional: true,
          includeMega: false,
          includeGMax: false,
          includeOther: false,
          isShinyDex: false,
        );

        final paldeaFrame = _makeBgAndSpriteFrame(
          spriteR: 140,
          spriteG: 135,
          spriteB: 130,
        );
        final paldeaRes = resolver.resolve(
          FormDetectionContext(
            pokemon: wooper,
            parseResult: const OcrParseResult(
              type: ScannerEventType.encounter,
              extractedPokemonName: 'Wooper',
              gender: 'male',
            ),
            targetDex: natWithGenders,
            frame: paldeaFrame,
            settings: const ScannerSettings(enableVisualFormDetection: true),
          ),
        );
        expect(paldeaRes, isNotNull);
        expect(paldeaRes!.formName, 'paldea');
        expect(paldeaRes.source, FormDetectionSource.visualColor);

        // Blue/cyan sprite -> hue ~190 -> bin 6 (matches 'normal') -> yields to synthetic 'male'
        final johtoFrame = _makeBgAndSpriteFrame(
          spriteR: 30,
          spriteG: 190,
          spriteB: 220,
        );
        final johtoRes = resolver.resolve(
          FormDetectionContext(
            pokemon: wooper,
            parseResult: const OcrParseResult(
              type: ScannerEventType.encounter,
              extractedPokemonName: 'Wooper',
              gender: 'male',
            ),
            targetDex: natWithGenders,
            frame: johtoFrame,
            settings: const ScannerSettings(enableVisualFormDetection: true),
          ),
        );
        expect(johtoRes, isNotNull);
        expect(johtoRes!.formName, 'male');
        expect(johtoRes.imageId, 194);
        expect(johtoRes.source, FormDetectionSource.ocrGender);
      });

      test('Wooper male in National Dex (includeGenders: false) without frame returns null', () {
        final resolver = ScannerFormResolver(visualMatcher: overlapMatcher);
        final res = resolver.resolve(
          FormDetectionContext(
            pokemon: wooper,
            parseResult: const OcrParseResult(
              type: ScannerEventType.encounter,
              extractedPokemonName: 'Wooper',
              gender: 'male',
            ),
            targetDex: UserDex(
              id: 'nat_no_genders',
              title: 'National',
              region: 'national_overall',
              includeGenders: false,
              includeRegional: true,
              includeMega: false,
              includeGMax: false,
              includeOther: false,
              isShinyDex: false,
            ),
            settings: ScannerSettings.defaults(),
          ),
        );
        expect(res, isNull);
      });

      test('explicit gender forms (Meowstic female) resolve via ocrGender even when includeGenders is false', () {
        final resolver = ScannerFormResolver(visualMatcher: overlapMatcher);
        final res = resolver.resolve(
          FormDetectionContext(
            pokemon: meowstic,
            parseResult: const OcrParseResult(
              type: ScannerEventType.encounter,
              extractedPokemonName: 'Meowstic',
              gender: 'female',
            ),
            targetDex: UserDex(
              id: 'nat_other',
              title: 'National',
              region: 'national_overall',
              includeGenders: false,
              includeRegional: false,
              includeMega: false,
              includeGMax: false,
              includeOther: true,
              isShinyDex: false,
            ),
            settings: ScannerSettings.defaults(),
          ),
        );
        expect(res, isNotNull);
        expect(res!.formName, 'female');
        expect(res.imageId, 10025);
        expect(res.source, FormDetectionSource.ocrGender);
      });

      test('Pikachu female still resolves via ocrGender when targetDex is null or includeGenders is true', () {
        final resolver = ScannerFormResolver(visualMatcher: overlapMatcher);
        final resNullDex = resolver.resolve(
          FormDetectionContext(
            pokemon: pikachu,
            parseResult: const OcrParseResult(
              type: ScannerEventType.encounter,
              extractedPokemonName: 'Pikachu',
              gender: 'female',
            ),
            settings: ScannerSettings.defaults(),
          ),
        );
        expect(resNullDex?.formName, 'female');
        expect(resNullDex?.source, FormDetectionSource.ocrGender);

        final resInclude = resolver.resolve(
          FormDetectionContext(
            pokemon: pikachu,
            parseResult: const OcrParseResult(
              type: ScannerEventType.encounter,
              extractedPokemonName: 'Pikachu',
              gender: 'female',
            ),
            targetDex: UserDex(
              id: 'kanto_g',
              title: 'Kanto',
              region: 'kanto',
              includeGenders: true,
              includeRegional: false,
              includeMega: false,
              includeGMax: false,
              includeOther: false,
              isShinyDex: false,
            ),
            settings: ScannerSettings.defaults(),
          ),
        );
        expect(resInclude?.formName, 'female');
        expect(resInclude?.source, FormDetectionSource.ocrGender);
      });

      test('multi-encounter applies per-name form hints without bleeding onto other species', () async {
        final vulpixSpecies = Pokemon(
          id: 37,
          nameDe: 'Vulpix',
          nameEn: 'Vulpix',
          hasGenderDifferences: false,
          genderRate: 6,
          captureRate: 190,
          evolutionChainId: 15,
          eggGroups: const ['field'],
          weight: 99,
          speed: 65,
          forms: [
            PokemonForm(
              name: 'normal',
              formType: 'normal',
              minGen: 1,
              imageId: 37,
              types: const ['fire'],
              exclusiveRegions: const [],
            ),
            PokemonForm(
              name: 'alola',
              formType: 'regional',
              minGen: 7,
              imageId: 10103,
              types: const ['ice'],
              exclusiveRegions: const [],
            ),
          ],
        );
        final meowthSpecies = Pokemon(
          id: 52,
          nameDe: 'Mauzi',
          nameEn: 'Meowth',
          hasGenderDifferences: false,
          genderRate: 4,
          captureRate: 255,
          evolutionChainId: 22,
          eggGroups: const ['field'],
          weight: 42,
          speed: 90,
          forms: [
            PokemonForm(
              name: 'normal',
              formType: 'normal',
              minGen: 1,
              imageId: 52,
              types: const ['normal'],
              exclusiveRegions: const [],
            ),
            PokemonForm(
              name: 'alola',
              formType: 'regional',
              minGen: 7,
              imageId: 10107,
              types: const ['dark'],
              exclusiveRegions: const [],
            ),
            PokemonForm(
              name: 'galar',
              formType: 'regional',
              minGen: 8,
              imageId: 10161,
              types: const ['steel'],
              exclusiveRegions: const [],
            ),
          ],
        );
        final coordinator = ScannerCoordinator(
          engine: OcrDetectionEngine(),
          matcher: PokemonFuzzyMatcher.withEntries(const [
            PokemonMatcherEntry(id: 37, name: 'Vulpix', language: 'de'),
            PokemonMatcherEntry(id: 52, name: 'Mauzi', language: 'de'),
          ]),
          formResolver: ScannerFormResolver(),
          pokemonLookup: (id) {
            if (id == 37) return vulpixSpecies;
            if (id == 52) return meowthSpecies;
            return null;
          },
        );
        addTearDown(coordinator.dispose);

        final dialogueEvents = await coordinator.processFrameText(
          'Ein wildes Alola-Vulpix und Mauzi erscheinen!',
          allowMultiEncounter: true,
        );
        final vulpixDlg = dialogueEvents.firstWhere((e) => e.pokemonId == 37);
        final meowthDlg = dialogueEvents.firstWhere((e) => e.pokemonId == 52);
        expect(vulpixDlg.formName, 'alola');
        expect(vulpixDlg.formDetectionSource, FormDetectionSource.ocrText);
        expect(meowthDlg.formName, isNull);

        coordinator.clearBattleState();

        final hudEvents = await coordinator.processFrameText(
          'Alola-Vulpix Lv. 12\nMauzi Lv. 12',
          encounterOnly: true,
          allowMultiEncounter: true,
        );
        final vulpixHud = hudEvents.firstWhere((e) => e.pokemonId == 37);
        final meowthHud = hudEvents.firstWhere((e) => e.pokemonId == 52);
        expect(vulpixHud.formName, 'alola');
        expect(vulpixHud.formDetectionSource, FormDetectionSource.ocrText);
        expect(meowthHud.formName, isNull);
      });
    });
  });
}
