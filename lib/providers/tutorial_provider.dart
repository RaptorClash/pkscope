import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/tutorial_step.dart';

/// Manages the state of onboarding hints, feature guides, and tutorials.
///
/// Persists completion flags and multi-step progress in [SharedPreferences].
class TutorialProvider extends ChangeNotifier {
  final SharedPreferences _prefs;

  /// Current major tutorial version (v1.6 = 2, Scanner Update = 3).
  static const int currentTutorialVersion = 3;

  /// Prefix for namespaced tutorial keys (all keys with this prefix are cleared on reset).
  static const String tutorialKeyPrefix = 'tutorial_';

  /// Internal SharedPreferences key tracking dynamically written tutorial keys.
  static const String _trackedKeysPrefKey = 'tutorial_tracked_keys';

  /// Complete static set of known unprefixed tutorial feature & meta keys.
  static const Set<String> _knownStaticTutorialKeys = {
    // Meta keys
    'skip_all_tutorials',
    'completed_tutorial_version',
    'v1_6_update_announced',
    'scanner_update_announced',
    // Feature keys used across lib/
    'box_content_edit',
    'box_drag_shift',
    'box_edit_screen',
    'box_management',
    'cloud_sync',
    'collector_metadata',
    'completion_card',
    'controls_guide',
    'create_dex_sheet',
    'create_folder_dialog',
    'create_folder_step',
    'create_hunt_dialog',
    'data_backup',
    'desktop_scanner_tour',
    'dex_appbar_tools',
    'dex_machomei_found',
    'dex_pikachu_found',
    'dex_screen',
    'dex_statistics',
    'gender_differences',
    'home_bottom_sheet',
    'home_organize_part1',
    'home_organize_part2',
    'home_screen',
    'home_settings_intro',
    'ignore_confirm',
    'ignored_pokemon',
    'ignored_restore',
    'language_settings_tour',
    'local_api_automation_tour',
    'mobile_scanner_tour',
    'multi_hunt_dashboard',
    'open_dex',
    'pokemon_details',
    'pokemon_search_selection',
    'route_tracker',
    'settings_screen',
    'shiny_auto_counter_bar',
    'shiny_auto_counter_setup',
    'shiny_hunt_counter',
    'shiny_hunt_counter_v17_delta',
    'shiny_hunt_hub',
    'shiny_hunt_hub_v17_delta',
    'special_obtainable',
  };

  /// All known tutorial keys: static registry merged with all [TutorialChapters.all] feature keys.
  static Set<String> get knownTutorialKeys => {
    ..._knownStaticTutorialKeys,
    for (final chapter in TutorialChapters.all) ...chapter.requiredFeatureKeys,
  };

  bool _isDeltaTourActive = false;
  bool _isScannerDeltaTourActive = false;

  /// Whether the v1.6 delta walkthrough is currently in progress.
  bool get isDeltaTourActive => _isDeltaTourActive;

  /// Whether the Scanner delta walkthrough is currently in progress.
  bool get isScannerDeltaTourActive => _isScannerDeltaTourActive;

  /// Creates a [TutorialProvider] with the given [SharedPreferences] instance.
  TutorialProvider(this._prefs) {
    _initVersionTracking();
  }

  void _initVersionTracking() {
    if (!_prefs.containsKey('completed_tutorial_version')) {
      if (_prefs.getBool('home_screen') == true) {
        _prefs.setInt('completed_tutorial_version', 1);
      } else {
        _prefs.setInt('completed_tutorial_version', 0);
        _prefs.setBool('v1_6_update_announced', true);
        _prefs.setBool('scanner_update_announced', true);
      }
    }
  }

  /// Retrieves the current step number reached in a multi-step feature walkthrough.
  int getFeatureStep(String id) => _prefs.getInt(id) ?? 0;

  /// Checks whether a specific feature guide has already been shown or dismissed.
  bool hasSeenFeature(String id) {
    if (_prefs.getBool('skip_all_tutorials') == true) {
      return true;
    }
    return _prefs.getBool(id) ?? false;
  }

