import '../models/scanner_event.dart';
import '../models/scanner_settings.dart';
import 'ocr_noise_stop_words.dart';

/// Specifies which UI region / semantic role an OCR scan came from.
enum OcrScanRole {
  /// Dialogue / textbox / catch confirmation scanner.
  dialogueAndCatch,

  /// Opponent HUD scanner: strictly extracts encounter/focus targets, never catches.
  enemyHudFocusOnly,

  /// Location banner scanner (Zone C): strictly extracts route/city names.
  routeBannerOnly,
}

/// Semantic combat-phase cues used by the single-screen battle state machine.
enum BattleCue {
  none,
  battleMenu,
  battleEnded,
}

/// Semantic egg-hatching cues used by the Shiny-Hunt auto-counter state machine.
enum EggHatchCue {
  none,
  ohPrompt,
  hatched,
}

/// Semantic soft-reset / title-screen cues used to re-arm a counted slot.
enum ResetCue {
  none,
  titleOrContinue,
  customReset,
}

/// Result from parsing raw OCR text through the [OcrDetectionEngine].
class OcrParseResult {
  final ScannerEventType type;
  final String extractedPokemonName;
  final List<String> extractedPokemonNames;
  final List<String?> extractedPokemonFormHints;
  final String? extractedPreEvolutionName;
  final String? detectedLanguage;
  final bool isShiny;
  final String? gender;
  final bool isAlpha;
  final double confidence;
  final bool isSmartSearchFallback;
  final bool isMultiEncounter;
  final String? formHint;
  final Map<String, String> formHintsByName;
  final String? matchedCustomPatternId;

  const OcrParseResult({
    required this.type,
    required this.extractedPokemonName,
    this.extractedPokemonNames = const [],
    this.extractedPokemonFormHints = const [],
    this.extractedPreEvolutionName,
    this.detectedLanguage,
    this.isShiny = false,
    this.gender,
    this.isAlpha = false,
    this.confidence = 1.0,
    this.isSmartSearchFallback = false,
    this.isMultiEncounter = false,
    this.formHint,
    this.formHintsByName = const {},
    this.matchedCustomPatternId,
  });
}

/// Multi-lingual regex and token parser for in-game dialogue and status text.
class OcrDetectionEngine {
  static final RegExp _noisePattern = RegExp(
    r'\b(?:was\s+soll|soll\s+\S+(?:\s+\S+)?\s+tun|what\s+will|will\s+\S+(?:\s+\S+)?\s+do|spitzname\w*|nickname\w*|beutel|flucht|tasche|speichern|gespeichert|options?|bericht|level\s*\d+|kp\s*\d+|setzt\s+.+\s+ein|used\s+.+|potion|ball)\b',
    caseSensitive: false,
  );

  static final RegExp _battlePromptPattern = RegExp(
    r'(?:\b(?:was|wlas|klas|kas)\s+soll\b|\bsoll\s+\S+(?:\s+\S+)?\s+(?:tun|t[l1i][.rn]{1,3}\S*|tt\.rn\S*)\??|\bwhat\s+will\b|\bwill\s+[^\n\r?]+\s+do\??|\b(?:kampf|fight)\b[\s\S]*\b(?:beutel|bag)\b[\s\S]*\b(?:flucht|run)\b)',
    caseSensitive: false,
  );

  static final RegExp _nicknamePromptPattern = RegExp(
    r'(?:\bgib\b[^\n\r?]*\bspitzname|\bnickname\b)',
    caseSensitive: false,
  );

  static final RegExp _battleEndCuePattern = RegExp(
    r'(?:\berfolgreich\s+geflohen\b|\bentkommen\b|\bgot\s+away\s+safely\b|\bran\s+away\b|\bdu\s+hast\b[\s\S]*\b(?:gewonnen|besiegt)\b|\byou\s+(?:won|defeated)\b|\bin\s+ohnmacht\b|\bblacked\s+out\b|\bwhited\s+out\b|\b(?:wurde\s+besiegt|ging\s+k\.?o\.?|fainted)\b|\best\s+k\.?o\.?|\bse\s+debilit[oó](?:$|[!！.\s])|(?:^|\s)è\s+esausto\b|vous\s+prenez\s+la\s+fuite|escapaste\s+sin\s+problemas|scappato\s+senza\s+problemi|にげきれた|たおれた|도망쳤다|쓰러졌다|逃走了|逃跑了|倒下了|失去了战斗能力|失去了戰鬥能力)',
    caseSensitive: false,
  );

  static final RegExp _fullBattleEndCuePattern = RegExp(
    r'(?:\berfolgreich\s+geflohen\b|\bentkommen\b|\bgot\s+away\s+safely\b|\bran\s+away\b|\bdu\s+hast\b[\s\S]*\b(?:gewonnen|besiegt)\b|\byou\s+(?:won|defeated)\b|\bin\s+ohnmacht\b|\bblacked\s+out\b|\bwhited\s+out\b|vous\s+prenez\s+la\s+fuite|escapaste\s+sin\s+problemas|scappato\s+senza\s+problemi|にげきれた|도망쳤다|逃走了|逃跑了)',
    caseSensitive: false,
  );

  static final List<RegExp> _singleFaintCuePatterns = [
    RegExp(
      r'(?:(?:ein\s+)?(?:wildes?|gegnerisches?|gegner\.?)\s+)?([^\n\r!！]+?)\s+(?:wurde\s+besiegt|ging\s+k\.?o\.?)(?:[!！.\s]|$)',
      caseSensitive: false,
    ),
    RegExp(
      r"(?:(?:a\s+|the\s+)?(?:wild|foe(?:'s)?)\s+)?([^\n\r!！]+?)\s+fainted(?:[!！.\s]|$)",
      caseSensitive: false,
    ),
    RegExp(
      r'(?:(?:le|la|un|une)\s+)?([^\n\r!！]+?)\s+(?:sauvage\s+)?est\s+k\.?o\.?(?:[!！.\s]|$)',
      caseSensitive: false,
    ),
    RegExp(
      r'([^\n\r!！]+?)\s+(?:salvaje\s+)?se\s+debilit[oó](?:[!！.\s]|$)',
      caseSensitive: false,
    ),
    RegExp(
      r'([^\n\r!！]+?)\s+(?:selvatico\s+)?è\s+esausto(?:[!！.\s]|$)',
      caseSensitive: false,
    ),
    RegExp(r'(?:やせいの\s*)?([^\n\r!！]+?)は\s*たおれた(?:[!！。.\s]|$)'),
    RegExp(r'(?:야생의\s*)?([^\n\r!！]+?)(?:은|는)\s*쓰러졌다(?:[!！。.\s]|$)'),
    RegExp(r'(?:野生的\s*)?([^\n\r!！]+?)(?:倒下了|失去了战斗能力|失去了戰鬥能力)(?:[!！。.\s]|$)'),
  ];

  static final RegExp _eggPromptCuePattern = RegExp(
    r'(?:^|[\s"„“])(?:oh\?|nanu\?!*|huh\?|¿eh\?|eh\?|おや[？?]|어라[？?]|咦[？?])(?:$|[\s.!?"„“])',
    caseSensitive: false,
  );

  static final RegExp _softResetCuePattern = RegExp(
    r'^\s*(?:weiter|continue|continuer|continuar|continua|press\s+start|neues\s+spiel|new\s+game|spielstand|つづきから|さいしょから|이어하기|继续游戏|繼續遊戲)\s*[!:.▶►]*\s*$',
    caseSensitive: false,
  );

