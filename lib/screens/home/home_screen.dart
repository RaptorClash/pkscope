import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../i18n/strings.g.dart';
import '../../main.dart' show openRecoveryScreenFromNavigator;
import '../../providers/dex_provider.dart';
import '../../providers/tutorial_provider.dart';
import '../../services/dex_storage_service.dart';
import '../../models/pokemon.dart';
import '../../models/user_dex.dart';
import '../../models/tutorial_step.dart';
import '../../widgets/tutorial/tutorial_overlay.dart';
import '../../widgets/tutorial/rotom_update_welcome_dialog.dart';
import '../analytics/global_analytics_screen.dart';
import '../dex/dex_screen.dart';
import '../settings/settings_screen.dart';
import '../settings/update_recovery_screen.dart';
import '../../utils/update_helper.dart';
import '../../widgets/dialogs/update_dialog.dart';
import '../../utils/notification_helper.dart';
import '../../utils/tracker_platform_helper.dart';
import 'create_dex_bottom_sheet.dart';
import 'widgets/home_dialogs.dart';
import 'widgets/home_ui_components.dart';
import 'widgets/import_dex_preview_dialog.dart';
import '../../services/google_drive_sync_service.dart';
import '../../services/startup_guard_service.dart';
import '../../providers/settings_provider.dart';
import 'widgets/breadcrumb_bar.dart';
import 'widgets/home_dex_tree_view.dart';
import 'package:flutter/services.dart';
import '../moves/moves_dex_screen.dart';
import '../abilities/abilities_dex_screen.dart';
import '../../providers/shiny_hunt_provider.dart';
import '../shiny_hunt/shiny_hunts_hub_screen.dart';
import '../desktop_tracker/widgets/persistent_tracker_dock.dart';
import '../../services/scanner_core/scanner_launcher_helper.dart';

class HomeScreen extends StatefulWidget {
  final String currentFolderId;
  final String? folderName;

  @visibleForTesting
  static Duration startupWatchdogDuration = const Duration(seconds: 10);

  const HomeScreen({super.key, this.currentFolderId = 'root', this.folderName});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final GlobalKey _fabKey = GlobalKey();
  final GlobalKey _moveActionKey = GlobalKey();
  final GlobalKey _sortDropdownKey = GlobalKey();
  final GlobalKey _settingsActionKey = GlobalKey();
  final GlobalKey _shinyHuntActionKey = GlobalKey();
  final GlobalKey _scannerActionKey = GlobalKey();
  final Map<String, GlobalKey> _dexKeys = {};
  final Set<String> _selectedItemIds = {};
  String _searchQuery = '';
  String _currentSort = 'manual';
  late String _currentFolderId;
  int _previousDexCount = 0;
  int _previousFolderCount = 0;
  final FocusNode _searchFocusNode = FocusNode();
  final TextEditingController _searchController = TextEditingController();
  Timer? _startupWatchdogTimer;
  bool _showStartupRecoveryAction = false;
  bool _startupMarkedHealthy = false;

  bool get _isSelectionMode => _selectedItemIds.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _currentFolderId = widget.currentFolderId;