  /// Highest completed tutorial version (defaults to 1 for existing users who saw home_screen).
  int get completedTutorialVersion =>
      _prefs.getInt('completed_tutorial_version') ?? 0;

  /// Whether the v1.6 update announcement has already been shown or dismissed.
  bool get isV16UpdateAnnounced =>
      _prefs.getBool('v1_6_update_announced') ?? false;

  /// Whether the v1.6 update announcement dialog should be displayed.
  bool get shouldShowV16UpdatePrompt {
    if (_prefs.getBool('skip_all_tutorials') == true) {
      return false;
    }
    if (isV16UpdateAnnounced) {
      return false;
    }
    return completedTutorialVersion >= 1;
  }

  /// Whether the Scanner update announcement has already been shown or dismissed.
  bool get isScannerUpdateAnnounced =>
      _prefs.getBool('scanner_update_announced') ?? false;

  /// Whether the Scanner update announcement dialog should be displayed.
  bool get shouldShowScannerUpdatePrompt {
    if (_prefs.getBool('skip_all_tutorials') == true) {
      return false;
    }
    if (isScannerUpdateAnnounced || shouldShowV16UpdatePrompt) {
      return false;
    }
    return completedTutorialVersion >= 1 &&
        completedTutorialVersion < currentTutorialVersion;
  }

  /// Dismisses the v1.6 update prompt without starting the tour.
  Future<void> dismissV16UpdatePrompt() async {
    await _prefs.setBool('v1_6_update_announced', true);
    notifyListeners();
  }

  /// Dismisses the Scanner update prompt without starting the tour.
  Future<void> dismissScannerUpdatePrompt() async {
    await _prefs.setBool('scanner_update_announced', true);
    notifyListeners();
  }

  /// Marks the v1.6 tutorial as completely finished.
  Future<void> completeV16Tutorial() async {
    await _prefs.setInt('completed_tutorial_version', 2);
    await _prefs.setBool('v1_6_update_announced', true);
    _isDeltaTourActive = false;
    notifyListeners();
  }

  /// Marks the Scanner tutorial (v3) as completely finished.
  Future<void> completeScannerTutorial() async {
    await _prefs.setInt('completed_tutorial_version', currentTutorialVersion);
    await _prefs.setBool('v1_6_update_announced', true);
    await _prefs.setBool('scanner_update_announced', true);
    _isScannerDeltaTourActive = false;
    notifyListeners();
  }

  /// Starts the v1.6 Delta Walkthrough by resetting v1.6 keys and activating delta tour.
  Future<void> startV16DeltaTour() async {
    await dismissV16UpdatePrompt();

    // Reset v1.6 chapter keys for guided experience
    final v16Keys = [
      'box_management',
      'box_drag_shift',
      'shiny_hunt_hub',
      'shiny_hunt_counter',
      'dex_statistics',
      'completion_card',
      'gender_differences',
      'special_obtainable',
      'route_tracker',
      'controls_guide',
      'dex_appbar_tools',
    ];

    for (final key in v16Keys) {
      await _prefs.remove(key);
    }

    _isDeltaTourActive = true;
    notifyListeners();
  }

  /// Starts the v1.7 Delta Walkthrough (Scanner + Multi-Hunt Dashboard & Auto-Counter)
  /// by resetting all v1.7 tour and delta spotlight keys.
  Future<void> startV17DeltaTour() async {
    await dismissScannerUpdatePrompt();
    await _prefs.remove('skip_all_tutorials');
    const v17Keys = [
      'mobile_scanner_tour',
      'desktop_scanner_tour',
      'shiny_hunt_hub_v17_delta',
      'shiny_hunt_counter_v17_delta',
      'multi_hunt_dashboard',
      'shiny_auto_counter_setup',
      'shiny_auto_counter_bar',
    ];
    for (final key in v17Keys) {
      await _prefs.remove(key);
    }
    _isScannerDeltaTourActive = true;
    notifyListeners();
  }