  // Egg Hatch Patterns across all 9 franchise languages
  static final List<({RegExp regex, String lang})> _eggHatchPatterns = [
    (
      regex: RegExp(
        r'Aus\s+dem\s+Ei\s+ist\s+(?:ein\s+|eine\s+)?([^\n\r!！]+?)\s+geschlüpft(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    (
      regex: RegExp(
        r'(?:Ein\s+|Eine\s+)?([^\n\r!！]+?)\s+ist\s+aus\s+dem\s+Ei\s+geschlüpft(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    (
      regex: RegExp(
        r'(?:An?\s+)?([^\n\r!！]+?)\s+hatched\s+from\s+the\s+Egg(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'en',
    ),
    (
      regex: RegExp(
        r"(?:Un\s+|Une\s+)?([^\n\r!！]+?)\s+vient\s+d['’]éclore(?:\s*[!！]|$)",
        caseSensitive: false,
      ),
      lang: 'fr',
    ),
    (
      regex: RegExp(
        r'¡?(?:Un\s+|Una\s+)?([^\n\r!！]+?)\s+salió\s+del\s+Huevo(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'es',
    ),
    (
      regex: RegExp(
        r"(?:Un\s+|Una\s+)?([^\n\r!！]+?)\s+è\s+nato\s+dall['’]Uovo(?:[!！]|$)",
        caseSensitive: false,
      ),
      lang: 'it',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)が\s*タマゴから\s*かえった(?:[!！]|$)',
      ),
      lang: 'ja',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)(?:이|가)\s*알에서\s*태어났다(?:[!！]|$)',
      ),
      lang: 'ko',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)从蛋里孵出来了(?:[!！]|$)',
      ),
      lang: 'zh-Hans',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)從蛋裡孵出來了(?:[!！]|$)',
      ),
      lang: 'zh-Hant',
    ),
  ];

  static final RegExp _uiOrCounterPattern = RegExp(
    r'(?:\b[o0-9]+\s*(?:von|of|/)\s*\d+\b|^\s*[o0-9]+\s+(?:gefangen|caught)\s*$|\b(?:ziel-?pok[eé]dex|live-?ereignisse|aktueller\s+live-?fokus|fehlt\s+im\s+ziel-?dex|scan-?bereich|desktop\s+tracker|ocr\s+aktiv|floating\s+hud)\b)',
    caseSensitive: false,
  );

  static final RegExp _hudUiChromePattern = RegExp(
    r'(?:^\s*[o0-9]+\s+(?:gefangen|caught)\s*$|\b(?:ziel-?pok[eé]dex|live-?ereignisse|aktueller\s+live-?fokus|fehlt\s+im\s+ziel-?dex|scan-?bereich|desktop\s+tracker|ocr\s+aktiv|floating\s+hud)\b)',
    caseSensitive: false,
  );

  static final RegExp _emulatorChromePattern = RegExp(
    r'(?:\[\s*\d+\s*/\s*\d+\s*[\]\)]?|\b(?:melonds|desmume|mgba|retroarch|citra|azahar|ryujinx|yuzu)\b|\bfile\s+system\b|\bview\s+config\b|\bconfig\s+help\b|^\s*\d+\s+[a-z]{1,2}\s*$|^\s*\d+\s*/\s*\d+\s*$)',
    caseSensitive: false,
  );

  static final RegExp _smartCatchContextPattern = RegExp(
    r'(?:\b(?:klasse|klase|klas|super|prima|gotcha|hurra)\s*!|\bw[uü]?r?d[ea]\b|\b(?:gefangen|aefar\S*|gefan\S*|caught|captur\S*)\b)',
    caseSensitive: false,
  );

  static final RegExp _smartEncounterContextPattern = RegExp(
    r'(?:\b(?:wildes|wilde|wild)\b|\bersch(?:eint|ien|in)\b|\bappea?r\S*\b|\bsalvaje\b|\bsauvage\b)',
    caseSensitive: false,
  );

  static final RegExp _pureExclamationTriggerPattern = RegExp(
    r'^(?:klasse|klase|klas|super|prima|gotcha|hurra|toll)[!.\s]*$',
    caseSensitive: false,
  );

  static final RegExp _letterPattern = RegExp(
    r'[A-Za-zÀ-ÿ\u3040-\u30FF\u4E00-\u9FFF\uAC00-\uD7AF]',
  );

  static final RegExp _cjkPattern = RegExp(
    r'[\u3040-\u30FF\u4E00-\u9FFF\uAC00-\uD7AF]',
  );

  static final RegExp _genderMalePattern = RegExp(
    r'(?:♂|\b(?:männlich|male)\b)',
    caseSensitive: false,
  );

  static final RegExp _genderFemalePattern = RegExp(
    r'(?:♀|\b(?:weiblich|female)\b)',
    caseSensitive: false,
  );

  static final RegExp _shinyPattern = RegExp(
    r'(?:✨|\b(?:shiny|schillernd|chromatique|variocolor|cromatico)\b|いろちがい|色違い|이로치|异色|異色)',
    caseSensitive: false,
  );

  static final RegExp _alphaPattern = RegExp(
    r'(?:\b(?:alpha|elite|herrscher|baron|alfa)\b|オヤブン|우두머리|头目|頭目)',
    caseSensitive: false,
  );

  // Evolved Patterns: returns (pre, evolved, lang)
  static final List<({RegExp regex, String lang})> _evolutionPatterns = [
    (
      regex: RegExp(
        r'([^\n\r!！]+?)\s+hat sich zu\s+([^\n\r!！]+?)\s+entwickelt(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)\s+entwickelt sich zu\s+([^\n\r!！]+?)(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)\s+evolved into\s+([^\n\r!！]+?)(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'en',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)\s+a évolué en\s+([^\n\r!！]+?)(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'fr',
    ),
    (
      regex: RegExp(
        r'¡?([^\n\r!！]+?)\s+(?:ha\s+)?evolucionado\s+a\s+([^\n\r!！]+?)(?:[!！]|$)|¡?([^\n\r!！]+?)\s+evolucionó\s+a\s+([^\n\r!！]+?)(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'es',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)\s+si è evoluto in\s+([^\n\r!！]+?)(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'it',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)は\s*([^\n\r!！]+?)に\s*しんかした(?:[!！]|$)',
      ),
      lang: 'ja',
    ),
    // Korean
    (
      regex: RegExp(
        r'([^\n\r!！]+?)(?:은\(는\)|은|는)\s*([^\n\r!！]+?)(?:\(으\)로|으로|로)\s*진화했다(?:[!！]|$)',
      ),
      lang: 'ko',
    ),
    // Simplified Chinese
    (
      regex: RegExp(
        r'([^\n\r!！]+?)进化成了\s*([^\n\r!！]+?)(?:[!！]|$)',
      ),
      lang: 'zh-Hans',
    ),
    // Traditional Chinese
    (
      regex: RegExp(
        r'([^\n\r!！]+?)進化成了\s*([^\n\r!！]+?)(?:[!！]|$)',
      ),
      lang: 'zh-Hant',
    ),
  ];

  // Caught Patterns: returns (pokemonName, lang)
  static final List<({RegExp regex, String lang})> _caughtPatterns = [
    // German
    (
      regex: RegExp(
        r'(?:(?:Kl[aeuw]s+e|Super|Toll|Heureka)[!.,]?\s+)?([^\n\r!！]+?)\s+wurde gefangen(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    (
      regex: RegExp(
        r'(?:(?:Kl[aeuw]s+e|Super|Toll|Heureka)[!.,]?\s+|Du\s+hast\s+)?([^\n\r!！]+?)\s+gefangen(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    // English
    (
      regex: RegExp(
        r'(?:(?:Gotcha|All right)!\s+)?([^\n\r!！]+?)\s+was caught(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'en',
    ),
    (
      regex: RegExp(
        r'You caught\s+([^\n\r!！]+?)(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'en',
    ),
    // French
    (
      regex: RegExp(
        r'(?:Et hop\s*!\s+)?([^\n\r!！]+?)\s+(?:est capturé|a été attrapé)\s*(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'fr',
    ),
    // Spanish
    (
      regex: RegExp(
        r'(?:¡?Ya está!\s+)?¡?(?:Has atrapado a\s+([^\n\r!！]+?)|([^\n\r!！]+?)\s+atrapado)(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'es',
    ),
    // Italian
    (
      regex: RegExp(
        r'(?:Preso!\s+)?(?:Hai catturato\s+([^\n\r!！]+?)|([^\n\r!！]+?)\s+è stato catturato)(?:[!！]|$)',
        caseSensitive: false,
      ),
      lang: 'it',
    ),
    // Japanese
    (
      regex: RegExp(
        r'([^\n\r!！]+?)を\s*つかまえた(?:[!！]|$)',
      ),
      lang: 'ja',
    ),
    // Korean
    (
      regex: RegExp(
        r'(?:신난다[!！]?\s+)?([^\n\r!！]+?)(?:을\(를\)|을|를)\s*잡았다(?:[!！]|$)',
      ),
      lang: 'ko',
    ),
    // Simplified Chinese
    (
      regex: RegExp(
        r'(?:太好了[!！]?\s*)?(?:收服了\s*([^\n\r!！]+?)|([^\n\r!！]+?)被收服了)(?:[!！]|$)',
      ),
      lang: 'zh-Hans',
    ),
    // Traditional Chinese
    (
      regex: RegExp(
        r'(?:太好了[!！]?\s*)?(?:收服了\s*([^\n\r!！]+?)|([^\n\r!！]+?)被收服了)(?:[!！]|$)',
      ),
      lang: 'zh-Hant',
    ),
  ];

  static final RegExp _trainerChallengeCuePattern = RegExp(
    r'(?:möchte\s+kämpfen|fordert\s+dich\b[\s\S]*\bheraus|wants\s+to\s+battle|challenges\s+you|veut\s+se\s+battre|vous\s+défie|quiere\s+luchar|te\s+desafía|vuole\s+lottare|ti\s+sfida|勝負をしかけてきた|승부를\s*걸어왔다|发起了挑战|發起了挑戰)',
    caseSensitive: false,
  );

  // Double/Multi Trainer Send-Out Patterns across all 9 franchise languages
  static final List<({RegExp regex, String lang})> _multiTrainerSendOutPatterns = [
    (
      regex: RegExp(
        r'(?:^|[\n.!！]\s*)(?!\s*(?:du|ihr)\b)[^\n\r!！]+?\s+schick(?:t|en)\s+([^\n\r!！]+?)\s+und\s+([^\n\r!！]+?)(?:\s+in\s+den\s+kampf)?(?:[!！]|(?<!\b(?:Mr|Ms|Jr|St|Dr|M))\.(?=\s|$)|$)',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    (
      regex: RegExp(
        r'(?:^|[\n.!！]\s*)(?!\s*you\b)[^\n\r!！]+?\s+(?:sent|sends)\s+out\s+([^\n\r!！]+?)\s+and\s+([^\n\r!！]+?)(?:[!！]|(?<!\b(?:Mr|Ms|Jr|St|Dr|M))\.(?=\s|$)|$)',
        caseSensitive: false,
      ),
      lang: 'en',
    ),
    (
      regex: RegExp(
        r'(?:^|[\n.!！]\s*)(?!\s*(?:tu|vous)\b)[^\n\r!！]+?\s+(?:envoie|envoient|va\s+envoyer)\s+([^\n\r!！]+?)\s+et\s+([^\n\r!！]+?)(?:\s*(?:[!！]|(?<!\b(?:Mr|Ms|Jr|St|Dr|M))\.(?=\s|$)|$))',
        caseSensitive: false,
      ),
      lang: 'fr',
    ),
    (
      regex: RegExp(
        r'(?:^|[\n.!！]\s*)¡?(?!\s*(?:tú|vosotros)\b)[^\n\r!！]+?\s+(?:sacó|envió|sacan|va\s+a\s+sacar)\s+a\s+([^\n\r!！]+?)\s+y\s+(?:a\s+)?([^\n\r!！]+?)(?:[!！]|(?<!\b(?:Mr|Ms|Jr|St|Dr|M))\.(?=\s|$)|$)',
        caseSensitive: false,
      ),
      lang: 'es',
    ),
    (
      regex: RegExp(
        r'(?:^|[\n.!！]\s*)(?!\s*(?:tu|voi)\b)[^\n\r!！]+?\s+(?:manda|mandano|sta\s+per\s+mandare)\s+in\s+campo\s+([^\n\r!！]+?)\s+e\s+([^\n\r!！]+?)(?:[!！]|(?<!\b(?:Mr|Ms|Jr|St|Dr|M))\.(?=\s|$)|$)',
        caseSensitive: false,
      ),
      lang: 'it',
    ),
    (
      regex: RegExp(
        r'[^\n\r!！]+?は\s*([^\n\r!！]+?)と\s*([^\n\r!！]+?)を\s*(?:くりだした|繰り出した|くりだそうとしている)(?:[!！。.]|$)',
      ),
      lang: 'ja',
    ),
    (
      regex: RegExp(
        r'[^\n\r!！]+?(?:은|는)\s*([^\n\r!！]+?)(?:과|와)\s*([^\n\r!！]+?)(?:을\(를\)|을|를)\s*내보(?:냈다|내려)(?:[!！。.]|$)',
      ),
      lang: 'ko',
    ),
    (
      regex: RegExp(
        r'[^\n\r!！]+?(?:派出了|即将派出)\s*([^\n\r!！]+?)(?:和|与)\s*([^\n\r!！]+?)(?:[!！。.]|$)',
      ),
      lang: 'zh-Hans',
    ),
    (
      regex: RegExp(
        r'[^\n\r!！]+?(?:派出了|即將派出)\s*([^\n\r!！]+?)(?:和|與)\s*([^\n\r!！]+?)(?:[!！。.]|$)',
      ),
      lang: 'zh-Hant',
    ),
  ];

  // Single Trainer Send-Out Patterns across all 9 franchise languages
  static final List<({RegExp regex, String lang})> _trainerSendOutPatterns = [
    (
      regex: RegExp(
        r'(?:^|[\n.!！]\s*)(?!\s*(?:du|ihr)\b)[^\n\r!！]+?\s+schick(?:t|en)\s+([^\n\r!！]+?)(?:\s+in\s+den\s+kampf)?(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    (
      regex: RegExp(
        r'(?:^|[\n.!！]\s*)(?!\s*(?:du|ihr)\b)[^\n\r!！]+?\s+(?:möchte|will)\s+([^\n\r!！]+?)\s+einsetzen(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    (
      regex: RegExp(
        r'(?:^|[\n.!！]\s*)(?!\s*you\b)[^\n\r!！]+?\s+(?:sent|sends)\s+out\s+([^\n\r!！]+?)(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'en',
    ),
    (
      regex: RegExp(
        r'(?:^|[\n.!！]\s*)(?!\s*you\b)[^\n\r!！]+?\s+is\s+about\s+to\s+(?:send\s+in|use)\s+([^\n\r!！]+?)(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'en',
    ),
    (
      regex: RegExp(
        r'(?:^|[\n.!！]\s*)(?!\s*(?:tu|vous)\b)[^\n\r!！]+?\s+(?:envoie|envoient|va\s+envoyer)\s+([^\n\r!！]+?)(?:\s*[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'fr',
    ),
    (
      regex: RegExp(
        r'(?:^|[\n.!！]\s*)¡?(?!\s*(?:tú|vosotros)\b)[^\n\r!！]+?\s+(?:sacó|envió|va\s+a\s+sacar)\s+a\s+([^\n\r!！]+?)(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'es',
    ),
    (
      regex: RegExp(
        r'(?:^|[\n.!！]\s*)(?!\s*(?:tu|voi)\b)[^\n\r!！]+?\s+(?:manda|sta\s+per\s+mandare)\s+in\s+campo\s+([^\n\r!！]+?)(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'it',
    ),
    (
      regex: RegExp(
        r'[^\n\r!！]+?は\s*([^\n\r!！]+?)を\s*(?:くりだした|繰り出した|くりだそうとしている)(?:[!！。.]|$)',
      ),
      lang: 'ja',
    ),
    (
      regex: RegExp(
        r'[^\n\r!！]+?(?:은|는)\s*([^\n\r!！]+?)(?:을\(를\)|을|를)\s*내보(?:냈다|내려)(?:[!！。.]|$)',
      ),
      lang: 'ko',
    ),
    (
      regex: RegExp(
        r'[^\n\r!！]+?(?:派出了|即将派出)\s*([^\n\r!！]+?)(?:[!！。.]|$)',
      ),
      lang: 'zh-Hans',
    ),
    (
      regex: RegExp(
        r'[^\n\r!！]+?(?:派出了|即將派出)\s*([^\n\r!！]+?)(?:[!！。.]|$)',
      ),
      lang: 'zh-Hant',
    ),
  ];

  // Trade Patterns across all 9 franchise languages (checked BEFORE gift)
  static final List<({RegExp regex, String lang})> _tradePatterns = [
    (
      regex: RegExp(
        r'Kümmere\s+dich\s+gut\s+um\s+([^\n\r!！]+?)(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    (
      regex: RegExp(
        r'Im\s+Tausch(?:\s+gegen\s+[^\n\r!！]+?)?\s+(?:erhältst|bekommst)\s+du\s+(?:ein\s+|eine\s+)?([^\n\r!！]+?)(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)\s+wurde(?:\s+gegen\s+[^\n\r!！]+?)?\s+getauscht(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    (
      regex: RegExp(
        r'Take\s+good\s+care\s+of\s+([^\n\r!！]+?)(?:[!！]|(?<!\b(?:Mr|Ms|Jr|St|Dr|M))\.(?=\s|$)|$)',
        caseSensitive: false,
      ),
      lang: 'en',
    ),
    (
      regex: RegExp(
        r'(?:Received|Obtained)\s+(?:an?\s+)?([^\n\r!！]+?)\s+in\s+a\s+trade(?:[!！]|(?<!\b(?:Mr|Ms|Jr|St|Dr|M))\.(?=\s|$)|$)',
        caseSensitive: false,
      ),
      lang: 'en',
    ),
    (
      regex: RegExp(
        r'traded\s+[^\n\r!！]+?\s+for\s+(?:an?\s+)?([^\n\r!！]+?)(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'en',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)\s+was\s+traded(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'en',
    ),
    (
      regex: RegExp(
        r'Prends\s+bien\s+soin\s+de\s+([^\n\r!！]+?)(?:\s*[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'fr',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)\s+a\s+été\s+échangé(?:e)?(?:\s*[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'fr',
    ),
    (
      regex: RegExp(
        r'¡?Cuida\s+bien\s+de\s+([^\n\r!！]+?)(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'es',
    ),
    (
      regex: RegExp(
        r'¡?([^\n\r!！]+?)\s+ha\s+sido\s+intercambiado(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'es',
    ),
    (
      regex: RegExp(
        r'Prenditi\s+cura\s+di\s+([^\n\r!！]+?)(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'it',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)\s+è\s+stato\s+scambiato(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'it',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)を\s*かわいがってあげてね(?:[!！。.]|$)',
      ),
      lang: 'ja',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)が\s*やってきた(?:[!！。.]|$)',
      ),
      lang: 'ja',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)(?:을\(를\)|을|를)\s*잘\s*부탁해(?:[!！。.]|$)',
      ),
      lang: 'ko',
    ),
    (
      regex: RegExp(
        r'请好好照顾\s*([^\n\r!！]+?)(?:[!！。.]|$)',
      ),
      lang: 'zh-Hans',
    ),
    (
      regex: RegExp(
        r'請好好照顧\s*([^\n\r!！]+?)(?:[!！。.]|$)',
      ),
      lang: 'zh-Hant',
    ),
  ];

  // Gift / Received Patterns across all 9 franchise languages
  static final List<({RegExp regex, String lang})> _giftPatterns = [
    (
      regex: RegExp(
        r'(?:Du\s+hast|Ihr\s+habt)\s+(?:ein\s+|eine\s+)?([^\n\r!！]+?)\s+erhalten(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    (
      regex: RegExp(
        r'[^\n\r!！]+?\s+(?:erhält|bekommt)\s+(?:ein\s+|eine\s+)?([^\n\r!！]+?)(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    (
      regex: RegExp(
        r'(?:Ein\s+|Eine\s+)?([^\n\r!！]+?)\s+wurde\s+erhalten(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    (
      regex: RegExp(
        r'(?:You|[^\n\r!！]+?)\s+(?:received|obtained)\s+(?:an?\s+)?([^\n\r!！]+?)(?:[!！]|(?<!\b(?:Mr|Ms|Jr|St|Dr|M))\.(?=\s|$)|$)',
        caseSensitive: false,
      ),
      lang: 'en',
    ),
    (
      regex: RegExp(
        r'(?:Vous\s+avez\s+reçu|Tu\s+as\s+reçu|[^\n\r!！]+?\s+(?:reçoit|recevez|a\s+reçu))\s+(?:un\s+|une\s+)?([^\n\r!！]+?)(?:\s*[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'fr',
    ),
    (
      regex: RegExp(
        r'¡?(?:Has\s+recibido|[^\n\r!！]+?\s+recibió)\s+(?:a\s+|un\s+|una\s+)?([^\n\r!！]+?)(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'es',
    ),
    (
      regex: RegExp(
        r'(?:Hai\s+ricevuto|[^\n\r!！]+?\s+riceve)\s+(?:un\s+|una\s+)?([^\n\r!！]+?)(?:[!！.]|$)',
        caseSensitive: false,
      ),
      lang: 'it',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)を\s*(?:もらった|手に入れた)(?:[!！。.]|$)',
      ),
      lang: 'ja',
    ),
    (
      regex: RegExp(
        r'([^\n\r!！]+?)(?:을\(를\)|을|를)\s*받았다(?:[!！。.]|$)',
      ),
      lang: 'ko',
    ),
    (
      regex: RegExp(
        r'(?:获得了|得到了)\s*([^\n\r!！]+?)(?:[!！。.]|$)',
      ),
      lang: 'zh-Hans',
    ),
    (
      regex: RegExp(
        r'(?:獲得了|得到了)\s*([^\n\r!！]+?)(?:[!！。.]|$)',
      ),
      lang: 'zh-Hant',
    ),
  ];

  // Encounter Patterns: returns (pokemonName, lang)
  static final List<({RegExp regex, String lang})> _encounterPatterns = [
    // German
    (
      regex: RegExp(
        r'(?:Ein\s+)?wildes?\s+([^\n\r!！]+?)\s+(?:erscheint|taucht auf|greift an)[!！]?',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    // English
    (
      regex: RegExp(
        r'Wild\s+([^\n\r!！]+?)\s+appeared[!！]?',
        caseSensitive: false,
      ),
      lang: 'en',
    ),
    // French
    (
      regex: RegExp(
        r'(?:Un|Une)\s+([^\n\r!！]+?)\s+sauvage\s+apparaît\s*[!！]?',
        caseSensitive: false,
      ),
      lang: 'fr',
    ),
    // Spanish
    (
      regex: RegExp(
        r'¡?(?:Un|Una)\s+([^\n\r!！]+?)\s+salvaje\s+apareció[!！]?',
        caseSensitive: false,
      ),
      lang: 'es',
    ),
    // Italian
    (
      regex: RegExp(
        r'(?:È\s+apparso\s+un|Appare\s+un)\s+([^\n\r!！]+?)\s+selvatico[!！]?',
        caseSensitive: false,
      ),
      lang: 'it',
    ),
    // Japanese
    (
      regex: RegExp(
        r'やせいの\s*([^\n\r!！]+?)が\s*とびだしてきた[!！]?',
      ),
      lang: 'ja',
    ),
    // Korean
    (
      regex: RegExp(
        r'야생의\s*([^\n\r!！]+?)(?:이\(가\)|이|가)\s*나타났다[!！]?',
      ),
      lang: 'ko',
    ),
    // Simplified Chinese
    (
      regex: RegExp(
        r'野生的\s*([^\n\r!！]+?)\s*出现了[!！]?',
      ),
      lang: 'zh-Hans',
    ),
    // Traditional Chinese
    (
      regex: RegExp(
        r'野生的\s*([^\n\r!！]+?)\s*出現了[!！]?',
      ),
      lang: 'zh-Hant',
    ),
  ];

  static final List<({RegExp regex, String lang})> _multiEncounterPatterns = [
    // German: Double grass / Double battle / Horde / Outbreak across Gen 3-9
    (
      regex: RegExp(
        r'Ein\s+wildes?\s+([^\n\r!！]+?)\s+und\s+(?:ein\s+)?(?:wildes?\s+)?([^\n\r!！]+?)\s+(?:erscheint|erscheinen|greifen\s+an|tauchen\s+auf|sind\s+aufgetaucht)[!！]?',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    (
      regex: RegExp(
        r'(?:Eine\s+(?:Gruppe|Horde)\s+wilder|Wilde)\s+([^\n\r!！]+?)\s+(?:erscheint|erscheinen|greift\s+an|greifen\s+an|taucht\s+auf|tauchen\s+auf)[!！]?',
        caseSensitive: false,
      ),
      lang: 'de',
    ),
    // English: Double / Horde / SOS across Gen 3-9
    (
      regex: RegExp(
        r'(?:A\s+)?wild\s+([^\n\r!！]+?)\s+and\s+(?:a\s+)?(?:wild\s+)?([^\n\r!！]+?)\s+(?:appeared|attacked)[!！]?',
        caseSensitive: false,
      ),
      lang: 'en',
    ),
    (
      regex: RegExp(
        r'A\s+(?:horde|pack)\s+of\s+wild\s+([^\n\r!！]+?)\s+appeared[!！]?',
        caseSensitive: false,
      ),
      lang: 'en',
    ),
    // French
    (
      regex: RegExp(
        r'(?:Un|Une)\s+([^\n\r!！]+?)\s+et\s+(?:un|une)\s+([^\n\r!！]+?)\s+sauvages?\s+apparaissent\s*[!！]?|Une\s+horde\s+de\s+([^\n\r!！]+?)\s+sauvages\s+apparaît\s*[!！]?',
        caseSensitive: false,
      ),
      lang: 'fr',
    ),
    // Spanish
    (
      regex: RegExp(
        r'¡?(?:Un|Una)\s+([^\n\r!！]+?)\s+y\s+(?:un|una)\s+([^\n\r!！]+?)\s+salvajes\s+aparecieron[!！]?|¡?Una\s+horda\s+de\s+([^\n\r!！]+?)\s+salvajes\s+apareció[!！]?',
        caseSensitive: false,
      ),
      lang: 'es',
    ),
    // Italian
    (
      regex: RegExp(
        r'(?:Un|Una)\s+([^\n\r!！]+?)\s+e\s+(?:un|una)\s+([^\n\r!！]+?)\s+selvatici\s+appaiono[!！]?|Un\s+gruppo\s+di\s+([^\n\r!！]+?)\s+selvatici\s+è\s+apparso[!！]?',
        caseSensitive: false,
      ),
      lang: 'it',
    ),
    // Japanese
    (
      regex: RegExp(
        r'やせいの\s*([^\n\r!！]+?)と\s*([^\n\r!！]+?)が\s*とびだしてきた[!！]?',
      ),
      lang: 'ja',
    ),
    // Korean
    (
      regex: RegExp(
        r'야생의\s*([^\n\r!！]+?)(?:와|과)\s*([^\n\r!！]+?)(?:이|가)\s*나타났다[!！]?',
      ),
      lang: 'ko',
    ),
    // Chinese (Simplified & Traditional)
    (
      regex: RegExp(
        r'野生的\s*([^\n\r!！]+?)[和与與]\s*([^\n\r!！]+?)\s*(?:出现了|出現了)[!！]?',
      ),
      lang: 'zh-Hans',
    ),
  ];

  List<({
    String id,
    RegExp regex,
    ScannerEventType eventType,
    bool hasPokemonPlaceholder,
  })> _compiledCustomPatterns = const [];

  OcrDetectionEngine({List<CustomOcrPattern> customPatterns = const []}) {
    updateCustomPatterns(customPatterns);
  }

  /// Replaces the active custom OCR pattern list and compiles regexes once.
  void updateCustomPatterns(List<CustomOcrPattern> patterns) {
    final compiled = <({
      String id,
      RegExp regex,
      ScannerEventType eventType,
      bool hasPokemonPlaceholder,
    })>[];
    for (final p in patterns) {
      if (!p.enabled) continue;
      final regex = _compileCustomTemplate(
        p.template,
        allowLiteralWithoutPlaceholder:
            p.eventType == ScannerEventType.softReset ||
            p.eventType == ScannerEventType.customReset ||
            p.eventType == ScannerEventType.eggHatched ||
            p.eventType == ScannerEventType.encounter,
      );
      if (regex != null) {
        compiled.add((
          id: p.id,
          regex: regex,
          eventType: p.eventType,
          hasPokemonPlaceholder: p.template.contains('{pokemon}'),
        ));
      }
    }
    _compiledCustomPatterns = List.unmodifiable(compiled);
  }

  static RegExp? _compileCustomTemplate(
    String rawTemplate, {
    bool allowLiteralWithoutPlaceholder = false,
  }) {
    final template = rawTemplate.trim();
    if (template.isEmpty) return null;
    final hasPlaceholder = template.contains('{pokemon}');
    if (!hasPlaceholder && !allowLiteralWithoutPlaceholder) return null;

    final endsWithPokemon = hasPlaceholder && template.endsWith('{pokemon}');
    final buffer = StringBuffer();
    int idx = 0;
    while (idx < template.length) {
      if (template.startsWith('{pokemon}', idx)) {
        final atEnd = endsWithPokemon && idx + 9 == template.length;
        buffer.write(atEnd ? r'([^\n\r!?]+?)\s*[!?.]*$' : r'([^\n\r!?]+?)');
        idx += 9;
      } else if (template[idx] == '*') {
        buffer.write(r'.*?');
        idx += 1;
      } else {
        buffer.write(RegExp.escape(template[idx]));
        idx += 1;
      }
    }
    return RegExp(buffer.toString(), caseSensitive: false);
  }

  /// Classifies whether [rawText] indicates a trainer battle challenge dialogue
  /// (e.g. "Teenager Joey möchte kämpfen!" / "Youngster Joey wants to battle!").
  bool detectTrainerChallengeCue(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return false;
    return _trainerChallengeCuePattern.hasMatch(trimmed);
  }

  /// Classifies whether [rawText] indicates an ongoing battle command menu
  /// or an explicit battle-end message (fled / defeated / fainted) for the
  /// single-screen battle-state deduplication tracker.
  BattleCue detectBattleCue(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return BattleCue.none;
    if (_battleEndCuePattern.hasMatch(trimmed)) {
      return BattleCue.battleEnded;
    }
    if (_battlePromptPattern.hasMatch(trimmed)) {
      return BattleCue.battleMenu;
    }
    return BattleCue.none;
  }

  /// Returns `true` when [rawText] indicates a single Pokémon fainting (e.g. "Wildes Flampion wurde besiegt!")
  /// rather than a full battle termination (fleeing, trainer victory, blackout).
  bool isSingleFaintCue(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return false;
    if (_fullBattleEndCuePattern.hasMatch(trimmed)) return false;
    return extractFaintedPokemonName(trimmed) != null;
  }

  /// Extracts the Pokémon name from a single-faint message, or returns `null` if none matches.
  String? extractFaintedPokemonName(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty || _fullBattleEndCuePattern.hasMatch(trimmed)) {
      return null;
    }
    final lines = trimmed
        .split(RegExp(r'[\r\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final candidates = <String>[
      if (lines.length > 1) lines.join(' '),
      ...lines,
    ];
    for (final candidate in candidates) {
      for (final pattern in _singleFaintCuePatterns) {
        final match = pattern.firstMatch(candidate);
        if (match == null) continue;
        var rawName = _extractFirstGroup(match).trim();
        rawName = rawName.replaceFirst(
          RegExp(
            r"^(?:(?:ein\s+)?wildes?|gegnerisches?|gegner\.?|(?:a\s+|the\s+)?(?:wild|foe(?:'s)?))\s+",
            caseSensitive: false,
          ),
          '',
        );
        final cleaned = _cleanName(rawName);
        if (cleaned.isNotEmpty && !_isInvalidCandidate(cleaned)) {
          return cleaned;
        }
      }
    }
    return null;
  }

  /// Classifies whether [rawText] indicates an egg-hatching prompt ("Oh?") or completion.
  EggHatchCue detectEggHatchCue(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return EggHatchCue.none;
    for (final ep in _eggHatchPatterns) {
      if (ep.regex.hasMatch(trimmed)) {
        return EggHatchCue.hatched;
      }
    }
    for (final line in trimmed.split(RegExp(r'[\r\n]+'))) {
      final lineTrimmed = line.trim();
      if (lineTrimmed.isNotEmpty && _eggPromptCuePattern.hasMatch(lineTrimmed)) {
        return EggHatchCue.ohPrompt;
      }
    }
    return EggHatchCue.none;
  }

  /// Classifies whether [rawText] indicates a soft-reset / title-screen cue or custom reset rule.
  ResetCue detectResetCue(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return ResetCue.none;
    for (final cp in _compiledCustomPatterns) {
      if (cp.id.startsWith('shiny_hunt:') || cp.id.startsWith('shiny_base:')) {
        continue;
      }
      if ((cp.eventType == ScannerEventType.customReset ||
              cp.eventType == ScannerEventType.softReset) &&
          cp.regex.hasMatch(trimmed)) {
        return ResetCue.customReset;
      }
    }
    for (final line in trimmed.split(RegExp(r'[\r\n]+'))) {
      final lineTrimmed = line.trim();
      if (lineTrimmed.isNotEmpty && _softResetCuePattern.hasMatch(lineTrimmed)) {
        return ResetCue.titleOrContinue;
      }
    }
    return ResetCue.none;
  }

  /// Parses [rawText] into an [OcrParseResult], or returns `null` if the text contains no valid game events.
  OcrParseResult? parse(
    String rawText, {
    OcrScanRole role = OcrScanRole.dialogueAndCatch,
    bool Function(String patternId)? customPatternFilter,
  }) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return null;

    // Split text into lines, strip PKScope HUD/emulator chrome & noise lines,
    // and add a joined dialogue view so multi-line DS boxes match cleanly.
    final lines = trimmed
        .split(RegExp(r'[\r\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final filteredLines = lines.where((l) {
      if (_emulatorChromePattern.hasMatch(l) ||
          _battlePromptPattern.hasMatch(l) ||
          _nicknamePromptPattern.hasMatch(l)) {
        return false;
      }
      if (role == OcrScanRole.enemyHudFocusOnly) {
        return !_hudUiChromePattern.hasMatch(l);
      }
      return !_uiOrCounterPattern.hasMatch(l) && !_noisePattern.hasMatch(l);
    }).toList();
    if (filteredLines.isEmpty) return null;

    // Evaluate shiny/alpha/gender markers only on filtered game text so emulator
    // title bars or ROM filenames containing "Shiny" never trigger false positives.
    final filteredJoined = filteredLines.join('\n');
    final isShiny = _shinyPattern.hasMatch(filteredJoined);
    final isAlpha = _alphaPattern.hasMatch(filteredJoined);

    String? gender;
    if (_genderMalePattern.hasMatch(filteredJoined)) {
      gender = 'male';
    } else if (_genderFemalePattern.hasMatch(filteredJoined)) {
      gender = 'female';
    }

    final globalFormHint = _extractFormHint(
      filteredJoined,
      includeAmbiguous: false,
    );

    // Dedicated enemy HUD focus role (Zone B): never emit caught/evolved, allow multi-enemy names.
    if (role == OcrScanRole.enemyHudFocusOnly) {
      final hudNames = <String>[];
      final hudFormHints = <String?>[];
      final hudFormHintsByName = <String, String>{};
      for (final rawLine in filteredLines) {
        final rawStripped = _stripHudMetadataRaw(rawLine);
        final cleanedLine = _cleanName(rawStripped);
        if (cleanedLine.isEmpty || _isInvalidCandidate(cleanedLine)) continue;
        final allowAmbiguous = !_ambiguousFormBattleNoisePattern.hasMatch(rawLine);
        final subParts = rawStripped.split(RegExp(r'\s{2,}|[·|,/]+'));
        for (final rawPart in subParts) {
          final partHint = _extractFormHint(
            rawPart,
            includeAmbiguous: allowAmbiguous,
          );
          final part = _cleanName(rawPart);
          if (part.isEmpty || _isInvalidCandidate(part)) continue;
          if (part.length >= (_cjkPattern.hasMatch(part) ? 2 : 3)) {
            hudNames.add(part);
            hudFormHints.add(partHint);
            if (partHint != null) {
              hudFormHintsByName[part.toLowerCase()] = partHint;
            }
          }
        }
      }
      final joinedHud = _stripFormTokens(filteredLines.join(' ').trim());
      final meaningfulTokens = joinedHud
          .split(RegExp(r'\s+'))
          .map((t) => t.replaceAll(RegExp(r'''[!?,.:;"'`’•·_«»‹›\[\]\(\)]+'''), ''))
          .where(
            (t) =>
                t.length >= (_cjkPattern.hasMatch(t) ? 2 : 3) &&
                _letterPattern.hasMatch(t) &&
                !_stopWordCandidatePattern.hasMatch(t) &&
                !_pureExclamationTriggerPattern.hasMatch(t),
          );
      if (joinedHud.isEmpty || (meaningfulTokens.isEmpty && hudNames.isEmpty)) {
        return null;
      }
      String? hudFormHint;
      if (hudNames.length == 1) {
        hudFormHint = hudFormHintsByName[hudNames.first.toLowerCase()] ??
            globalFormHint;
      } else if (hudFormHintsByName.isEmpty) {
        hudFormHint = globalFormHint;
      }
      return OcrParseResult(
        type: ScannerEventType.encounter,
        extractedPokemonName: joinedHud,
        extractedPokemonNames: List.unmodifiable(hudNames),
        extractedPokemonFormHints: List.unmodifiable(hudFormHints),
        detectedLanguage: null,
        isShiny: isShiny,
        gender: gender,
        isAlpha: isAlpha,
        confidence: 0.85,
        isSmartSearchFallback: true,
        isMultiEncounter: true,
        formHint: hudFormHint,
        formHintsByName: Map.unmodifiable(hudFormHintsByName),
      );
    }

    final candidates = <String>[
      if (filteredLines.length > 1) filteredLines.join(' '),
      ...filteredLines,
    ];

    for (final lineTrimmed in candidates) {
      // Reject player battle-command / nickname prompts even when split across lines
      if (_battlePromptPattern.hasMatch(lineTrimmed) ||
          _nicknamePromptPattern.hasMatch(lineTrimmed)) {
        continue;
      }

      // Check user custom patterns first (allows explicit overrides per game/ROM)
      for (final cp in _compiledCustomPatterns) {
        if (customPatternFilter != null && !customPatternFilter(cp.id)) {
          continue;
        }
        final match = cp.regex.firstMatch(lineTrimmed);
        if (match != null) {
          if (!cp.hasPokemonPlaceholder) {
            return OcrParseResult(
              type: cp.eventType,
              extractedPokemonName: match.group(0)?.trim() ?? lineTrimmed,
              detectedLanguage: 'custom',
              isShiny: isShiny,
              gender: gender,
              isAlpha: isAlpha,
              confidence: 0.96,
              formHint: globalFormHint,
              matchedCustomPatternId: cp.id,
            );
          }
          if (match.groupCount >= 1) {
            final rawCaptured = match.group(1) ?? '';
            final hint = _extractFormHint(rawCaptured, includeAmbiguous: true) ??
                globalFormHint;
            final name = _cleanName(rawCaptured);
            if (name.isNotEmpty && !_isInvalidCandidate(name)) {
              return OcrParseResult(
                type: cp.eventType,
                extractedPokemonName: name,
                detectedLanguage: 'custom',
                isShiny: isShiny,
                gender: gender,
                isAlpha: isAlpha,
                confidence: 0.96,
                isSmartSearchFallback: name.contains(' '),
                formHint: hint,
                matchedCustomPatternId: cp.id,
              );
            }
          }
        }
      }

      // Check Egg Hatched
      for (final eh in _eggHatchPatterns) {
        final match = eh.regex.firstMatch(lineTrimmed);
        if (match != null) {
          final rawCaptured = _extractFirstGroup(match);
          final hint = _extractFormHint(rawCaptured, includeAmbiguous: true) ??
              globalFormHint;
          final name = _cleanName(rawCaptured);
          if (name.isNotEmpty && !_isInvalidCandidate(name)) {
            return OcrParseResult(
              type: ScannerEventType.eggHatched,
              extractedPokemonName: name,
              detectedLanguage: eh.lang,
              isShiny: isShiny,
              gender: gender,
              isAlpha: isAlpha,
              confidence: 0.95,
              formHint: hint,
            );
          }
        }
      }

      // Check Evolutions first
      for (final ep in _evolutionPatterns) {
        final match = ep.regex.firstMatch(lineTrimmed);
        if (match != null) {
          final (rawPre, rawEvo) = _extractTwoGroups(match);
          final hint = _extractFormHint(rawEvo, includeAmbiguous: true) ??
              globalFormHint;
          final pre = _cleanName(rawPre);
          final evo = _cleanName(rawEvo);
          if (pre.isNotEmpty &&
              evo.isNotEmpty &&
              !_isInvalidCandidate(pre) &&
              !_isInvalidCandidate(evo)) {
            return OcrParseResult(
              type: ScannerEventType.evolved,
              extractedPokemonName: evo,
              extractedPreEvolutionName: pre,
              detectedLanguage: ep.lang,
              isShiny: isShiny,
              gender: gender,
              isAlpha: isAlpha,
              confidence: 0.95,
              formHint: hint,
            );
          }
        }
      }

      // Check Caught
      for (final cp in _caughtPatterns) {
        final match = cp.regex.firstMatch(lineTrimmed);
        if (match != null) {
          final rawCaptured = _extractFirstGroup(match);
          final hint = _extractFormHint(rawCaptured, includeAmbiguous: true) ??
              globalFormHint;
          final name = _cleanName(rawCaptured);
          if (name.isNotEmpty && !_isInvalidCandidate(name)) {
            return OcrParseResult(
              type: ScannerEventType.caught,
              extractedPokemonName: name,
              detectedLanguage: cp.lang,
              isShiny: isShiny,
              gender: gender,
              isAlpha: isAlpha,
              confidence: 0.95,
              formHint: hint,
            );
          }
        }
      }

      // Check Trade (before Gift so "received in a trade" resolves to trade)
      for (final tp in _tradePatterns) {
        final match = tp.regex.firstMatch(lineTrimmed);
        if (match != null) {
          final rawCaptured = _extractFirstGroup(match);
          final hint = _extractFormHint(rawCaptured, includeAmbiguous: true) ??
              globalFormHint;
          final name = _cleanName(rawCaptured);
          if (name.isNotEmpty && !_isInvalidCandidate(name)) {
            return OcrParseResult(
              type: ScannerEventType.trade,
              extractedPokemonName: name,
              detectedLanguage: tp.lang,
              isShiny: isShiny,
              gender: gender,
              isAlpha: isAlpha,
              confidence: 0.94,
              formHint: hint,
            );
          }
        }
      }

      // Check Gift / Received
      for (final gp in _giftPatterns) {
        final match = gp.regex.firstMatch(lineTrimmed);
        if (match != null) {
          final rawCaptured = _extractFirstGroup(match);
          final hint = _extractFormHint(rawCaptured, includeAmbiguous: true) ??
              globalFormHint;
          final name = _cleanName(rawCaptured);
          if (name.isNotEmpty && !_isInvalidCandidate(name)) {
            return OcrParseResult(
              type: ScannerEventType.gift,
              extractedPokemonName: name,
              detectedLanguage: gp.lang,
              isShiny: isShiny,
              gender: gender,
              isAlpha: isAlpha,
              confidence: 0.93,
              formHint: hint,
            );
          }
        }
      }

      // Check Multi Trainer Send-Out (Double battle)
      for (final mt in _multiTrainerSendOutPatterns) {
        final match = mt.regex.firstMatch(lineTrimmed);
        if (match != null) {
          final groups = <String>[];
          for (int g = 1; g <= match.groupCount; g++) {
            final grp = match.group(g);
            if (grp != null && grp.trim().isNotEmpty) {
              groups.add(grp);
            }
          }
          final parsed = _splitMultiPokemonNamesWithHints(groups);
          final names = parsed.names;
          final hints = parsed.formHintsByName;
          if (names.isNotEmpty) {
            final singleHint = names.length == 1
                ? (hints[names.first.toLowerCase()] ?? globalFormHint)
                : (hints.isEmpty ? globalFormHint : null);
            return OcrParseResult(
              type: ScannerEventType.trainerBattle,
              extractedPokemonName: names.first,
              extractedPokemonNames: names,
              extractedPokemonFormHints: parsed.formHints,
              detectedLanguage: mt.lang,
              isShiny: isShiny,
              gender: gender,
              isAlpha: isAlpha,
              confidence: 0.92,
              isMultiEncounter: true,
              formHint: singleHint,
              formHintsByName: hints,
            );
          }
        }
      }

      // Check Single Trainer Send-Out
      for (final ts in _trainerSendOutPatterns) {
        final match = ts.regex.firstMatch(lineTrimmed);
        if (match != null) {
          final rawCaptured = _extractFirstGroup(match);
          final hint = _extractFormHint(rawCaptured, includeAmbiguous: true) ??
              globalFormHint;
          final name = _cleanName(rawCaptured);
          if (name.isNotEmpty && !_isInvalidCandidate(name)) {
            return OcrParseResult(
              type: ScannerEventType.trainerBattle,
              extractedPokemonName: name,
              detectedLanguage: ts.lang,
              isShiny: isShiny,
              gender: gender,
              isAlpha: isAlpha,
              confidence: 0.92,
              formHint: hint,
            );
          }
        }
      }

      // Check Multi-Encounter / Horde / Double Battle BEFORE single-encounter patterns
      for (final me in _multiEncounterPatterns) {
        final match = me.regex.firstMatch(lineTrimmed);
        if (match != null) {
          final groups = <String>[];
          for (int g = 1; g <= match.groupCount; g++) {
            final grp = match.group(g);
            if (grp != null && grp.trim().isNotEmpty) {
              groups.add(grp);
            }
          }
          final parsed = _splitMultiPokemonNamesWithHints(groups);
          final names = parsed.names;
          final hints = parsed.formHintsByName;
          if (names.isNotEmpty) {
            final singleHint = names.length == 1
                ? (hints[names.first.toLowerCase()] ?? globalFormHint)
                : (hints.isEmpty ? globalFormHint : null);
            return OcrParseResult(
              type: ScannerEventType.encounter,
              extractedPokemonName: names.first,
              extractedPokemonNames: names,
              extractedPokemonFormHints: parsed.formHints,
              detectedLanguage: me.lang,
              isShiny: isShiny,
              gender: gender,
              isAlpha: isAlpha,
              confidence: 0.92,
              isMultiEncounter: true,
              formHint: singleHint,
              formHintsByName: hints,
            );
          }
        }
      }

      // Check Single Encounter
      for (final ec in _encounterPatterns) {
        final match = ec.regex.firstMatch(lineTrimmed);
        if (match != null) {
          final rawCaptured = _extractFirstGroup(match);
          final hint = _extractFormHint(rawCaptured, includeAmbiguous: true) ??
              globalFormHint;
          final name = _cleanName(rawCaptured);
          if (name.isNotEmpty && !_isInvalidCandidate(name)) {
            return OcrParseResult(
              type: ScannerEventType.encounter,
              extractedPokemonName: name,
              detectedLanguage: ec.lang,
              isShiny: isShiny,
              gender: gender,
              isAlpha: isAlpha,
              confidence: 0.90,
              formHint: hint,
            );
          }
        }
      }
    }

    // Smart-Search Context Fallback: when DS pixel fonts garble dialogue verbs
    // (e.g. "Klasse!\nZr-rrokex wrde aefar«t!"), retain non-chrome dialogue tokens
    // so PokemonFuzzyMatcher.matchTokensFromLine can resolve the Pokémon.
    final dialogueText = filteredLines.join(' ');
    if (_battlePromptPattern.hasMatch(dialogueText) ||
        _battlePromptPattern.hasMatch(trimmed) ||
        _nicknamePromptPattern.hasMatch(dialogueText) ||
        _nicknamePromptPattern.hasMatch(trimmed)) {
      return null;
    }
    final isCatchContext = _smartCatchContextPattern.hasMatch(dialogueText);
    final isEncounterContext =
        !isCatchContext && _smartEncounterContextPattern.hasMatch(dialogueText);

    if (isCatchContext || isEncounterContext) {
      final candidateLines = filteredLines
          .where((l) => !_pureExclamationTriggerPattern.hasMatch(l))
          .toList();
      final candidateText = (candidateLines.isNotEmpty
              ? candidateLines.join(' ')
              : dialogueText)
          .trim();
      final meaningfulTokens = candidateText
          .split(RegExp(r'\s+'))
          .map((t) => t.replaceAll(RegExp(r'''[!?,.:;"'`’•·_«»‹›\[\]\(\)]+'''), ''))
          .where(
            (t) =>
                t.length >= (_cjkPattern.hasMatch(t) ? 2 : 3) &&
                _letterPattern.hasMatch(t) &&
                !_stopWordCandidatePattern.hasMatch(t) &&
                !_pureExclamationTriggerPattern.hasMatch(t) &&
                !OcrNoiseStopWords.all.contains(t.toLowerCase()),
          );
      if (candidateText.isNotEmpty && meaningfulTokens.isNotEmpty) {
        final hasMultiCue = isEncounterContext &&
            RegExp(
              r'(?:\b(?:und|and|et|y|e|horde|gruppe|pack)\b|[&,と과和与與])',
              caseSensitive: false,
            ).hasMatch(candidateText);
        return OcrParseResult(
          type: isCatchContext
              ? ScannerEventType.caught
              : ScannerEventType.encounter,
          extractedPokemonName: _stripFormTokens(candidateText),
          detectedLanguage: null,
          isShiny: isShiny,
          gender: gender,
          isAlpha: isAlpha,
          confidence: 0.78,
          isSmartSearchFallback: true,
          isMultiEncounter: hasMultiCue,
          formHint: globalFormHint,
        );
      }
    }

    return null;
  }

  bool _isNoise(String text) {
    if (text.trim().isEmpty) return true;
    return _noisePattern.hasMatch(text) || _uiOrCounterPattern.hasMatch(text);
  }

  static final RegExp _stopWordCandidatePattern = RegExp(
    r'^(?:wurde|worden|was|were|been|ist|est|ein|eine|einer|der|die|das|the|you|du|es)$',
    caseSensitive: false,
  );

  bool _isInvalidCandidate(String candidate) {
    final trimmed = candidate.trim();
    if (_isNoise(trimmed)) return true;
    final lower = trimmed.toLowerCase();
    if (_stopWordCandidatePattern.hasMatch(trimmed) ||
        OcrNoiseStopWords.all.contains(lower)) {
      return true;
    }
    // Reject purely numeric / symbol garbage like "1487"
    if (!_letterPattern.hasMatch(trimmed)) return true;
    return false;
  }

  String _extractFirstGroup(RegExpMatch match) {
    for (int g = 1; g <= match.groupCount; g++) {
      final value = match.group(g);
      if (value != null && value.trim().isNotEmpty) {
        return value;
      }
    }
    return '';
  }

  (String, String) _extractTwoGroups(RegExpMatch match) {
    final nonNull = <String>[];
    for (int g = 1; g <= match.groupCount; g++) {
      final value = match.group(g);
      if (value != null && value.trim().isNotEmpty) {
        nonNull.add(value);
      }
    }
    if (nonNull.length >= 2) {
      return (nonNull[0], nonNull[1]);
    }
    return ('', '');
  }

  String _cleanName(String raw) {
    var s = raw.trim();
    // Strip common surrounding noise / quotes / punctuation
    s = s.replaceAll(RegExp(r'^["\s¡!！]+|["\s!！]+$'), '');
    // Strip standalone leading indefinite articles (e.g. "ein Glumanda", "a Charmander")
    final withoutArticle = s.replaceFirst(
      RegExp(r'^(?:ein|eine|un|une|una|a|an)\s+', caseSensitive: false),
      '',
    );
    if (withoutArticle.trim().isNotEmpty) {
      s = withoutArticle.trim();
    }
    // Strip tags like (Männlich), (Weiblich), (Shiny), (schillernd), ♂, ♀, ✨, Alpha, Elite
    s = s.replaceAll(
      RegExp(
        r'[\(\[](?:männlich|weiblich|male|female|shiny|schillernd|chromatique|variocolor|cromatico|alpha|elite|baron|alfa)[\)\]]',
        caseSensitive: false,
      ),
      '',
    );
    s = s.replaceAll(RegExp(r'[♂♀✨*]'), '');
    s = s.replaceAll(
      RegExp(
        r'\b(?:shiny|schillernd|chromatique|variocolor|cromatico|alpha|elite|baron|alfa)\b',
        caseSensitive: false,
      ),
      '',
    );
    s = s.replaceAll(
      RegExp(r'(?:いろちがい|色違い|이로치|异色|異色|オヤブン|우두머리|头目|頭目)'),
      '',
    );
    s = _stripFormTokens(s);
    return s.trim();
  }

  static final RegExp _ambiguousFormBattleNoisePattern = RegExp(
    r'\b(?:ball|steigt|sinkt|rose|fell|setzt|used)\b',
    caseSensitive: false,
  );

  /// Globally safe form prefixes/suffixes (regional, Mega, Primal, G-Max).
  static final List<({RegExp pattern, String hint})> _globalFormHintRules = [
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
  static final List<({RegExp pattern, String hint})> _nameScopedFormHintRules = [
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

  static final RegExp _stripFormTokensPattern = RegExp(
    r"(?:^(?:alolan?|galarian|hisuian|paldean|alola|galar|hisui|paldea|mega|proto|primal|gigadynamax|gigantamax|g-?max|hitze|wasch|frost|wirbel|schneid|heat|wash|fan|mow|angriff|attack|verteidigung|defense|initiative|speed|zwielicht|dusk|mitternacht|midnight|tag|midday)[-\s]+|(?:\s+(?:d['’]\s*|de\s+|di\s+)(?:alola|galar|hisui|paldea)|\s+(?:x|y|hitze|heat|wasch|wash|frost|wirbel|fan|mow|angriff|attack|verteidigung|defense|initiative|speed|zwielicht|dusk|mitternacht|midnight|tag|midday))$|(?:アローラ(?:の|\s)*|ガラル(?:の|\s)*|ヒスイ(?:の|\s)*|パルデア(?:の|\s)*|メガ|ゲンシ|キョダイマックス\s*|알로라\s*|가라르\s*|히스이\s*|팔데아\s*|메가\s*|원시\s*|거다이맥스\s*|阿[罗羅]拉\s*|伽勒[尔爾]\s*|洗翠\s*|帕底[亚亞]\s*|超[级級]\s*|原始\s*|超[极極]巨化\s*))",
    caseSensitive: false,
  );

  static String? _extractFormHint(
    String text, {
    bool includeAmbiguous = false,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    for (final rule in _globalFormHintRules) {
      if (rule.pattern.hasMatch(trimmed)) {
        return rule.hint;
      }
    }
    if (includeAmbiguous) {
      for (final rule in _nameScopedFormHintRules) {
        if (rule.pattern.hasMatch(trimmed)) {
          return rule.hint;
        }
      }
    }
    return null;
  }

  static String _stripFormTokens(String input) {
    var out = input.trim();
    for (int i = 0; i < 3; i++) {
      final next = out
          .replaceAll(_stripFormTokensPattern, ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (next == out) break;
      out = next;
    }
    return out;
  }

  ({
    List<String> names,
    List<String?> formHints,
    Map<String, String> formHintsByName,
  }) _splitMultiPokemonNamesWithHints(List<String> rawGroups) {
    final out = <String>[];
    final formHints = <String?>[];
    final hints = <String, String>{};
    for (final group in rawGroups) {
      final parts = group.split(
        RegExp(r'(?:,|\s+(?:und|and|&)\s+)', caseSensitive: false),
      );
      for (final part in parts) {
        final hint = _extractFormHint(
          part,
          includeAmbiguous: !_ambiguousFormBattleNoisePattern.hasMatch(part),
        );
        final cleaned = _cleanName(part);
        if (cleaned.isEmpty || _isInvalidCandidate(cleaned)) continue;
        final key = cleaned.toLowerCase();
        out.add(cleaned);
        formHints.add(hint);
        if (hint != null) {
          hints[key] = hint;
        }
      }
    }
    return (
      names: List.unmodifiable(out),
      formHints: List.unmodifiable(formHints),
      formHintsByName: Map.unmodifiable(hints),
    );
  }

  String _stripHudMetadataRaw(String rawLine) {
    var line = rawLine.trim();
    line = line.replaceAll(RegExp(r'[♂♀✨*]'), ' ');
    line = line.replaceAll(
      RegExp(r'(?:Lv|Lvl|Level)\.?\s*\d*', caseSensitive: false),
      ' ',
    );
    line = line.replaceAll(
      RegExp(r'\b(?:KP|HP)\b\s*\d*(?:/\d+)?', caseSensitive: false),
      ' ',
    );
    line = line.replaceAll(RegExp(r'\b\d+\s*[/\-–:]\s*\d+\b'), ' ');
    line = line.replaceAllMapped(
      RegExp(r'([A-Za-zÀ-ÿ])\s+([01|]+)\s+([A-Za-zÀ-ÿ])'),
      (m) => '${m[1]}${m[2]}${m[3]}',
    );
    line = line.replaceAll(RegExp(r'\b\d+(?:/\d+)?\b'), ' ');
    return line.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
