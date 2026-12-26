import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_io/io.dart' as io;
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../i18n/strings.g.dart';
import '../../main.dart' show appNavigatorKey;
import '../../models/pokemon.dart';
import '../../models/user_dex.dart';
import '../../providers/dex_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/camera_ocr/platform_camera_ocr_driver.dart';
import '../../services/desktop_tracker/desktop_capture_driver.dart';
import '../../services/desktop_tracker/tracker_alert_service.dart';
import '../../services/desktop_tracker/windows_desktop_bridge.dart';
import '../../services/mobile_scanner/camera_image_converter.dart';
import '../../services/mobile_scanner/camera_scan_region.dart';
import '../../services/mobile_scanner/mobile_camera_source.dart';
import '../../services/mobile_scanner/mobile_camera_tracker_service.dart';
import '../../services/scanner_core/engine/form_detection_strategy.dart';
import '../../services/scanner_core/media/visual_form_color_matcher.dart';
import '../../services/scanner_core/ml/ml_form_model_manager.dart';
import '../../services/scanner_core/ml/ml_visual_form_strategy.dart';
import '../../services/scanner_core/models/scanner_event.dart';
import '../../services/scanner_core/models/scanner_settings.dart';
import '../../services/scanner_core/models/scanner_template.dart';
import '../../services/scanner_core/route_tracker_session_controller.dart';
import '../../services/scanner_core/scanner_coordinator.dart';
import '../../services/scanner_core/scanner_persistence_service.dart';
import '../../services/scanner_core/scanner_pokemon_navigation_helper.dart';
import '../../services/scanner_core/scanner_template_service.dart';
import '../../utils/dex_logic_helper.dart';
import '../../widgets/tutorial/tutorial_overlay.dart';
import '../desktop_tracker/controllers/desktop_tracker_dex_controller.dart';
import '../desktop_tracker/widgets/custom_pattern_studio_dialog.dart';
import '../desktop_tracker/widgets/dex_selection_modal.dart';
import '../desktop_tracker/widgets/live_route_tracker_card.dart';
import '../scanner_templates/scanner_template_dialogs.dart';
import 'controllers/mobile_camera_hardware_controller.dart';
import 'controllers/mobile_scanner_tutorial_controller.dart';
import 'widgets/mobile_camera_viewport.dart';
import 'widgets/mobile_scanner_bottom_panel.dart';
import 'widgets/mobile_scanner_dialogs.dart';
import 'widgets/mobile_tracker_tabs.dart';

Translations _resolveTranslations(BuildContext context) {
  try {
    return Translations.of(context);
  } catch (_) {
    return t;
  }
}

/// Feature-complete Mobile Camera Tracker screen supporting Auto full-frame OCR,
/// freely drawn/resizable rectangle zones, Fullscreen/Split-Screen/PiP modes,
/// hardware camera controls, photo import, and direct Pokédex/evolution tracking.
class MobileCameraTrackerScreen extends StatefulWidget {
  final ScannerCoordinator coordinator;
  final MobileCameraSource? cameraSource;
  final String? initialDexId;
  final bool disableHardwareCamera;
  final bool simulatePermissionDenied;
  final Future<CapturedFrame?> Function()? photoFramePicker;
  final bool initialSplitView;
  final List<CameraDescription>? availableCamerasOverride;
  final Uint8List? staticPreviewBytes;
  final ScannerTemplateService? templateService;

  const MobileCameraTrackerScreen({
    super.key,
    required this.coordinator,
    this.cameraSource,
    this.initialDexId,
    this.disableHardwareCamera = false,
    this.simulatePermissionDenied = false,
    this.photoFramePicker,
    this.initialSplitView = false,
    this.availableCamerasOverride,
    this.staticPreviewBytes,
    this.templateService,
  });

  @override
  State<MobileCameraTrackerScreen> createState() =>
      _MobileCameraTrackerScreenState();
}

