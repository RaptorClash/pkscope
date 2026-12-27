import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../i18n/strings.g.dart';
import '../../../../services/desktop_tracker/tracker_alert_service.dart';
import '../../../../services/mobile_scanner/camera_scan_region.dart';
import '../../../../services/scanner_core/ml/ml_form_model_manager.dart';
import '../../../../services/scanner_core/models/scanner_settings.dart';
import '../../../../widgets/scanner/ml_form_model_card.dart';

Translations _resolveTranslations(BuildContext context) {
  try {
    return Translations.of(context);
  } catch (_) {
    return t;
  }
}
class MobileCameraHardwareConfig {
  final bool torchEnabled;
  final double zoomLevel;
  final double minZoom;
  final double maxZoom;
  final List<CameraDescription> cameras;
  final int selectedCameraIndex;

  const MobileCameraHardwareConfig({
    this.torchEnabled = false,
    this.zoomLevel = 1.0,
    this.minZoom = 1.0,
    this.maxZoom = 1.0,
    this.cameras = const [],
    this.selectedCameraIndex = 0,
  });
}

/// Grouped scan zone and multi-instance editor state for [MobileZonesCameraTab].
class MobileZonesEditConfig {
  final MobileCameraScanMode scanMode;
  final ScanRegionPreset autoPreset;
  final List<NormalizedScanRect> regions;
  final CameraBrushTarget activeBrushTarget;
  final List<int> multiSlotIds;
  final bool isEditingRegions;

  const MobileZonesEditConfig({
    required this.scanMode,
    required this.autoPreset,
    required this.regions,
    required this.activeBrushTarget,
    required this.multiSlotIds,
    required this.isEditingRegions,
  });
}

/// Tab 2: Auto vs. Draw rectangle management, paired Multi-Instance Zone A/B cards,
/// camera selection dropdown & hardware controls, and OCR language & preprocessing.
class MobileZonesCameraTab extends StatelessWidget {
  final MobileCameraHardwareConfig? hardwareConfig;
  final MobileZonesEditConfig? zonesConfig;
  final MobileCameraScanMode? scanMode;
  final ScanRegionPreset? autoPreset;
  final List<NormalizedScanRect>? regions;
  final CameraBrushTarget? activeBrushTarget;
  final List<int>? multiSlotIds;
  final bool? isEditingRegions;
  final ScannerSettings settings;
  final String ocrLanguageCode;
  final TrackerAlertSettings alertSettings;
  final bool? torchEnabled;
  final double? zoomLevel;
  final double? minZoom;
  final double? maxZoom;
  final List<CameraDescription>? cameras;
  final int? selectedCameraIndex;
  final ValueChanged<MobileCameraScanMode> onScanModeChanged;
  final ValueChanged<ScanRegionPreset> onAutoPresetChanged;
  final ValueChanged<CameraBrushTarget> onSelectBrushTarget;
  final ValueChanged<bool> onEditingChanged;
  final VoidCallback onAddMultiSlot;
  final ValueChanged<int> onRemoveMultiSlot;
  final ValueChanged<int> onToggleMultiSlotEnabled;
  final VoidCallback onClearRegions;
  final ValueChanged<String> onDeleteRegion;
  final ValueChanged<String> onToggleRegionEnabled;
  final VoidCallback onToggleTorch;
  final ValueChanged<double> onZoomChanged;
  final ValueChanged<int> onSelectCameraIndex;
  final VoidCallback onSwitchCamera;
  final VoidCallback onImportPhoto;
  final ValueChanged<ScannerSettings> onSettingsChanged;
  final ValueChanged<String> onOcrLanguageChanged;
  final ValueChanged<TrackerAlertSettings> onAlertSettingsChanged;
  final VoidCallback onOpenCustomPatterns;

