import 'package:material_ui/material_ui.dart';
import '../../../i18n/strings.g.dart';
import '../../../models/app_theme_models.dart';
import '../../../theme/pkscope_theme_builder.dart';

/// Native, zero-jank `material_ui` color picker supporting a smooth HSV visual
/// picker (`ValueNotifier` + `RepaintBoundary` + `CustomPainter`), HEX
/// (`#RRGGBB`/`#AARRGGBB`), and RGBA inputs (`R`, `G`, `B`, `A` + `rgba(...)`).
///
/// Replaces `flutter_colorpicker` to avoid legacy `MaterialLocalizations`
/// errors inside `package:material_ui/material_ui.dart` and eliminate drag lag.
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
  late final ValueNotifier<HSVColor> _hsvNotifier;
  int _tabIndex = 0;
  String? _errorText;
  bool _suppressControllerSync = false;

  late final TextEditingController _hexController;
  late final TextEditingController _rgbaPasteController;
  late final TextEditingController _rController;
  late final TextEditingController _gController;
  late final TextEditingController _bController;
  late final TextEditingController _aController;

  Color get _currentColor => widget.showAlpha
      ? _hsvNotifier.value.toColor()
      : _hsvNotifier.value.toColor().withValues(alpha: 1.0);

  @override
  void initState() {
    super.initState();
    final start = widget.showAlpha
        ? widget.initialColor
        : widget.initialColor.withValues(alpha: 1.0);
    _hsvNotifier = ValueNotifier<HSVColor>(HSVColor.fromColor(start));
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
    _hsvNotifier.dispose();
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
    final color = _currentColor;
    final r = (color.r * 255).round().clamp(0, 255);
    final g = (color.g * 255).round().clamp(0, 255);
    final b = (color.b * 255).round().clamp(0, 255);
    if (!skipHex) {
      _hexController.text = ColorInputParser.toHex(
        color,
        includeAlpha: widget.showAlpha && color.a < 0.999,
      );
    }
    if (!skipRgbaPaste) {
      _rgbaPasteController.text = ColorInputParser.toRgba(color);
    }
    if (!skipChannels) {
      _rController.text = r.toString();
      _gController.text = g.toString();
      _bController.text = b.toString();
      _aController.text = color.a.toStringAsFixed(2);
    }
    _suppressControllerSync = false;
  }

  void _applyParsedColor(
    Color parsed, {
    bool skipHex = false,
    bool skipRgbaPaste = false,
    bool skipChannels = false,
  }) {
    final normalized =
        widget.showAlpha ? parsed : parsed.withValues(alpha: 1.0);
    _hsvNotifier.value = HSVColor.fromColor(normalized);
    _syncControllersFromColor(
      skipHex: skipHex,
      skipRgbaPaste: skipRgbaPaste,
      skipChannels: skipChannels,
    );
    if (_errorText != null) {
      setState(() => _errorText = null);
    }
  }

  void _onHexChanged(String value) {
    if (_suppressControllerSync) return;
    final parsed = ColorInputParser.tryParse(value);
    if (parsed == null) {
      setState(() => _errorText = t.theme_picker_invalid_color);
      return;
    }
    _applyParsedColor(parsed, skipHex: true);
  }

  void _onRgbaPasteChanged(String value) {
    if (_suppressControllerSync) return;
    final parsed = ColorInputParser.tryParse(value);
    if (parsed == null) {
      setState(() => _errorText = t.theme_picker_invalid_color);
      return;
    }
    _applyParsedColor(parsed, skipRgbaPaste: true);
  }

  void _onChannelChanged() {
    if (_suppressControllerSync) return;
    final r = int.tryParse(_rController.text.trim());
    final g = int.tryParse(_gController.text.trim());
    final b = int.tryParse(_bController.text.trim());
    final a = widget.showAlpha ? double.tryParse(_aController.text.trim()) : 1.0;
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
    final next = Color.fromARGB(
      widget.showAlpha ? (a * 255).round().clamp(0, 255) : 255,
      r,
      g,
      b,
    );
    _applyParsedColor(next, skipChannels: true);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return AlertDialog(
      title: Text(widget.title, overflow: TextOverflow.ellipsis),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Live preview header driven solely by ValueNotifier (zero full-dialog rebuilds)
              ValueListenableBuilder<HSVColor>(
                valueListenable: _hsvNotifier,
                builder: (context, hsv, _) {
                  final color = widget.showAlpha
                      ? hsv.toColor()
                      : hsv.toColor().withValues(alpha: 1.0);
                  final contrast = widget.contrastAgainst != null
                      ? PkScopeThemeBuilder.contrastRatio(
                          color,
                          widget.contrastAgainst!,
                        )
                      : null;

                  return Container(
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
                            color: color,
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
                                  color,
                                  includeAlpha:
                                      widget.showAlpha && color.a < 0.999,
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'monospace',
                                ),
                              ),
                              Text(
                                ColorInputParser.toRgba(color),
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
                  );
                },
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
                  final nextTab = sel.first;
                  if (nextTab == 1) {
                    _syncControllersFromColor();
                  }
                  setState(() {
                    _tabIndex = nextTab;
                    _errorText = null;
                  });
                },
              ),
              const SizedBox(height: 14),
              if (_tabIndex == 0)
                _NativeHsvPicker(
                  hsvNotifier: _hsvNotifier,
                  showAlpha: widget.showAlpha,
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
          onPressed: _errorText == null
              ? () => Navigator.pop(context, _currentColor)
              : null,
          child: Text(t.apply),
        ),
      ],
    );
  }
}

