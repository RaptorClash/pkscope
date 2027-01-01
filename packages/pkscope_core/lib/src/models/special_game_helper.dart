/// Metadata for a canonical Pokémon game edition used to filter
/// `trades_dex` and `gifts_dex` entries consistently across DE and EN databases.
class SpecialGameDefinition {
  final String key;
  final int generation;
  final String regionKey;
  final String labelEn;
  final String labelDe;
  final Map<String, String> labels;

  const SpecialGameDefinition({
    required this.key,
    required this.generation,
    required this.regionKey,
    required this.labelEn,
    required this.labelDe,
    this.labels = const {},
  });

  String label(String language) {
    final canonical = SpecialGameHelper.normalizeLanguageTag(language);
    return labels[canonical] ?? (canonical == 'de' ? labelDe : labelEn);
  }
}

/// Pure-Dart normalization and filtering helpers for in-game trade and gift Pokémon.
class SpecialGameHelper {
  SpecialGameHelper._();

  /// Normalizes a locale tag (e.g. `'zh_Hans'`, `'FR'`, `'fr-CA'`) to one of
  /// the canonical app language keys used in `labels` maps.
  static String normalizeLanguageTag(String language) {
    final normalized = language.trim().replaceAll('_', '-');
    final lower = normalized.toLowerCase();
    if (lower == 'zh-hans' || lower.startsWith('zh-hans-')) return 'zh-Hans';
    if (lower == 'zh-hant' || lower.startsWith('zh-hant-')) return 'zh-Hant';
    if (lower.isEmpty) return 'en';
    return lower.split('-').first;
  }

  static const Map<String, String> _tradeLabels = {
    'de': 'Tausch',
    'en': 'Trade',
    'fr': 'Échange',
    'es': 'Intercambio',
    'it': 'Scambio',
    'ja': '交換',
    'ko': '교환',
    'zh-Hans': '交换',
    'zh-Hant': '交換',
    'pt': 'Troca',
    'nl': 'Ruil',
    'pl': 'Wymiana',
    'ru': 'Обмен',
  };

  static const Map<String, String> _giftLabels = {
    'de': 'Geschenk',
    'en': 'Gift',
    'fr': 'Cadeau',
    'es': 'Regalo',
    'it': 'Dono',
    'ja': 'プレゼント',
    'ko': '선물',
    'zh-Hans': '赠送',
    'zh-Hant': '贈送',
    'pt': 'Presente',
    'nl': 'Cadeau',
    'pl': 'Prezent',
    'ru': 'Подарок',
  };

  /// Returns the localized "Trade" label for [language], falling back to `'Trade'`.
  static String tradeLabel(String language) =>
      _tradeLabels[normalizeLanguageTag(language)] ?? 'Trade';

  /// Returns the localized "Gift" label for [language], falling back to `'Gift'`.
  static String giftLabel(String language) =>
      _giftLabels[normalizeLanguageTag(language)] ?? 'Gift';

  static const Map<String, String> _underleveledLabels = {
    'de': 'Unterlevelt',
    'en': 'Underleveled',
    'fr': 'Sous-niveau',
    'es': 'Bajo nivel',
    'it': 'Sottolivello',
    'ja': '低レベル',
    'ko': '저레벨',
    'zh-Hans': '低等级',
    'zh-Hant': '低等級',
    'pt': 'Nível baixo',
    'nl': 'Onderleveld',
    'pl': 'Niski poziom',
    'ru': 'Низкий ур.',
  };

  /// Returns the localized "Underleveled" label for [language], falling back to `'Underleveled'`.
  static String underleveledLabel(String language) =>
      _underleveledLabels[normalizeLanguageTag(language)] ?? 'Underleveled';

  static const Map<String, String> _sosMethodLabels = {
    'de': 'SOS-Kampf',
    'en': 'SOS Battle',
    'fr': 'Combat SOS',
    'es': 'Combate SOS',
    'it': 'Lotta SOS',
    'ja': '仲間呼び',
    'ko': '동료 부르기',
    'zh-Hans': '召唤伙伴',
    'zh-Hant': '召喚夥伴',
    'pt': 'Batalha SOS',
    'nl': 'SOS-gevecht',
    'pl': 'Walka SOS',
    'ru': 'SOS-бой',
  };

  static const Map<String, String> _raidMethodLabels = {
    'de': 'Raid',
    'en': 'Raid',
    'fr': 'Raid',
    'es': 'Incursión',
    'it': 'Raid',
    'ja': 'レイド',
    'ko': '레이드',
    'zh-Hans': '团体战',
    'zh-Hant': '團體戰',
    'pt': 'Reide',
    'nl': 'Raid',
    'pl': 'Rajd',
    'ru': 'Рейд',
  };