  const MobileZonesCameraTab({
    super.key,
    this.hardwareConfig,
    this.zonesConfig,
    this.scanMode,
    this.autoPreset,
    this.regions,
    this.activeBrushTarget,
    this.multiSlotIds,
    this.isEditingRegions,
    required this.settings,
    required this.ocrLanguageCode,
    required this.alertSettings,
    this.torchEnabled,
    this.zoomLevel,
    this.minZoom,
    this.maxZoom,
    this.cameras,
    this.selectedCameraIndex,
    required this.onScanModeChanged,
    required this.onAutoPresetChanged,
    required this.onSelectBrushTarget,
    required this.onEditingChanged,
    required this.onAddMultiSlot,
    required this.onRemoveMultiSlot,
    required this.onToggleMultiSlotEnabled,
    required this.onClearRegions,
    required this.onDeleteRegion,
    required this.onToggleRegionEnabled,
    required this.onToggleTorch,
    required this.onZoomChanged,
    required this.onSelectCameraIndex,
    required this.onSwitchCamera,
    required this.onImportPhoto,
    required this.onSettingsChanged,
    required this.onOcrLanguageChanged,
    required this.onAlertSettingsChanged,
    required this.onOpenCustomPatterns,
  }) : assert(zonesConfig != null || scanMode != null),
       assert(zonesConfig != null || autoPreset != null),
       assert(zonesConfig != null || regions != null),
       assert(zonesConfig != null || activeBrushTarget != null),
       assert(zonesConfig != null || multiSlotIds != null),
       assert(zonesConfig != null || isEditingRegions != null);

  MobileCameraScanMode get _scanMode => zonesConfig?.scanMode ?? scanMode!;
  ScanRegionPreset get _autoPreset => zonesConfig?.autoPreset ?? autoPreset!;
  List<NormalizedScanRect> get _regions => zonesConfig?.regions ?? regions!;
  CameraBrushTarget get _activeBrushTarget =>
      zonesConfig?.activeBrushTarget ?? activeBrushTarget!;
  List<int> get _multiSlotIds => zonesConfig?.multiSlotIds ?? multiSlotIds!;
  bool get _isEditingRegions =>
      zonesConfig?.isEditingRegions ?? isEditingRegions!;

  bool get _torchEnabled =>
      hardwareConfig?.torchEnabled ?? torchEnabled ?? false;
  double get _zoomLevel => hardwareConfig?.zoomLevel ?? zoomLevel ?? 1.0;
  double get _minZoom => hardwareConfig?.minZoom ?? minZoom ?? 1.0;
  double get _maxZoom => hardwareConfig?.maxZoom ?? maxZoom ?? 1.0;
  List<CameraDescription> get _cameras =>
      hardwareConfig?.cameras ?? cameras ?? const [];
  int get _selectedCameraIndex =>
      hardwareConfig?.selectedCameraIndex ?? selectedCameraIndex ?? 0;

