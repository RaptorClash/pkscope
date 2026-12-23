import 'dart:convert';
import 'package:pkscope_core/src/models/ribbon.dart';
import 'package:test/test.dart';

void main() {
  group('Ribbon multi-language support', () {
    test('parses names_json and descs_json and resolves all 9 ribbons.json languages', () {
      final namesMap = {
        'en': 'Cool Ribbon',
        'de': 'Band der Coolness',
        'es': 'Cinta Carisma',
        'es-419': 'Cinta Carisma LatAm',
        'fr': 'Ruban Sang-froid',
        'it': 'Fiocco Classe',
        'ja': 'クールリボン',
        'ko': '쿨리본',
        'zh-hans': '帅气奖章',
        'zh-hant': '帥氣獎章',
      };
      final descsMap = {
        'en': 'Hoenn Cool Contest Normal Rank winner!',
        'de': 'Hoenn Coolness-Wettbewerb Sieger in der Normal-Klasse!',
        'es': 'Concurso Carisma de Hoenn Ganador nivel normal.',
        'es-419': 'Concurso Carisma LatAm.',
        'fr': 'Concours de Sang-froid de Hoenn Gagnant catégorie Normal!',
        'it': 'Gara di Classe della regione di Hoenn Vincitore Livello Normale!',
        'ja': 'ホウエンちほう かっこよさコンテスト ノーマルランク ゆうしょう！',
        'ko': '호연지방 근사함콘테스트 노말랭크 우승!',
        'zh-hans': '丰缘地区帅气华丽大赛普通级优胜！',
        'zh-hant': '豐緣地區帥氣華麗大賽普通級優勝！',
      };

      final ribbon = Ribbon.fromMap({
        'id': 'cool-ribbon-hoenn',
        'name_en': 'Cool Ribbon',
        'name_de': 'Band der Coolness',
        'desc_en': 'Hoenn Cool Contest Normal Rank winner!',
        'desc_de': 'Hoenn Coolness-Wettbewerb Sieger in der Normal-Klasse!',
        'title_de': '',
        'location_de': '',
        'image_url': 'https://example.com/cool.png',
        'is_mark': 0,
        'min_gen': 3,
        'available_games': 'ruby,sapphire,emerald',
        'names_json': jsonEncode(namesMap),
        'descs_json': jsonEncode(descsMap),
      });

      expect(ribbon.getName('en'), 'Cool Ribbon');
      expect(ribbon.getName('de'), 'Band der Coolness');
      expect(ribbon.getName('es'), 'Cinta Carisma');
      expect(ribbon.getName('es-419'), 'Cinta Carisma LatAm');
      expect(ribbon.getName('fr'), 'Ruban Sang-froid');
      expect(ribbon.getName('it'), 'Fiocco Classe');
      expect(ribbon.getName('ja'), 'クールリボン');
      expect(ribbon.getName('ko'), '쿨리본');
      expect(ribbon.getName('zh-Hans'), '帅气奖章');
      expect(ribbon.getName('zh_hans'), '帅气奖章');
      expect(ribbon.getName('zh-Hant'), '帥氣獎章');
      expect(ribbon.getName('zh_Hant'), '帥氣獎章');

      expect(ribbon.getDesc('en'), 'Hoenn Cool Contest Normal Rank winner!');
      expect(ribbon.getDesc('de'), 'Hoenn Coolness-Wettbewerb Sieger in der Normal-Klasse!');
      expect(ribbon.getDesc('es'), 'Concurso Carisma de Hoenn Ganador nivel normal.');
      expect(ribbon.getDesc('fr'), 'Concours de Sang-froid de Hoenn Gagnant catégorie Normal!');
      expect(ribbon.getDesc('it'), 'Gara di Classe della regione di Hoenn Vincitore Livello Normale!');
      expect(ribbon.getDesc('ja'), 'ホウエンちほう かっこよさコンテスト ノーマルランク ゆうしょう！');
      expect(ribbon.getDesc('ko'), '호연지방 근사함콘테스트 노말랭크 우승!');
      expect(ribbon.getDesc('zh-Hans'), '丰缘地区帅气华丽大赛普通级优胜！');
      expect(ribbon.getDesc('zh-Hant'), '豐緣地區帥氣華麗大賽普通級優勝！');
    });

    test('resolves aliases and base language prefixes', () {
      final ribbon = Ribbon.fromMap({
        'id': 'alias-test',
        'name_en': 'English Name',
        'name_de': 'Deutscher Name',
        'desc_en': 'English Desc',
        'desc_de': 'Deutsche Beschreibung',
        'names_json': jsonEncode({
          'zh-hans': '简体名称',
          'zh-hant': '繁體名稱',
          'es-419': 'Nombre LatAm',
          'fr': 'Nom Français',
          'de': 'Deutscher Name',
          'en': 'English Name',
        }),
        'descs_json': jsonEncode({
          'zh-hans': '简体描述',
          'zh-hant': '繁體描述',
          'es-es': 'Desc España',
          'fr': 'Desc Français',
        }),
      });

      expect(ribbon.getName('zh'), '简体名称');
      expect(ribbon.getName('zh-CN'), '简体名称');
      expect(ribbon.getName('zh-SG'), '简体名称');
      expect(ribbon.getName('zh-cmn-Hans'), '简体名称');
      expect(ribbon.getName('zh-TW'), '繁體名稱');
      expect(ribbon.getName('zh-HK'), '繁體名稱');
      expect(ribbon.getName('zh-MO'), '繁體名稱');
      expect(ribbon.getName('zh-cmn-Hant'), '繁體名稱');
      expect(ribbon.getName('es'), 'Nombre LatAm');
      expect(ribbon.getName('es-ES'), 'Nombre LatAm');
      expect(ribbon.getName('fr-CA'), 'Nom Français');
      expect(ribbon.getName('de-AT'), 'Deutscher Name');

      expect(ribbon.getDesc('zh'), '简体描述');
      expect(ribbon.getDesc('zh-TW'), '繁體描述');
      expect(ribbon.getDesc('es'), 'Desc España');
      expect(ribbon.getDesc('es-ES'), 'Desc España');
      expect(ribbon.getDesc('fr-CA'), 'Desc Français');
    });

    test('falls back to English for unsupported languages (nl, pl, pt, ru) and empty values', () {
      final ribbon = Ribbon.fromMap({
        'id': 'fallback-test',
        'name_en': 'Champion Ribbon',
        'name_de': 'Band des Champs',
        'desc_en': 'Champion Ribbon description.',
        'desc_de': 'Band des Champs Beschreibung.',
        'names_json': jsonEncode({
          'en': 'Champion Ribbon',
          'de': 'Band des Champs',
          'fr': '',
        }),
        'descs_json': jsonEncode({
          'en': 'Champion Ribbon description.',
          'de': 'Band des Champs Beschreibung.',
          'ja': '   ',
        }),
      });

      for (final lang in ['nl', 'pl', 'pt', 'ru', 'xx']) {
        expect(ribbon.getName(lang), 'Champion Ribbon');
        expect(ribbon.getDesc(lang), 'Champion Ribbon description.');
      }
      expect(ribbon.getName('fr'), 'Champion Ribbon');
      expect(ribbon.getDesc('ja'), 'Champion Ribbon description.');
    });

    test('normalizes uppercase keys inside names_json and descs_json', () {
      final ribbon = Ribbon.fromMap({
        'id': 'upper-keys',
        'name_en': 'Fallback Name',
        'name_de': 'Fallback Name',
        'desc_en': 'Fallback Desc',
        'desc_de': 'Fallback Desc',
        'names_json': jsonEncode({
          'zh-Hans': '简体',
          'zh-Hant': '繁體',
        }),
        'descs_json': jsonEncode({
          'zh-Hans': '简体说明',
          'zh-Hant': '繁體說明',
        }),
      });

      expect(ribbon.getName('zh-hans'), '简体');
      expect(ribbon.getName('zh-hant'), '繁體');
      expect(ribbon.getDesc('zh-hans'), '简体说明');
      expect(ribbon.getDesc('zh-hant'), '繁體說明');
    });

    test('is backwards compatible when names_json and descs_json are missing, null, empty, or malformed', () {
      for (final rawJson in [null, '', 'not-valid-json', '[]', '{}']) {
        final ribbon = Ribbon.fromMap({
          'id': 'legacy-ribbon',
          'name_en': 'Legacy Name',
          'name_de': 'Alt-Name',
          'desc_en': 'Legacy Desc',
          'desc_de': 'Alt-Desc',
          'names_json': ?rawJson,
          'descs_json': ?rawJson,
        });

        expect(ribbon.getName('de'), 'Alt-Name');
        expect(ribbon.getName('en'), 'Legacy Name');
        expect(ribbon.getName('fr'), 'Legacy Name');
        expect(ribbon.getDesc('de'), 'Alt-Desc');
        expect(ribbon.getDesc('en'), 'Legacy Desc');
        expect(ribbon.getDesc('ru'), 'Legacy Desc');
      }
    });

    test('constructor keeps names and descs optional with empty defaults', () {
      final ribbon = Ribbon(
        id: 'ctor-test',
        nameEn: 'Test EN',
        nameDe: 'Test DE',
        descEn: 'Desc EN',
        descDe: 'Desc DE',
        titleDe: '',
        locationDe: '',
        imageUrl: '',
        isMark: 0,
        minGen: 3,
        availableGames: const ['ruby'],
      );

      expect(ribbon.names, isEmpty);
      expect(ribbon.descs, isEmpty);
      expect(ribbon.getName('de'), 'Test DE');
      expect(ribbon.getName('en'), 'Test EN');
      expect(ribbon.getName('pl'), 'Test EN');
      expect(ribbon.getDesc('de'), 'Desc DE');
      expect(ribbon.getDesc('en'), 'Desc EN');
      expect(ribbon.getDesc('pt'), 'Desc EN');
    });

    test('fromMap trims whitespace and removes empty tokens from available_games', () {
      final ribbon = Ribbon.fromMap({
        'id': 'games-cleanup',
        'name_en': 'Cleanup Ribbon',
        'name_de': 'Bereinigtes Band',
        'desc_en': 'Desc',
        'desc_de': 'Beschr',
        'available_games': ' ruby , , sapphire , emerald ',
      });
      expect(ribbon.availableGames, ['ruby', 'sapphire', 'emerald']);

      final emptyGames = Ribbon.fromMap({
        'id': 'games-empty',
        'name_en': 'Empty Ribbon',
        'name_de': 'Leeres Band',
        'desc_en': 'Desc',
        'desc_de': 'Beschr',
        'available_games': ' ,  , ',
      });
      expect(emptyGames.availableGames, isEmpty);
    });
  });
}
