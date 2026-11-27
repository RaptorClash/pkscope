/// Pure-Dart localization helpers and language registry shared by CLI and TUI.
class CoreI18n {
  CoreI18n._();

  static const List<String> supportedAppLanguages = [
    'de',
    'en',
    'fr',
    'es',
    'it',
    'ja',
    'ko',
    'zh-Hans',
    'zh-Hant',
    'pt',
    'nl',
    'pl',
    'ru',
  ];

  static const Set<String> pokemonFranchiseLanguages = {
    'de',
    'en',
    'fr',
    'es',
    'it',
    'ja',
    'ko',
    'zh-Hans',
    'zh-Hant',
  };

  /// Mirrors `LanguageRegistry.resolveEffectivePokemonLanguage` for pure-Dart targets.
  static String resolveEffectivePokemonLanguage(
    String uiLanguage,
    String pokemonLanguage,
  ) {
    if (pokemonLanguage != 'auto' &&
        pokemonFranchiseLanguages.contains(pokemonLanguage)) {
      return pokemonLanguage;
    }
    if (pokemonFranchiseLanguages.contains(uiLanguage)) {
      return uiLanguage;
    }
    return 'en';
  }

  static const Map<String, Map<String, String>> _strings = {
    'de': {
      'nav_home': 'Home',
      'nav_dex': 'Pokédex',
      'nav_shiny': 'Shiny Hunt',
      'nav_tools': 'Tools & Guides',
      'nav_settings': 'Einstellungen',
      'mode_live': '● Live (GUI)',
      'mode_direct': '○ Direkt (SQLite WAL)',
      'status_caught': 'Gefangen',
      'status_shiny': 'Shiny',
      'status_alpha': 'Alpha',
      'status_missing': 'Fehlend',
      'hint_help': 'Hilfe',
      'hint_quit': 'Beenden',
      'hint_search': 'Suche',
      'hint_toggle_view': 'Box/Liste',
      'hint_mark': 'Fangen',
      'hint_shiny': 'Shiny',
      'settings_style': 'TUI-Stil',
      'settings_mouse': 'Maus-Steuerung',
      'settings_pixel_art': 'Pixel-Art Vorschau',
      'settings_ui_lang': 'App-Sprache',
      'settings_poke_lang': 'Pokémon-Sprache',
      'settings_aliases': 'CLI-Aliase',
      'no_dexes': 'Noch keine Dexe vorhanden. Drücke [n] zum Erstellen.',
      'no_hunts': 'Keine aktiven Shiny Hunts. Drücke [n] zum Starten.',
    },
    'en': {
      'nav_home': 'Home',
      'nav_dex': 'Pokédex',
      'nav_shiny': 'Shiny Hunt',
      'nav_tools': 'Tools & Guides',
      'nav_settings': 'Settings',
      'mode_live': '● Live (GUI)',
      'mode_direct': '○ Direct (SQLite WAL)',
      'status_caught': 'Caught',
      'status_shiny': 'Shiny',
      'status_alpha': 'Alpha',
      'status_missing': 'Missing',
      'hint_help': 'Help',
      'hint_quit': 'Quit',
      'hint_search': 'Search',
      'hint_toggle_view': 'Box/List',
      'hint_mark': 'Catch',
      'hint_shiny': 'Shiny',
      'settings_style': 'TUI Style',
      'settings_mouse': 'Mouse Input',
      'settings_pixel_art': 'Pixel-Art Preview',
      'settings_ui_lang': 'App Language',
      'settings_poke_lang': 'Pokémon Language',
      'settings_aliases': 'CLI Aliases',
      'no_dexes': 'No Dexes yet. Press [n] to create one.',
      'no_hunts': 'No active Shiny Hunts. Press [n] to start one.',
    },
  };

  static String tr(String languageCode, String key) {
    final normalized = languageCode.toLowerCase().split('-').first;
    final table = _strings[normalized] ?? _strings['en']!;
    return table[key] ?? _strings['en']![key] ?? key;
  }
}
