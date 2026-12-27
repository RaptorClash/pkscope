import 'package:material_ui/material_ui.dart';
// Bridge legacy Material ancestor required by flutter_colorpicker until upstream migrates to material_ui.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as legacy_material
    show
        Brightness,
        DefaultMaterialLocalizations,
        Material,
        MaterialType,
        Theme,
        ThemeData;
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import '../../../i18n/strings.g.dart';
import '../../../models/app_theme_models.dart';
import '../../../theme/pkscope_theme_builder.dart';

/// Multi-mode color picker supporting a visual picker, HEX (`#RRGGBB`/`#AARRGGBB`),
/// and RGBA inputs (`R`, `G`, `B`, `A` sliders/fields and `rgba(...)` paste).
class AdvancedColorPickerDialog extends StatefulWidget {
  final String title;
  final Color initialColor;
  final bool isDarkMode;
  final bool showAlpha;
  final Color? contrastAgainst;

  const AdvancedColorPickerDialog({
    super.key,
    required this.title,
    required this.initialColor,
    required this.isDarkMode,
    this.showAlpha = true,
    this.contrastAgainst,
  });

  static Future<Color?> show(
    BuildContext context, {
    required String title,
    required Color initialColor,
    required bool isDarkMode,
    bool showAlpha = true,
    Color? contrastAgainst,
  }) {
    return showDialog<Color>(
      context: context,
      builder: (_) => AdvancedColorPickerDialog(
        title: title,
        initialColor: initialColor,
        isDarkMode: isDarkMode,
        showAlpha: showAlpha,
        contrastAgainst: contrastAgainst,
      ),
    );
  }

  @override
  State<AdvancedColorPickerDialog> createState() =>
      _AdvancedColorPickerDialogState();
}

class _AdvancedColorPickerDialogState extends State<AdvancedColorPickerDialog> {
  late Color _color;
  int _tabIndex = 0;
  String? _errorText;
  bool _suppressControllerSync = false;

  late final TextEditingController _hexController;
  late final TextEditingController _rgbaPasteController;
  late final TextEditingController _rController;
  late final TextEditingController _gController;
  late final TextEditingController _bController;
  late final TextEditingController _aController;

  @override
  void initState() {
    super.initState();
    _color = widget.initialColor;
    _hexController = TextEditingController();
    _rgbaPasteController = TextEditingController();
    _rController = TextEditingController();
    _gController = TextEditingController();
    _bController = TextEditingController();
    _aController = TextEditingController();
    _syncControllersFromColor();
  }

  @override
  void dispose() {
    _hexController.dispose();
    _rgbaPasteController.dispose();
    _rController.dispose();
    _gController.dispose();
    _bController.dispose();
    _aController.dispose();
    super.dispose();
  }

  void _syncControllersFromColor({
    bool skipHex = false,
    bool skipRgbaPaste = false,
    bool skipChannels = false,
  }) {
    _suppressControllerSync = true;
    final r = (_color.r * 255).round().clamp(0, 255);
    final g = (_color.g * 255).round().clamp(0, 255);
    final b = (_color.b * 255).round().clamp(0, 255);
    if (!skipHex) {
      _hexController.text = ColorInputParser.toHex(
        _color,
        includeAlpha: widget.showAlpha && _color.a < 0.999,
      );
    }
    if (!skipRgbaPaste) {
      _rgbaPasteController.text = ColorInputParser.toRgba(_color);
    }
    if (!skipChannels) {
      _rController.text = r.toString();
      _gController.text = g.toString();
      _bController.text = b.toString();
      _aController.text = _color.a.toStringAsFixed(2);
    }
    _suppressControllerSync = false;
  }

  void _onHexChanged(String value) {
    if (_suppressControllerSync) return;
    final parsed = ColorInputParser.tryParse(value);
    if (parsed == null) {
      setState(() => _errorText = t.theme_picker_invalid_color);
      return;
    }
    setState(() {
      _color = widget.showAlpha ? parsed : parsed.withValues(alpha: 1.0);
      _errorText = null;
      _syncControllersFromColor(skipHex: true);
    });
  }

  void _onRgbaPasteChanged(String value) {
    if (_suppressControllerSync) return;
    final parsed = ColorInputParser.tryParse(value);
    if (parsed == null) {
      setState(() => _errorText = t.theme_picker_invalid_color);
      return;
    }
    setState(() {
      _color = widget.showAlpha ? parsed : parsed.withValues(alpha: 1.0);
      _errorText = null;
      _syncControllersFromColor(skipRgbaPaste: true);
    });
  }

