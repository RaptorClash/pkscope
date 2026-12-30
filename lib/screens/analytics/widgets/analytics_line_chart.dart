import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// Single data point rendered by [AnalyticsLineChart].
class AnalyticsChartPoint {
  final String label;
  final double value;
  final Color? pointColor;

  const AnalyticsChartPoint({
    required this.label,
    required this.value,
    this.pointColor,
  });
}

/// Lightweight native Flutter line chart painted with [CustomPainter] (zero external chart dependencies).
class AnalyticsLineChart extends StatelessWidget {
  final List<AnalyticsChartPoint> points;
  final Color lineColor;
  final double? referenceValue;
  final String? referenceLabel;
  final String Function(double)? yLabelFormatter;
  final double height;
  final bool showPoints;

  const AnalyticsLineChart({
    super.key,
    required this.points,
    required this.lineColor,
    this.referenceValue,
    this.referenceLabel,
    this.yLabelFormatter,
    this.height = 160,
    this.showPoints = true,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final gridColor = cs.outlineVariant.withValues(alpha: 0.45);
    final labelColor = cs.onSurfaceVariant;
    final refColor = cs.onSurfaceVariant.withValues(alpha: 0.8);

    if (points.isEmpty) {
      return SizedBox(height: height);
    }

    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _AnalyticsLineChartPainter(
          points: points,
          lineColor: lineColor,
          gridColor: gridColor,
          labelColor: labelColor,
          refColor: refColor,
          referenceValue: referenceValue,
          referenceLabel: referenceLabel,
          yLabelFormatter: yLabelFormatter,
          showPoints: showPoints,
        ),
      ),
    );
  }
}

class _AnalyticsLineChartPainter extends CustomPainter {
  final List<AnalyticsChartPoint> points;
  final Color lineColor;
  final Color gridColor;
  final Color labelColor;
  final Color refColor;
  final double? referenceValue;
  final String? referenceLabel;
  final String Function(double)? yLabelFormatter;
  final bool showPoints;

  const _AnalyticsLineChartPainter({
    required this.points,
    required this.lineColor,
    required this.gridColor,
    required this.labelColor,
    required this.refColor,
    required this.referenceValue,
    required this.referenceLabel,
    required this.yLabelFormatter,
    required this.showPoints,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 38.0;
    const rightPad = 10.0;
    const topPad = 10.0;
    const bottomPad = 22.0;

    final chartW = math.max(1.0, size.width - leftPad - rightPad);
    final chartH = math.max(1.0, size.height - topPad - bottomPad);

    var maxVal = 0.0;
    for (final p in points) {
      if (p.value.isFinite && p.value > maxVal) maxVal = p.value;
    }
    if (referenceValue != null && referenceValue! > maxVal) {
      maxVal = referenceValue!;
    }
    if (maxVal <= 0) {
      maxVal = 1.0;
    } else {
      maxVal *= 1.15;
    }
    const minVal = 0.0;

    double yFor(double v) {
      final norm = ((v - minVal) / (maxVal - minVal)).clamp(0.0, 1.0);
      return topPad + chartH * (1.0 - norm);
    }

    double xFor(int idx) {
      if (points.length <= 1) return leftPad + chartW / 2;
      return leftPad + (idx / (points.length - 1)) * chartW;
    }

    String fmtY(double v) {
      if (yLabelFormatter != null) return yLabelFormatter!(v);
      return v >= 10 ? v.round().toString() : v.toStringAsFixed(1);
    }

    // Horizontal grid lines + Y labels (0%, 50%, 100%)
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8;
    for (final frac in [0.0, 0.5, 1.0]) {
      final val = minVal + (maxVal - minVal) * frac;
      final y = yFor(val);
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + chartW, y), gridPaint);
      _drawText(
        canvas,
        fmtY(val),
        Offset(0, y - 6),
        maxWidth: leftPad - 4,
        color: labelColor,
        fontSize: 9.5,
        align: TextAlign.right,
      );
    }

    // Optional dashed horizontal reference line (e.g., 1.0x odds)
    if (referenceValue != null && referenceValue! >= minVal && referenceValue! <= maxVal) {
      final ry = yFor(referenceValue!);
      final refPaint = Paint()
        ..color = refColor
        ..strokeWidth = 1.2;
      const dashW = 5.0;
      const gapW = 4.0;
      var x = leftPad;
      while (x < leftPad + chartW) {
        final endX = math.min(x + dashW, leftPad + chartW);
        canvas.drawLine(Offset(x, ry), Offset(endX, ry), refPaint);
        x += dashW + gapW;
      }
      if (referenceLabel != null && referenceLabel!.isNotEmpty) {
        _drawText(
          canvas,
          referenceLabel!,
          Offset(leftPad + chartW - 34, math.max(0.0, ry - 12)),
          maxWidth: 34,
          color: refColor,
          fontSize: 9.5,
          align: TextAlign.right,
          bold: true,
        );
      }
    }

    // Build path and area fill
    final offsets = <Offset>[
      for (var i = 0; i < points.length; i++) Offset(xFor(i), yFor(points[i].value)),
    ];

    if (offsets.length >= 2) {
      final linePath = Path()..moveTo(offsets.first.dx, offsets.first.dy);
      for (var i = 1; i < offsets.length; i++) {
        linePath.lineTo(offsets[i].dx, offsets[i].dy);
      }

      final areaPath = Path.from(linePath)
        ..lineTo(offsets.last.dx, topPad + chartH)
        ..lineTo(offsets.first.dx, topPad + chartH)
        ..close();

      final areaPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: 0.28),
            lineColor.withValues(alpha: 0.02),
          ],
        ).createShader(Rect.fromLTWH(leftPad, topPad, chartW, chartH));
      canvas.drawPath(areaPath, areaPaint);

      final linePaint = Paint()
        ..color = lineColor
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(linePath, linePaint);
    }

    // Data points
    if (showPoints && points.length <= 36) {
      for (var i = 0; i < offsets.length; i++) {
        final dotColor = points[i].pointColor ?? lineColor;
        canvas.drawCircle(
          offsets[i],
          points.length > 18 ? 2.4 : 3.4,
          Paint()..color = dotColor,
        );
      }
    }

    // Thinned X-axis labels (max ~6 labels so narrow screens never overlap)
    final maxLabels = math.max(2, (chartW / 54).floor()).clamp(2, 6);
    final labelIndices = <int>{};
    if (points.length <= maxLabels) {
      for (var i = 0; i < points.length; i++) {
        labelIndices.add(i);
      }
    } else {
      for (var k = 0; k < maxLabels; k++) {
        final idx = ((k / (maxLabels - 1)) * (points.length - 1)).round();
        labelIndices.add(idx);
      }
    }
    for (final idx in labelIndices) {
      final lx = xFor(idx);
      const labelW = 48.0;
      final clampedLeft = (lx - labelW / 2).clamp(
        leftPad - 4,
        math.max(leftPad - 4, size.width - labelW),
      );
      _drawText(
        canvas,
        points[idx].label,
        Offset(clampedLeft.toDouble(), topPad + chartH + 5),
        maxWidth: labelW,
        color: labelColor,
        fontSize: 9.0,
        align: TextAlign.center,
      );
    }
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset offset, {
    required double maxWidth,
    required Color color,
    required double fontSize,
    required TextAlign align,
    bool bold = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: 1,
      ellipsis: '…',
    )..layout(minWidth: maxWidth, maxWidth: maxWidth);
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _AnalyticsLineChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.labelColor != labelColor ||
        oldDelegate.referenceValue != referenceValue ||
        oldDelegate.referenceLabel != referenceLabel;
  }
}