class _NativeHsvPicker extends StatelessWidget {
  final ValueNotifier<HSVColor> hsvNotifier;
  final bool showAlpha;

  const _NativeHsvPicker({
    required this.hsvNotifier,
    required this.showAlpha,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pickerWidth = (MediaQuery.sizeOf(context).width - 136).clamp(
      160.0,
      280.0,
    );
    return ValueListenableBuilder<HSVColor>(
      valueListenable: hsvNotifier,
      builder: (context, hsv, _) {
        final opaqueColor = hsv.withAlpha(1.0).toColor();
        final r = (opaqueColor.r * 255).round().clamp(0, 255);
        final g = (opaqueColor.g * 255).round().clamp(0, 255);
        final b = (opaqueColor.b * 255).round().clamp(0, 255);

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 2D Saturation / Value plane (no LayoutBuilder inside AlertDialog!)
            SizedBox(
              width: pickerWidth,
              height: 165,
              child: Builder(
                builder: (boxCtx) {
                  void updateSv(Offset local) {
                    final box = boxCtx.findRenderObject() as RenderBox?;
                    if (box == null || !box.hasSize) return;
                    final w = box.size.width;
                    final h = box.size.height;
                    final s = (local.dx / w).clamp(0.0, 1.0);
                    final v = (1.0 - local.dy / h).clamp(0.0, 1.0);
                    hsvNotifier.value = hsv.withSaturation(s).withValue(v);
                  }

                  return GestureDetector(
                    key: const Key('picker_sv_area'),
                    onPanDown: (d) => updateSv(d.localPosition),
                    onPanUpdate: (d) => updateSv(d.localPosition),
                    child: RepaintBoundary(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: CustomPaint(
                          painter: _SvBoxPainter(hsv: hsv),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),

            // Hue rainbow bar
            SizedBox(
              width: pickerWidth,
              height: 22,
              child: Builder(
                builder: (hueCtx) {
                  void updateHue(Offset local) {
                    final box = hueCtx.findRenderObject() as RenderBox?;
                    if (box == null || !box.hasSize) return;
                    final hue =
                        (local.dx / box.size.width).clamp(0.0, 1.0) * 360.0;
                    hsvNotifier.value = hsv.withHue(hue == 360.0 ? 359.99 : hue);
                  }

                  return GestureDetector(
                    key: const Key('picker_hue_bar'),
                    onPanDown: (d) => updateHue(d.localPosition),
                    onPanUpdate: (d) => updateHue(d.localPosition),
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _HueBarPainter(hue: hsv.hue),
                      ),
                    ),
                  );
                },
              ),
            ),

            if (showAlpha) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: pickerWidth,
                height: 22,
                child: Builder(
                  builder: (alphaCtx) {
                    void updateAlpha(Offset local) {
                      final box = alphaCtx.findRenderObject() as RenderBox?;
                      if (box == null || !box.hasSize) return;
                      final a = (local.dx / box.size.width).clamp(0.0, 1.0);
                      hsvNotifier.value = hsv.withAlpha(a);
                    }

                    return GestureDetector(
                      key: const Key('picker_alpha_bar'),
                      onPanDown: (d) => updateAlpha(d.localPosition),
                      onPanUpdate: (d) => updateAlpha(d.localPosition),
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _AlphaBarPainter(
                            color: opaqueColor,
                            alpha: hsv.alpha,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],

            const SizedBox(height: 12),
            // Lightweight read-only RGB(A) readout (no legacy DropdownButton!)
            Wrap(
              alignment: WrapAlignment.spaceEvenly,
              spacing: 6,
              runSpacing: 6,
              children: [
                _ReadoutPill(label: 'R', value: '$r', cs: cs),
                _ReadoutPill(label: 'G', value: '$g', cs: cs),
                _ReadoutPill(label: 'B', value: '$b', cs: cs),
                if (showAlpha)
                  _ReadoutPill(
                    label: 'A',
                    value: '${(hsv.alpha * 100).round()}%',
                    cs: cs,
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _ReadoutPill extends StatelessWidget {
  final String label;
  final String value;
  final ColorScheme cs;

  const _ReadoutPill({
    required this.label,
    required this.value,
    required this.cs,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          fontFamily: 'monospace',
          color: cs.onSurface,
        ),
      ),
    );
  }
}

class _SvBoxPainter extends CustomPainter {
  final HSVColor hsv;

  const _SvBoxPainter({required this.hsv});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final hueColor = HSVColor.fromAHSV(1.0, hsv.hue, 1.0, 1.0).toColor();

    final satPaint = Paint()
      ..shader = LinearGradient(
        colors: [Colors.white, hueColor],
      ).createShader(rect);
    canvas.drawRect(rect, satPaint);

    final valPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.transparent, Colors.black],
      ).createShader(rect);
    canvas.drawRect(rect, valPaint);

    final thumbPos = Offset(
      hsv.saturation * size.width,
      (1.0 - hsv.value) * size.height,
    );
    canvas.drawCircle(
      thumbPos,
      9,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    canvas.drawCircle(
      thumbPos,
      8,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
  }

  @override
  bool shouldRepaint(covariant _SvBoxPainter oldDelegate) =>
      oldDelegate.hsv != hsv;
}

class _HueBarPainter extends CustomPainter {
  final double hue;

  const _HueBarPainter({required this.hue});

  static const List<Color> _spectrum = [
    Color(0xFFFF0000),
    Color(0xFFFFFF00),
    Color(0xFF00FF00),
    Color(0xFF00FFFF),
    Color(0xFF0000FF),
    Color(0xFFFF00FF),
    Color(0xFFFF0000),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final barRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, size.height * 0.2, size.width, size.height * 0.6),
      const Radius.circular(999),
    );
    canvas.drawRRect(
      barRect,
      Paint()
        ..shader = const LinearGradient(colors: _spectrum)
            .createShader(barRect.outerRect),
    );

    final x = ((hue / 360.0).clamp(0.0, 1.0)) * size.width;
    final center = Offset(x, size.height / 2);
    final selectedHueColor = HSVColor.fromAHSV(1.0, hue, 1.0, 1.0).toColor();

    canvas.drawCircle(center, 10, Paint()..color = Colors.white);
    canvas.drawCircle(center, 7.2, Paint()..color = selectedHueColor);
  }

  @override
  bool shouldRepaint(covariant _HueBarPainter oldDelegate) =>
      oldDelegate.hue != hue;
}

class _AlphaBarPainter extends CustomPainter {
  final Color color;
  final double alpha;

  const _AlphaBarPainter({required this.color, required this.alpha});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, size.height * 0.2, size.width, size.height * 0.6);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(999));

    canvas.save();
    canvas.clipRRect(rrect);
    const tile = 6.0;
    final bgLight = Paint()..color = const Color(0xFFE0E0E0);
    final bgDark = Paint()..color = const Color(0xFF9E9E9E);
    for (double y = rect.top; y < rect.bottom; y += tile) {
      for (double x = rect.left; x < rect.right; x += tile) {
        final isAlt = (((x - rect.left) ~/ tile) + ((y - rect.top) ~/ tile)) % 2 == 0;
        canvas.drawRect(Rect.fromLTWH(x, y, tile, tile), isAlt ? bgLight : bgDark);
      }
    }
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: [color.withValues(alpha: 0.0), color.withValues(alpha: 1.0)],
        ).createShader(rect),
    );
    canvas.restore();

    final x = alpha.clamp(0.0, 1.0) * size.width;
    final center = Offset(x, size.height / 2);
    canvas.drawCircle(center, 10, Paint()..color = Colors.white);
    canvas.drawCircle(center, 7.2, Paint()..color = color.withValues(alpha: alpha));
  }

  @override
  bool shouldRepaint(covariant _AlphaBarPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.alpha != alpha;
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