class _MobileCameraTrackerScreenState extends State<MobileCameraTrackerScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const String _regionsPrefsKey = 'pokevault_mobile_camera_regions_v1';
  static const String _scanModePrefsKey =
      'pokevault_mobile_camera_scan_mode_v1';
  static const String _multiSlotsPrefsKey = 'pokevault_mobile_multi_slots_v1';

  final GlobalKey _tutModesKey = GlobalKey();
  final GlobalKey _tutPhotoKey = GlobalKey();
  final GlobalKey _tutPipKey = GlobalKey();
  final GlobalKey _tutViewportKey = GlobalKey();
  final GlobalKey _tutBottomPanelKey = GlobalKey();

  late final MobileCameraSource _cameraSource;
  late final bool _ownsCameraSource;
  final MobileCameraTrackerService _trackerService =
      MobileCameraTrackerService.instance;
  final ScannerPersistenceService _persistenceService =
      ScannerPersistenceService();
  late final ScannerTemplateService _templateService;
  List<ScannerTemplate> _cameraTemplates = const [];
  String? _activeCameraTemplateId;
  bool _isApplyingTemplate = false;
  late final TrackerAlertService _alertService;
  late final TabController _splitTabController;
  late final MobileCameraHardwareController _hardwareController;
  late final MobileScannerTutorialController _tutorialController;

  StreamSubscription<ScannerEvent>? _eventSub;
  StreamSubscription<List<ScannerEvent>>? _focusSub;
  late final RouteTrackerSessionController _routeController;
  DexProvider? _dexProvider;

  MobileScannerViewMode _viewMode = MobileScannerViewMode.fullscreen;
  MobileCameraScanMode _scanMode = MobileCameraScanMode.autoFull;
  ScanRegionPreset _autoPreset = ScanRegionPreset.fullWindow;
  CameraBrushTarget _activeBrushTarget = CameraBrushTarget.zoneA();
  bool _isEditingRegions = true;
  List<NormalizedScanRect> _regions = const [];
  List<int> _multiSlotIds = [];

  String? _selectedDexId;
  bool _isScanningActive = true;
  bool _handedOffToPip = false;
  bool _isDrawerExpanded = false;

  final List<ScannerEvent> _events = [];
  List<ScannerEvent> _activeFocusEvents = const [];
  final Map<int, ScannerEvent> _focusByInstance = {};
  final DesktopTrackerDexController _dexController =
      DesktopTrackerDexController();

  List<int> get _effectiveMultiSlotIds {
    final merged = {..._multiSlotIds, ..._regions.multiSlotIds}.toList()
      ..sort();
    return merged;
  }

  List<ScannerEvent> get _combinedFocusEvents {
    if (_focusByInstance.length > 1) {
      final sortedKeys = _focusByInstance.keys.toList()..sort();
      return sortedKeys.map((k) => _focusByInstance[k]!).toList(growable: false);
    }
    return _activeFocusEvents;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _splitTabController = TabController(length: 3, vsync: this);
    _selectedDexId = widget.initialDexId ?? _trackerService.activeDexId;
    if (widget.initialSplitView) {
      _viewMode = MobileScannerViewMode.split;
    }

    _alertService = TrackerAlertService(
      soundPlayer: (_) {
        if (_alertService.settings.hapticEnabled) {
          unawaited(HapticFeedback.mediumImpact());
        }
      },
      visualAlertHandler: (_) {},
    );
    _templateService = widget.templateService ??
        ScannerTemplateService(
          onMutated: () => _dexProvider?.triggerAutoUpload(),
        );

    if (widget.cameraSource != null) {
      _cameraSource = widget.cameraSource!;
      _ownsCameraSource = false;
    } else {
      _cameraSource = MobileCameraSource(
        ocrDriver: createPlatformCameraOcrDriver(
          initialPreprocessProfile: widget.coordinator.settings.preprocessProfile,
        ),
        preprocessProfile: widget.coordinator.settings.preprocessProfile,
      );
      _ownsCameraSource = true;
    }

    _hardwareController = MobileCameraHardwareController(
      trackerService: _trackerService,
      cameraSource: _cameraSource,
      getScanIntervalMs: () => widget.coordinator.settings.scanIntervalMs,
      isScanningActive: () => _isScanningActive,
      disableHardwareCamera: widget.disableHardwareCamera,
      simulatePermissionDenied: widget.simulatePermissionDenied,
      availableCamerasOverride: widget.availableCamerasOverride,
    );
    _hardwareController.tryReattachExisting();

    _tutorialController = MobileScannerTutorialController(
      viewportKey: _tutViewportKey,
      modesKey: _tutModesKey,
      photoKey: _tutPhotoKey,
      pipKey: _tutPipKey,
      bottomPanelKey: _tutBottomPanelKey,
    );

    _scanMode = _cameraSource.scanMode;
    _autoPreset = _cameraSource.autoPreset;
    _regions = _cameraSource.regions;
    _multiSlotIds = List<int>.from(_regions.multiSlotIds);

    widget.coordinator.configureFormContext(
      formResolver: ScannerFormResolver(
        mlStrategy: MlVisualFormStrategy(MlFormModelManager.instance),
      ),
      pokemonLookup: _lookupPokemon,
      activeDexProvider: () {
        try {
          final prov = _dexProvider ??
              (mounted
                  ? Provider.of<DexProvider>(context, listen: false)
                  : null);
          return prov != null ? _getActiveDex(prov) : null;
        } catch (_) {
          return null;
        }
      },
      latestFrameProvider: () => _cameraSource.latestUprightFrame,
    );
    unawaited(MlFormModelManager.instance.initialize());
    unawaited(
      VisualFormColorMatcher.loadFromAsset().then((visualMatcher) {
        if (!mounted && !_handedOffToPip) return;
        widget.coordinator.configureFormContext(
          formResolver: ScannerFormResolver(
            visualMatcher: visualMatcher,
            mlStrategy: MlVisualFormStrategy(MlFormModelManager.instance),
          ),
        );
      }),
    );

    widget.coordinator.bindSource(_cameraSource);
    widget.coordinator.start();

    _trackerService.startSession(
      coordinator: widget.coordinator,
      cameraSource: _cameraSource,
      dexId: _selectedDexId,
      pipCameraPreviewBuilder: _buildPipPreviewWidget,
      onExpandFromPip: _reopenFromPip,
      onToggleTorch: _hardwareController.toggleTorch,
      ownsCameraSource: _ownsCameraSource,
    );
    _trackerService.attachPipCallbacks(
      onDisposeCamera: _hardwareController.disposeHardwareCamera,
      onDisableWakelock: _disableWakelock,
    );
    if (_trackerService.viewMode == MobileScannerViewMode.pip) {
      _trackerService.exitPipMode(targetMode: _viewMode);
    }

    _eventSub = widget.coordinator.events.listen(_onScannerEvent);
    _focusSub = widget.coordinator.activeFocusStream.listen((focusGroup) {
      if (!mounted) return;
      setState(() {
        _activeFocusEvents = focusGroup;
        if (focusGroup.isEmpty) {
          _focusByInstance.clear();
        } else {
          for (final ev in focusGroup) {
            _focusByInstance[ev.instanceIndex ?? 1] = ev;
          }
        }
      });
      if (focusGroup.isNotEmpty) {
        _refreshEvolutionFor(focusGroup.first);
      }
    });

    _routeController = RouteTrackerSessionController(
      coordinator: widget.coordinator,
      onStateChanged: () {
        if (mounted) setState(() {});
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncRouteTrackerContext(initialize: true);
    });

    unawaited(_enableWakelock());
    unawaited(_loadPersistedState());
    if (widget.templateService != null ||
        kIsWeb ||
        !io.Platform.environment.containsKey('FLUTTER_TEST')) {
      unawaited(_loadTemplates());
    }
    if (!widget.disableHardwareCamera &&
        !widget.simulatePermissionDenied &&
        _hardwareController.controller == null) {
      unawaited(_hardwareController.initHardwareCamera());
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _tutorialController.maybeShowIfNeeded(
          context,
          getViewMode: () => _viewMode,
        );
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (_handedOffToPip) return;
    _hardwareController.handleAppLifecycleChange(state);
  }

  void _attachDexProviderListener(DexProvider? next) {
    if (identical(_dexProvider, next)) return;
    _dexProvider?.removeListener(_onDexProviderChanged);
    _dexProvider = next;
    _dexProvider?.addListener(_onDexProviderChanged);
  }

  void _onDexProviderChanged() {
    if (!mounted) return;
    _syncTargetDexFilter();
    _syncRouteTrackerContext();
  }

  Map<int, Pokemon> _buildPokemonLookupMap(DexProvider? dexProv) {
    if (dexProv == null) return const {};
    try {
      return {for (final p in dexProv.allPokemon) p.id: p};
    } catch (_) {
      return const {};
    }
  }

  void _syncRouteTrackerContext({bool initialize = false}) {
    DexProvider? dexProv = _dexProvider;
    if (dexProv == null) {
      try {
        dexProv = Provider.of<DexProvider>(context, listen: false);
      } catch (_) {}
    }
    final activeDex = dexProv != null ? _getActiveDex(dexProv) : null;
    final byId = _buildPokemonLookupMap(dexProv);
    if (initialize) {
      unawaited(
        _routeController.initialize(activeDex: activeDex, pokemonById: byId),
      );
    } else {
      unawaited(
        _routeController.syncTargetDex(activeDex: activeDex, pokemonById: byId),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    try {
      final nextProv = Provider.of<DexProvider>(context, listen: false);
      _attachDexProviderListener(nextProv);
    } catch (_) {}
    _syncOcrLanguageTag();
    _syncTargetDexFilter();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _dexProvider?.removeListener(_onDexProviderChanged);
    TutorialOverlay.resetShowing();
    _splitTabController.dispose();
    _eventSub?.cancel();
    _focusSub?.cancel();
    _routeController.dispose();

    if (!_handedOffToPip) {
      unawaited(_trackerService.stopSession());
    }
    _hardwareController.dispose();
    super.dispose();
  }

  Future<void> _enableWakelock() async {
    try {
      await WakelockPlus.enable();
    } catch (_) {}
  }

  Future<void> _disableWakelock() async {
    try {
      await WakelockPlus.disable();
    } catch (_) {}
  }

  Future<void> _loadPersistedState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final regionsRaw = prefs.getString(_regionsPrefsKey);
      if (regionsRaw != null && regionsRaw.isNotEmpty && mounted) {
        final decoded = jsonDecode(regionsRaw);
        if (decoded is List) {
          final parsed = decoded
              .whereType<Map>()
              .map(
                (m) => NormalizedScanRect.fromMap(Map<String, dynamic>.from(m)),
              )
              .toList(growable: false);
          if (parsed.isNotEmpty && _regions.isEmpty) {
            setState(() => _regions = parsed);
            _trackerService.setRegions(parsed);
          }
        }
      }
      final savedMode = prefs.getString(_scanModePrefsKey);
      if (savedMode != null && mounted && _cameraSource.regions.isEmpty) {
        final mode = MobileCameraScanMode.values
            .where((m) => m.name == savedMode)
            .firstOrNull;
        if (mode != null) {
          setState(() => _scanMode = mode);
          _trackerService.setScanMode(mode);
        }
      }
      final savedSlotsRaw = prefs.getString(_multiSlotsPrefsKey);
      if (savedSlotsRaw != null && savedSlotsRaw.isNotEmpty && mounted) {
        final decodedSlots = jsonDecode(savedSlotsRaw);
        if (decodedSlots is List) {
          final slotInts = decodedSlots.whereType<int>().where((id) => id >= 2).toList()
            ..sort();
          if (slotInts.isNotEmpty && _multiSlotIds.isEmpty) {
            setState(() => _multiSlotIds = slotInts);
          }
        }
      }

      final current = widget.coordinator.settings;
      final mobileDefaultBase = current.copyWith(
        enableVisualFormDetection: false,
      );
      final savedSettings = await _persistenceService.loadScannerSettings(
        base: mobileDefaultBase,
      );
      if (!mounted) return;
      final merged = current.copyWith(
        scanIntervalMs: savedSettings.scanIntervalMs,
        autoMarkCaught: savedSettings.autoMarkCaught,
        ocrLanguage: savedSettings.ocrLanguage,
        customPatterns: savedSettings.customPatterns,
        ignoredPokemonIds: savedSettings.ignoredPokemonIds,
        enableVisualFormDetection: savedSettings.enableVisualFormDetection,
        enableMlFormDetection: savedSettings.enableMlFormDetection,
        mlFormConfidenceThreshold: savedSettings.mlFormConfidenceThreshold,
        preferMlOverColor: savedSettings.preferMlOverColor,
        dexFilterMode: savedSettings.dexFilterMode,
        routeTrackerEnabled: savedSettings.routeTrackerEnabled,
        routeSelectedGamesByDex: savedSettings.routeSelectedGamesByDex,
      );
      widget.coordinator.updateSettings(merged);
      _cameraSource.setPollInterval(
        Duration(milliseconds: merged.scanIntervalMs),
      );
      _cameraSource.setVisualFormDetectionEnabled(
        merged.enableVisualFormDetection,
      );
      _syncOcrLanguageTag();
      _syncTargetDexFilter();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _saveRegions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _regionsPrefsKey,
        jsonEncode(_regions.map((r) => r.toMap()).toList()),
      );
      await prefs.setString(_scanModePrefsKey, _scanMode.name);
      await prefs.setString(_multiSlotsPrefsKey, jsonEncode(_effectiveMultiSlotIds));
    } catch (_) {}
  }

  void _syncOcrLanguageTag() {
    String appLang = 'de';
    try {
      appLang = Provider.of<SettingsProvider>(context, listen: false)
          .effectivePokemonLanguage;
    } catch (_) {
      appLang = 'de';
    }
    widget.coordinator.setEffectiveOcrLanguage(appLang);

    final configured = widget.coordinator.settings.ocrLanguage;
    final effectiveLang =
        (configured != 'auto' && configured.isNotEmpty) ? configured : appLang;
    final mapped = WindowsDesktopBridge.mapPokemonLanguageToBcp47(effectiveLang);
    if (_cameraSource.ocrLanguageTag != mapped) {
      _cameraSource.setOcrLanguageTag(mapped);
    }
  }

  Pokemon? _lookupPokemon(int pokemonId, {DexProvider? dexProv}) {
    try {
      final prov = dexProv ??
          _dexProvider ??
          (mounted ? Provider.of<DexProvider>(context, listen: false) : null);
      if (prov == null) return null;
      for (final p in prov.allPokemon) {
        if (p.id == pokemonId) return p;
      }
    } catch (_) {}
    return null;
  }

  void _onScannerEvent(ScannerEvent event) {
    if (!mounted) return;
    _alertService.handleEvent(event);

    final dexProv = Provider.of<DexProvider>(context, listen: false);
    final poke = event.pokemonId != null
        ? _lookupPokemon(event.pokemonId!, dexProv: dexProv)
        : null;
    final stored = DesktopTrackerDexController.prepareIncomingEvent(
      event,
      targetDex: _getActiveDex(dexProv),
      autoMarkCaught: widget.coordinator.settings.autoMarkCaught,
      pokemon: poke,
    );

    setState(() {
      DesktopTrackerDexController.insertOrUpgradeFeedEvent(_events, stored);
    });

    _refreshEvolutionFor(stored);

    if (widget.coordinator.settings.autoMarkCaught &&
        stored.type.isAcquisitionEvent &&
        stored.pokemonId != null) {
      unawaited(
        _markPokemonCaughtInDex(
          stored.pokemonId!,
          formName: stored.formName,
          isShiny: stored.isShiny,
          isAlpha: stored.isAlpha,
          silent: true,
        ),
      );
    }
  }

  void _refreshEvolutionFor(ScannerEvent? event) {
    if (!mounted) return;
    final dexProv = Provider.of<DexProvider>(context, listen: false);
    final activeDex = _getActiveDex(dexProv);
    String lang = 'de';
    try {
      lang = Provider.of<SettingsProvider>(context, listen: false)
          .effectivePokemonLanguage;
    } catch (_) {}

    _dexController.refreshEvolutionStatusFor(
      event: event,
      activeDex: activeDex,
      dexProvider: dexProv,
      languageCode: lang,
      isMounted: () => mounted,
      onStatusChanged: (_) {
        if (mounted) setState(() {});
      },
      onSyncServiceStatus: _trackerService.updateEvolutionStatus,
    );
  }

  UserDex? _getActiveDex(DexProvider dexProvider) {
    final resolved =
        DesktopTrackerDexController.resolveTargetDex(dexProvider, _selectedDexId);
    if (resolved != null) {
      _selectedDexId ??= resolved.id;
    }
    return resolved;
  }

  bool _isPokemonCaughtInActiveDex(int pokemonId) {
    if (!mounted) return false;
    try {
      final dexProv = Provider.of<DexProvider>(context, listen: false);
      final dex = _getActiveDex(dexProv);
      if (dex == null) return false;
      return DexLogicHelper.isPokemonCaught(dex, pokemonId.toString());
    } catch (_) {
      return false;
    }
  }

  bool _isEventCaughtInActiveDex(ScannerEvent event) {
    if (!mounted || event.pokemonId == null) return false;
    try {
      final dexProv = Provider.of<DexProvider>(context, listen: false);
      final dex = _getActiveDex(dexProv);
      if (dex == null) return false;
      final poke = _lookupPokemon(event.pokemonId!, dexProv: dexProv);
      return DesktopTrackerDexController.isEventCaughtInDex(dex, poke, event);
    } catch (_) {
      return false;
    }
  }

  Future<void> _markPokemonCaughtInDex(
    int pokemonId, {
    String? formName,
    bool isShiny = false,
    bool isAlpha = false,
    bool silent = false,
  }) async {
    final dexProv = Provider.of<DexProvider>(context, listen: false);
    final targetDex = _getActiveDex(dexProv);
    if (targetDex == null) return;
    final poke = _lookupPokemon(pokemonId, dexProv: dexProv);
    final targetUniqueId =
        DesktopTrackerDexController.resolveNextCatchTargetUniqueId(
      targetDex: targetDex,
      pokemon: poke,
      pokemonId: pokemonId,
      formName: formName,
      isShiny: isShiny,
      isAlpha: isAlpha,
    );

    await DesktopTrackerDexController.persistCaughtStatus(
      dexProv,
      targetDex,
      pokemonId,
      targetUniqueId: targetUniqueId,
      isShiny: isShiny,
      isAlpha: isAlpha,
      onLocalStateUpdated: () {
        if (mounted) {
          setState(() {});
        }
      },
    );

    if (!mounted) return;
    setState(() {});
    _refreshEvolutionFor(_events.isNotEmpty ? _events.first : null);
    if (!silent) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('In "${targetDex.title}" eingetragen!'),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _unmarkPokemonCaughtInDex(
    int pokemonId, {
    String? formName,
  }) async {
    final dexProv = Provider.of<DexProvider>(context, listen: false);
    final targetDex = _getActiveDex(dexProv);
    if (targetDex == null) return;
    final poke = _lookupPokemon(pokemonId, dexProv: dexProv);
    final targets = DesktopTrackerDexController.resolveUncaughtTargets(
      targetDex: targetDex,
      pokemon: poke,
      pokemonId: pokemonId,
      formName: formName,
    );

    await DesktopTrackerDexController.persistUncaughtStatus(
      dexProv,
      targetDex,
      pokemonId,
      targetUniqueId: targets.targetUniqueId,
      targetUniqueIds: targets.targetUniqueIds,
      skipSaveIfUnchanged: true,
      onLocalStateUpdated: () {
        if (mounted) {
          setState(() {});
        }
      },
    );

    if (!mounted) return;
    setState(() {});
    _refreshEvolutionFor(_events.isNotEmpty ? _events.first : null);
  }

  Future<void> _importAndScanPhoto() async {
    final frame = await CameraImageConverter.pickAndDecodePhotoFrame(
      overridePicker: widget.photoFramePicker,
    );
    if (frame == null || !mounted) return;
    await _cameraSource.processPhotoFrame(frame);
  }

  void _selectBrushTarget(CameraBrushTarget target) {
    setState(() {
      _activeBrushTarget = target;
      _scanMode = MobileCameraScanMode.customRegions;
      _isEditingRegions = true;
    });
    _trackerService.setScanMode(MobileCameraScanMode.customRegions);
    unawaited(_saveRegions());
  }

  void _addMultiSlot() {
    final nextSlot = _regions.nextMultiSlotId(_multiSlotIds);
    setState(() {
      _multiSlotIds = [..._effectiveMultiSlotIds, nextSlot]..sort();
      _activeBrushTarget = CameraBrushTarget.multiScan(nextSlot);
      _scanMode = MobileCameraScanMode.customRegions;
      _isEditingRegions = true;
    });
    _trackerService.setScanMode(MobileCameraScanMode.customRegions);
    unawaited(_saveRegions());
  }

  void _removeMultiSlot(int slotId) {
    final nextRegions =
        _regions.where((r) => r.slotId != slotId).toList(growable: false);
    setState(() {
      _multiSlotIds = _multiSlotIds.where((id) => id != slotId).toList();
      _focusByInstance.remove(slotId);
      if (_activeBrushTarget.slotId == slotId &&
          _activeBrushTarget.role == CameraZoneRole.multiInstance) {
        _activeBrushTarget = CameraBrushTarget.zoneA();
      }
      _regions = nextRegions;
    });
    _trackerService.setRegions(nextRegions);
    unawaited(_saveRegions());
  }

  void _toggleMultiSlotEnabled(int slotId) {
    final slotRegions = _regions.where((r) => r.slotId == slotId).toList();
    if (slotRegions.isEmpty) return;
    final enableNext = !slotRegions.every((r) => r.enabled);
    _updateRegions(
      _regions
          .map((r) => r.slotId == slotId ? r.copyWith(enabled: enableNext) : r)
          .toList(growable: false),
    );
  }

  void _setScanMode(MobileCameraScanMode mode) {
    setState(() => _scanMode = mode);
    _trackerService.setScanMode(mode);
    unawaited(_saveRegions());
  }

  void _updateRegions(List<NormalizedScanRect> next) {
    setState(() => _regions = next);
    _trackerService.setRegions(next);
    unawaited(_saveRegions());
  }

  void _toggleScanning() {
    setState(() {
      _isScanningActive = !_isScanningActive;
      if (_isScanningActive) {
        widget.coordinator.start();
        unawaited(_hardwareController.framePump?.resume());
      } else {
        widget.coordinator.stop();
        unawaited(_hardwareController.framePump?.pause());
      }
    });
    _trackerService.isPausedNotifier.value = !_isScanningActive;
  }

  void _minimizeToPip() {
    _handedOffToPip = true;
    _trackerService.attachPipCallbacks(
      pipCameraPreviewBuilder: _buildPipPreviewWidget,
      onExpandFromPip: _reopenFromPip,
      onToggleTorch: _hardwareController.toggleTorch,
      onDisposeCamera: _hardwareController.disposeHardwareCamera,
      onDisableWakelock: _disableWakelock,
    );
    _trackerService.enterPipMode();
    Navigator.of(context).pop();
  }

  void _reopenFromPip() {
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;
    nav.push(
      MaterialPageRoute(
        builder: (_) => MobileCameraTrackerScreen(
          coordinator: widget.coordinator,
          cameraSource: _cameraSource,
          initialDexId: _selectedDexId,
          disableHardwareCamera: widget.disableHardwareCamera,
          simulatePermissionDenied: widget.simulatePermissionDenied,
          photoFramePicker: widget.photoFramePicker,
          availableCamerasOverride: widget.availableCamerasOverride,
        ),
      ),
    );
  }

  Widget _buildPipPreviewWidget(BuildContext context) {
    final ctrl = _hardwareController.controller;
    if (ctrl != null && ctrl.value.isInitialized) {
      return CameraPreview(ctrl);
    }
    return Container(
      color: const Color(0xFF151822),
      child: const Center(
        child: Icon(Icons.photo_camera, color: Colors.white30, size: 26),
      ),
    );
  }

  void _openTargetDexModal(DexProvider dexProv) {
    showDialog(
      context: context,
      builder: (ctx) => DexSelectionModal(
        userDexes: dexProv.userDexes,
        selectedDexId: _selectedDexId,
        onDexSelected: (dex) {
          setState(() => _selectedDexId = dex.id);
          _trackerService.setActiveDexId(dex.id);
          _syncTargetDexFilter(dexProvider: dexProv);
          Navigator.of(ctx).pop();
        },
      ),
    );
  }

  void _openCustomPatternsDialog() {
    showDialog(
      context: context,
      builder: (ctx) => CustomPatternStudioDialog(
        initialPatterns: widget.coordinator.settings.customPatterns,
        matcher: widget.coordinator.matcher,
        initialProfile: widget.coordinator.settings.preprocessProfile,
        onPatternsChanged: (patterns) {
          final next = widget.coordinator.settings.copyWith(
            customPatterns: patterns,
          );
          widget.coordinator.updateSettings(next);
          unawaited(_persistenceService.saveScannerSettings(next));
          setState(() {});
        },
        onRunPhotoOcr: (frame, profile) async {
          final lines = await _cameraSource.ocrDriver.recognizeText(frame);
          return OcrRecognitionResult(
            lines: lines,
            resolvedLanguageTag: _cameraSource.ocrLanguageTag,
          );
        },
      ),
    );
  }

  Future<void> _openEventCorrectionDialog(int index) async {
    if (index < 0 || index >= _events.length) return;
    final targetEvent = _events[index];
    final dexProv = Provider.of<DexProvider>(context, listen: false);
    await showMobileEventCorrectionDialog(
      context: context,
      event: targetEvent,
      allPokemon: dexProv.allPokemon,
      onEventUpdated: (updated) {
        final liveIndex = _events.indexOf(targetEvent);
        final resolvedIndex =
            liveIndex >= 0 ? liveIndex : (index < _events.length ? index : -1);
        if (resolvedIndex < 0) return;

        if (updated.pokemonId != null) {
          unawaited(
            _applyMobileEventCorrection(resolvedIndex, updated, dexProv),
          );
        } else {
          setState(() => _events[resolvedIndex] = updated);
        }
      },
    );
  }

  Future<void> _selectEventForm(
    ScannerEvent targetEvent,
    String? newFormName,
    int? newImageId,
  ) async {
    final dexProv = Provider.of<DexProvider>(context, listen: false);
    final idx = _events.indexOf(targetEvent);
    if (idx >= 0 && targetEvent.pokemonId != null) {
      await DesktopTrackerDexController.correctEventAt(
        events: _events,
        index: idx,
        newPokemonId: targetEvent.pokemonId!,
        newPokemonName: targetEvent.matchedName,
        dexProvider: dexProv,
        targetDex: _getActiveDex(dexProv),
        autoMarkCaught: widget.coordinator.settings.autoMarkCaught,
        newFormName: newFormName,
        newFormImageId: newImageId,
        clearForm: newFormName == null,
        newPokemon: _lookupPokemon(targetEvent.pokemonId!, dexProv: dexProv),
      );
    }
    final focusIdx = _activeFocusEvents.indexOf(targetEvent);
    if (focusIdx >= 0 && mounted) {
      final updatedFocus = List<ScannerEvent>.from(_activeFocusEvents);
      updatedFocus[focusIdx] = targetEvent.copyWith(
        formName: newFormName,
        formImageId: newImageId,
        formDetectionSource: FormDetectionSource.manual,
        clearForm: newFormName == null,
      );
      setState(() => _activeFocusEvents = updatedFocus);
    } else if (mounted) {
      setState(() {});
    }
  }

  Future<void> _applyMobileEventCorrection(
    int index,
    ScannerEvent updated,
    DexProvider dexProv,
  ) async {
    if (index < 0 || index >= _events.length || updated.pokemonId == null) {
      return;
    }
    await DesktopTrackerDexController.correctEventAt(
      events: _events,
      index: index,
      newPokemonId: updated.pokemonId!,
      newPokemonName: updated.matchedName,
      dexProvider: dexProv,
      targetDex: _getActiveDex(dexProv),
      autoMarkCaught: widget.coordinator.settings.autoMarkCaught,
      newType: updated.type,
      isShiny: updated.isShiny,
      isAlpha: updated.isAlpha,
      newFormName: updated.formName,
      newFormImageId: updated.formImageId,
      clearForm: updated.formName == null,
      newPokemon: _lookupPokemon(updated.pokemonId!, dexProv: dexProv),
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadTemplates() async {
    final loaded =
        await _templateService.loadTemplates(kind: ScannerTemplateKind.camera);
    if (!mounted) return;
    setState(() {
      _cameraTemplates = loaded;
      if (_activeCameraTemplateId != null &&
          !loaded.any((e) => e.id == _activeCameraTemplateId)) {
        _activeCameraTemplateId = null;
      }
    });
  }

  ScannerTemplate? _findActiveTemplate() {
    if (_activeCameraTemplateId == null) return null;
    for (final tpl in _cameraTemplates) {
      if (tpl.id == _activeCameraTemplateId) return tpl;
    }
    return null;
  }

  Future<void> _saveCurrentTemplate() async {
    final active = _findActiveTemplate();
    final result = await showSaveScannerTemplateDialog(
      context,
      activeTemplate: active,
    );
    if (result == null || !mounted) return;
    try {
      ScannerTemplate saved;
      if (result.updateExisting && active != null) {
        saved = await _templateService.updateTemplate(
          active.copyWith(
            settings: widget.coordinator.settings,
            cameraScanMode: _scanMode,
            cameraAutoPreset: _autoPreset,
            cameraRegions: _regions,
            cameraMultiSlotIds: _effectiveMultiSlotIds,
          ),
        );
      } else {
        saved = await _templateService.saveNewTemplate(
          name: result.name,
          kind: ScannerTemplateKind.camera,
          settings: widget.coordinator.settings,
          cameraScanMode: _scanMode,
          cameraAutoPreset: _autoPreset,
          cameraRegions: _regions,
          cameraMultiSlotIds: _effectiveMultiSlotIds,
        );
      }
      await _loadTemplates();
      if (!mounted) return;
      setState(() => _activeCameraTemplateId = saved.id);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.updateExisting
                ? t.scanner_tpl_updated_toast.replaceAll('{name}', saved.name)
                : t.scanner_tpl_saved_toast.replaceAll('{name}', saved.name),
          ),
        ),
      );
    } catch (e) {
      debugPrint('Failed to save camera template: $e');
    }
  }

  Future<void> _applyTemplate(ScannerTemplate tpl) async {
    _isApplyingTemplate = true;
    try {
      setState(() {
        _activeCameraTemplateId = tpl.id;
        _scanMode = tpl.cameraScanMode;
        _autoPreset = tpl.cameraAutoPreset;
        _regions = List.unmodifiable(tpl.cameraRegions);
        _multiSlotIds = List<int>.from(tpl.cameraMultiSlotIds);
      });
      _trackerService.setScanMode(tpl.cameraScanMode);
      _trackerService.setRegions(tpl.cameraRegions);
      _cameraSource
        ..setScanMode(tpl.cameraScanMode)
        ..setAutoPreset(tpl.cameraAutoPreset)
        ..setRegions(tpl.cameraRegions);
      _updateSettings(tpl.settings);
      unawaited(_saveRegions());
    } finally {
      _isApplyingTemplate = false;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            t.scanner_tpl_applied_toast.replaceAll('{name}', tpl.name),
          ),
        ),
      );
    }
  }

  Future<void> _openTemplatesBottomSheet() async {
    await showScannerTemplateBottomSheet(
      context,
      title: t.scanner_tpl_camera_title,
      templates: _cameraTemplates,
      activeTemplateId: _activeCameraTemplateId,
      onSaveCurrent: _saveCurrentTemplate,
      onApply: _applyTemplate,
      onRename: (id, name) async {
        await _templateService.renameTemplate(id, name);
        await _loadTemplates();
      },
      onDuplicate: (tpl) async {
        await _templateService.duplicateTemplate(
          tpl,
          copySuffix: t.scanner_tpl_copy_suffix,
        );
        await _loadTemplates();
      },
      onDelete: (id) async {
        await _templateService.deleteTemplate(id);
        await _loadTemplates();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(t.scanner_tpl_deleted_toast)),
          );
        }
      },
      onExportSingle: (tpl) async {
        final path = await _templateService.exportTemplatesToFile([tpl]);
        if (path != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(t.scanner_tpl_exported_toast)),
          );
        }
      },
      onExportAll: () async {
        final path =
            await _templateService.exportTemplatesToFile(_cameraTemplates);
        if (path != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(t.scanner_tpl_exported_toast)),
          );
        }
      },
      onImport: () async {
        final imported = await _templateService.importTemplatesFromFile();
        if (imported == null || !mounted) return;
        if (imported == 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(t.scanner_tpl_import_empty)),
          );
          return;
        }
        await _loadTemplates();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                t.scanner_tpl_imported_toast.replaceAll('{count}', '$imported'),
              ),
            ),
          );
        }
      },
      onReload: () async {
        await _loadTemplates();
        return _cameraTemplates;
      },
    );
  }

  void _syncTargetDexFilter({DexProvider? dexProvider}) {
    DexProvider? dexProv = dexProvider ?? _dexProvider;
    if (dexProv == null && mounted) {
      try {
        dexProv = Provider.of<DexProvider>(context, listen: false);
      } catch (_) {}
    }
    DesktopTrackerDexController.syncTargetDexFilter(
      dexProvider: dexProv,
      selectedDexId: _selectedDexId,
      coordinator: widget.coordinator,
    );
  }

  void _updateSettings(ScannerSettings next) {
    widget.coordinator.updateSettings(next);
    _cameraSource.setPollInterval(Duration(milliseconds: next.scanIntervalMs));
    _cameraSource.setPreprocessProfile(next.preprocessProfile);
    _cameraSource.setVisualFormDetectionEnabled(
      next.enableVisualFormDetection,
    );
    _syncOcrLanguageTag();
    _syncTargetDexFilter();
    unawaited(_persistenceService.saveScannerSettings(next));
    if (!_isApplyingTemplate) {
      setState(() {});
    }
  }

  void _ignorePokemon(int pokemonId, {String? displayName}) {
    final cur = widget.coordinator.settings.ignoredPokemonIds;
    if (cur.contains(pokemonId)) return;
    _updateSettings(
      widget.coordinator.settings.copyWith(
        ignoredPokemonIds: [...cur, pokemonId],
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${displayName ?? '#$pokemonId'} wird ignoriert.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _unignorePokemon(int pokemonId) {
    final cur = widget.coordinator.settings.ignoredPokemonIds;
    _updateSettings(
      widget.coordinator.settings.copyWith(
        ignoredPokemonIds: cur.where((id) => id != pokemonId).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dexProv = Provider.of<DexProvider>(context);
    final activeDex = _getActiveDex(dexProv);
    final byId = {for (final p in dexProv.allPokemon) p.id: p};
    final media = MediaQuery.sizeOf(context);
    final isLandscape = media.width > media.height && media.height < 520;
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: _hardwareController,
      builder: (context, _) {
        return PopScope(
          canPop: true,
          child: Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            body: SafeArea(
              child: _viewMode == MobileScannerViewMode.split
                  ? _buildSplitLayout(
                      dexProv: dexProv,
                      activeDex: activeDex,
                      byId: byId,
                      isLandscape: isLandscape,
                    )
                  : _buildFullscreenLayout(
                      dexProv: dexProv,
                      activeDex: activeDex,
                      byId: byId,
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopToolbar(DexProvider dexProv, UserDex? activeDex) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const Key('mobile_tracker_top_toolbar'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(Icons.arrow_back, color: colors.onSurface, size: 20),
              tooltip: 'Schließen',
              visualDensity: VisualDensity.compact,
              onPressed: () => Navigator.of(context).pop(),
            ),
            InkWell(
              onTap: () => _openTargetDexModal(dexProv),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.menu_book, size: 14, color: colors.primary),
                    const SizedBox(width: 4),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 110),
                      child: Text(
                        activeDex?.title ?? 'Ziel-Dex',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.onSurface,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            KeyedSubtree(
              key: _tutModesKey,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ChoiceChip(
                    key: const Key('btn_scan_mode_auto'),
                    label: const Text('Auto', style: TextStyle(fontSize: 11)),
                    selected: _scanMode == MobileCameraScanMode.autoFull,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) =>
                        _setScanMode(MobileCameraScanMode.autoFull),
                  ),
                  const SizedBox(width: 4),
                  ChoiceChip(
                    key: const Key('btn_scan_mode_draw'),
                    label: const Text('Vierecke', style: TextStyle(fontSize: 11)),
                    selected: _scanMode == MobileCameraScanMode.customRegions,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) =>
                        _setScanMode(MobileCameraScanMode.customRegions),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            if (_cameraSource.ocrDriver is WebOcrStatusReportingDriver)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ValueListenableBuilder<WebOcrEngineStatus>(
                  valueListenable:
                      (_cameraSource.ocrDriver as WebOcrStatusReportingDriver)
                          .statusListenable,
                  builder: (context, status, _) {
                    return Container(
                      key: const Key('web_ocr_status_pill'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.secondaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        status.displayLabelDe,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: colors.onSecondaryContainer,
                        ),
                      ),
                    );
                  },
                ),
              ),
            KeyedSubtree(
              key: _tutPhotoKey,
              child: IconButton(
                key: const Key('btn_import_photo_scan'),
                icon: Icon(
                  Icons.photo_library_outlined,
                  color: colors.onSurface,
                  size: 20,
                ),
                tooltip: 'Foto scannen',
                visualDensity: VisualDensity.compact,
                onPressed: _importAndScanPhoto,
              ),
            ),
            KeyedSubtree(
              key: _tutPipKey,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: const Key('btn_toggle_split_view'),
                    icon: Icon(
                      _viewMode == MobileScannerViewMode.split
                          ? Icons.fullscreen
                          : Icons.view_agenda_outlined,
                      color: colors.primary,
                      size: 20,
                    ),
                    tooltip: _viewMode == MobileScannerViewMode.split
                        ? 'Vollbild'
                        : 'Split-Screen',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      final next = _viewMode == MobileScannerViewMode.split
                          ? MobileScannerViewMode.fullscreen
                          : MobileScannerViewMode.split;
                      setState(() => _viewMode = next);
                      _trackerService.setViewMode(next);
                    },
                  ),
                  IconButton(
                    key: const Key('btn_minimize_to_pip'),
                    icon: Icon(
                      Icons.picture_in_picture_alt,
                      color: colors.onSurface,
                      size: 20,
                    ),
                    tooltip: 'Als Mini-Fenster (PiP)',
                    visualDensity: VisualDensity.compact,
                    onPressed: _minimizeToPip,
                  ),
                  IconButton(
                    key: const Key('btn_mobile_templates_toolbar'),
                    icon: Icon(
                      Icons.layers_outlined,
                      color: colors.onSurface,
                      size: 20,
                    ),
                    tooltip: _resolveTranslations(context)
                        .scanner_tpl_manage_tooltip,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => unawaited(_openTemplatesBottomSheet()),
                  ),
                ],
              ),
            ),
            IconButton(
              key: const Key('btn_mobile_scanner_help'),
              icon: Icon(
                Icons.help_outline,
                color: colors.primary,
                size: 20,
              ),
              tooltip: 'Scanner-Tutorial',
              visualDensity: VisualDensity.compact,
              onPressed: () => _tutorialController.startTutorial(
                context,
                getViewMode: () => _viewMode,
                force: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildViewport() {
    return MobileCameraViewport(
      tutorialKey: _tutViewportKey,
      cameraController: _hardwareController.controller,
      permissionDenied: _hardwareController.permissionDenied,
      isInitializingCamera: _hardwareController.isInitializing,
      cameraErrorText: _hardwareController.cameraErrorText,
      livePreviewAspectRatio: _hardwareController.livePreviewAspectRatio,
      scanMode: _scanMode,
      autoPreset: _autoPreset,
      regions: _regions,
      activeBrushTarget: _activeBrushTarget,
      isEditingRegions: _isEditingRegions,
      isScanningActive: _isScanningActive,
      supportsTorchControl: _hardwareController.supportsTorchControl,
      torchEnabled: _hardwareController.torchEnabled,
      cameraCount: _hardwareController.cameras.length,
      staticPreviewBytes: widget.staticPreviewBytes,
      onRegionsChanged: _updateRegions,
      onTapCameraFocus: _hardwareController.handleTapCameraFocus,
      onRetryCamera: () => unawaited(_hardwareController.initHardwareCamera()),
      onImportPhoto: _importAndScanPhoto,
      onToggleScanning: _toggleScanning,
      onToggleTorch: () => unawaited(_hardwareController.toggleTorch()),
      onSwitchCamera: () => unawaited(_hardwareController.switchCamera()),
      onTriggerManualScan: () => unawaited(_cameraSource.triggerSingleScan()),
    );
  }

  Widget _buildBrushBar() {
    return MobileDrawBrushBar(
      activeBrushTarget: _activeBrushTarget,
      multiSlotIds: _effectiveMultiSlotIds,
      isEditingRegions: _isEditingRegions,
      onSelectBrushTarget: (target) =>
          setState(() => _activeBrushTarget = target),
      onAddMultiSlot: _addMultiSlot,
      onEditingChanged: (v) => setState(() => _isEditingRegions = v),
      onOpenTemplates: () => unawaited(_openTemplatesBottomSheet()),
      templateCount: _cameraTemplates.length,
    );
  }

  Widget _buildFullscreenLayout({
    required DexProvider dexProv,
    required UserDex? activeDex,
    required Map<int, Pokemon> byId,
  }) {
    final focusEvent = _activeFocusEvents.isNotEmpty
        ? _activeFocusEvents.first
        : (_events.isNotEmpty ? _events.first : null);
    final mediaH = MediaQuery.sizeOf(context).height;

    return Column(
      children: [
        _buildTopToolbar(dexProv, activeDex),
        if (_scanMode == MobileCameraScanMode.customRegions) _buildBrushBar(),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildViewport(),
              if (focusEvent != null)
                Positioned(
                  left: 10,
                  right: 52,
                  bottom: 8,
                  child: MobileCompactFocusPill(
                    event: focusEvent,
                    pokemon: focusEvent.pokemonId != null
                        ? byId[focusEvent.pokemonId!]
                        : null,
                    isCaught: _isEventCaughtInActiveDex(focusEvent),
                    evolutionStatus: _dexController.activeEvolutionStatus,
                    onSelectForm: _selectEventForm,
                    onMarkCaught: focusEvent.pokemonId != null
                        ? () => unawaited(
                              _markPokemonCaughtInDex(
                                focusEvent.pokemonId!,
                                formName: focusEvent.formName,
                                isShiny: focusEvent.isShiny,
                                isAlpha: focusEvent.isAlpha,
                              ),
                            )
                        : null,
                    onUnmarkCaught: focusEvent.pokemonId != null
                        ? () => unawaited(
                              _unmarkPokemonCaughtInDex(
                                focusEvent.pokemonId!,
                                formName: focusEvent.formName,
                              ),
                            )
                        : null,
                  ),
                ),
            ],
          ),
        ),
        MobileFullscreenBottomPanel(
          tutorialKey: _tutBottomPanelKey,
          isExpanded: _isDrawerExpanded,
          eventCount: _events.length,
          activeDex: activeDex,
          dexFilterMode: widget.coordinator.settings.dexFilterMode,
          allowedPokemonCount: widget.coordinator.activeAllowedPokemonIds?.length,
          maxHeight: math.max(90, mediaH * 0.42),
          onExpandedChanged: (v) => setState(() => _isDrawerExpanded = v),
          buildTabbedPanel: (headerAction) => _buildTabbedPanel(
            activeDex: activeDex,
            byId: byId,
            headerAction: headerAction,
          ),
        ),
      ],
    );
  }

  Widget _buildSplitLayout({
    required DexProvider dexProv,
    required UserDex? activeDex,
    required Map<int, Pokemon> byId,
    required bool isLandscape,
  }) {
    final content = isLandscape
        ? Row(
            children: [
              Expanded(flex: 5, child: _buildViewport()),
              Expanded(
                flex: 6,
                child: _buildTabbedPanel(activeDex: activeDex, byId: byId),
              ),
            ],
          )
        : Column(
            children: [
              Expanded(flex: 4, child: _buildViewport()),
              Expanded(
                flex: 6,
                child: _buildTabbedPanel(activeDex: activeDex, byId: byId),
              ),
            ],
          );

    return Column(
      children: [
        _buildTopToolbar(dexProv, activeDex),
        if (_scanMode == MobileCameraScanMode.customRegions) _buildBrushBar(),
        Expanded(child: content),
      ],
    );
  }

  Widget _buildTabbedPanel({
    required UserDex? activeDex,
    required Map<int, Pokemon> byId,
    Widget? headerAction,
  }) {
    final dexProv = Provider.of<DexProvider>(context, listen: false);
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLowest,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TabBar(
                  controller: _splitTabController,
                  isScrollable: false,
                  labelStyle: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                  tabs: const [
                    Tab(key: Key('split_tab_focus'), text: 'Fokus & Dex'),
                    Tab(key: Key('split_tab_zones'), text: 'Zonen & Kamera'),
                    Tab(key: Key('split_tab_feed'), text: 'Feed & Diagnose'),
                  ],
                ),
              ),
              ?headerAction,
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _splitTabController,
              children: [
                MobileFocusDexTab(
                  activeDex: activeDex,
                  activeFocusEvents: _combinedFocusEvents,
                  latestEvent: _events.isNotEmpty ? _events.first : null,
                  evolutionStatus: _dexController.activeEvolutionStatus,
                  pokemonById: byId,
                  ignoredPokemonIds:
                      widget.coordinator.settings.ignoredPokemonIds,
                  routeTrackerCard:
                      widget.coordinator.settings.routeTrackerEnabled
                          ? LiveRouteTrackerCard(
                              routeState: _routeController.activeRoute,
                              isLoading: _routeController.isLoadingRoute,
                              onSearchLocations:
                                  _routeController.searchLocations,
                              onSelectManualRoute:
                                  _routeController.selectManualRoute,
                              onClearRoute: _routeController.clearRoute,
                              onToggleGameVersion: (version) {
                                unawaited(
                                  _routeController.toggleGameVersion(
                                    version,
                                    activeDex: activeDex,
                                    pokemonById: byId,
                                    onPersistGames: (updatedGames) async {
                                      final dexId = activeDex?.id ?? '';
                                      final nextMap =
                                          Map<String, List<String>>.from(
                                        widget.coordinator.settings
                                            .routeSelectedGamesByDex,
                                      )..[dexId] = updatedGames;
                                      final nextSettings =
                                          widget.coordinator.settings.copyWith(
                                        routeSelectedGamesByDex: nextMap,
                                      );
                                      widget.coordinator
                                          .updateSettings(nextSettings);
                                      await _persistenceService
                                          .saveScannerSettings(nextSettings);
                                    },
                                  ),
                                );
                              },
                              onMarkCaught: (pokemonId) => unawaited(
                                _markPokemonCaughtInDex(pokemonId),
                              ),
                              onPokemonTap: (pokemonId) =>
                                  ScannerPokemonNavigationHelper.openPokemonInfo(
                                context,
                                event: ScannerEvent(
                                  type: ScannerEventType.encounter,
                                  rawText: '#$pokemonId',
                                  matchedName: byId[pokemonId]?.getName(
                                        LocaleSettings.currentLocale.languageCode,
                                      ) ??
                                      '#$pokemonId',
                                  pokemonId: pokemonId,
                                  confidence: 1.0,
                                  timestamp: DateTime.now(),
                                ),
                                activeDex: activeDex,
                              ),
                            )
                          : null,
                  isPokemonCaught: _isPokemonCaughtInActiveDex,
                  isEventCaught: _isEventCaughtInActiveDex,
                  onSelectDex: () => _openTargetDexModal(dexProv),
                  onOpenStarterFilterInfo: () =>
                      showMobileStarterFilterDialog(context),
                  onUnignorePokemon: _unignorePokemon,
                  onIgnorePokemon: _ignorePokemon,
                  onSelectForm: _selectEventForm,
                  onMarkCaught: (pid, {isShiny = false, isAlpha = false}) =>
                      unawaited(
                    _markPokemonCaughtInDex(
                      pid,
                      isShiny: isShiny,
                      isAlpha: isAlpha,
                    ),
                  ),
                  onMarkEventCaught: (ev) async {
                    if (ev.pokemonId == null) return;
                    await _markPokemonCaughtInDex(
                      ev.pokemonId!,
                      formName: ev.formName,
                      isShiny: ev.isShiny,
                      isAlpha: ev.isAlpha,
                    );
                  },
                  onUnmarkCaught: (pid) =>
                      unawaited(_unmarkPokemonCaughtInDex(pid)),
                  onUnmarkEventCaught: (ev) async {
                    if (ev.pokemonId == null) return;
                    await _unmarkPokemonCaughtInDex(
                      ev.pokemonId!,
                      formName: ev.formName,
                    );
                  },
                  onOpenPokemonInfo: (ev) =>
                      ScannerPokemonNavigationHelper.openPokemonInfo(
                    context,
                    event: ev,
                    activeDex: activeDex,
                  ),
                ),
                MobileZonesCameraTab(
                  zonesConfig: MobileZonesEditConfig(
                    scanMode: _scanMode,
                    autoPreset: _autoPreset,
                    regions: _regions,
                    activeBrushTarget: _activeBrushTarget,
                    multiSlotIds: _effectiveMultiSlotIds,
                    isEditingRegions: _isEditingRegions,
                  ),
                  hardwareConfig: MobileCameraHardwareConfig(
                    torchEnabled: _hardwareController.torchEnabled,
                    zoomLevel: _hardwareController.zoomLevel,
                    minZoom: _hardwareController.minZoom,
                    maxZoom: _hardwareController.maxZoom,
                    cameras: _hardwareController.cameras,
                    selectedCameraIndex: _hardwareController.selectedCameraIndex,
                  ),
                  settings: widget.coordinator.settings,
                  ocrLanguageCode: widget.coordinator.settings.ocrLanguage,
                  alertSettings: _alertService.settings,
                  onScanModeChanged: _setScanMode,
                  onAutoPresetChanged: (p) {
                    setState(() => _autoPreset = p);
                    _cameraSource.setAutoPreset(p);
                  },
                  onSelectBrushTarget: _selectBrushTarget,
                  onEditingChanged: (v) =>
                      setState(() => _isEditingRegions = v),
                  onAddMultiSlot: _addMultiSlot,
                  onRemoveMultiSlot: _removeMultiSlot,
                  onToggleMultiSlotEnabled: _toggleMultiSlotEnabled,
                  onClearRegions: () => _updateRegions(const []),
                  onDeleteRegion: (id) => _updateRegions(
                    _regions.where((r) => r.id != id).toList(),
                  ),
                  onToggleRegionEnabled: (id) => _updateRegions(
                    _regions
                        .map(
                          (r) => r.id == id ? r.copyWith(enabled: !r.enabled) : r,
                        )
                        .toList(),
                  ),
                  onToggleTorch: () =>
                      unawaited(_hardwareController.toggleTorch()),
                  onZoomChanged: (z) =>
                      unawaited(_hardwareController.setZoom(z)),
                  onSelectCameraIndex: (idx) =>
                      unawaited(_hardwareController.selectCameraByIndex(idx)),
                  onSwitchCamera: () =>
                      unawaited(_hardwareController.switchCamera()),
                  onImportPhoto: () => unawaited(_importAndScanPhoto()),
                  onSettingsChanged: _updateSettings,
                  onOcrLanguageChanged: (lang) {
                    _updateSettings(
                      widget.coordinator.settings.copyWith(ocrLanguage: lang),
                    );
                    _syncOcrLanguageTag();
                  },
                  onAlertSettingsChanged: (a) {
                    setState(() => _alertService.updateSettings(a));
                  },
                  onOpenCustomPatterns: _openCustomPatternsDialog,
                ),
                MobileFeedDiagnoseTab(
                  events: _events,
                  cameraSource: _cameraSource,
                  pokemonById: byId,
                  onCorrectEvent: (i) =>
                      unawaited(_openEventCorrectionDialog(i)),
                  onDeleteEvent: (i) {
                    if (i >= 0 && i < _events.length) {
                      setState(() => _events.removeAt(i));
                    }
                  },
                  onMarkCaught: (pid, {isShiny = false, isAlpha = false}) =>
                      unawaited(
                    _markPokemonCaughtInDex(
                      pid,
                      isShiny: isShiny,
                      isAlpha: isAlpha,
                    ),
                  ),
                  onMarkEventCaught: (ev) async {
                    if (ev.pokemonId == null) return;
                    await _markPokemonCaughtInDex(
                      ev.pokemonId!,
                      formName: ev.formName,
                      isShiny: ev.isShiny,
                      isAlpha: ev.isAlpha,
                    );
                  },
                  isEventCaught: _isEventCaughtInActiveDex,
                  onUnmarkCaught: (pid) =>
                      unawaited(_unmarkPokemonCaughtInDex(pid)),
                  onUnmarkEventCaught: (ev) async {
                    if (ev.pokemonId == null) return;
                    await _unmarkPokemonCaughtInDex(
                      ev.pokemonId!,
                      formName: ev.formName,
                    );
                  },
                  onOpenPokemonInfo: (ev) =>
                      ScannerPokemonNavigationHelper.openPokemonInfo(
                    context,
                    event: ev,
                    activeDex: activeDex,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