  @override
  Widget build(BuildContext context) {
    final tr = _resolveTranslations(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cardColor = colors.surface;
    final borderColor = colors.outlineVariant;
    final mainZoneA = _findById('zone_a');
    final mainZoneB = _findById('zone_b');
    final mainZoneC = _findById('zone_c');

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _sectionCard(
          color: cardColor,
          borderColor: borderColor,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.scanner_mob_scan_mode_header,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: Text(t.scanner_mob_auto_fullscreen),
                    selected: _scanMode == MobileCameraScanMode.autoFull,
                    onSelected: (_) =>
                        onScanModeChanged(MobileCameraScanMode.autoFull),
                  ),
                  ChoiceChip(
                    label: Text(t.scanner_mob_draw_rects),
                    selected: _scanMode == MobileCameraScanMode.customRegions,
                    onSelected: (_) =>
                        onScanModeChanged(MobileCameraScanMode.customRegions),
                  ),
                ],
              ),
              if (_scanMode == MobileCameraScanMode.autoFull) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: ScanRegionPreset.values.map((p) {
                    return ChoiceChip(
                      label: Text(p.labelDe, style: const TextStyle(fontSize: 11)),
                      selected: _autoPreset == p,
                      onSelected: (_) => onAutoPresetChanged(p),
                    );
                  }).toList(),
                ),
              ] else ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    FilterChip(
                      label: Text(
                        _isEditingRegions
                            ? t.scanner_mob_drawing_active
                            : t.scanner_mob_rects_locked,
                        style: const TextStyle(fontSize: 11),
                      ),
                      selected: _isEditingRegions,
                      onSelected: onEditingChanged,
                    ),
                    if (_regions.isNotEmpty)
                      TextButton.icon(
                        onPressed: onClearRegions,
                        icon: const Icon(Icons.delete_sweep, size: 15),
                        label: Text(
                          t.scanner_clear_all,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                _buildZoneRow(
                  context: context,
                  target: CameraBrushTarget.zoneA(),
                  region: mainZoneA,
                  drawLabel: mainZoneA == null
                      ? t.scanner_mob_draw_zone_a
                      : t.scanner_mob_redraw_zone_a,
                ),
                const SizedBox(height: 6),
                _buildZoneRow(
                  context: context,
                  target: CameraBrushTarget.zoneB(),
                  region: mainZoneB,
                  drawLabel: mainZoneB == null
                      ? t.scanner_mob_draw_zone_b
                      : t.scanner_mob_redraw_zone_b,
                ),
                const SizedBox(height: 6),
                _buildZoneRow(
                  context: context,
                  target: CameraBrushTarget.zoneC(),
                  region: mainZoneC,
                  drawLabel: t.scanner_route_zone_c_pick,
                  drawButtonKey: const Key('btn_mobile_draw_zone_c'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        _buildMultiInstancesSection(
          context: context,
          cardColor: cardColor,
          borderColor: borderColor,
        ),
        const SizedBox(height: 10),
        _sectionCard(
          color: cardColor,
          borderColor: borderColor,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.scanner_mob_camera_photo_header,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                key: const Key('dropdown_mobile_camera_selector'),
                initialValue: _cameras.isEmpty
                    ? -1
                    : _selectedCameraIndex.clamp(0, _cameras.length - 1),
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: t.scanner_mob_active_camera,
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                items: _cameras.isEmpty
                    ? [
                        DropdownMenuItem<int>(
                          value: -1,
                          child: Text(
                            t.scanner_mob_no_hw_camera,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ]
                    : List.generate(_cameras.length, (i) {
                        final cam = _cameras[i];
                        return DropdownMenuItem<int>(
                          value: i,
                          child: Text(
                            _formatCameraLabel(cam, i),
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }),
                onChanged: _cameras.isEmpty
                    ? null
                    : (idx) {
                        if (idx != null && idx >= 0) {
                          onSelectCameraIndex(idx);
                        }
                      },
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: onToggleTorch,
                    icon: Icon(
                      _torchEnabled ? Icons.flash_on : Icons.flash_off,
                      size: 16,
                    ),
                    label: Text(
                      _torchEnabled
                          ? t.scanner_mob_light_on
                          : t.scanner_mob_torch,
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                  if (_cameras.length > 1)
                    OutlinedButton.icon(
                      onPressed: onSwitchCamera,
                      icon: const Icon(Icons.cameraswitch_outlined, size: 16),
                      label: Text(
                        t.scanner_mob_flip_camera,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: onImportPhoto,
                    icon: const Icon(Icons.photo_library_outlined, size: 16),
                    label: Text(
                      t.scanner_webcam_scan_photo,
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              ),
              if (_maxZoom > _minZoom) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.zoom_in, size: 16),
                    Expanded(
                      child: Slider(
                        value: _zoomLevel.clamp(_minZoom, _maxZoom),
                        min: _minZoom,
                        max: _maxZoom,
                        label: '${_zoomLevel.toStringAsFixed(1)}×',
                        onChanged: onZoomChanged,
                      ),
                    ),
                    Text(
                      '${_zoomLevel.toStringAsFixed(1)}×',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        _sectionCard(
          color: cardColor,
          borderColor: borderColor,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.scanner_mob_ocr_automation_header,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: const Key('dropdown_mobile_ocr_language'),
                isExpanded: true,
                initialValue: kSupportedScannerOcrLanguages
                        .any((o) => o.code == ocrLanguageCode)
                    ? ocrLanguageCode
                    : 'auto',
                decoration: InputDecoration(
                  labelText: t.scanner_mob_ocr_lang_label,
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                items: kSupportedScannerOcrLanguages
                    .map(
                      (o) => DropdownMenuItem(
                        value: o.code,
                        child: Text(o.label, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) onOcrLanguageChanged(val);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<ScannerDexFilterMode>(
                key: const Key('dropdown_mobile_dex_filter_mode'),
                isExpanded: true,
                initialValue: settings.dexFilterMode,
                decoration: InputDecoration(
                  labelText: tr.scanner_settings_dex_filter_title,
                  helperText: tr.scanner_settings_dex_filter_desc,
                  helperMaxLines: 2,
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem(
                    value: ScannerDexFilterMode.targetDexOnly,
                    child: Text(
                      tr.scanner_settings_dex_filter_target_dex,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: ScannerDexFilterMode.upToTargetGeneration,
                    child: Text(
                      tr.scanner_settings_dex_filter_target_gen,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: ScannerDexFilterMode.off,
                    child: Text(
                      tr.scanner_settings_dex_filter_off,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                onChanged: (val) {
                  if (val == null) return;
                  onSettingsChanged(settings.copyWith(dexFilterMode: val));
                },
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: OcrPreprocessProfile.values.map((profile) {
                  return ChoiceChip(
                    label: Text(
                      profile.labelDe,
                      style: const TextStyle(fontSize: 11),
                    ),
                    selected: settings.preprocessProfile == profile,
                    onSelected: (_) => onSettingsChanged(
                      settings.copyWith(preprocessProfile: profile),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    t.scanner_mob_scan_interval,
                    style: const TextStyle(fontSize: 11),
                  ),
                  Expanded(
                    child: Slider(
                      value: settings.scanIntervalMs.toDouble().clamp(200, 3000),
                      min: 200,
                      max: 3000,
                      divisions: 14,
                      label: '${settings.scanIntervalMs} ms',
                      onChanged: (val) => onSettingsChanged(
                        settings.copyWith(scanIntervalMs: val.round()),
                      ),
                    ),
                  ),
                  Text(
                    '${settings.scanIntervalMs} ms',
                    style: const TextStyle(fontSize: 11),
                  ),
                ],
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  t.scanner_mob_auto_save,
                  style: const TextStyle(fontSize: 12),
                ),
                value: settings.autoMarkCaught,
                onChanged: (val) => onSettingsChanged(
                  settings.copyWith(autoMarkCaught: val),
                ),
              ),
              SwitchListTile(
                key: const Key('switch_mobile_visual_form_detection'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  t.scanner_mob_visual_form_toggle,
                  style: const TextStyle(fontSize: 12),
                ),
                value: settings.enableVisualFormDetection,
                onChanged: (val) => onSettingsChanged(
                  settings.copyWith(enableVisualFormDetection: val),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: MlFormModelCard(
                  modelManager: MlFormModelManager.instance,
                  settings: settings,
                  onSettingsChanged: onSettingsChanged,
                ),
              ),
              SwitchListTile(
                key: const Key('switch_mobile_route_tracker'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  t.scanner_route_toggle_setting,
                  style: const TextStyle(fontSize: 12),
                ),
                value: settings.routeTrackerEnabled,
                onChanged: (val) => onSettingsChanged(
                  settings.copyWith(routeTrackerEnabled: val),
                ),
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  t.scanner_mob_haptics_alerts,
                  style: const TextStyle(fontSize: 12),
                ),
                value: alertSettings.soundEnabled,
                onChanged: (val) => onAlertSettingsChanged(
                  alertSettings.copyWith(soundEnabled: val, hapticEnabled: val),
                ),
              ),
              const SizedBox(height: 4),
              OutlinedButton.icon(
                key: const Key('btn_mobile_custom_patterns'),
                onPressed: onOpenCustomPatterns,
                icon: const Icon(Icons.auto_fix_high, size: 16),
                label: Text(
                  t.scanner_mob_custom_patterns.replaceAll(
                    '{count}',
                    '${settings.customPatterns.length}',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  NormalizedScanRect? _findById(String id) {
    for (final r in _regions) {
      if (r.id == id) return r;
    }
    return null;
  }

  String _formatCameraLabel(CameraDescription cam, int index) {
    final lens = switch (cam.lensDirection) {
      CameraLensDirection.back => t.scanner_mob_rear_camera,
      CameraLensDirection.front => t.scanner_mob_front_camera,
      CameraLensDirection.external => t.scanner_mob_external_camera,
    };
    final cleanName = cam.name.trim();
    if (cleanName.length > 2) {
      return '$cleanName ($lens)';
    }
    return '$lens #${index + 1} ($cleanName)';
  }

  Widget _buildMultiInstancesSection({
    required BuildContext context,
    required Color cardColor,
    required Color borderColor,
  }) {
    final colors = Theme.of(context).colorScheme;
    return _sectionCard(
      color: cardColor,
      borderColor: borderColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t.scanner_mob_multi_header
                      .replaceAll('{count}', '${_multiSlotIds.length}'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              FilledButton.tonalIcon(
                key: const Key('btn_mobile_multi_add_instance'),
                onPressed: onAddMultiSlot,
                icon: const Icon(Icons.add, size: 16),
                label: Text(
                  t.scanner_mob_instance_btn,
                  style: const TextStyle(fontSize: 11),
                ),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (_multiSlotIds.isEmpty)
            Text(
              t.scanner_mob_multi_hint,
              style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
            )
          else
            ..._multiSlotIds.map(
              (slotId) => _buildMultiInstanceCard(context, slotId),
            ),
        ],
      ),
    );
  }

  Widget _buildMultiInstanceCard(BuildContext context, int slotId) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final slotColor = Color(
      MultiInstanceGridHelper.colorForIndex(slotId > 0 ? slotId - 1 : 0),
    );
    final scanRect = _regions.scanRectForSlot(slotId);
    final focusRect = _regions.focusRectForSlot(slotId);
    final slotEnabled =
        (scanRect?.enabled ?? true) || (focusRect?.enabled ?? true);

    return Container(
      key: Key('mobile_multi_card_$slotId'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: slotColor.withValues(alpha: 0.65), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: slotColor.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '#$slotId',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: slotColor,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  t.scanner_multi_instance_title.replaceAll(
                    '{label}',
                    '#$slotId',
                  ),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Switch(
                value: slotEnabled,
                onChanged: (_) => onToggleMultiSlotEnabled(slotId),
              ),
              IconButton(
                key: Key('btn_mobile_multi_remove_$slotId'),
                tooltip: t.scanner_multi_remove_tooltip,
                icon: const Icon(Icons.delete_outline, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: () => onRemoveMultiSlot(slotId),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _buildZoneRow(
            context: context,
            target: CameraBrushTarget.multiScan(slotId),
            region: scanRect,
            drawLabel: scanRect == null
                ? t.scanner_multi_draw_scan
                : t.scanner_multi_redraw_scan,
            drawButtonKey: Key('btn_mobile_multi_draw_scan_$slotId'),
          ),
          const SizedBox(height: 6),
          _buildZoneRow(
            context: context,
            target: CameraBrushTarget.multiFocus(slotId),
            region: focusRect,
            drawLabel: focusRect == null
                ? t.scanner_multi_draw_focus
                : t.scanner_multi_redraw_focus,
            drawButtonKey: Key('btn_mobile_multi_draw_focus_$slotId'),
          ),
        ],
      ),
    );
  }

  Widget _buildZoneRow({
    required BuildContext context,
    required CameraBrushTarget target,
    required NormalizedScanRect? region,
    required String drawLabel,
    Key? drawButtonKey,
  }) {
    final colors = Theme.of(context).colorScheme;
    final zoneColor = Color(target.colorHex);
    final isSelectedBrush = _activeBrushTarget == target;
    final sizeText = region == null
        ? t.scanner_mob_not_drawn
        : '${(region.width * 100).round()}% × ${(region.height * 100).round()}%';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: isSelectedBrush
            ? zoneColor.withValues(alpha: 0.12)
            : colors.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isSelectedBrush ? zoneColor : colors.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(radius: 5, backgroundColor: zoneColor),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  target.role == CameraZoneRole.route
                      ? t.scanner_route_zone_c_label
                      : (target.encounterOnly
                          ? t.scanner_mob_zone_b_focus
                          : t.scanner_mob_zone_a_scan),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  sizeText,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: colors.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (region != null) ...[
            Switch(
              value: region.enabled,
              onChanged: (_) => onToggleRegionEnabled(region.id),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 15),
              visualDensity: VisualDensity.compact,
              tooltip: t.scanner_mob_delete_rect,
              onPressed: () => onDeleteRegion(region.id),
            ),
          ],
          OutlinedButton.icon(
            key: drawButtonKey,
            onPressed: () => onSelectBrushTarget(target),
            icon: Icon(
              isSelectedBrush ? Icons.brush : Icons.crop_free,
              size: 14,
              color: zoneColor,
            ),
            label: Text(drawLabel, style: const TextStyle(fontSize: 11)),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              side: BorderSide(color: zoneColor),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required Color color,
    required Color borderColor,
    required Widget child,
  }) {
    return Card(
      elevation: 0,
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor),
      ),
      child: Padding(padding: const EdgeInsets.all(12), child: child),
    );
  }
}

/// Tab 3: Live OCR recognition feed, event correction/deletion, and raw ML Kit log console.
