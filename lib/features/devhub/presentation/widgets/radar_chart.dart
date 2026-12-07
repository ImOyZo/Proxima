import 'dart:math' as math;
import 'package:flutter/material.dart';

/// One axis of the skill radar.
class RadarPoint {
  final String label;

  /// Current level, 0..1.
  final double value;

  /// Level the target role requires, 0..1.
  final double target;

  /// Dot colour (status: strong / developing / critical).
  final Color color;

  const RadarPoint({
    required this.label,
    required this.value,
    required this.target,
    required this.color,
  });
}

/// Skill map radar chart: the filled shape is the user's current level per
/// skill, the outline is what their target role requires. Needs at least
/// three points.
class RadarChartPainter extends CustomPainter {
  final List<RadarPoint> points;
  final Color fillColor;
  final Color targetColor;
  final Color gridColor;
  final Color labelColor;

  RadarChartPainter({
    required this.points,
    this.fillColor = Colors.blue,
    this.targetColor = const Color(0xFFF59E0B),
    Color? gridColor,
    this.labelColor = const Color(0xFF94A3B8),
  }) : gridColor = gridColor ?? Colors.blue.withValues(alpha: 0.1);

  static String _wrap(String label) {
    if (label.length <= 10 || !label.contains(' ')) return label;
    final i = label.indexOf(' ');
    return '${label.substring(0, i)}\n${label.substring(i + 1)}';
  }

  @override
  void paint(Canvas canvas, Size size) {
    final n = points.length;
    if (n < 3) return;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2.8;
    double angle(int j) => j * 2 * math.pi / n - math.pi / 2;
    Offset at(int j, double r) =>
        Offset(center.dx + r * math.cos(angle(j)), center.dy + r * math.sin(angle(j)));

    Path polygon(double Function(int j) r) {
      final path = Path()..moveTo(at(0, r(0)).dx, at(0, r(0)).dy);
      for (var j = 1; j < n; j++) {
        final p = at(j, r(j));
        path.lineTo(p.dx, p.dy);
      }
      return path..close();
    }

    final gridPaint = Paint()
      ..color = gridColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // Grid rings at 20, 40, 60, 80 and 100%, and spokes.
    for (var i = 1; i <= 5; i++) {
      canvas.drawPath(polygon((_) => radius * i / 5), gridPaint);
    }
    for (var j = 0; j < n; j++) {
      canvas.drawLine(center, at(j, radius), gridPaint);
    }

    double clamp01(double v) => v.isNaN ? 0 : v.clamp(0.0, 1.0);

    // Current level.
    final current = polygon((j) => radius * clamp01(points[j].value));
    canvas.drawPath(
        current,
        Paint()
          ..color = fillColor.withValues(alpha: 0.35)
          ..style = PaintingStyle.fill);
    canvas.drawPath(
        current,
        Paint()
          ..color = fillColor.withValues(alpha: 0.8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);

    // Required level.
    canvas.drawPath(
        polygon((j) => radius * clamp01(points[j].target)),
        Paint()
          ..color = targetColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);

    // Status dots and labels.
    for (var j = 0; j < n; j++) {
      final dotPos = at(j, radius + 10);
      canvas.drawCircle(dotPos, 4, Paint()..color = points[j].color);

      final textPainter = TextPainter(
        text: TextSpan(
          text: _wrap(points[j].label),
          style: TextStyle(color: labelColor, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: 90);

      final cos = math.cos(angle(j));
      final sin = math.sin(angle(j));
      var textX = dotPos.dx;
      var textY = dotPos.dy;

      if (cos > 0.1) {
        textX += 8;
      } else if (cos < -0.1) {
        textX -= textPainter.width + 8;
      } else {
        textX -= textPainter.width / 2;
      }

      if (cos.abs() <= 0.1) {
        textY += sin > 0 ? 8 : -(textPainter.height + 8);
      } else {
        textY -= textPainter.height / 2;
      }

      textPainter.paint(canvas, Offset(textX, textY));
    }
  }

  @override
  bool shouldRepaint(covariant RadarChartPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.labelColor != labelColor;
}
