/// Static multilingual regular expressions and custom-template compiler for
/// [OcrDetectionEngine].
class OcrRegexPatterns {
  const OcrRegexPatterns._();

  static final RegExp noisePattern = RegExp(
    r'\b(?:was\s+soll|soll\s+\S+(?:\s+\S+)?\s+tun|what\s+will|will\s+\S+(?:\s+\S+)?\s+do|spitzname\w*|nickname\w*|beutel|flucht|tasche|speichern|gespeichert|options?|bericht|level\s*\d+|kp\s*\d+|setzt\s+.+\s+ein|used\s+.+|potion|ball)\b',
    caseSensitive: false,
  );

  static final RegExp battlePromptPattern = RegExp(
    r'(?:\b(?:was|wlas|klas|kas)\s+soll\b|\bsoll\s+\S+(?:\s+\S+)?\s+(?:tun|t[l1i][.rn]{1,3}\S*|tt\.rn\S*)\??|\bwhat\s+will\b|\bwill\s+[^\n\r?]+\s+do\??|\b(?:kampf|fight)\b[\s\S]*\b(?:beutel|bag)\b[\s\S]*\b(?:flucht|run)\b)',
    caseSensitive: false,
  );

  static final RegExp nicknamePromptPattern = RegExp(
    r'(?:\bgib\b[^\n\r?]*\bspitzname|\bnickname\b)',
    caseSensitive: false,
  );

  static final RegExp battleEndCuePattern = RegExp(
    r'(?:\berfolgreich\s+geflohen\b|\bentkommen\b|\bgot\s+away\s+safely\b|\bran\s+away\b|\bdu\s+hast\b[\s\S]*\b(?:gewonnen|besiegt)\b|\byou\s+(?:won|defeated)\b|\bin\s+ohnmacht\b|\bblacked\s+out\b|\bwhited\s+out\b|\b(?:wurde\s+besiegt|ging\s+k\.?o\.?|fainted)\b|\best\s+k\.?o\.?|\bse\s+debilit[oó](?:$|[!！.\s])|(?:^|\s)è\s+esausto\b|vous\s+prenez\s+la\s+fuite|escapaste\s+sin\s+problemas|scappato\s+senza\s+problemi|にげきれた|たおれた|도망쳤다|쓰러졌다|逃走了|逃跑了|倒下了|失去了战斗能力|失去了戰鬥能力)',
    caseSensitive: false,
  );

  static final RegExp fullBattleEndCuePattern = RegExp(
    r'(?:\berfolgreich\s+geflohen\b|\bentkommen\b|\bgot\s+away\s+safely\b|\bran\s+away\b|\bdu\s+hast\b[\s\S]*\b(?:gewonnen|besiegt)\b|\byou\s+(?:won|defeated)\b|\bin\s+ohnmacht\b|\bblacked\s+out\b|\bwhited\s+out\b|vous\s+prenez\s+la\s+fuite|escapaste\s+sin\s+problemas|scappato\s+senza\s+problemi|にげきれた|도망쳤다|逃走了|逃跑了)',
    caseSensitive: false,
  );