  /// Starts the Scanner / v1.7 Delta Walkthrough (delegates to [startV17DeltaTour]).
  Future<void> startScannerDeltaTour() => startV17DeltaTour();

  /// Resets all live tutorial flags for [chapterId] (including companion keys
  /// and global skip flag) so the user can replay the real interactive Rotom tour.
  Future<void> prepareChapterForLiveReplay(String chapterId) async {
    await _prefs.remove('skip_all_tutorials');

    final chapter = TutorialChapters.all.firstWhere(
      (c) => c.id == chapterId,
      orElse: () => TutorialChapter(
        id: chapterId,
        titleKey: '',
        descKey: '',
        icon: Icons.help_outline,
        requiredFeatureKeys: [chapterId],
        stepCount: 1,
      ),
    );

    const companionKeys = <String, List<String>>{
      'module_home': [
        'home_screen',
        'open_dex',
        'home_organize_part1',
        'home_organize_part2',
        'home_settings_intro',
        'home_bottom_sheet',
      ],
      'module_create_dex': ['create_dex_sheet'],
      'module_dex_screen': ['dex_screen', 'ignored_pokemon', 'dex_appbar_tools'],
      'module_box_management': [
        'box_management',
        'box_drag_shift',
        'box_edit_screen',
        'box_content_edit',
        'dex_appbar_tools',
      ],
      'module_shiny_hunt': [
        'shiny_hunt_hub',
        'shiny_hunt_counter',
        'create_hunt_dialog',
        'shiny_hunt_hub_v17_delta',
        'shiny_hunt_counter_v17_delta',
      ],
      'module_stats_share': ['dex_statistics', 'completion_card', 'dex_appbar_tools'],
      'module_pokemon_info': [
        'pokemon_details',
        'gender_differences',
        'special_obtainable',
      ],
      'module_route_tracker': ['route_tracker', 'dex_appbar_tools'],
      'module_controls': ['controls_guide'],
      'module_backup_sync': ['settings_screen', 'cloud_sync', 'data_backup'],
      'module_scanner_mobile': ['mobile_scanner_tour'],
      'module_scanner_desktop': ['desktop_scanner_tour'],
      'module_shiny_auto_counter': [
        'multi_hunt_dashboard',
        'shiny_auto_counter_setup',
        'shiny_auto_counter_bar',
      ],
      'module_languages': ['language_settings_tour'],
      'module_automation': ['local_api_automation_tour'],
    };

    final keysToClear = <String>{
      ...chapter.requiredFeatureKeys,
      ...?companionKeys[chapterId],
    };

    for (final key in keysToClear) {
      await _prefs.remove(key);
    }
    notifyListeners();
  }

  /// Ends the delta tour mode.
  void endDeltaTour() {
    _isDeltaTourActive = false;
    notifyListeners();
  }

  /// Ends the Scanner delta tour mode.
  void endScannerDeltaTour() {
    _isScannerDeltaTourActive = false;
    notifyListeners();
  }

  /// Checks whether all required feature keys for a given chapter are seen.
  bool isChapterCompleted(String chapterId) {
    if (_prefs.getBool('skip_all_tutorials') == true) return true;

    final chapter = TutorialChapters.all.firstWhere(
      (c) => c.id == chapterId,
      orElse: () => TutorialChapter(
        id: chapterId,
        titleKey: '',
        descKey: '',
        icon: Icons.help_outline,
        requiredFeatureKeys: [chapterId],
        stepCount: 1,
      ),
    );

    for (final key in chapter.requiredFeatureKeys) {
      if (!hasSeenFeature(key)) {
        return false;
      }
    }
    return true;
  }