  static const Map<String, String> _eventMethodLabels = {
    'de': 'Event',
    'en': 'Event',
    'fr': 'Événement',
    'es': 'Evento',
    'it': 'Evento',
    'ja': 'イベント',
    'ko': '이벤트',
    'zh-Hans': '活动',
    'zh-Hant': '活動',
    'pt': 'Evento',
    'nl': 'Evenement',
    'pl': 'Wydarzenie',
    'ru': 'Событие',
  };

  static const Map<String, String> _wildMethodLabels = {
    'de': 'Wild',
    'en': 'Wild',
    'fr': 'Sauvage',
    'es': 'Salvaje',
    'it': 'Selvatico',
    'ja': '野生',
    'ko': '야생',
    'zh-Hans': '野生',
    'zh-Hant': '野生',
    'pt': 'Selvagem',
    'nl': 'Wild',
    'pl': 'Dziki',
    'ru': 'Дикий',
  };

  static const Map<String, String> _spinoffMethodLabels = {
    'de': 'Spin-Off',
    'en': 'Spin-Off',
    'fr': 'Spin-off',
    'es': 'Spin-off',
    'it': 'Spin-off',
    'ja': '外伝',
    'ko': '외전',
    'zh-Hans': '衍生作品',
    'zh-Hant': '衍生作品',
    'pt': 'Spin-off',
    'nl': 'Spin-off',
    'pl': 'Spin-off',
    'ru': 'Спин-офф',
  };

  /// Returns a localized display label for an underleveled acquisition [method].
  static String underleveledMethodLabel(String method, String language) {
    final m = method.trim().toLowerCase();
    final lang = normalizeLanguageTag(language);
    return switch (m) {
      'sos' => _sosMethodLabels[lang] ?? 'SOS Battle',
      'raid' => _raidMethodLabels[lang] ?? 'Raid',
      'trade' => tradeLabel(language),
      'gift' => giftLabel(language),
      'event' => _eventMethodLabels[lang] ?? 'Event',
      'spinoff' => _spinoffMethodLabels[lang] ?? 'Spin-Off',
      _ => _wildMethodLabels[lang] ?? 'Wild',
    };
  }

  /// Formats a compact level display string from [level] and optional [levelMax] (e.g. `'Lv. 9'` or `'Lv. 7–9'`).
  static String formatLevelRange(int level, [int levelMax = 0]) {
    if (level <= 0) return '';
    if (levelMax > level) return 'Lv. $level–$levelMax';
    return 'Lv. $level';
  }

