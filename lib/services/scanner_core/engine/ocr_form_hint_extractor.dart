/// Extracts and strips regional, Mega, Primal, G-Max, and name-scoped form
/// tokens from OCR-recognized Pokémon text across 9 franchise languages.
class OcrFormHintExtractor {
  const OcrFormHintExtractor._();

  static final RegExp ambiguousFormBattleNoisePattern = RegExp(
    r'\b(?:ball|steigt|sinkt|rose|fell|setzt|used)\b',
    caseSensitive: false,
  );

  /// Globally safe form prefixes/suffixes (regional, Mega, Primal, G-Max).
  static final List<({RegExp pattern, String hint})> globalFormHintRules = [
    // Mega X / Mega Y (must precede generic Mega)
    (
      pattern: RegExp(
        r'(?:\bmega(?:[-\s]+|\s*)|メガ)\S+\s+x\b|\bmega\s+x\b',
        caseSensitive: false,
      ),
      hint: 'mega-x',
    ),
    (
      pattern: RegExp(
        r'(?:\bmega(?:[-\s]+|\s*)|メガ)\S+\s+y\b|\bmega\s+y\b',
        caseSensitive: false,
      ),
      hint: 'mega-y',
    ),
    // Generic Mega (require hyphen or space after "mega" so "Meganium" is untouched)
    (
      pattern: RegExp(
        r'(?:\bmega[-\s]+|メガ|메가\s*|超级|超級)',
        caseSensitive: false,
      ),
      hint: 'mega',
    ),
    // Primal / Proto
    (
      pattern: RegExp(
        r'(?:\b(?:proto|primal)[-\s]+|ゲンシ|원시\s*|原始)',
        caseSensitive: false,
      ),
      hint: 'primal',
    ),
    // Gigantamax / Gigadynamax / G-Max
    (
      pattern: RegExp(
        r'(?:\b(?:gigadynamax|gigantamax|g-?max)[-\s]+|キョダイマックス\s*|거다이맥스\s*|超[极極]巨化\s*)',
        caseSensitive: false,
      ),
      hint: 'gmax',
    ),
    // Regional forms (Alola, Galar, Hisui, Paldea) across 9 languages
    (
      pattern: RegExp(
        r"(?:\b(?:alolan?|alola)[-\s]+|(?:d['’]\s*|\b(?:de|di)\s+)alola\b|アローラ(?:の|\s)*|알로라\s*|阿[罗羅]拉\s*)",
        caseSensitive: false,
      ),
      hint: 'alola',
    ),
    (
      pattern: RegExp(
        r"(?:\b(?:galarian|galar)[-\s]+|(?:d['’]\s*|\b(?:de|di)\s+)galar\b|ガラル(?:の|\s)*|가라르\s*|伽勒[尔爾]\s*)",
        caseSensitive: false,
      ),
      hint: 'galar',
    ),
    (
      pattern: RegExp(
        r"(?:\b(?:hisuian|hisui)[-\s]+|(?:d['’]\s*|\b(?:de|di)\s+)hisui\b|ヒスイ(?:の|\s)*|히스이\s*|洗翠\s*)",
        caseSensitive: false,
      ),
      hint: 'hisui',
    ),
    (
      pattern: RegExp(
        r"(?:\b(?:paldean|paldea)[-\s]+|(?:d['’]\s*|\b(?:de|di)\s+)paldea\b|パルデア(?:の|\s)*|팔데아\s*|帕底[亚亞]\s*)",
        caseSensitive: false,
      ),
      hint: 'paldea',
    ),
  ];