  /// Resets all feature keys associated with a chapter.
  Future<void> resetChapter(String chapterId) async {
    final chapter = TutorialChapters.all.firstWhere(
      (c) => c.id == chapterId,
      orElse: () => TutorialChapter(
        id: chapterId,
        titleKey: '',
        descKey: '',
        icon: Icons.help_outline,
        requiredFeatureKeys: [chapterId],
        stepCount: 1,
      ),
    );

    for (final key in chapter.requiredFeatureKeys) {
      await _prefs.remove(key);
    }
    notifyListeners();
  }

  /// Marks all feature keys of a chapter as seen.
  Future<void> markChapterSeen(String chapterId) async {
    final chapter = TutorialChapters.all.firstWhere(
      (c) => c.id == chapterId,
      orElse: () => TutorialChapter(
        id: chapterId,
        titleKey: '',
        descKey: '',
        icon: Icons.help_outline,
        requiredFeatureKeys: [chapterId],
        stepCount: 1,
      ),
    );

    for (final key in chapter.requiredFeatureKeys) {
      final trackFuture = _trackTutorialKey(key);
      final setFuture = _prefs.setBool(key, true);
      if (trackFuture != null) {
        await trackFuture;
      }
      await setFuture;
    }
    notifyListeners();
  }

  /// Marks a specific feature walkthrough or tooltip as seen.
  Future<void> markFeatureAsSeen(String id) async {
    final trackFuture = _trackTutorialKey(id);
    final setFuture = _prefs.setBool(id, true);
    if (trackFuture != null) {
      await trackFuture;
    }
    await setFuture;
    notifyListeners();
  }

  /// Resets the seen state for a specific tutorial feature.
  Future<void> resetTutorial(String id) async {
    await _prefs.remove(id);
    notifyListeners();
  }

  Set<String> _readTrackedTutorialKeys() {
    final raw = _prefs.get(_trackedKeysPrefKey);
    if (raw is List) {
      return raw.whereType<String>().where((k) => k.isNotEmpty).toSet();
    }
    return <String>{};
  }

  /// Starts tracking [id] synchronously in [_trackedKeysPrefKey] when it is not
  /// covered by [knownTutorialKeys] or [tutorialKeyPrefix], avoiding an extra
  /// microtask yield before updating [_prefs] for known keys.
  Future<void>? _trackTutorialKey(String id) {
    if (id.isEmpty ||
        id.startsWith(tutorialKeyPrefix) ||
        knownTutorialKeys.contains(id)) {
      return null;
    }
    final tracked = _readTrackedTutorialKeys();
    if (tracked.add(id)) {
      return _prefs.setStringList(_trackedKeysPrefKey, tracked.toList());
    }
    return null;
  }

  /// Resets all tutorial and walkthrough flags without clearing user preferences.
  Future<void> resetAllTutorials() async {
    final keysToRemove = <String>{
      ...knownTutorialKeys,
      ..._readTrackedTutorialKeys(),
      for (final key in _prefs.getKeys())
        if (key.startsWith(tutorialKeyPrefix)) key,
    };

    for (final key in keysToRemove) {
      if (_prefs.containsKey(key)) {
        await _prefs.remove(key);
      }
    }

    await _prefs.setBool('v1_6_update_announced', true);
    await _prefs.setBool('scanner_update_announced', true);
    await _prefs.setInt('completed_tutorial_version', 0);

    _isDeltaTourActive = false;
    _isScannerDeltaTourActive = false;
    notifyListeners();
  }

  /// Updates the progress step index of an active multi-step walkthrough.
  Future<void> updateFatureStep(String id, int step) async {
    final trackFuture = _trackTutorialKey(id);
    final setFuture = _prefs.setInt(id, step);
    if (trackFuture != null) {
      await trackFuture;
    }
    await setFuture;
    notifyListeners();
  }

  /// Globally disables all in-app tutorials and tooltips.
  Future<void> skipAllTutorials() async {
    await _prefs.setBool('skip_all_tutorials', true);
    _isDeltaTourActive = false;
    _isScannerDeltaTourActive = false;
    notifyListeners();
  }
}