  void _onChannelChanged() {
    if (_suppressControllerSync) return;
    final r = int.tryParse(_rController.text.trim());
    final g = int.tryParse(_gController.text.trim());
    final b = int.tryParse(_bController.text.trim());
    final a = double.tryParse(_aController.text.trim());
    if (r == null ||
        g == null ||
        b == null ||
        a == null ||
        r < 0 ||
        r > 255 ||
        g < 0 ||
        g > 255 ||
        b < 0 ||
        b > 255 ||
        a < 0.0 ||
        a > 1.0) {
      setState(() => _errorText = t.theme_picker_invalid_color);
      return;
    }
    setState(() {
      _color = Color.fromARGB(
        widget.showAlpha ? (a * 255).round().clamp(0, 255) : 255,
        r,
        g,
        b,
      );
      _errorText = null;
      _syncControllersFromColor(skipChannels: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final contrast = widget.contrastAgainst != null
        ? PkScopeThemeBuilder.contrastRatio(_color, widget.contrastAgainst!)
        : null;

    return AlertDialog(
      title: Text(widget.title, overflow: TextOverflow.ellipsis),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Live preview header
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _color,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: cs.outline),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ColorInputParser.toHex(
                              _color,
                              includeAlpha: widget.showAlpha && _color.a < 0.999,
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontFamily: 'monospace',
                            ),
                          ),
                          Text(
                            ColorInputParser.toRgba(_color),
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                              fontFamily: 'monospace',
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (contrast != null)
                            Text(
                              (contrast >= 4.5
                                      ? t.theme_studio_wcag_ok
                                      : t.theme_studio_wcag_warn)
                                  .replaceAll(
                                    '{ratio}',
                                    contrast.toStringAsFixed(1),
                                  ),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: contrast >= 4.5
                                    ? const Color(0xFF4CAF50)
                                    : const Color(0xFFFFB300),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<int>(
                segments: [
                  ButtonSegment<int>(
                    value: 0,
                    label: Text(t.theme_picker_tab_visual),
                    icon: const Icon(Icons.colorize, size: 16),
                  ),
                  ButtonSegment<int>(
                    value: 1,
                    label: Text(
                      t.theme_picker_tab_values,
                      key: const Key('picker_tab_values'),
                    ),
                    icon: const Icon(Icons.tag, size: 16),
                  ),
                ],
                selected: {_tabIndex},
                onSelectionChanged: (sel) {
                  setState(() {
                    _tabIndex = sel.first;
                    _errorText = null;
                  });
                },
              ),
              const SizedBox(height: 14),
              if (_tabIndex == 0)
                Localizations.override(
                  context: context,
                  delegates: const [
                    legacy_material.DefaultMaterialLocalizations.delegate,
                  ],
                  child: legacy_material.Theme(
                    data: legacy_material.ThemeData(
                      brightness: widget.isDarkMode
                          ? legacy_material.Brightness.dark
                          : legacy_material.Brightness.light,
                    ),
                    child: legacy_material.Material(
                      type: legacy_material.MaterialType.transparency,
                      child: ColorPicker(
                        pickerColor: _color,
                        onColorChanged: (c) {
                          setState(() {
                            _color = c;
                            _errorText = null;
                            _syncControllersFromColor();
                          });
                        },
                        colorPickerWidth: 240,
                        pickerAreaHeightPercent: 0.65,
                        portraitOnly: true,
                        enableAlpha: widget.showAlpha,
                        displayThumbColor: true,
                        hexInputBar: false,
                      ),
                    ),
                  ),
                )
              else ...[
                TextField(
                  key: const Key('picker_hex_field'),
                  controller: _hexController,
                  onChanged: _onHexChanged,
                  decoration: InputDecoration(
                    labelText: t.theme_picker_hex_label,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('picker_rgba_paste_field'),
                  controller: _rgbaPasteController,
                  onChanged: _onRgbaPasteChanged,
                  decoration: InputDecoration(
                    labelText: t.theme_picker_rgba_paste_label,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _ChannelField(
                        fieldKey: const Key('picker_r_field'),
                        label: 'R',
                        controller: _rController,
                        onChanged: _onChannelChanged,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _ChannelField(
                        fieldKey: const Key('picker_g_field'),
                        label: 'G',
                        controller: _gController,
                        onChanged: _onChannelChanged,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _ChannelField(
                        fieldKey: const Key('picker_b_field'),
                        label: 'B',
                        controller: _bController,
                        onChanged: _onChannelChanged,
                      ),
                    ),
                    if (widget.showAlpha) ...[
                      const SizedBox(width: 6),
                      Expanded(
                        child: _ChannelField(
                          fieldKey: const Key('picker_a_field'),
                          label: 'A',
                          controller: _aController,
                          onChanged: _onChannelChanged,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              if (_errorText != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorText!,
                  style: TextStyle(color: cs.error, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        ElevatedButton(
          key: const Key('picker_apply_btn'),
          onPressed: _errorText == null ? () => Navigator.pop(context, _color) : null,
          child: Text(t.apply),
        ),
      ],
    );
  }
}

class _ChannelField extends StatelessWidget {
  final Key fieldKey;
  final String label;
  final TextEditingController controller;
  final VoidCallback onChanged;

  const _ChannelField({
    required this.fieldKey,
    required this.label,
    required this.controller,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: fieldKey,
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => onChanged(),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      ),
    );
  }
}
