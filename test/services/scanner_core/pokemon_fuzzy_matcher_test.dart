import 'package:flutter_test/flutter_test.dart';
import 'package:pkscope/services/scanner_core/engine/ocr_noise_stop_words.dart';
import 'package:pkscope/services/scanner_core/engine/pokemon_fuzzy_matcher.dart';

void main() {
  group('PokemonFuzzyMatcher Tests (TDD & Adversarial OCR Typo Handling)', () {
    late PokemonFuzzyMatcher matcher;

    setUp(() {
      // Seed with representative test dictionary across multiple languages
      matcher = PokemonFuzzyMatcher.withEntries([
        const PokemonMatcherEntry(id: 1, name: 'Bisasam', language: 'de'),
        const PokemonMatcherEntry(id: 1, name: 'Bulbasaur', language: 'en'),
        const PokemonMatcherEntry(id: 1, name: 'Bulbizarre', language: 'fr'),
        const PokemonMatcherEntry(id: 1, name: 'フシギダネ', language: 'ja'),
        const PokemonMatcherEntry(id: 4, name: 'Glumanda', language: 'de'),
        const PokemonMatcherEntry(id: 4, name: 'Charmander', language: 'en'),
        const PokemonMatcherEntry(id: 4, name: 'Salamèche', language: 'fr'),
        const PokemonMatcherEntry(id: 4, name: 'ヒトカゲ', language: 'ja'),
        const PokemonMatcherEntry(id: 5, name: 'Glutexo', language: 'de'),
        const PokemonMatcherEntry(id: 5, name: 'Charmeleon', language: 'en'),
        const PokemonMatcherEntry(id: 5, name: 'Reptincel', language: 'fr'),
        const PokemonMatcherEntry(id: 5, name: 'リザード', language: 'ja'),
        const PokemonMatcherEntry(id: 6, name: 'Glurak', language: 'de'),
        const PokemonMatcherEntry(id: 6, name: 'Charizard', language: 'en'),
        const PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'de'),
        const PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'en'),
        const PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'fr'),
        const PokemonMatcherEntry(id: 25, name: 'ピカチュウ', language: 'ja'),
        const PokemonMatcherEntry(id: 150, name: 'Mewtu', language: 'de'),
        const PokemonMatcherEntry(id: 150, name: 'Mewtwo', language: 'en'),
        const PokemonMatcherEntry(id: 554, name: 'Flampion', language: 'de'),
        const PokemonMatcherEntry(id: 554, name: 'Darumaka', language: 'en'),
        const PokemonMatcherEntry(id: 559, name: 'Zurrokex', language: 'de'),
        const PokemonMatcherEntry(id: 559, name: 'Scraggy', language: 'en'),
        const PokemonMatcherEntry(id: 560, name: 'Irokex', language: 'de'),
        const PokemonMatcherEntry(id: 560, name: 'Scrafty', language: 'en'),
        const PokemonMatcherEntry(id: 570, name: 'Zorua', language: 'de'),
      ]);
    });

    test('Exact match lookup across languages', () {
      final mDe = matcher.match('Glumanda');
      expect(mDe, isNotNull);
      expect(mDe!.pokemonId, 4);
      expect(mDe.canonicalName, 'Glumanda');
      expect(mDe.confidence, 1.0);

      final mEn = matcher.match('Charmander');
      expect(mEn, isNotNull);
      expect(mEn!.pokemonId, 4);
      expect(mEn.canonicalName, 'Charmander');

      final mFr = matcher.match('Salamèche');
      expect(mFr, isNotNull);
      expect(mFr!.pokemonId, 4);

      final mJa = matcher.match('ヒトカゲ');
      expect(mJa, isNotNull);
      expect(mJa!.pokemonId, 4);
    });

    test('Case insensitivity and surrounding whitespace/punctuation', () {
      final res = matcher.match('   gLuMaNdA!  ');
      expect(res, isNotNull);
      expect(res!.pokemonId, 4);
      expect(res.confidence, 1.0);
    });

    test('Tolerates common OCR character substitutions (1/l, 4/A, 0/O, @/a)', () {
      // Glum4nda -> Glumanda
      final r1 = matcher.match('Glum4nda');
      expect(r1, isNotNull);
      expect(r1!.pokemonId, 4);
      expect(r1.confidence, greaterThanOrEqualTo(0.80));

      // Pik4chu -> Pikachu
      final r2 = matcher.match('Pik4chu');
      expect(r2, isNotNull);
      expect(r2!.pokemonId, 25);
      expect(r2.confidence, greaterThanOrEqualTo(0.80));

      // B1sas4m -> Bisasam
      final r3 = matcher.match('B1sas4m');
      expect(r3, isNotNull);
      expect(r3!.pokemonId, 1);

      // Mewtw0 -> Mewtwo
      final r4 = matcher.match('Mewtw0');
      expect(r4, isNotNull);
      expect(r4!.pokemonId, 150);
    });

    test('Rejects gibberish and low confidence words below threshold', () {
      expect(matcher.match(''), isNull);
      expect(matcher.match('XZYYQQWW'), isNull);
      expect(matcher.match('Supertrank'), isNull);
      expect(matcher.match('Hyperball'), isNull);
    });

    test('Matcher entries can be initialized dynamically from Pokemon model list', () {
      final dynamicMatcher = PokemonFuzzyMatcher.fromPokemonData([
        {
          'id': 4,
          'names': {'de': 'Glumanda', 'en': 'Charmander', 'fr': 'Salamèche'}
        },
        {
          'id': 25,
          'names': {'de': 'Pikachu', 'en': 'Pikachu'}
        }
      ]);

      expect(dynamicMatcher.match('Glumanda')?.pokemonId, 4);
      expect(dynamicMatcher.match('Charmander')?.pokemonId, 4);
      expect(dynamicMatcher.match('Pikachu')?.pokemonId, 25);
    });

    test('Matches Gen 5 pixel-font OCR glitches for Flampion from real WinRT logs', () {
      expect(matcher.match("F'lanpiorl")?.pokemonId, 554);
      expect(matcher.match("F'lanpign")?.pokemonId, 554);
      expect(matcher.match(".F'1anpipn")?.pokemonId, 554);
    });

    test('Smart-Search matchTopK and matchTokensFromLine resolve garbled Zurrokex Black log lines', () {
      final topK = matcher.matchTopK('Zr-rrokex', limit: 3);
      expect(topK, isNotEmpty);
      expect(topK.first.pokemonId, 559);
      expect(topK.first.canonicalName, 'Zurrokex');

      final lineMatches = matcher.matchTokensFromLine('Zr-rrokex wrde aefar«t!', limit: 3);
      expect(lineMatches, isNotEmpty);
      expect(lineMatches.first.pokemonId, 559);
      expect(lineMatches.first.canonicalName, 'Zurrokex');

      final noise = matcher.matchTokensFromLine('[110/601 melonDS 1.1 File System View Config Help 150/204');
      expect(noise, isEmpty);
    });

    test('matchAllFromText extracts up to 5 non-overlapping Pokemon from multi-encounter / HUD lines', () {
      final hordeMatcher = PokemonFuzzyMatcher.withEntries(const [
        PokemonMatcherEntry(id: 551, name: 'Ganovil', language: 'de'),
        PokemonMatcherEntry(id: 554, name: 'Flampion', language: 'de'),
        PokemonMatcherEntry(id: 559, name: 'Zurrokex', language: 'de'),
        PokemonMatcherEntry(id: 497, name: 'Serpiroyal', language: 'de'),
        PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'de'),
        PokemonMatcherEntry(id: 133, name: 'Evoli', language: 'de'),
      ]);

      final hudMatches = hordeMatcher.matchAllFromText(
        'Zurrokex Lv.16   Flampion Lv.16   Ganovil Lv.17',
      );
      expect(hudMatches.map((m) => m.pokemonId).toList(), [559, 554, 551]);

      final multiPhraseMatches = hordeMatcher.matchAllFromText(
        'Eine Gruppe wilder Zurrokex und Ganovil erscheint!',
      );
      expect(multiPhraseMatches.map((m) => m.pokemonId).toList(), [559, 551]);

      // Deduplicates repeated mentions of the same Pokemon
      final duplicateMentions = hordeMatcher.matchAllFromText(
        'Pikachu Lv.5   Pikachu Lv.5   Evoli Lv.6',
      );
      expect(duplicateMentions.map((m) => m.pokemonId).toList(), [25, 133]);

      // Rejects emulator chrome
      expect(
        hordeMatcher.matchAllFromText('[97/601 melonDS 1.1 File System View Config Help'),
        isEmpty,
      );
    });

    test('Zero-lag performance benchmark & Top-10 descending probability ranking across 2500 entries', () {
      final largeEntries = <PokemonMatcherEntry>[
        const PokemonMatcherEntry(id: 554, name: 'Flampion', language: 'de'),
        const PokemonMatcherEntry(id: 555, name: 'Flampivian', language: 'de'),
        const PokemonMatcherEntry(id: 136, name: 'Flamara', language: 'de'),
        const PokemonMatcherEntry(id: 500, name: 'Flambirex', language: 'de'),
        const PokemonMatcherEntry(id: 725, name: 'Flamiau', language: 'de'),
        const PokemonMatcherEntry(id: 669, name: 'Flabebe', language: 'de'),
        const PokemonMatcherEntry(id: 670, name: 'Floette', language: 'de'),
        const PokemonMatcherEntry(id: 671, name: 'Florges', language: 'de'),
        const PokemonMatcherEntry(id: 79, name: 'Flegmon', language: 'de'),
        const PokemonMatcherEntry(id: 255, name: 'Flemmli', language: 'de'),
        const PokemonMatcherEntry(id: 527, name: 'Fleknoil', language: 'de'),
        const PokemonMatcherEntry(id: 528, name: 'Fletiamo', language: 'de'),
        const PokemonMatcherEntry(id: 662, name: 'Dartignis', language: 'de'),
      ];
      for (int i = 1; i <= 2500; i++) {
        largeEntries.add(PokemonMatcherEntry(
          id: 1000 + i,
          name: 'MonSpecies${i}Alpha',
          language: 'de',
        ));
      }

      final largeMatcher = PokemonFuzzyMatcher.withEntries(largeEntries);

      // 1. Hot-path live-OCR threshold benchmark: 20 queries across 2513 entries
      final hotSw = Stopwatch()..start();
      for (int q = 0; q < 20; q++) {
        final best = largeMatcher.match("Fdlanp,io.n", threshold: 0.65);
        expect(best?.pokemonId, 554);
      }
      hotSw.stop();
      expect(hotSw.elapsedMilliseconds, lessThan(200));

      // 2. Top-10 descending probability ranking for Event Correction Dialog
      final topSw = Stopwatch()..start();
      final top10 = largeMatcher.matchTopK("Fdlanp,io.n", limit: 10, threshold: 0.15);
      topSw.stop();

      expect(top10, hasLength(10));
      expect(top10.first.pokemonId, 554);
      for (int i = 0; i < top10.length - 1; i++) {
        expect(top10[i].confidence, greaterThanOrEqualTo(top10[i + 1].confidence));
      }
      expect(topSw.elapsedMilliseconds, lessThan(100));
    });

    test('matches unspaced CJK dialogue and 2-char CJK HUD tokens', () {
      final cjkMatcher = PokemonFuzzyMatcher.withEntries(const [
        PokemonMatcherEntry(id: 25, name: 'ピカチュウ', language: 'ja'),
        PokemonMatcherEntry(id: 133, name: 'イーブイ', language: 'ja'),
        PokemonMatcherEntry(id: 151, name: 'ミュウ', language: 'ja'),
        PokemonMatcherEntry(id: 25, name: '皮卡丘', language: 'zh-Hans'),
        PokemonMatcherEntry(id: 151, name: '梦幻', language: 'zh-Hans'),
        PokemonMatcherEntry(id: 25, name: '피카츄', language: 'ko'),
      ]);

      // Unspaced Japanese dialogue via matchTokensFromLine
      final jaDialogue = cjkMatcher.matchTokensFromLine('やせいのピカチュウがとびだしてきた');
      expect(jaDialogue, isNotEmpty);
      expect(jaDialogue.first.pokemonId, 25);

      // Unspaced multi-Pokemon Japanese HUD / phrase via matchAllFromText
      final jaMulti = cjkMatcher.matchAllFromText('ピカチュウとイーブイLv12');
      expect(jaMulti.map((m) => m.pokemonId).toList(), [25, 133]);

      // 2-character CJK names (e.g. 梦幻 / ミュウ=3 chars, 梦幻=2 chars)
      final zhTwoChar = cjkMatcher.matchAllFromText('梦幻 Lv.50');
      expect(zhTwoChar.map((m) => m.pokemonId).toList(), [151]);

      // Unspaced Simplified Chinese sentence
      final zhSentence = cjkMatcher.matchTokensFromLine('野生的皮卡丘出现了');
      expect(zhSentence, isNotEmpty);
      expect(zhSentence.first.pokemonId, 25);

      // Issue #76: Duplicate CJK names in matchAllWithCounts
      final cjkDupMatcher = PokemonFuzzyMatcher.withEntries(const [
        PokemonMatcherEntry(id: 315, name: 'ロゼリア', language: 'ja'),
      ]);
      final cjkDupCounts = cjkDupMatcher.matchAllWithCounts(
        'ロゼリア ロゼリア',
        threshold: 0.72,
      );
      expect(cjkDupCounts, hasLength(1));
      expect(cjkDupCounts.first.match.pokemonId, 315);
      expect(cjkDupCounts.first.count, 2);

      final cjkGluedCounts = cjkDupMatcher.matchAllWithCounts(
        'ロゼリアLv14 ロゼリアLv14',
        threshold: 0.72,
      );
      expect(cjkGluedCounts, hasLength(1));
      expect(cjkGluedCounts.first.match.pokemonId, 315);
      expect(cjkGluedCounts.first.count, 2);
    });

    test('extracts stacked/glued multi-encounter HUD tokens and aggregates species counts', () {
      final hudMatcher = PokemonFuzzyMatcher.withEntries(const [
        PokemonMatcherEntry(id: 88, name: 'Sleima', language: 'de'),
        PokemonMatcherEntry(id: 41, name: 'Zubat', language: 'de'),
        PokemonMatcherEntry(id: 83, name: 'Porenta', language: 'de'),
      ]);

      final doubleHud = hudMatcher.matchAllFromText(
        'Sleima♀Lv17\nKP 45/45\nZubat♂Lv.15',
        threshold: 0.72,
      );
      expect(doubleHud.map((m) => m.pokemonId).toList(), [88, 41]);

      final ocrGlitchedZubat = hudMatcher.matchAllFromText(
        'Sleima ♀ Lv.17\n2ubat ♂ Lv.15',
        threshold: 0.72,
      );
      expect(ocrGlitchedZubat.map((m) => m.pokemonId).toList(), [88, 41]);

      final hordeCounts = hudMatcher.matchAllWithCounts(
        'Zubat Lv.7\nZubat Lv.7\nZubat Lv.7\nZubat Lv.7\nPorenta Lv.8',
        threshold: 0.72,
      );
      expect(hordeCounts, hasLength(2));
      expect(hordeCounts[0].match.pokemonId, 41);
      expect(hordeCounts[0].count, 4);
      expect(hordeCounts[1].match.pokemonId, 83);
      expect(hordeCounts[1].count, 1);
    });

    test('exposes centralized OcrNoiseStopWords and rejects UI/dialogue noise', () {
      expect(
        OcrNoiseStopWords.all,
        containsAll(<String>[
          'melonds',
          'retroarch',
          'desmume',
          'beutel',
          'flucht',
          'spitzname',
          'nickname',
          'gespeichert',
          'potion',
          'ball',
        ]),
      );

      for (final stopWord in ['melonds', 'retroarch', 'beutel', 'flucht', 'potion']) {
        expect(matcher.matchTopK(stopWord), isEmpty);
      }
    });

    test('caches repeated matchTopK and matchAllWithCounts queries via LRU and supports clearCache', () {
      matcher.clearCache();
      expect(matcher.debugCacheSize, 0);

      final firstTopK = matcher.matchTopK('Glumanda', limit: 2, threshold: 0.72);
      expect(firstTopK, isNotEmpty);
      expect(firstTopK.first.pokemonId, 4);
      final sizeAfterFirst = matcher.debugCacheSize;
      expect(sizeAfterFirst, greaterThan(0));

      final cachedTopK = matcher.matchTopK('Glumanda', limit: 2, threshold: 0.72);
      expect(cachedTopK.first.pokemonId, 4);
      expect(matcher.debugCacheSize, sizeAfterFirst);

      final multiFirst = matcher.matchAllWithCounts('Glumanda Lv.5\nPikachu Lv.4', threshold: 0.72);
      expect(multiFirst, hasLength(2));
      final sizeAfterMulti = matcher.debugCacheSize;
      expect(sizeAfterMulti, greaterThan(sizeAfterFirst));

      final multiCached = matcher.matchAllWithCounts('Glumanda Lv.5\nPikachu Lv.4', threshold: 0.72);
      expect(identical(multiFirst, multiCached), isTrue);

      matcher.clearCache();
      expect(matcher.debugCacheSize, 0);
    });

    test('restricts fuzzy and exact matching to activeLanguage when set (prevents French Ixon false-positive on German Folikon OCR fragment "ikon")', () {
      final multiLangMatcher = PokemonFuzzyMatcher.withEntries(const [
        PokemonMatcherEntry(id: 541, name: 'Folikon', language: 'de'),
        PokemonMatcherEntry(id: 862, name: 'Barrikadax', language: 'de'),
        PokemonMatcherEntry(id: 862, name: 'Ixon', language: 'fr'),
        PokemonMatcherEntry(id: 95, name: 'Onix', language: 'de'),
      ]);

      multiLangMatcher.setActiveLanguage('de-DE');
      expect(multiLangMatcher.activeLanguage, 'de');

      // French "Ixon" and garbled "ikon" must NOT match when activeLanguage is German ('de')
      expect(multiLangMatcher.matchTopK('Ixon', threshold: 0.72), isEmpty);
      expect(multiLangMatcher.matchTopK('ikon', threshold: 0.72), isEmpty);

      // Reproduces screenshot OCR garbage: "Folik.on · 2-2 · mtmm · F 011 ikon"
      final hudMatches = multiLangMatcher.matchAllWithCounts(
        'Folik.on · 2-2 · mtmm · F 011 ikon',
        threshold: 0.72,
      );
      expect(hudMatches.map((m) => m.match.pokemonId).toList(), [541]);
      expect(hudMatches.first.match.canonicalName, 'Folikon');

      expect(
        multiLangMatcher.matchTopK('Barrikadax', threshold: 0.72).first.canonicalName,
        'Barrikadax',
      );

      // Switching activeLanguage to French enables 'Ixon' cleanly
      multiLangMatcher.setActiveLanguage('fr');
      expect(multiLangMatcher.activeLanguage, 'fr');
      final frHit = multiLangMatcher.matchTopK('Ixon', threshold: 0.72);
      expect(frHit, isNotEmpty);
      expect(frHit.first.pokemonId, 862);
      expect(frHit.first.canonicalName, 'Ixon');

      // Resetting to 'auto' / null re-enables all languages
      multiLangMatcher.setActiveLanguage('auto');
      expect(multiLangMatcher.activeLanguage, isNull);
      expect(multiLangMatcher.matchTopK('Ixon', threshold: 0.72), isNotEmpty);
      expect(multiLangMatcher.matchTopK('Barrikadax', threshold: 0.72), isNotEmpty);
    });

    test('supports 48-bit trigram matching for high-code-unit CJK/Japanese/Korean names without 32-bit shift truncation', () {
      final cjkMatcher = PokemonFuzzyMatcher.withEntries(const [
        PokemonMatcherEntry(id: 1, name: 'フシギダネ', language: 'ja'),
        PokemonMatcherEntry(id: 4, name: 'ヒトカゲ', language: 'ja'),
        PokemonMatcherEntry(id: 25, name: 'ピカチュウ', language: 'ja'),
        PokemonMatcherEntry(id: 25, name: '피카츄', language: 'ko'),
        // Synthetic high-code-unit entries whose c0|c2 values could collide under 32-bit truncation
        PokemonMatcherEntry(id: 9001, name: '\u30A0\u30B0\u30A1', language: 'ja'),
        PokemonMatcherEntry(id: 9002, name: '\u30A1\u30B0\u30A0', language: 'ja'),
        PokemonMatcherEntry(
          id: 9003,
          name: '\u30A0\u30B0\u30A1\u30C0\u30D0',
          language: 'ja',
        ),
        PokemonMatcherEntry(
          id: 9004,
          name: '\u30A1\u30B0\u30A0\u30C0\u30D0',
          language: 'ja',
        ),
      ]);

      // Exact & minor OCR typo matches for CJK names (length >= 5 avoids shortTokenMinFloor)
      final pikaTypo = cjkMatcher.matchTopK('ヒカチュウ', threshold: 0.72);
      expect(pikaTypo, isNotEmpty);
      expect(pikaTypo.first.pokemonId, 25);
      expect(pikaTypo.first.canonicalName, 'ピカチュウ');

      final fushigiTypo = cjkMatcher.matchTopK('フシギタネ', threshold: 0.72);
      expect(fushigiTypo, isNotEmpty);
      expect(fushigiTypo.first.pokemonId, 1);

      final koHit = cjkMatcher.match('피카츄');
      expect(koHit, isNotNull);
      expect(koHit!.pokemonId, 25);
      expect(koHit.confidence, 1.0);

      // Reversed c0/c2 high-code-unit entries must remain strictly distinguishable
      final hitA = cjkMatcher.matchTopK('\u30A0\u30B0\u30A1', threshold: 0.72);
      expect(hitA, isNotEmpty);
      expect(hitA.first.pokemonId, 9001);
      expect(hitA.first.confidence, 1.0);

      final hitB = cjkMatcher.matchTopK('\u30A1\u30B0\u30A0', threshold: 0.72);
      expect(hitB, isNotEmpty);
      expect(hitB.first.pokemonId, 9002);
      expect(hitB.first.confidence, 1.0);

      // Non-exact fuzzy queries bypass _exactMap and exercise _packedTrigrams / _trigramDiceFast
      final fuzzyHitA =
          cjkMatcher.matchTopK('\u30A0\u30B0\u30A1\u30C0\u30D1', threshold: 0.72);
      expect(fuzzyHitA, isNotEmpty);
      expect(fuzzyHitA.first.pokemonId, 9003);
      expect(fuzzyHitA.first.confidence, greaterThanOrEqualTo(0.72));
      expect(fuzzyHitA.first.confidence, lessThan(1.0));
      for (final other in fuzzyHitA.where((m) => m.pokemonId == 9004)) {
        expect(other.confidence, lessThan(fuzzyHitA.first.confidence));
      }

      final fuzzyHitB =
          cjkMatcher.matchTopK('\u30A1\u30B0\u30A0\u30C0\u30D1', threshold: 0.72);
      expect(fuzzyHitB, isNotEmpty);
      expect(fuzzyHitB.first.pokemonId, 9004);
      expect(fuzzyHitB.first.confidence, greaterThanOrEqualTo(0.72));
      expect(fuzzyHitB.first.confidence, lessThan(1.0));
      for (final other in fuzzyHitB.where((m) => m.pokemonId == 9003)) {
        expect(other.confidence, lessThan(fuzzyHitB.first.confidence));
      }
    });

    test('handles short, empty, and repeated-trigram boundary inputs cleanly', () {
      final edgeMatcher = PokemonFuzzyMatcher.withEntries(const [
        PokemonMatcherEntry(id: 1, name: '', language: 'en'),
        PokemonMatcherEntry(id: 2, name: 'A', language: 'en'),
        PokemonMatcherEntry(id: 3, name: 'Aa', language: 'en'),
        PokemonMatcherEntry(id: 4, name: 'Aaa', language: 'en'),
        PokemonMatcherEntry(id: 5, name: 'Aaaa', language: 'en'),
        PokemonMatcherEntry(id: 89, name: 'Sleimok', language: 'de'),
      ]);

      expect(edgeMatcher.matchTopK('', threshold: 0.72), isEmpty);
      expect(edgeMatcher.matchTopK('   ', threshold: 0.72), isEmpty);

      final oneChar = edgeMatcher.matchTopK('A', threshold: 0.72);
      expect(oneChar.map((m) => m.pokemonId), contains(2));

      final twoChar = edgeMatcher.matchTopK('Aa', threshold: 0.72);
      expect(twoChar.first.pokemonId, 3);
      expect(twoChar.first.confidence, 1.0);

      final repeated = edgeMatcher.matchTopK('Aaaa', threshold: 0.72);
      expect(repeated.first.pokemonId, 5);
      expect(repeated.first.confidence, 1.0);
    });

    group('allowedPokemonIds filter', () {
      late PokemonFuzzyMatcher dexMatcher;

      setUp(() {
        dexMatcher = PokemonFuzzyMatcher.withEntries(const [
          PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'de'),
          PokemonMatcherEntry(id: 25, name: 'Pikachu', language: 'en'),
          PokemonMatcherEntry(id: 25, name: 'ピカチュウ', language: 'ja'),
          PokemonMatcherEntry(id: 215, name: 'Sniebel', language: 'de'),
          PokemonMatcherEntry(id: 215, name: 'Sneasel', language: 'en'),
          PokemonMatcherEntry(id: 903, name: 'Snieboss', language: 'de'),
          PokemonMatcherEntry(id: 903, name: 'Sneasler', language: 'en'),
          PokemonMatcherEntry(id: 903, name: 'オオニューラ', language: 'ja'),
        ]);
      });

      test('blocks later-gen Snieboss and resolves OCR glitch to Sniebel', () {
        expect(dexMatcher.allowedPokemonIds, isNull);
        expect(dexMatcher.match('Snieboss')?.pokemonId, 903);

        dexMatcher.setAllowedPokemonIds({25, 215});
        expect(dexMatcher.allowedPokemonIds, equals({25, 215}));

        expect(dexMatcher.match('Snieboss'), isNull);
        expect(dexMatcher.matchTopK('Snieboss', limit: 3, threshold: 0.72), isEmpty);

        final glitchMatch = dexMatcher.matchTopK('Sniebl', limit: 3, threshold: 0.72);
        expect(glitchMatch, isNotEmpty);
        expect(glitchMatch.first.pokemonId, 215);
        expect(glitchMatch.first.canonicalName, 'Sniebel');

        final glitchMatch2 = dexMatcher.matchTopK('Sniebe', limit: 3, threshold: 0.72);
        expect(glitchMatch2, isNotEmpty);
        expect(glitchMatch2.first.pokemonId, 215);
        expect(glitchMatch2.first.canonicalName, 'Sniebel');
      });

      test('CJK exact extraction respects allowedPokemonIds', () {
        dexMatcher.setAllowedPokemonIds({25, 215});

        final lineMatches = dexMatcher.matchTokensFromLine('やせいのオオニューラがとびだしてきた');
        expect(lineMatches, isEmpty);

        final multiMatches = dexMatcher.matchAllFromText('ピカチュウとオオニューラLv12');
        expect(multiMatches.map((m) => m.pokemonId).toList(), [25]);
      });

      test('explicit empty allowedPokemonIds set returns no matches', () {
        dexMatcher.setAllowedPokemonIds(<int>{});
        expect(dexMatcher.allowedPokemonIds, isEmpty);
        expect(dexMatcher.match('Pikachu'), isNull);
        expect(dexMatcher.matchTopK('Sniebel', threshold: 0.5), isEmpty);
        expect(dexMatcher.matchAllFromText('Pikachu Lv.5 Sniebel Lv.10'), isEmpty);
      });

      test('cache invalidates on pool change and preserves cache on identical set', () {
        dexMatcher.setAllowedPokemonIds({25, 215});
        expect(dexMatcher.matchTopK('Snieboss', limit: 1, threshold: 0.72), isEmpty);
        final cachedSize = dexMatcher.debugCacheSize;
        expect(cachedSize, greaterThan(0));

        // Structurally identical set must NOT clear cache
        dexMatcher.setAllowedPokemonIds({215, 25});
        expect(dexMatcher.debugCacheSize, cachedSize);

        // Changing to null clears cache and re-enables Snieboss immediately
        dexMatcher.setAllowedPokemonIds(null);
        expect(dexMatcher.debugCacheSize, 0);
        expect(dexMatcher.allowedPokemonIds, isNull);
        expect(dexMatcher.matchTopK('Snieboss', limit: 1, threshold: 0.72).first.pokemonId, 903);

        // Restricting back clears cache and blocks Snieboss again
        dexMatcher.setAllowedPokemonIds({25, 215});
        expect(dexMatcher.debugCacheSize, 0);
        expect(dexMatcher.matchTopK('Snieboss', limit: 1, threshold: 0.72), isEmpty);
      });

      test('ignoreAllowedIds bypasses whitelist across match, matchTopK, matchTokensFromLine, and CJK', () {
        dexMatcher.setAllowedPokemonIds({25, 215});

        // Filtered calls still block #903 Snieboss / オオニューラ
        expect(dexMatcher.match('Snieboss'), isNull);
        expect(dexMatcher.matchTopK('Snieboss', limit: 3, threshold: 0.72), isEmpty);
        expect(dexMatcher.matchTokensFromLine('やせいのオオニューラがとびだしてきた'), isEmpty);

        // Unfiltered bypass resolves #903 across all methods including CJK
        expect(
          dexMatcher.match('Snieboss', ignoreAllowedIds: true)?.pokemonId,
          903,
        );
        final topKUnfiltered = dexMatcher.matchTopK(
          'Snieboss',
          limit: 3,
          threshold: 0.72,
          ignoreAllowedIds: true,
        );
        expect(topKUnfiltered, isNotEmpty);
        expect(topKUnfiltered.first.pokemonId, 903);

        final lineUnfiltered = dexMatcher.matchTokensFromLine(
          'Wildes Snieboss erscheint',
          ignoreAllowedIds: true,
        );
        expect(lineUnfiltered.map((m) => m.pokemonId), contains(903));

        final cjkUnfiltered = dexMatcher.matchTokensFromLine(
          'やせいのオオニューラがとびだしてきた',
          ignoreAllowedIds: true,
        );
        expect(cjkUnfiltered.map((m) => m.pokemonId), contains(903));
      });

      test('LRU cache does not collide between filtered and unfiltered matchTopK queries', () {
        dexMatcher.setAllowedPokemonIds({25, 215});

        // Prime cache with filtered miss, then verify unfiltered hit
        expect(dexMatcher.matchTopK('Snieboss', limit: 1, threshold: 0.72), isEmpty);
        final sizeAfterFiltered = dexMatcher.debugCacheSize;
        final unfiltered = dexMatcher.matchTopK(
          'Snieboss',
          limit: 1,
          threshold: 0.72,
          ignoreAllowedIds: true,
        );
        expect(unfiltered, hasLength(1));
        expect(unfiltered.first.pokemonId, 903);
        expect(dexMatcher.debugCacheSize, greaterThan(sizeAfterFiltered));

        // Subsequent filtered lookup must still return empty (not poisoned by unfiltered entry)
        expect(dexMatcher.matchTopK('Snieboss', limit: 1, threshold: 0.72), isEmpty);

        // Reverse order: prime with unfiltered hit first, then filtered must still be empty
        dexMatcher.clearCache();
        expect(
          dexMatcher
              .matchTopK('Snieboss', limit: 1, threshold: 0.72, ignoreAllowedIds: true)
              .first
              .pokemonId,
          903,
        );
        expect(dexMatcher.matchTopK('Snieboss', limit: 1, threshold: 0.72), isEmpty);
      });
    });
  });
}