    final provider = Provider.of<DexProvider>(context, listen: false);
    _previousDexCount = provider.userDexes.length;
    _previousFolderCount = provider.folders.length;
    if (!provider.isInitialized && provider.initError == null) {
      _startStartupWatchdog();
    } else if (provider.isInitialized) {
      _markHealthyOnce();
    }
    if (_currentFolderId == 'root') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkWebWarning();
        _checkForUpdates();
        _showTutorialIfNeeded();
        _autoSyncDrive();
      });
    }
  }

  void _startStartupWatchdog() {
    _startupWatchdogTimer?.cancel();
    _startupWatchdogTimer = Timer(HomeScreen.startupWatchdogDuration, () {
      if (!mounted) return;
      final provider = Provider.of<DexProvider>(context, listen: false);
      if (!provider.isInitialized && provider.initError == null) {
        setState(() {
          _showStartupRecoveryAction = true;
        });
      }
    });
  }

  void _markHealthyOnce() {
    _startupWatchdogTimer?.cancel();
    _startupWatchdogTimer = null;
    if (_startupMarkedHealthy) return;
    _startupMarkedHealthy = true;
    unawaited(StartupGuardService.instance.markStartupHealthy());
  }

  @override
  void dispose() {
    _startupWatchdogTimer?.cancel();
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _autoSyncDrive() async {
    final settingsProvider = Provider.of<SettingsProvider>(
      context,
      listen: false,
    );
    final dexProvider = Provider.of<DexProvider>(context, listen: false);

    await settingsProvider.initialized;
    if (!mounted) return;
    if (!settingsProvider.autoSyncEnabled) return;

    await dexProvider.initialized;
    if (!mounted) return;

    final clientId = settingsProvider.googleClientId;
    final clientSecret = settingsProvider.googleClientSecret;

    if (clientId.isEmpty) return;

    try {
      bool isConnected = GoogleDriveSyncService.instance.isSignedIn;
      if (!isConnected) {
        isConnected = await GoogleDriveSyncService.instance.restoreSignIn(
          clientId,
          clientSecret,
        );
      }

      if (isConnected && mounted) {
        await dexProvider.syncCoordinator.performStartupSync();
      }
    } catch (e) {
      NotificationHelper.showError(t.bg_sync_failed);
    }
  }

  Future<void> _checkWebWarning() async {
    if (!kIsWeb) return;

    final prefs = await SharedPreferences.getInstance();
    final hasSeenWarning = prefs.getBool('web_backup_warning_seen') ?? false;

    if (!hasSeenWarning && mounted) {
      ScaffoldMessenger.of(context).showMaterialBanner(
        MaterialBanner(
          padding: const EdgeInsets.all(16),
          backgroundColor: Colors.orange.shade100,
          leading: const Icon(
            Icons.warning_amber_rounded,
            color: Colors.orange,
          ),
          content: Text(
            t.web_backup_warning_text,
            style: const TextStyle(color: Colors.black87),
          ),
          actions: [
            TextButton(
              onPressed: () {
                prefs.setBool('web_backup_warning_seen', true);
                ScaffoldMessenger.of(context).hideCurrentMaterialBanner();
              },
              child: Text(
                t.web_backup_warning_action,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );
    }
  }

  bool _safeTutFlag(bool Function() read) {
    try {
      return read();
    } catch (_) {
      return false;
    }
  }

  void _showTutorialIfNeeded() {
    final tutProvider = Provider.of<TutorialProvider>(context, listen: false);
    final dexProvider = Provider.of<DexProvider>(context, listen: false);

    if (tutProvider.shouldShowV16UpdatePrompt) {
      RotomUpdateWelcomeDialog.show(
        context,
        onStartTour: () {
          _showTutorialIfNeeded();
        },
      );
      return;
    }

    if (_safeTutFlag(() => tutProvider.shouldShowScannerUpdatePrompt)) {
      RotomUpdateWelcomeDialog.show(
        context,
        updateType: RotomUpdateType.scanner,
        onStartTour: () {
          _showTutorialIfNeeded();
        },
      );
      return;
    }

    if (_safeTutFlag(() => tutProvider.isScannerDeltaTourActive)) {
      final hasScannerBtn =
          TrackerPlatformHelper.isDesktopOverlaySupported ||
              TrackerPlatformHelper.isCameraTrackerSupported;
      if (_currentFolderId == 'root') {
        TutorialOverlay.show(
          context,
          TutorialFeature(
            id: 'scanner_delta_home',
            nameKey: 'tutorial_v17_tour_btn',
            steps: [
              if (hasScannerBtn) ...[
                TutorialStep(
                  targetKey: _shinyHuntActionKey,
                  titleKey: 'tutorial_v17_home_shiny_title',
                  textKey: 'tutorial_v17_home_shiny_text',
                  rotomMood: RotomMood.explaining,
                  requireTargetTap: false,
                ),
                TutorialStep(
                  targetKey: _scannerActionKey,
                  titleKey: 'tutorial_scanner_home_delta_title',
                  textKey: 'tutorial_scanner_home_delta_text',
                  rotomMood: RotomMood.happy,
                  requireTargetTap: true,
                  onTargetTap: () {
                    tutProvider.endScannerDeltaTour();
                    _openPlatformTrackerSelector();
                  },
                ),
              ] else
                TutorialStep(
                  targetKey: _shinyHuntActionKey,
                  titleKey: 'tutorial_v17_home_shiny_title',
                  textKey: 'tutorial_v17_home_shiny_text',
                  rotomMood: RotomMood.happy,
                  requireTargetTap: true,
                  onTargetTap: () {
                    tutProvider.endScannerDeltaTour();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ShinyHuntsHubScreen(),
                      ),
                    ).then((_) {
                      if (mounted) _showTutorialIfNeeded();
                    });
                  },
                ),
            ],
          ),
          () => tutProvider.endScannerDeltaTour(),
        );
        return;
      }
      tutProvider.endScannerDeltaTour();
    }

    if (tutProvider.isDeltaTourActive) {
      if (dexProvider.userDexes.isNotEmpty) {
        final newestDex = dexProvider.userDexes.last;
        if (!_dexKeys.containsKey(newestDex.id)) {
          _dexKeys[newestDex.id] = GlobalKey();
        }
        TutorialOverlay.show(
          context,
          TutorialFeature(
            id: 'v16_delta_home',
            nameKey: 'tutorial_feature_home',
            steps: [
              TutorialStep(
                targetKey: _shinyHuntActionKey,
                titleKey: 'tutorial_v16_tour_shiny_title',
                textKey: 'tutorial_v16_tour_shiny_text',
                rotomMood: RotomMood.explaining,
                requireTargetTap: false,
              ),
              TutorialStep(
                targetKey: _dexKeys[newestDex.id],
                titleKey: 'tutorial_v16_tour_dex_title',
                textKey: 'tutorial_v16_tour_dex_text',
                rotomMood: RotomMood.happy,
                requireTargetTap: true,
                onTargetTap: () {
                  tutProvider.endDeltaTour();
                  _openDex(newestDex);
                },
              ),
            ],
          ),
          () => tutProvider.endDeltaTour(),
        );
      } else {
        TutorialOverlay.show(
          context,
          TutorialFeature(
            id: 'v16_delta_home',
            nameKey: 'tutorial_feature_home',
            steps: [
              TutorialStep(
                targetKey: _shinyHuntActionKey,
                titleKey: 'tutorial_v16_tour_shiny_title',
                textKey: 'tutorial_v16_tour_shiny_text',
                rotomMood: RotomMood.explaining,
                requireTargetTap: false,
              ),
              TutorialStep(
                targetKey: _fabKey,
                titleKey: 'tutorial_v16_tour_fab_title',
                textKey: 'tutorial_v16_tour_fab_text',
                rotomMood: RotomMood.explaining,
                requireTargetTap: true,
                onTargetTap: () {
                  tutProvider.endDeltaTour();
                  _openCreateBottomSheet();
                },
              ),
            ],
          ),
          () => tutProvider.endDeltaTour(),
        );
      }
      return;
    }

    if (!tutProvider.hasSeenFeature('home_screen')) {
      TutorialOverlay.show(
        context,
        TutorialFeature(
          id: 'home_screen',
          nameKey: 'tutorial_feature_home',
          steps: [
            TutorialStep(
              targetKey: null,
              titleKey: 'tutorial_home_intro_title',
              textKey: 'tutorial_home_intro_text',
            ),
            TutorialStep(
              targetKey: _fabKey,
              titleKey: 'tutorial_home_fab_title',
              textKey: 'tutorial_home_fab_text',
              requireTargetTap: true,
              onTargetTap: () {
                try {
                  tutProvider.markFeatureAsSeen('home_screen');
                  _openCreateBottomSheet();
                } catch (e) {
                  NotificationHelper.showError('${t.error} $e');
                }
              },
            ),
          ],
        ),
        () => tutProvider.markFeatureAsSeen('home_screen'),
        initialIndex: tutProvider.getFeatureStep('home_screen'),
        onStepChanged: (step) =>
            tutProvider.updateFatureStep('home_screen', step),
      );
    } else if (dexProvider.userDexes.isNotEmpty &&
        !tutProvider.hasSeenFeature('open_dex')) {
      final newestDex = dexProvider.userDexes.last;
      if (!_dexKeys.containsKey(newestDex.id)) {
        _dexKeys[newestDex.id] = GlobalKey();
      }
      TutorialOverlay.show(
        context,
        TutorialFeature(
          id: 'open_dex',
          nameKey: 'tutorial_feature_home',
          steps: [
            TutorialStep(
              targetKey: _dexKeys[newestDex.id],
              titleKey: 'tutorial_open_dex_title',
              textKey: 'tutorial_open_dex_text',
              requireTargetTap: true,
              onTargetTap: () {
                tutProvider.markFeatureAsSeen('open_dex');
                _openDex(newestDex);
              },
            ),
          ],
        ),
        () => tutProvider.markFeatureAsSeen('open_dex'),
      );
    } else if (tutProvider.hasSeenFeature('open_dex') &&
        !tutProvider.hasSeenFeature('home_organize_part1') &&
        dexProvider.userDexes.isNotEmpty) {
      final newestDex = dexProvider.userDexes.last;
      if (!_dexKeys.containsKey(newestDex.id)) {
        _dexKeys[newestDex.id] = GlobalKey();
      }

      TutorialOverlay.show(
        context,
        TutorialFeature(
          id: 'home_organize_part1',
          nameKey: 'tutorial_feature_home',
          steps: [
            TutorialStep(
              targetKey: null,
              titleKey: 'tutorial_org1_intro_title',
              textKey: 'tutorial_org1_intro_text',
            ),
            TutorialStep(
              targetKey: _sortDropdownKey,
              titleKey: 'tutorial_org1_sort_title',
              textKey: 'tutorial_org1_sort_text',
              requireTargetTap: false,
            ),
            TutorialStep(
              targetKey: _dexKeys[newestDex.id],
              titleKey: 'tutorial_org1_options_title',
              textKey: 'tutorial_org1_options_text',
              requireTargetTap: false,
            ),
            TutorialStep(
              targetKey: _fabKey,
              titleKey: 'tutorial_org1_folder_title',
              textKey: 'tutorial_org1_folder_text',
              requireTargetTap: true,
              onTargetTap: () {
                tutProvider.markFeatureAsSeen('home_organize_part1');
                _openCreateBottomSheet();
              },
            ),
          ],
        ),
        () => tutProvider.markFeatureAsSeen('home_organize_part1'),
      );
    } else if (tutProvider.hasSeenFeature('home_organize_part1') &&
        !tutProvider.hasSeenFeature('home_organize_part2') &&
        dexProvider.folders.isNotEmpty &&
        dexProvider.userDexes.isNotEmpty) {
      final newestDex = dexProvider.userDexes.last;
      if (!_dexKeys.containsKey(newestDex.id)) {
        _dexKeys[newestDex.id] = GlobalKey();
      }

      TutorialOverlay.show(
        context,
        TutorialFeature(
          id: 'home_organize_part2',
          nameKey: 'tutorial_feature_home',
          steps: [
            TutorialStep(
              targetKey: _dexKeys[newestDex.id],
              titleKey: 'tutorial_org2_longpress_title',
              textKey: 'tutorial_org2_longpress_text',
              requireTargetTap: true,
              requireLongPress: true,
              onTargetTap: () {
                setState(() {
                  _selectedItemIds.add(newestDex.id);
                });
              },
            ),
            TutorialStep(
              targetKey: _moveActionKey,
              titleKey: 'tutorial_org2_move_title',
              textKey: 'tutorial_org2_move_text',
              requireTargetTap: true,
              preCalculateDelayMilliseconds: 500,
              onTargetTap: () {
                tutProvider.markFeatureAsSeen('home_organize_part2');
                HomeDialogs.showMoveDialog(
                  context,
                  dexProvider,
                  _selectedItemIds,
                  () {
                    _clearSelection();
                    Future.delayed(const Duration(milliseconds: 600), () {
                      if (mounted) _showTutorialIfNeeded();
                    });
                  },
                );
              },
            ),
          ],
        ),
        () => tutProvider.markFeatureAsSeen('home_organize_part2'),
      );
    } else if (tutProvider.hasSeenFeature('home_organize_part2') &&
        !tutProvider.hasSeenFeature('home_settings_intro')) {
      TutorialOverlay.show(
        context,
        TutorialFeature(
          id: 'home_settings_intro',
          nameKey: 'tutorial_feature_home',
          steps: [
            TutorialStep(
              targetKey: _settingsActionKey,
              titleKey: 'tutorial_home_settings_title',
              textKey: 'tutorial_home_settings_text',
              requireTargetTap: true,
              onTargetTap: () {
                tutProvider.markFeatureAsSeen('home_settings_intro');
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const SettingsScreen(),
                  ),
                ).then((_) {
                  if (mounted) _showTutorialIfNeeded();
                });
              },
            ),
          ],
        ),
        () => tutProvider.markFeatureAsSeen('home_settings_intro'),
      );
    }
  }

  void _openDex(UserDex dex) {
    final provider = Provider.of<DexProvider>(context, listen: false);

    if (dex.region == 'moves_dex') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => MovesDexScreen(dex: dex),
        ),
      ).then((_) {
        if (mounted) {
          setState(() {});
          _showTutorialIfNeeded();
        }
      });
      return;
    }

    if (dex.region == 'abilities_dex') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => AbilitiesDexScreen(dex: dex),
        ),
      ).then((_) {
        if (mounted) _showTutorialIfNeeded();
      });
      return;
    }

    List<int> selectedOrder = provider.allAvailableDexes[dex.region] ?? [];
    if (dex.region == 'custom_empty' || selectedOrder.isEmpty) {
      selectedOrder = provider.allAvailableDexes['national_overall'] ?? [];
    }
    Map<int, Pokemon> pokemonMap = {for (var p in provider.allPokemon) p.id: p};

    List<Pokemon> selectedDatabase = selectedOrder
        .map(
          (id) =>
              pokemonMap[id] ??
              Pokemon(
                id: id,
                nameDe: 'Unbekannt',
                nameEn: 'Unknown',
                hasGenderDifferences: false,
                genderRate: -1,
                captureRate: 255,
                evolutionChainId: -1,
                eggGroups: [],
                weight: 0.0,
                speed: 0,
                forms: [],
              ),
        )
        .toList();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            DexScreen(initialDex: dex, pokemonList: selectedDatabase),
      ),
    ).then((_) {
      if (mounted) _showTutorialIfNeeded();
    });
  }

  void _openDesktopTracker() {
    final dexProvider = Provider.of<DexProvider>(context, listen: false);
    ScannerLauncherHelper.openDesktopOverlayTracker(
      context,
      allPokemon: dexProvider.allPokemon,
    );
  }

  void _openPlatformTrackerSelector() {
    final dexProvider = Provider.of<DexProvider>(context, listen: false);
    ScannerLauncherHelper.openPlatformTracker(
      context,
      allPokemon: dexProvider.allPokemon,
    );
  }

  void _openPlatformTracker() => _openPlatformTrackerSelector();

  void _openCreateBottomSheet() {
    final provider = Provider.of<DexProvider>(context, listen: false);
    showModalBottomSheet(
      context: context,
      builder: (ctx) => HomeBottomSheetMenu(
        provider: provider,
        currentFolderId: _currentFolderId,
        onFolderCreate: () async {
          Navigator.pop(ctx);
          await HomeDialogs.showCreateFolderDialog(
            context,
            provider,
            _currentFolderId,
          );
          TutorialOverlay.resetShowing();
          Future.delayed(const Duration(milliseconds: 350), () {
            if (mounted) _showTutorialIfNeeded();
          });
        },
        onDexCreate: () {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            builder: (context) => CreateDexBottomSheet(
              provider: provider,
              currentFolderId: _currentFolderId,
            ),
          ).then((_) {
            TutorialOverlay.resetShowing();
            Future.delayed(const Duration(milliseconds: 350), () {
              if (mounted) _showTutorialIfNeeded();
            });
          });
        },
        onImportDexes: () async {
          await ImportDexPreviewDialog.runImportFlow(
            context,
            provider,
            targetFolderId: _currentFolderId,
          );
        },
      ),
    );
  }

  Future<void> _checkForUpdates() async {
    try {
      final updateInfo = await UpdateHelper.checkForUpdate();
      if (updateInfo != null && mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => UpdateDialog(updateInfo: updateInfo),
        );
      }
    } catch (e) {
      debugPrint("Update Check failed: $e");
    }
  }

  void _clearSelection() => setState(() => _selectedItemIds.clear());

  List<BreadcrumbItem> _getBreadcrumbs(DexProvider provider) {
    List<BreadcrumbItem> path = [];
    String current = _currentFolderId;

    while (current != 'root') {
      final folder = provider.folders.where((f) => f.id == current).firstOrNull;
      if (folder != null) {
        path.insert(0, BreadcrumbItem(id: folder.id, title: folder.title));
      }
      current = HomeDialogs.getParentId(provider, current);
    }
    return path;
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DexProvider>();

    if (!provider.isInitialized) {
      if (provider.initError != null) {
        _startupWatchdogTimer?.cancel();
        return UpdateRecoveryScreen(
          errorMessage: provider.initError!,
          onRetry: provider.retryInit,
        );
      }
      if (provider.isMigrating || _showStartupRecoveryAction) {
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const CircularProgressIndicator(),
                      if (provider.isMigrating) ...[
                        const SizedBox(height: 24),
                        Text(
                          t.migration_loading_text,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                      if (_showStartupRecoveryAction) ...[
                        const SizedBox(height: 28),
                        Text(
                          t.recovery_startup_slow_hint,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          key: const Key('startup_watchdog_recovery_btn'),
                          onPressed: () {
                            openRecoveryScreenFromNavigator(
                              t.recovery_startup_slow_hint,
                              fallbackNavigator: Navigator.of(context),
                            );
                          },
                          icon: const Icon(Icons.health_and_safety_outlined),
                          label: Text(t.recovery_open_button),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      } else {
        return const Scaffold();
      }
    }

    _markHealthyOnce();

    if (provider.userDexes.length != _previousDexCount) {
      bool increased = provider.userDexes.length > _previousDexCount;
      _previousDexCount = provider.userDexes.length;

      if (increased) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          Future.delayed(const Duration(milliseconds: 800), () {
            if (mounted) _showTutorialIfNeeded();
          });
        });
      }
    }

    if (provider.folders.length != _previousFolderCount) {
      bool increased = provider.folders.length > _previousFolderCount;
      _previousFolderCount = provider.folders.length;
      if (increased) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          Future.delayed(const Duration(milliseconds: 800), () {
            if (mounted) _showTutorialIfNeeded();
          });
        });
      }
    }

    final bool canPop = !_isSelectionMode && _currentFolderId == 'root';

    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;

        if (_isSelectionMode) {
          _clearSelection();
        } else if (_currentFolderId != 'root') {
          setState(() {
            _currentFolderId = HomeDialogs.getParentId(
              provider,
              _currentFolderId,
            );
            _searchQuery = '';
          });
        }
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
            _searchFocusNode.requestFocus();
          },
          const SingleActivator(LogicalKeyboardKey.keyF, meta: true): () {
            _searchFocusNode.requestFocus();
          },
          const SingleActivator(LogicalKeyboardKey.keyO, control: true, shift: true): () {
            _openPlatformTracker();
          },
          const SingleActivator(LogicalKeyboardKey.keyO, meta: true, shift: true): () {
            _openPlatformTracker();
          },
        },
        child: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent) {
            if ((HardwareKeyboard.instance.isControlPressed ||
                    HardwareKeyboard.instance.isMetaPressed) &&
                event.logicalKey == LogicalKeyboardKey.keyF) {
              _searchFocusNode.requestFocus();
              return KeyEventResult.handled;
            }

            if (event.logicalKey == LogicalKeyboardKey.escape) {
              if (_searchFocusNode.hasFocus) {
                _searchFocusNode.unfocus();
                return KeyEventResult.handled;
              }
              if (_isSelectionMode) {
                _clearSelection();
                return KeyEventResult.handled;
              }
            }

            if (_searchFocusNode.hasFocus &&
                event.logicalKey == LogicalKeyboardKey.backspace) {
              return KeyEventResult.ignored;
            }

            if (event.logicalKey == LogicalKeyboardKey.backspace ||
                event.logicalKey == LogicalKeyboardKey.browserBack) {
              if (_isSelectionMode) {
                _clearSelection();
                return KeyEventResult.handled;
              } else if (_currentFolderId != 'root') {
                setState(() {
                  _currentFolderId = HomeDialogs.getParentId(
                    provider,
                    _currentFolderId,
                  );
                  _searchQuery = '';
                });
                return KeyEventResult.handled;
              }
            }
          }
          return KeyEventResult.ignored;
        },
        child: Scaffold(
          appBar: AppBar(
            leading: _isSelectionMode
                ? IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: _clearSelection,
                  )
                : (_currentFolderId != 'root'
                      ? IconButton(
                          icon: const Icon(Icons.arrow_back),
                          onPressed: () {
                            setState(() {
                              _currentFolderId = HomeDialogs.getParentId(
                                provider,
                                _currentFolderId,
                              );
                              _searchQuery = '';
                            });
                          },
                        )
                      : null),
            titleSpacing: _isSelectionMode ? null : 0,
            title: _isSelectionMode
                ? Text('${_selectedItemIds.length} ${t.selected}')
                : BreadcrumbBar(
                    path: _getBreadcrumbs(provider),
                    onHomeTap: () {
                      if (_currentFolderId != 'root') {
                        setState(() {
                          _currentFolderId = 'root';
                          _searchQuery = '';
                        });
                      }
                    },
                    onFolderTap: (folderId) {
                      if (_currentFolderId != folderId) {
                        setState(() {
                          _currentFolderId = folderId;
                          _searchQuery = '';
                        });
                      }
                    },
                  ),
            actions: _isSelectionMode
                ? [
                    IconButton(
                      key: _moveActionKey,
                      icon: const Icon(Icons.drive_file_move_outline),
                      tooltip: t.move_tooltip,
                      onPressed: () => HomeDialogs.showMoveDialog(
                        context,
                        provider,
                        _selectedItemIds,
                        _clearSelection,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.upload),
                      tooltip: t.export_tooltip,
                      onPressed: () async {
                        try {
                          final bundle =
                              DexStorageService.buildDexBundleFromSelection(
                            provider,
                            _selectedItemIds,
                          );
                          if (bundle.dexes.isNotEmpty) {
                            final exported =
                                await DexStorageService.exportDexBundle(bundle);
                            if (exported && mounted) {
                              _clearSelection();
                            }
                          } else {
                            NotificationHelper.showWarning(
                              t.no_dexes_to_export,
                            );
                          }
                        } catch (e) {
                          NotificationHelper.showError(
                            '${t.error} $e',
                          );
                        }
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete, color: Colors.red),
                      tooltip: t.delete_tooltip,
                      onPressed: () => HomeDialogs.confirmMultipleDelete(
                        context,
                        provider,
                        _selectedItemIds,
                        _clearSelection,
                      ),
                    ),
                  ]
                : [
                    Builder(
                      builder: (context) {
                        ShinyHuntProvider? huntProvider;
                        try {
                          huntProvider = Provider.of<ShinyHuntProvider>(context);
                        } catch (_) {
                          huntProvider = null;
                        }
                        final count = huntProvider?.activeHunts.length ?? 0;
                        return IconButton(
                          key: _shinyHuntActionKey,
                          icon: Badge(
                            isLabelVisible: count > 0,
                            label: Text('$count'),
                            child: const Icon(Icons.auto_awesome),
                          ),
                          tooltip: t.shiny_hunt_badge_tooltip,
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const ShinyHuntsHubScreen(),
                              ),
                            );
                          },
                        );
                      },
                    ),
                    IconButton(
                      key: const Key('home_analytics_action_btn'),
                      icon: const Icon(Icons.insights_rounded),
                      tooltip: t.analytics_tooltip,
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const GlobalAnalyticsScreen(),
                          ),
                        );
                      },
                    ),
                    if (_currentFolderId == 'root') ...[
                      if (TrackerPlatformHelper.isDesktopOverlaySupported)
                        IconButton(
                          key: _scannerActionKey,
                          icon: const Icon(Icons.track_changes),
                          tooltip: TrackerPlatformHelper.isCameraTrackerSupported
                              ? t.scanner_home_desktop_webcam
                              : t.scanner_home_desktop_only,
                          onPressed: _openPlatformTrackerSelector,
                        )
                      else if (TrackerPlatformHelper.isCameraTrackerSupported)
                        IconButton(
                          key: _scannerActionKey,
                          icon: const Icon(Icons.photo_camera_outlined),
                          tooltip: TrackerPlatformHelper.isMobile
                              ? t.scanner_home_mobile_camera
                              : t.scanner_home_webcam_photo,
                          onPressed: _openPlatformTrackerSelector,
                        ),
                      IconButton(
                        key: _settingsActionKey,
                        icon: const Icon(Icons.settings),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const SettingsScreen(),
                            ),
                          ).then((_) {
                            _showTutorialIfNeeded();
                          });
                        },
                      ),
                    ],
                  ],
          ),
          body: Column(
            children: [
              if (!_isSelectionMode)
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          focusNode: _searchFocusNode,
                          decoration: InputDecoration(
                            hintText: t.search_hint_global,
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    key: const Key('home_search_clear_btn'),
                                    icon: const Icon(Icons.close, size: 20),
                                    tooltip: t.search_clear_tooltip,
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                            filled: true,
                            fillColor: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                                .withValues(alpha: 0.3),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onChanged: (value) =>
                              setState(() => _searchQuery = value),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        key: _sortDropdownKey,
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest
                              .withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: PopupMenuButton<String>(
                          icon: const Icon(Icons.sort),
                          onSelected: (value) =>
                              setState(() => _currentSort = value),
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: 'manual',
                              child: Text(
                                t.sort_manual,
                                style: TextStyle(
                                  fontWeight: _currentSort == 'manual'
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                            PopupMenuItem(
                              value: 'az',
                              child: Text(
                                'A-Z',
                                style: TextStyle(
                                  fontWeight: _currentSort == 'az'
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                            PopupMenuItem(
                              value: 'caught',
                              child: Text(
                                t.sort_most_caught,
                                style: TextStyle(
                                  fontWeight: _currentSort == 'caught'
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                            PopupMenuItem(
                              value: 'region',
                              child: Text(
                                t.sort_by_region,
                                style: TextStyle(
                                  fontWeight: _currentSort == 'region'
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: HomeDexTreeView(
                  currentFolderId: _currentFolderId,
                  searchQuery: _searchQuery,
                  currentSort: _currentSort,
                  selectedItemIds: _selectedItemIds,
                  dexKeys: _dexKeys,
                  onOpenDex: _openDex,
                  onOpenFolder: (folder) {
                    setState(() {
                      _currentFolderId = folder.id;
                      _searchQuery = '';
                    });
                  },
                  onToggleSelect: (id) {
                    setState(() {
                      if (_selectedItemIds.contains(id)) {
                        _selectedItemIds.remove(id);
                      } else {
                        _selectedItemIds.add(id);
                      }
                    });
                  },
                  onClearSelection: _clearSelection,
                  onCreateDexPressed: _openCreateBottomSheet,
                ),
              ),
            ],
          ),
          bottomNavigationBar: PersistentTrackerDockHost(
            onOpenSetup: _openDesktopTracker,
          ),
          floatingActionButton: !_isSelectionMode
              ? FloatingActionButton(
                  key: _fabKey,
                  onPressed: _openCreateBottomSheet,
                  child: const Icon(Icons.add),
                )
              : null,
        ),
      ),
    ),
  );
}
}
