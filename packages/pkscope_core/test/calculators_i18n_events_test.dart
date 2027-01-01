import 'package:pkscope_core/pkscope_core.dart';
import 'package:test/test.dart';

void main() {
  group('CoreI18n', () {
    test('resolves effective Pokemon language identically to app rules', () {
      expect(CoreI18n.resolveEffectivePokemonLanguage('de', 'auto'), 'de');
      expect(CoreI18n.resolveEffectivePokemonLanguage('ja', 'auto'), 'ja');
      // Polish is a UI language, not an official Pokemon franchise DB column -> falls back to en
      expect(CoreI18n.resolveEffectivePokemonLanguage('pl', 'auto'), 'en');
      // Explicit override wins
      expect(CoreI18n.resolveEffectivePokemonLanguage('de', 'ja'), 'ja');
    });

    test('translates core keys in DE and EN with English fallback for unknown locales', () {
      expect(CoreI18n.tr('de', 'mode_live'), contains('Live'));
      expect(CoreI18n.tr('en', 'mode_live'), contains('Live'));
      expect(CoreI18n.tr('xx', 'nav_home'), CoreI18n.tr('en', 'nav_home'));
    });

    test('translates all TUI keys across all 13 supported languages including zh-Hans and zh-Hant', () {
      const requiredKeys = [
        'nav_home',
        'nav_dex',
        'nav_shiny',
        'nav_tools',
        'nav_settings',
        'nav_analytics',
        'analytics_empty',
        'analytics_collector',
        'analytics_shiny_luck',
        'analytics_activity_12m',
        'analytics_species',
        'analytics_shinies',
        'analytics_forms',
        'analytics_top_dexes',
        'analytics_luck_ratio',
        'analytics_fastest',
        'analytics_longest',
        'analytics_luckiest',
        'analytics_methods',
        'analytics_latest',
        'mode_live',
        'mode_direct',
        'status_caught',
        'status_shiny',
        'status_alpha',
        'status_missing',
        'hint_help',
        'hint_quit',
        'settings_style',
        'settings_mouse',
        'settings_pixel_art',
        'settings_ui_lang',
        'settings_poke_lang',
        'no_dexes',
        'no_hunts',
        'filter_all',
        'filter_caught',
        'filter_missing',
        'filter_shiny',
        'modal_create_dex',
        'modal_create_folder',
        'modal_rename_dex',
        'modal_delete_confirm',
        'modal_create_hunt',
        'modal_pick_pokemon',
        'modal_jump_to',
        'toast_live_connected',
        'toast_direct_mode',
        'btn_confirm',
        'btn_cancel',
        'pixel_art_off',
        'pixel_art_emblem',
        'pixel_art_sprites',
      ];
      for (final lang in CoreI18n.supportedAppLanguages) {
        for (final key in requiredKeys) {
          final val = CoreI18n.tr(lang, key);
          expect(val, isNot(key), reason: 'Missing $key for $lang');
          expect(val.trim(), isNotEmpty, reason: 'Empty $key for $lang');
          if (lang != 'en') {
            expect(
              CoreI18n.tr(lang, 'nav_settings'),
              isNot(CoreI18n.tr('en', 'nav_settings')),
              reason: '$lang fell back to English for nav_settings',
            );
          }
        }
      }
      expect(
        CoreI18n.tr('zh-Hans', 'nav_settings'),
        isNot(CoreI18n.tr('zh-Hant', 'nav_settings')),
      );
      expect(CoreI18n.tr('zh_Hant', 'nav_settings'), CoreI18n.tr('zh-Hant', 'nav_settings'));
    });
  });

  group('CoreCalculators', () {
    test('calculates binomial shiny probability accurately and safely at boundaries', () {
      expect(CoreCalculators.shinyProbability(4096, 0), 0.0);
      expect(CoreCalculators.shinyProbability(0, 100), 0.0);
      final atOdds = CoreCalculators.shinyProbability(4096, 4096);
      expect(atOdds, closeTo(0.6321, 0.001));
    });

    test('calculates Gen 9 catch probability in [0, 100] range', () {
      final poke = Pokemon(
        id: 25,
        nameDe: 'Pikachu',
        nameEn: 'Pikachu',
        hasGenderDifferences: true,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 10,
        eggGroups: ['field'],
        weight: 6.0,
        speed: 90,
        forms: [],
      );
      final ultraFullHp = CoreCalculators.estimateCatchChancePercent(
        pokemon: poke,
        ballMultiplier: 2.0,
        hpPercent: 100.0,
        statusMultiplier: 1.0,
      );
      final ultraLowHpSleep = CoreCalculators.estimateCatchChancePercent(
        pokemon: poke,
        ballMultiplier: 2.0,
        hpPercent: 1.0,
        statusMultiplier: 2.5,
      );
      expect(ultraFullHp, inInclusiveRange(0.0, 100.0));
      expect(ultraLowHpSleep, greaterThan(ultraFullHp));
      expect(
        CoreCalculators.estimateCatchChancePercent(
          pokemon: poke,
          ballMultiplier: 255.0,
          hpPercent: 100.0,
          statusMultiplier: 1.0,
        ),
        100.0,
      );
    });

    test('evaluates breeding path between compatible egg groups and via Ditto', () {
      final ditto = Pokemon(
        id: 132,
        nameDe: 'Ditto',
        nameEn: 'Ditto',
        hasGenderDifferences: false,
        genderRate: -1,
        captureRate: 35,
        evolutionChainId: 66,
        eggGroups: ['ditto'],
        weight: 4.0,
        speed: 48,
        forms: [],
      );
      final pikachu = Pokemon(
        id: 25,
        nameDe: 'Pikachu',
        nameEn: 'Pikachu',
        hasGenderDifferences: true,
        genderRate: 4,
        captureRate: 190,
        evolutionChainId: 10,
        eggGroups: ['field', 'fairy'],
        weight: 6.0,
        speed: 90,
        forms: [],
      );
      final eevee = Pokemon(
        id: 133,
        nameDe: 'Evoli',
        nameEn: 'Eevee',
        hasGenderDifferences: true,
        genderRate: 1,
        captureRate: 45,
        evolutionChainId: 67,
        eggGroups: ['field'],
        weight: 6.5,
        speed: 55,
        forms: [],
      );

      final dittoPaths = CoreCalculators.findBreedingPaths(
        startId: 132,
        targetId: 25,
        allPokemon: [ditto, pikachu, eevee],
      );
      expect(dittoPaths, [[132, 25]]);

      final directPaths = CoreCalculators.findBreedingPaths(
        startId: 133,
        targetId: 25,
        allPokemon: [ditto, pikachu, eevee],
      );
      expect(directPaths, isNotEmpty);
      expect(directPaths.first, [133, 25]);
    });

    test('enforces Ditto, genderRate, intermediate, and baby parity in findBreedingPaths', () {
      Pokemon mon(int id, String name, List<String> groups, {int genderRate = 4}) =>
          Pokemon(
            id: id,
            nameDe: name,
            nameEn: name,
            hasGenderDifferences: false,
            genderRate: genderRate,
            captureRate: 45,
            evolutionChainId: id,
            eggGroups: groups,
            weight: 10.0,
            speed: 50,
            forms: const [],
          );

      final ditto = mon(132, 'Ditto', const ['ditto'], genderRate: -1);
      final mewtwo = mon(150, 'Mewtwo', const ['no-eggs'], genderRate: -1);
      final unown = mon(201, 'Unown', const ['undiscovered'], genderRate: -1);
      final pichu = mon(172, 'Pichu', const ['no-eggs']);
      final pikachu = mon(25, 'Pikachu', const ['field', 'fairy']);
      final eevee = mon(133, 'Eevee', const ['field'], genderRate: 1);
      final kangaskhan = mon(115, 'Kangaskhan', const ['monster', 'field'], genderRate: 8);
      final bulbasaur = mon(1, 'Bulbasaur', const ['monster']);
      final magnemite = mon(81, 'Magnemite', const ['mineral'], genderRate: -1);
      final geodude = mon(74, 'Geodude', const ['mineral']);
      final hitmonlee = mon(106, 'Hitmonlee', const ['humanshape'], genderRate: 0);
      final machop = mon(66, 'Machop', const ['humanshape'], genderRate: 2);

      final pool = [
        ditto,
        mewtwo,
        unown,
        pichu,
        pikachu,
        eevee,
        kangaskhan,
        bulbasaur,
        magnemite,
        geodude,
        hitmonlee,
        machop,
      ];

      // Ditto rejects unbreedable targets, allows babies
      expect(
        CoreCalculators.findBreedingPaths(startId: 132, targetId: 150, allPokemon: pool),
        isEmpty,
      );
      expect(
        CoreCalculators.findBreedingPaths(startId: 132, targetId: 201, allPokemon: pool),
        isEmpty,
      );
      expect(
        CoreCalculators.findBreedingPaths(startId: 132, targetId: 172, allPokemon: pool),
        [[132, 172]],
      );

      // Start genderRate checks: 100% female or genderless rejected; 100% male allowed
      expect(
        CoreCalculators.findBreedingPaths(startId: 115, targetId: 1, allPokemon: pool),
        isEmpty,
      );
      expect(
        CoreCalculators.findBreedingPaths(startId: 81, targetId: 74, allPokemon: pool),
        isEmpty,
      );
      expect(
        CoreCalculators.findBreedingPaths(startId: 106, targetId: 66, allPokemon: pool),
        [[106, 66]],
      );

      // Intermediate 100% female rejected
      expect(
        CoreCalculators.findBreedingPaths(startId: 1, targetId: 133, allPokemon: pool),
        isEmpty,
      );

      // Target 100% male or genderless rejected when start != Ditto
      expect(
        CoreCalculators.findBreedingPaths(startId: 66, targetId: 106, allPokemon: pool),
        isEmpty,
      );

      // Baby target resolves adult egg groups (Pichu -> Pikachu: field/fairy)
      expect(
        CoreCalculators.findBreedingPaths(startId: 133, targetId: 172, allPokemon: pool),
        [[133, 172]],
      );
    });

    test('Gen 6 shiny guide lists accurate Friend Safari odds (1:819 / 1:585)', () {
      final gen6 = CoreCalculators.shinyGuides.firstWhere((g) => g['id'] == 'gen6');
      expect(gen6['odds'], contains('1:819'));
      expect(gen6['odds'], contains('1:585'));
      expect(gen6['odds'], isNot(contains('1:512 Friend Safari')));
    });

    test('shinyGuides includes gen1..gen9 (incl. gen3, gen5, gen8) in order with complete fields', () {
      final ids = CoreCalculators.shinyGuides.map((g) => g['id']).toList();
      expect(
        ids,
        ['gen1', 'gen2', 'gen3', 'gen4', 'gen5', 'gen6', 'gen7', 'gen8', 'gen8_5', 'gen9'],
      );
      for (final guide in CoreCalculators.shinyGuides) {
        expect(guide['title']?.trim(), isNotEmpty, reason: 'title missing for ${guide['id']}');
        expect(guide['odds']?.trim(), isNotEmpty, reason: 'odds missing for ${guide['id']}');
        expect(guide['summary']?.trim(), isNotEmpty, reason: 'summary missing for ${guide['id']}');
      }
    });

    test('provides centralized ball and status catch multipliers', () {
      expect(CoreCalculators.ballMultiplierFor('master'), 255.0);
      expect(CoreCalculators.ballMultiplierFor('ULTRA'), 2.0);
      expect(CoreCalculators.ballMultiplierFor('great'), 1.5);
      expect(CoreCalculators.ballMultiplierFor('quick'), 5.0);
      expect(CoreCalculators.ballMultiplierFor('dusk'), 3.0);
      expect(CoreCalculators.ballMultiplierFor('poke'), 1.0);
      expect(CoreCalculators.ballMultiplierFor('unknown'), 1.0);

      expect(CoreCalculators.statusMultiplierFor('sleep'), 2.5);
      expect(CoreCalculators.statusMultiplierFor('freeze'), 2.5);
      expect(CoreCalculators.statusMultiplierFor('para'), 1.5);
      expect(CoreCalculators.statusMultiplierFor('burn'), 1.5);
      expect(CoreCalculators.statusMultiplierFor('poison'), 1.5);
      expect(CoreCalculators.statusMultiplierFor('none'), 1.0);
    });
  });

  group('UserDex.copyWith', () {
    test('updates title while preserving all flags, ids, sort modes, and metadata maps', () {
      final original = UserDex(
        id: 'dex_1',
        title: 'Old Title',
        region: 'paldea',
        includeGenders: true,
        includeRegional: true,
        includeMega: false,
        includeGMax: true,
        includeOther: true,
        includeTrades: true,
        includeGifts: true,
        includeGlitch: false,
        isShinyDex: true,
        caughtIds: ['25', '6'],
        shinyIds: ['6'],
        ignoredIds: ['1'],
        alphaIds: ['25'],
        viewMode: 'grid',
        sortMode: 'name',
        megaSort: 'dex',
        gmaxSort: 'dex',
        regionalSort: 'origin',
        caughtRibbons: {'25': ['champion']},
        caughtTeraTypes: {'25': ['electric']},
        caughtLanguages: {'25': ['de', 'en']},
        customBoxes: [CustomBoxState(title: 'Box 1', pokemonIds: ['25'])],
      );

      final copy = original.copyWith(title: 'New Title');
      expect(copy.id, 'dex_1');
      expect(copy.title, 'New Title');
      expect(copy.region, 'paldea');
      expect(copy.includeGenders, isTrue);
      expect(copy.includeRegional, isTrue);
      expect(copy.includeGMax, isTrue);
      expect(copy.includeOther, isTrue);
      expect(copy.includeTrades, isTrue);
      expect(copy.includeGifts, isTrue);
      expect(copy.isShinyDex, isTrue);
      expect(copy.caughtIds, ['25', '6']);
      expect(copy.shinyIds, ['6']);
      expect(copy.ignoredIds, ['1']);
      expect(copy.alphaIds, ['25']);
      expect(copy.viewMode, 'grid');
      expect(copy.sortMode, 'name');
      expect(copy.megaSort, 'dex');
      expect(copy.gmaxSort, 'dex');
      expect(copy.regionalSort, 'origin');
      expect(copy.caughtRibbons, {'25': ['champion']});
      expect(copy.caughtTeraTypes, {'25': ['electric']});
      expect(copy.caughtLanguages, {'25': ['de', 'en']});
      expect(copy.customBoxes.length, 1);
      expect(copy.customBoxes.first.title, 'Box 1');
    });
  });

  group('ApiEvents', () {
    test('serializes and parses typed WebSocket events', () {
      final evt = ApiEvent(
        type: ApiEventType.pokemonMarked,
        timestamp: DateTime.utc(2026, 11, 27, 12, 0),
        payload: {'dexId': 'dex_1', 'uniqueId': '25', 'isCaught': true},
      );
      final decoded = ApiEvent.fromJsonString(evt.toJsonString());
      expect(decoded.type, ApiEventType.pokemonMarked);
      expect(decoded.payload['dexId'], 'dex_1');
      expect(decoded.payload['isCaught'], isTrue);
    });
  });
}