  /// Name-scoped form words (Rotom, Deoxys, Lycanroc) that collide with battle/item prose if checked globally.
  static final List<({RegExp pattern, String hint})> nameScopedFormHintRules = [
    (
      pattern: RegExp(r'(?:\b(?:hitze|heat)[-\s]+|[-\s]+(?:hitze|heat)\b)', caseSensitive: false),
      hint: 'heat',
    ),
    (
      pattern: RegExp(r'(?:\b(?:wasch|wash)[-\s]+|[-\s]+(?:wasch|wash)\b)', caseSensitive: false),
      hint: 'wash',
    ),
    (
      pattern: RegExp(r'(?:\b(?:frost)[-\s]+|[-\s]+(?:frost)\b)', caseSensitive: false),
      hint: 'frost',
    ),
    (
      pattern: RegExp(r'(?:\b(?:wirbel|fan)[-\s]+|[-\s]+(?:wirbel|fan)\b)', caseSensitive: false),
      hint: 'fan',
    ),
    (
      pattern: RegExp(r'(?:\b(?:schneid|mow)[-\s]+|[-\s]+(?:schneid|mow)\b)', caseSensitive: false),
      hint: 'mow',
    ),
    (
      pattern: RegExp(r'(?:\b(?:angriff|attack)[-\s]+|[-\s]+(?:angriff|attack)\b)', caseSensitive: false),
      hint: 'attack',
    ),
    (
      pattern: RegExp(r'(?:\b(?:verteidigung|defense)[-\s]+|[-\s]+(?:verteidigung|defense)\b)', caseSensitive: false),
      hint: 'defense',
    ),
    (
      pattern: RegExp(r'(?:\b(?:initiative|speed)[-\s]+|[-\s]+(?:initiative|speed)\b)', caseSensitive: false),
      hint: 'speed',
    ),
    (
      pattern: RegExp(r'(?:\b(?:zwielicht|dusk)[-\s]+|[-\s]+(?:zwielicht|dusk)\b)', caseSensitive: false),
      hint: 'dusk',
    ),
    (
      pattern: RegExp(r'(?:\b(?:mitternacht|midnight)[-\s]+|[-\s]+(?:mitternacht|midnight)\b)', caseSensitive: false),
      hint: 'midnight',
    ),
    (
      pattern: RegExp(r'(?:\b(?:tag|midday)[-\s]+|[-\s]+(?:tag|midday)\b)', caseSensitive: false),
      hint: 'midday',
    ),
  ];

  static final RegExp stripFormTokensPattern = RegExp(
    r"(?:^(?:alolan?|galarian|hisuian|paldean|alola|galar|hisui|paldea|mega|proto|primal|gigadynamax|gigantamax|g-?max|hitze|wasch|frost|wirbel|schneid|heat|wash|fan|mow|angriff|attack|verteidigung|defense|initiative|speed|zwielicht|dusk|mitternacht|midnight|tag|midday)[-\s]+|(?:\s+(?:d['’]\s*|de\s+|di\s+)(?:alola|galar|hisui|paldea)|\s+(?:x|y|hitze|heat|wasch|wash|frost|wirbel|fan|mow|angriff|attack|verteidigung|defense|initiative|speed|zwielicht|dusk|mitternacht|midnight|tag|midday))$|(?:アローラ(?:の|\s)*|ガラル(?:の|\s)*|ヒスイ(?:の|\s)*|パルデア(?:の|\s)*|メガ|ゲンシ|キョダイマックス\s*|알로라\s*|가라르\s*|히스이\s*|팔데아\s*|메가\s*|원시\s*|거다이맥스\s*|阿[罗羅]拉\s*|伽勒[尔爾]\s*|洗翠\s*|帕底[亚亞]\s*|超[级級]\s*|原始\s*|超[极極]巨化\s*))",
    caseSensitive: false,
  );

  /// Returns `true` when [text] contains battle/item prose that makes
  /// name-scoped form tokens ambiguous.
  static bool isAmbiguousBattleNoise(String text) =>
      ambiguousFormBattleNoisePattern.hasMatch(text);

  /// Extracts a normalized form hint slug (e.g. `alola`, `mega-x`, `heat`).
  static String? extractFormHint(
    String text, {
    bool includeAmbiguous = false,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    for (final rule in globalFormHintRules) {
      if (rule.pattern.hasMatch(trimmed)) {
        return rule.hint;
      }
    }
    if (includeAmbiguous) {
      for (final rule in nameScopedFormHintRules) {
        if (rule.pattern.hasMatch(trimmed)) {
          return rule.hint;
        }
      }
    }
    return null;
  }

  /// Strips form prefix/suffix tokens iteratively (up to 3 passes).
  static String stripFormTokens(String input) {
    var out = input.trim();
    for (int i = 0; i < 3; i++) {
      final next = out
          .replaceAll(stripFormTokensPattern, ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (next == out) break;
      out = next;
    }
    return out;
  }
}