  /// Canonical ordered list of Pokémon game groups across Generations 1–9.
  static const List<SpecialGameDefinition> allGames = [
    SpecialGameDefinition(
      key: 'rby',
      generation: 1,
      regionKey: 'kanto',
      labelEn: 'Red / Blue / Yellow',
      labelDe: 'Rot / Blau / Gelb',
      labels: {
        'de': 'Rot / Blau / Gelb',
        'en': 'Red / Blue / Yellow',
        'fr': 'Rouge / Bleu / Jaune',
        'es': 'Rojo / Azul / Amarillo',
        'it': 'Rosso / Blu / Giallo',
        'ja': '赤 / 緑 / 青 / ピカチュウ',
        'ko': '레드 / 그린 / 블루 / 피카츄',
        'zh-Hans': '红 / 绿 / 蓝 / 皮卡丘',
        'zh-Hant': '紅 / 綠 / 藍 / 皮卡丘',
        'pt': 'Vermelho / Azul / Amarelo',
        'nl': 'Rood / Blauw / Geel',
        'pl': 'Czerwony / Niebieski / Żółty',
        'ru': 'Красный / Синий / Жёлтый',
      },
    ),
    SpecialGameDefinition(
      key: 'frlg',
      generation: 1,
      regionKey: 'kanto',
      labelEn: 'FireRed / LeafGreen',
      labelDe: 'Feuerrot / Blattgrün',
      labels: {
        'de': 'Feuerrot / Blattgrün',
        'en': 'FireRed / LeafGreen',
        'fr': 'Rouge Feu / Vert Feuille',
        'es': 'Rojo Fuego / Verde Hoja',
        'it': 'Rosso Fuoco / Verde Foglia',
        'ja': 'ファイアレッド / リーフグリーン',
        'ko': '파이어레드 / 리프그린',
        'zh-Hans': '火红 / 叶绿',
        'zh-Hant': '火紅 / 葉綠',
        'pt': 'FireRed / LeafGreen',
        'nl': 'FireRed / LeafGreen',
        'pl': 'FireRed / LeafGreen',
        'ru': 'FireRed / LeafGreen',
      },
    ),
    SpecialGameDefinition(
      key: 'lgpe',
      generation: 1,
      regionKey: 'kanto',
      labelEn: "Let's Go Pikachu / Eevee",
      labelDe: "Let's Go Pikachu / Evoli",
      labels: {
        'de': "Let's Go Pikachu / Evoli",
        'en': "Let's Go Pikachu / Eevee",
        'fr': "Let's Go, Pikachu / Évoli",
        'es': "Let's Go, Pikachu! / Eevee!",
        'it': "Let's Go, Pikachu! / Eevee!",
        'ja': "Let's Go! ピカチュウ / イーブイ",
        'ko': "Let's Go! 피카츄 / 이브이",
        'zh-Hans': "Let's Go! 皮卡丘 / 伊布",
        'zh-Hant': "Let's Go! 皮卡丘 / 伊布",
        'pt': "Let's Go, Pikachu! / Eevee!",
        'nl': "Let's Go, Pikachu! / Eevee!",
        'pl': "Let's Go, Pikachu! / Eevee!",
        'ru': "Let's Go, Pikachu! / Eevee!",
      },
    ),
    SpecialGameDefinition(
      key: 'gsc',
      generation: 2,
      regionKey: 'johto',
      labelEn: 'Gold / Silver / Crystal',
      labelDe: 'Gold / Silber / Kristall',
      labels: {
        'de': 'Gold / Silber / Kristall',
        'en': 'Gold / Silver / Crystal',
        'fr': 'Or / Argent / Cristal',
        'es': 'Oro / Plata / Cristal',
        'it': 'Oro / Argento / Cristallo',
        'ja': '金 / 銀 / クリスタル',
        'ko': '금 / 은 / 크리스탈',
        'zh-Hans': '金 / 银 / 水晶',
        'zh-Hant': '金 / 銀 / 水晶',
        'pt': 'Ouro / Prata / Cristal',
        'nl': 'Goud / Zilver / Kristal',
        'pl': 'Złoto / Srebro / Kryształ',
        'ru': 'Золото / Серебро / Кристалл',
      },
    ),
    SpecialGameDefinition(
      key: 'hgss',
      generation: 2,
      regionKey: 'johto',
      labelEn: 'HeartGold / SoulSilver',
      labelDe: 'HeartGold / SoulSilver',
      labels: {
        'de': 'HeartGold / SoulSilver',
        'en': 'HeartGold / SoulSilver',
        'fr': 'Or HeartGold / Argent SoulSilver',
        'es': 'Oro HeartGold / Plata SoulSilver',
        'it': 'Oro HeartGold / Argento SoulSilver',
        'ja': 'ハートゴールド / ソウルシルバー',
        'ko': '하트골드 / 소울실버',
        'zh-Hans': '心金 / 魂银',
        'zh-Hant': '心金 / 魂銀',
        'pt': 'HeartGold / SoulSilver',
        'nl': 'HeartGold / SoulSilver',
        'pl': 'HeartGold / SoulSilver',
        'ru': 'HeartGold / SoulSilver',
      },
    ),
    SpecialGameDefinition(
      key: 'rse',
      generation: 3,
      regionKey: 'hoenn',
      labelEn: 'Ruby / Sapphire / Emerald',
      labelDe: 'Rubin / Saphir / Smaragd',
      labels: {
        'de': 'Rubin / Saphir / Smaragd',
        'en': 'Ruby / Sapphire / Emerald',
        'fr': 'Rubis / Saphir / Émeraude',
        'es': 'Rubí / Zafiro / Esmeralda',
        'it': 'Rubino / Zaffiro / Smeraldo',
        'ja': 'ルビー / サファイア / エメラルド',
        'ko': '루비 / 사파이어 / 에메랄드',
        'zh-Hans': '红宝石 / 蓝宝石 / 绿宝石',
        'zh-Hant': '紅寶石 / 藍寶石 / 綠寶石',
        'pt': 'Rubi / Safira / Esmeralda',
        'nl': 'Robijn / Saffier / Smaragd',
        'pl': 'Rubin / Szafir / Szmaragd',
        'ru': 'Рубин / Сапфир / Изумруд',
      },
    ),
    SpecialGameDefinition(
      key: 'oras',
      generation: 3,
      regionKey: 'hoenn',
      labelEn: 'Omega Ruby / Alpha Sapphire',
      labelDe: 'Omega Rubin / Alpha Saphir',
      labels: {
        'de': 'Omega Rubin / Alpha Saphir',
        'en': 'Omega Ruby / Alpha Sapphire',
        'fr': 'Rubis Oméga / Saphir Alpha',
        'es': 'Rubí Omega / Zafiro Alfa',
        'it': 'Rubino Omega / Zaffiro Alpha',
        'ja': 'オメガルビー / アルファサファイア',
        'ko': '오메가루비 / 알파사파이어',
        'zh-Hans': '欧米伽红宝石 / 阿尔法蓝宝石',
        'zh-Hant': '歐米伽紅寶石 / 阿爾法藍寶石',
        'pt': 'Omega Ruby / Alpha Sapphire',
        'nl': 'Omega Ruby / Alpha Sapphire',
        'pl': 'Omega Ruby / Alpha Sapphire',
        'ru': 'Omega Ruby / Alpha Sapphire',
      },
    ),
    SpecialGameDefinition(
      key: 'orre',
      generation: 3,
      regionKey: 'hoenn',
      labelEn: 'Colosseum & XD',
      labelDe: 'Colosseum & XD',
      labels: {
        'de': 'Colosseum & XD',
        'en': 'Colosseum & XD',
        'fr': 'Colosseum & XD',
        'es': 'Colosseum y XD',
        'it': 'Colosseum e XD',
        'ja': 'コロシアム & XD',
        'ko': '콜로세움 & XD',
        'zh-Hans': '竞技场 & XD',
        'zh-Hant': '競技場 & XD',
        'pt': 'Colosseum & XD',
        'nl': 'Colosseum & XD',
        'pl': 'Colosseum i XD',
        'ru': 'Colosseum и XD',
      },
    ),
    SpecialGameDefinition(
      key: 'pokemon_box',
      generation: 3,
      regionKey: 'hoenn',
      labelEn: 'Pokémon Box',
      labelDe: 'Pokémon Box',
      labels: {
        'de': 'Pokémon Box',
        'en': 'Pokémon Box',
        'fr': 'Pokémon Box',
        'es': 'Pokémon Box',
        'it': 'Pokémon Box',
        'ja': 'ポケモンボックス',
        'ko': '포켓몬 박스',
        'zh-Hans': '宝可梦盒子',
        'zh-Hant': '寶可夢盒子',
        'pt': 'Pokémon Box',
        'nl': 'Pokémon Box',
        'pl': 'Pokémon Box',
        'ru': 'Pokémon Box',
      },
    ),
    SpecialGameDefinition(
      key: 'dppt',
      generation: 4,
      regionKey: 'sinnoh',
      labelEn: 'Diamond / Pearl / Platinum',
      labelDe: 'Diamant / Perl / Platin',
      labels: {
        'de': 'Diamant / Perl / Platin',
        'en': 'Diamond / Pearl / Platinum',
        'fr': 'Diamant / Perle / Platine',
        'es': 'Diamante / Perla / Platino',
        'it': 'Diamante / Perla / Platino',
        'ja': 'ダイヤモンド / パール / プラチナ',
        'ko': '디아루가 / 펄기아 / 기라티나',
        'zh-Hans': '钻石 / 珍珠 / 白金',
        'zh-Hant': '鑽石 / 珍珠 / 白金',
        'pt': 'Diamante / Pérola / Platina',
        'nl': 'Diamant / Parel / Platina',
        'pl': 'Diament / Perła / Platyna',
        'ru': 'Алмаз / Жемчуг / Платина',
      },
    ),
    SpecialGameDefinition(
      key: 'bdsp',
      generation: 4,
      regionKey: 'sinnoh',
      labelEn: 'Brilliant Diamond / Shining Pearl',
      labelDe: 'Strahlender Diamant / Leuchtende Perle',
      labels: {
        'de': 'Strahlender Diamant / Leuchtende Perle',
        'en': 'Brilliant Diamond / Shining Pearl',
        'fr': 'Diamant Étincelant / Perle Scintillante',
        'es': 'Diamante Brillante / Perla Reluciente',
        'it': 'Diamante Lucente / Perla Splendente',
        'ja': 'ブリリアントダイヤモンド / シャイニングパール',
        'ko': '브릴리언트 다이아몬드 / 샤이닝 펄',
        'zh-Hans': '晶灿钻石 / 明亮珍珠',
        'zh-Hant': '晶燦鑽石 / 明亮珍珠',
        'pt': 'Brilliant Diamond / Shining Pearl',
        'nl': 'Brilliant Diamond / Shining Pearl',
        'pl': 'Brilliant Diamond / Shining Pearl',
        'ru': 'Brilliant Diamond / Shining Pearl',
      },
    ),
    SpecialGameDefinition(
      key: 'my_pokemon_ranch',
      generation: 4,
      regionKey: 'sinnoh',
      labelEn: 'My Pokémon Ranch',
      labelDe: 'My Pokémon Ranch',
      labels: {
        'de': 'My Pokémon Ranch',
        'en': 'My Pokémon Ranch',
        'fr': 'My Pokémon Ranch',
        'es': 'My Pokémon Ranch',
        'it': 'My Pokémon Ranch',
        'ja': 'みんなのポケモン牧場',
        'ko': '모두의 포켓몬 목장',
        'zh-Hans': '大家的宝可梦牧场',
        'zh-Hant': '大家的寶可夢牧場',
        'pt': 'My Pokémon Ranch',
        'nl': 'My Pokémon Ranch',
        'pl': 'My Pokémon Ranch',
        'ru': 'My Pokémon Ranch',
      },
    ),
    SpecialGameDefinition(
      key: 'pokewalker',
      generation: 4,
      regionKey: 'johto',
      labelEn: 'Pokéwalker',
      labelDe: 'Pokéwalker',
      labels: {
        'de': 'Pokéwalker',
        'en': 'Pokéwalker',
        'fr': 'Pokéwalker',
        'es': 'Pokéwalker',
        'it': 'Pokéwalker',
        'ja': 'ポケウォーカー',
        'ko': '포켓워커',
        'zh-Hans': '宝可梦计步器',
        'zh-Hant': '寶可夢計步器',
        'pt': 'Pokéwalker',
        'nl': 'Pokéwalker',
        'pl': 'Pokéwalker',
        'ru': 'Pokéwalker',
      },
    ),
    SpecialGameDefinition(
      key: 'bw',
      generation: 5,
      regionKey: 'unova',
      labelEn: 'Black / White',
      labelDe: 'Schwarz / Weiß',
      labels: {
        'de': 'Schwarz / Weiß',
        'en': 'Black / White',
        'fr': 'Noir / Blanc',
        'es': 'Negro / Blanco',
        'it': 'Nero / Bianco',
        'ja': 'ブラック / ホワイト',
        'ko': '블랙 / 화이트',
        'zh-Hans': '黑 / 白',
        'zh-Hant': '黑 / 白',
        'pt': 'Preto / Branco',
        'nl': 'Zwart / Wit',
        'pl': 'Czerń / Biel',
        'ru': 'Чёрный / Белый',
      },
    ),
    SpecialGameDefinition(
      key: 'b2w2',
      generation: 5,
      regionKey: 'unova',
      labelEn: 'Black 2 / White 2',
      labelDe: 'Schwarz 2 / Weiß 2',
      labels: {
        'de': 'Schwarz 2 / Weiß 2',
        'en': 'Black 2 / White 2',
        'fr': 'Noir 2 / Blanc 2',
        'es': 'Negro 2 / Blanco 2',
        'it': 'Nero 2 / Bianco 2',
        'ja': 'ブラック2 / ホワイト2',
        'ko': '블랙2 / 화이트2',
        'zh-Hans': '黑2 / 白2',
        'zh-Hant': '黑2 / 白2',
        'pt': 'Preto 2 / Branco 2',
        'nl': 'Zwart 2 / Wit 2',
        'pl': 'Czerń 2 / Biel 2',
        'ru': 'Чёрный 2 / Белый 2',
      },
    ),
    SpecialGameDefinition(
      key: 'dream_world',
      generation: 5,
      regionKey: 'unova',
      labelEn: 'Pokémon Dream World',
      labelDe: 'Pokémon Dream World',
      labels: {
        'de': 'Pokémon Dream World',
        'en': 'Pokémon Dream World',
        'fr': 'Pokémon Dream World',
        'es': 'Pokémon Dream World',
        'it': 'Pokémon Dream World',
        'ja': 'ポケモンドリームワールド',
        'ko': '포켓몬 드림 월드',
        'zh-Hans': '宝可梦梦境世界',
        'zh-Hant': '寶可夢夢境世界',
        'pt': 'Pokémon Dream World',
        'nl': 'Pokémon Dream World',
        'pl': 'Pokémon Dream World',
        'ru': 'Pokémon Dream World',
      },
    ),
    SpecialGameDefinition(
      key: 'xy',
      generation: 6,
      regionKey: 'kalos',
      labelEn: 'X / Y',
      labelDe: 'X / Y',
      labels: {
        'de': 'X / Y',
        'en': 'X / Y',
        'fr': 'X / Y',
        'es': 'X / Y',
        'it': 'X / Y',
        'ja': 'X / Y',
        'ko': 'X / Y',
        'zh-Hans': 'X / Y',
        'zh-Hant': 'X / Y',
        'pt': 'X / Y',
        'nl': 'X / Y',
        'pl': 'X / Y',
        'ru': 'X / Y',
      },
    ),
    SpecialGameDefinition(
      key: 'sm',
      generation: 7,
      regionKey: 'alola',
      labelEn: 'Sun / Moon',
      labelDe: 'Sonne / Mond',
      labels: {
        'de': 'Sonne / Mond',
        'en': 'Sun / Moon',
        'fr': 'Soleil / Lune',
        'es': 'Sol / Luna',
        'it': 'Sole / Luna',
        'ja': 'サン / ムーン',
        'ko': '썬 / 문',
        'zh-Hans': '太阳 / 月亮',
        'zh-Hant': '太陽 / 月亮',
        'pt': 'Sol / Lua',
        'nl': 'Zon / Maan',
        'pl': 'Słońce / Księżyc',
        'ru': 'Солнце / Луна',
      },
    ),
    SpecialGameDefinition(
      key: 'usum',
      generation: 7,
      regionKey: 'alola',
      labelEn: 'Ultra Sun / Ultra Moon',
      labelDe: 'Ultrasonne / Ultramond',
      labels: {
        'de': 'Ultrasonne / Ultramond',
        'en': 'Ultra Sun / Ultra Moon',
        'fr': 'Ultra-Soleil / Ultra-Lune',
        'es': 'Ultrasol / Ultraluna',
        'it': 'Ultrasole / Ultraluna',
        'ja': 'ウルトラサン / ウルトラムーン',
        'ko': '울트라썬 / 울트라문',
        'zh-Hans': '究极之日 / 究极之月',
        'zh-Hant': '究極之日 / 究極之月',
        'pt': 'Ultra Sol / Ultra Lua',
        'nl': 'Ultra Zon / Ultra Maan',
        'pl': 'Ultra Słońce / Ultra Księżyc',
        'ru': 'Ультрасолнце / Ультралуна',
      },
    ),
    SpecialGameDefinition(
      key: 'swsh',
      generation: 8,
      regionKey: 'galar',
      labelEn: 'Sword / Shield',
      labelDe: 'Schwert / Schild',
      labels: {
        'de': 'Schwert / Schild',
        'en': 'Sword / Shield',
        'fr': 'Épée / Bouclier',
        'es': 'Espada / Escudo',
        'it': 'Spada / Scudo',
        'ja': 'ソード / シールド',
        'ko': '소드 / 실드',
        'zh-Hans': '剑 / 盾',
        'zh-Hant': '劍 / 盾',
        'pt': 'Espada / Escudo',
        'nl': 'Zwaard / Schild',
        'pl': 'Miecz / Tarcza',
        'ru': 'Меч / Щит',
      },
    ),
    SpecialGameDefinition(
      key: 'la',
      generation: 8,
      regionKey: 'hisui',
      labelEn: 'Legends: Arceus',
      labelDe: 'Legenden: Arceus',
      labels: {
        'de': 'Legenden: Arceus',
        'en': 'Legends: Arceus',
        'fr': 'Légendes : Arceus',
        'es': 'Leyendas: Arceus',
        'it': 'Leggende: Arceus',
        'ja': 'LEGENDS アルセウス',
        'ko': 'LEGENDS 아르세우스',
        'zh-Hans': '传说 阿尔宙斯',
        'zh-Hant': '傳說 阿爾宙斯',
        'pt': 'Lendas: Arceus',
        'nl': 'Legenden: Arceus',
        'pl': 'Legendy: Arceus',
        'ru': 'Легенды: Арсеус',
      },
    ),
    SpecialGameDefinition(
      key: 'sv',
      generation: 9,
      regionKey: 'paldea',
      labelEn: 'Scarlet / Violet',
      labelDe: 'Karmesin / Purpur',
      labels: {
        'de': 'Karmesin / Purpur',
        'en': 'Scarlet / Violet',
        'fr': 'Écarlate / Violet',
        'es': 'Escarlata / Púrpura',
        'it': 'Scarlatto / Violetto',
        'ja': 'スカーレット / バイオレット',
        'ko': '스칼렛 / 바이올렛',
        'zh-Hans': '朱 / 紫',
        'zh-Hant': '朱 / 紫',
        'pt': 'Escarlate / Violeta',
        'nl': 'Scharlaken / Violet',
        'pl': 'Szkarłat / Fiolet',
        'ru': 'Алый / Фиолетовый',
      },
    ),
    SpecialGameDefinition(
      key: 'za',
      generation: 9,
      regionKey: 'lumiose',
      labelEn: 'Legends: Z-A',
      labelDe: 'Legenden: Z-A',
      labels: {
        'de': 'Legenden: Z-A',
        'en': 'Legends: Z-A',
        'fr': 'Légendes : Z-A',
        'es': 'Leyendas: Z-A',
        'it': 'Leggende: Z-A',
        'ja': 'LEGENDS Z-A',
        'ko': 'LEGENDS Z-A',
        'zh-Hans': '传说 Z-A',
        'zh-Hant': '傳說 Z-A',
        'pt': 'Lendas: Z-A',
        'nl': 'Legenden: Z-A',
        'pl': 'Legendy: Z-A',
        'ru': 'Легенды: Z-A',
      },
    ),
  ];