  static final List<RegExp> singleFaintCuePatterns = [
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

  static final RegExp eggPromptCuePattern = RegExp(
    r'(?:^|[\s"„“])(?:oh\?|nanu\?!*|huh\?|¿eh\?|eh\?|おや[？?]|어라[？?]|咦[？?])(?:$|[\s.!?"„“])',
    caseSensitive: false,
  );

  static final RegExp softResetCuePattern = RegExp(
    r'^\s*(?:weiter|continue|continuer|continuar|continua|press\s+start|neues\s+spiel|new\s+game|spielstand|つづきから|さいしょから|이어하기|继续游戏|繼續遊戲)\s*[!:.▶►]*\s*$',
    caseSensitive: false,
  );

  /// Egg Hatch Patterns across all 9 franchise languages.
  static final List<({RegExp regex, String lang})> eggHatchPatterns = [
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

  static final RegExp uiOrCounterPattern = RegExp(
    r'(?:\b[o0-9]+\s*(?:von|of|/)\s*\d+\b|^\s*[o0-9]+\s+(?:gefangen|caught)\s*$|\b(?:ziel-?pok[eé]dex|live-?ereignisse|aktueller\s+live-?fokus|fehlt\s+im\s+ziel-?dex|scan-?bereich|desktop\s+tracker|ocr\s+aktiv|floating\s+hud)\b)',
    caseSensitive: false,
  );

  static final RegExp hudUiChromePattern = RegExp(
    r'(?:^\s*[o0-9]+\s+(?:gefangen|caught)\s*$|\b(?:ziel-?pok[eé]dex|live-?ereignisse|aktueller\s+live-?fokus|fehlt\s+im\s+ziel-?dex|scan-?bereich|desktop\s+tracker|ocr\s+aktiv|floating\s+hud)\b)',
    caseSensitive: false,
  );

  static final RegExp emulatorChromePattern = RegExp(
    r'(?:\[\s*\d+\s*/\s*\d+\s*[\]\)]?|\b(?:melonds|desmume|mgba|retroarch|citra|azahar|ryujinx|yuzu)\b|\bfile\s+system\b|\bview\s+config\b|\bconfig\s+help\b|^\s*\d+\s+[a-z]{1,2}\s*$|^\s*\d+\s*/\s*\d+\s*$)',
    caseSensitive: false,
  );

  static final RegExp smartCatchContextPattern = RegExp(
    r'(?:\b(?:klasse|klase|klas|super|prima|gotcha|hurra)\s*!|\bw[uü]?r?d[ea]\b|\b(?:gefangen|aefar\S*|gefan\S*|caught|captur\S*)\b)',
    caseSensitive: false,
  );

  static final RegExp smartEncounterContextPattern = RegExp(
    r'(?:\b(?:wildes|wilde|wild)\b|\bersch(?:eint|ien|in)\b|\bappea?r\S*\b|\bsalvaje\b|\bsauvage\b)',
    caseSensitive: false,
  );

  static final RegExp pureExclamationTriggerPattern = RegExp(
    r'^(?:klasse|klase|klas|super|prima|gotcha|hurra|toll)[!.\s]*$',
    caseSensitive: false,
  );

  static final RegExp letterPattern = RegExp(
    r'[A-Za-zÀ-ÿ\u3040-\u30FF\u4E00-\u9FFF\uAC00-\uD7AF]',
  );

  static final RegExp cjkPattern = RegExp(
    r'[\u3040-\u30FF\u4E00-\u9FFF\uAC00-\uD7AF]',
  );

  static final RegExp genderMalePattern = RegExp(
    r'(?:♂|\b(?:männlich|male)\b)',
    caseSensitive: false,
  );

  static final RegExp genderFemalePattern = RegExp(
    r'(?:♀|\b(?:weiblich|female)\b)',
    caseSensitive: false,
  );

  static final RegExp shinyPattern = RegExp(
    r'(?:✨|\b(?:shiny|schillernd|chromatique|variocolor|cromatico)\b|いろちがい|色違い|이로치|异色|異色)',
    caseSensitive: false,
  );

  static final RegExp alphaPattern = RegExp(
    r'(?:\b(?:alpha|elite|herrscher|baron|alfa)\b|オヤブン|우두머리|头目|頭目)',
    caseSensitive: false,
  );

  static final RegExp stopWordCandidatePattern = RegExp(
    r'^(?:wurde|worden|was|were|been|ist|est|ein|eine|einer|der|die|das|the|you|du|es)$',
    caseSensitive: false,
  );

  /// Evolved Patterns: returns (pre, evolved, lang).
  static final List<({RegExp regex, String lang})> evolutionPatterns = [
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

  /// Caught Patterns: returns (pokemonName, lang).
  static final List<({RegExp regex, String lang})> caughtPatterns = [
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

  static final RegExp trainerChallengeCuePattern = RegExp(
    r'(?:möchte\s+kämpfen|fordert\s+dich\b[\s\S]*\bheraus|wants\s+to\s+battle|challenges\s+you|veut\s+se\s+battre|vous\s+défie|quiere\s+luchar|te\s+desafía|vuole\s+lottare|ti\s+sfida|勝負をしかけてきた|승부를\s*걸어왔다|发起了挑战|發起了挑戰)',
    caseSensitive: false,
  );

  /// Double/Multi Trainer Send-Out Patterns across all 9 franchise languages.
  static final List<({RegExp regex, String lang})> multiTrainerSendOutPatterns = [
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

  /// Single Trainer Send-Out Patterns across all 9 franchise languages.
  static final List<({RegExp regex, String lang})> trainerSendOutPatterns = [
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

  /// Trade Patterns across all 9 franchise languages (checked BEFORE gift).
  static final List<({RegExp regex, String lang})> tradePatterns = [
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

  /// Gift / Received Patterns across all 9 franchise languages.
  static final List<({RegExp regex, String lang})> giftPatterns = [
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

  /// Encounter Patterns: returns (pokemonName, lang).
  static final List<({RegExp regex, String lang})> encounterPatterns = [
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

  static final List<({RegExp regex, String lang})> multiEncounterPatterns = [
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

  /// Compiles a user-defined OCR template supporting `{pokemon}` and `*` wildcards.
  static RegExp? compileCustomTemplate(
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
}