  static final Map<String, SpecialGameDefinition> _byKey = {
    for (final game in allGames) game.key: game,
  };

  /// Returns all canonical game keys in display order.
  static List<String> get allGameKeys =>
      allGames.map((g) => g.key).toList(growable: false);

  /// Looks up a [SpecialGameDefinition] by canonical key.
  static SpecialGameDefinition? definitionFor(String key) => _byKey[key];

  /// Normalizes a raw DE or EN `special_obtainable.game_version` string to a
  /// canonical game key (e.g. `'sv'`, `'lgpe'`, `'b2w2'`, `'orre'`, `'za'`).
  ///
  /// Checks longer/more specific titles before shorter base titles to avoid
  /// substring collisions (e.g. `Z-A` / `XD` vs `X/Y`, `HeartGold` vs `Gold`).
  static String normalizeGameKey(String gameVersion) {
    final g = gameVersion.toLowerCase().replaceAll('’', "'").trim();
    if (g.isEmpty) return 'unknown';

    if (g.contains('z-a') || g.contains('plza')) return 'za';
    if (g.contains('pokémon box') || g.contains('pokemon box')) {
      return 'pokemon_box';
    }
    if (g.contains('ranch')) return 'my_pokemon_ranch';
    if (g.contains('pokéwalker') || g.contains('pokewalker')) {
      return 'pokewalker';
    }
    if (g.contains('dream world') || g.contains('traumwelt')) {
      return 'dream_world';
    }
    if (g.contains('colosseum') ||
        g.contains('gale of darkness') ||
        g.contains('dunkle sturm') ||
        RegExp(r'\bxd\b').hasMatch(g)) {
      return 'orre';
    }
    if (g.contains('arceus') || g.contains('hisui') || RegExp(r'\bpla\b').hasMatch(g)) {
      return 'la';
    }
    if (g.contains("let's go") ||
        g.contains('lgpe') ||
        g.contains('pikachu') ||
        g.contains('eevee') ||
        g.contains('evoli')) {
      return 'lgpe';
    }
    if (g.contains('heartgold') ||
        g.contains('soulsilver') ||
        g.contains('hgss')) {
      return 'hgss';
    }
    if (g.contains('firered') ||
        g.contains('leafgreen') ||
        g.contains('feuerrot') ||
        g.contains('blattgrün') ||
        g.contains('blattgruen') ||
        g.contains('frbg') ||
        g.contains('frlg')) {
      return 'frlg';
    }
    if (g.contains('black 2') ||
        g.contains('white 2') ||
        g.contains('schwarz 2') ||
        g.contains('weiß 2') ||
        g.contains('weiss 2') ||
        g.contains('b2/w2') ||
        g.contains('b2w2') ||
        g.contains('s2w2')) {
      return 'b2w2';
    }
    if (g.contains('ultra sun') ||
        g.contains('ultra moon') ||
        g.contains('ultrasonne') ||
        g.contains('ultramond') ||
        g.contains('us/um') ||
        g.contains('usum')) {
      return 'usum';
    }
    if (g.contains('brilliant diamond') ||
        g.contains('shining pearl') ||
        g.contains('strahlender') ||
        g.contains('leuchtende') ||
        g.contains('bd/sp') ||
        g.contains('bdsp') ||
        g.contains('sdlp')) {
      return 'bdsp';
    }
    if (g.contains('omega') ||
        g.contains('alpha') ||
        g.contains('or/as') ||
        g.contains('oras')) {
      return 'oras';
    }
    if (g.contains('red') ||
        g.contains('blue') ||
        g.contains('yellow') ||
        g.contains('rot') ||
        g.contains('blau') ||
        g.contains('gelb') ||
        RegExp(r'\b(rbg|rby)\b').hasMatch(g)) {
      return 'rby';
    }
    if (g.contains('gold') ||
        g.contains('silver') ||
        g.contains('crystal') ||
        g.contains('silber') ||
        g.contains('kristall') ||
        RegExp(r'\b(gsk|gsc)\b').hasMatch(g)) {
      return 'gsc';
    }
    if (g.contains('ruby') ||
        g.contains('sapphire') ||
        g.contains('emerald') ||
        g.contains('rubin') ||
        g.contains('saphir') ||
        g.contains('smaragd') ||
        RegExp(r'\b(rss|rse)\b').hasMatch(g)) {
      return 'rse';
    }
    if (g.contains('diamond') ||
        g.contains('pearl') ||
        g.contains('platinum') ||
        g.contains('diamant') ||
        g.contains('perl') ||
        g.contains('platin') ||
        g.contains('dppt')) {
      return 'dppt';
    }
    if (g.contains('black') ||
        g.contains('white') ||
        g.contains('schwarz') ||
        g.contains('weiß') ||
        g.contains('weiss')) {
      return 'bw';
    }
    if (g.contains('x and y') ||
        g.contains('x und y') ||
        g.contains('x/y') ||
        RegExp(r'\bpok[eé]mon\s+[xy]\b').hasMatch(g) ||
        RegExp(r'\bxy\b').hasMatch(g)) {
      return 'xy';
    }
    if (g.contains('sun') ||
        g.contains('moon') ||
        g.contains('sonne') ||
        g.contains('mond') ||
        RegExp(r'\bsomo\b').hasMatch(g)) {
      return 'sm';
    }
    if (g.contains('sword') ||
        g.contains('shield') ||
        g.contains('schwert') ||
        g.contains('schild') ||
        g.contains('swsh')) {
      return 'swsh';
    }
    if (g.contains('scarlet') ||
        g.contains('violet') ||
        g.contains('karmesin') ||
        g.contains('purpur') ||
        g.contains('kapu')) {
      return 'sv';
    }

    return 'unknown';
  }

  /// Maps a canonical game key to its Pokédex region key.
  static String getRegionForGameKey(String gameKey) =>
      _byKey[gameKey]?.regionKey ?? 'unknown';

  /// Maps a raw DE or EN `game_version` string to its Pokédex region key.
  static String getRegionFromGame(String gameVersion) =>
      getRegionForGameKey(normalizeGameKey(gameVersion));

  /// Returns the canonical game keys allowed in [dexRegion] when `includeTrades`
  /// or `includeGifts` is enabled, or `null` when all games are allowed.
  static Set<String>? expectedGameKeysForDexRegion(String dexRegion) {
    final r = dexRegion.toLowerCase();
    if (r == 'national_overall' ||
        r == 'custom_empty' ||
        r == 'event_dex' ||
        r == 'trades_dex' ||
        r == 'gifts_dex' ||
        r == 'underleveled_dex') {
      return null;
    }
    if (r.contains('lgpe') || r.contains('lets_go') || r.contains('letsgo')) {
      return const {'lgpe'};
    }
    if (r.contains('kanto')) return const {'rby', 'frlg'};
    if (r.contains('updated_johto') || r.contains('hgss')) return const {'hgss'};
    if (r.contains('johto')) return const {'gsc'};
    if (r.contains('updated_hoenn') || r.contains('oras')) return const {'oras'};
    if (r.contains('hoenn')) return const {'rse'};
    if (r.contains('bdsp')) return const {'bdsp'};
    if (r.contains('sinnoh') || r.contains('platinum')) {
      return const {'dppt', 'bdsp'};
    }
    if (r.contains('updated_unova') || r.contains('b2w2')) return const {'b2w2'};
    if (r.contains('unova')) return const {'bw'};
    if (r.contains('lumiose') || r.contains('z-a') || r.contains('plza')) {
      return const {'za'};
    }
    if (r.contains('kalos')) return const {'xy'};
    if (r.contains('updated_alola') ||
        r.contains('usum') ||
        r.contains('ultra')) {
      return const {'usum'};
    }
    if (r.contains('alola') ||
        r.contains('melemele') ||
        r.contains('akala') ||
        r.contains('ulaula') ||
        r.contains('poni')) {
      return const {'sm'};
    }
    if (r.contains('hisui')) return const {'la'};
    if (r.contains('galar') ||
        r.contains('isle_of_armor') ||
        r.contains('crown_tundra')) {
      return const {'swsh'};
    }
    if (r.contains('paldea') ||
        r.contains('kitakami') ||
        r.contains('blueberry')) {
      return const {'sv'};
    }
    return null;
  }

  /// Checks whether a `special_obtainable` row from [gameVersion] belongs in [dexRegion].
  static bool doesSpecialObtainableMatchDexRegion(
    String gameVersion,
    String dexRegion,
  ) {
    final expected = expectedGameKeysForDexRegion(dexRegion);
    if (expected == null) return true;
    final key = normalizeGameKey(gameVersion);
    return expected.contains(key);
  }

  /// Checks whether a `special_obtainable` row from [gameVersion] matches the
  /// user's [selectedGames] filter (`[]` = all games allowed).
  static bool doesSpecialObtainableMatchGameFilter(
    String gameVersion,
    List<String> selectedGames,
  ) {
    if (selectedGames.isEmpty) return true;
    final key = normalizeGameKey(gameVersion);
    return selectedGames.contains(key);
  }

  /// Builds the stable deduplication key for a `special_obtainable` row using
  /// the canonical game key so DE/EN wiki duplicates merge cleanly while
  /// distinct editions in the same region remain separate.
  static String buildDedupKey({
    required int pokemonId,
    required String obtainType,
    required String form,
    required String specType,
    required String gameKey,
    String method = '',
  }) {
    final base = '$pokemonId-$obtainType-$form-$specType-$gameKey';
    final normalizedMethod = method.trim().toLowerCase();
    return normalizedMethod.isEmpty ? base : '$base-$normalizedMethod';
  }

  /// Extracts distinct canonical game keys present for [obtainType] in [specialObtainables].
  static Set<String> availableGameKeysForObtainType(
    List<Map<String, dynamic>> specialObtainables,
    String obtainType,
  ) {
    final result = <String>{};
    for (final spec in specialObtainables) {
      if ((spec['obtain_type']?.toString() ?? '') != obtainType) continue;
      final key = normalizeGameKey(spec['game_version']?.toString() ?? '');
      if (key != 'unknown') result.add(key);
    }
    return result;
  }
}
