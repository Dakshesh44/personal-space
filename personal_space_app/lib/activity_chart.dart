import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_widgets.dart';

class ActivityStackedChart extends StatelessWidget {
  const ActivityStackedChart({
    required this.points,
    required this.hourly,
    super.key,
  });

  final List<Map<String, dynamic>> points;
  final bool hourly;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty ||
        points.every(
          (point) =>
              _value(point, 'applications') + _value(point, 'websites') == 0,
        )) {
      return const SizedBox(
        height: 180,
        child: Center(
          child: Text(
            'Activity will appear here as you use tracked apps and websites.',
            style: TextStyle(color: appMuted),
          ),
        ),
      );
    }
    return SizedBox(
      height: 205,
      width: double.infinity,
      child: CustomPaint(
        painter: _ActivityChartPainter(points: points, hourly: hourly),
      ),
    );
  }

  static int _value(Map<String, dynamic> point, String key) =>
      int.tryParse('${point[key] ?? 0}') ?? 0;
}

class _ActivityChartPainter extends CustomPainter {
  _ActivityChartPainter({required this.points, required this.hourly});

  final List<Map<String, dynamic>> points;
  final bool hourly;

  static const _appColor = appCyan;
  static const _webColor = appPurple;
  static const _gridColor = appBorder;
  static const _labelColor = appMuted;

  int _value(Map<String, dynamic> point, String key) =>
      int.tryParse('${point[key] ?? 0}') ?? 0;

  String _duration(double seconds) {
    final minutes = (seconds / 60).round();
    if (minutes < 60) return '${minutes}m';
    final hours = minutes ~/ 60;
    final remainder = minutes % 60;
    return remainder == 0 ? '${hours}h' : '${hours}h ${remainder}m';
  }

  String _label(Map<String, dynamic> point, int index) {
    if (hourly) {
      final hour = int.tryParse('${point['hour']}') ?? index;
      if (hour == 0) return '12a';
      if (hour < 12) return '${hour}a';
      if (hour == 12) return '12p';
      return '${hour - 12}p';
    }
    final raw = '${point['date'] ?? ''}';
    final date = DateTime.tryParse(raw);
    if (date == null) return '';
    return '${date.day}';
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = 48.0;
    const right = 10.0;
    const top = 10.0;
    const bottom = 30.0;
    final plot = Rect.fromLTRB(
      left,
      top,
      size.width - right,
      size.height - bottom,
    );
    final totals = points
        .map((p) => _value(p, 'applications') + _value(p, 'websites'))
        .toList();
    final highest = totals.fold<int>(
      0,
      (maximum, value) => value > maximum ? value : maximum,
    );
    final maxValue = math.max(highest, 60).toDouble();
    final gridPaint = Paint()
      ..color = _gridColor.withValues(alpha: 0.8)
      ..strokeWidth = 1;
    final appPaint = Paint()..color = _appColor;
    final webPaint = Paint()..color = _webColor;
    final labelStyle = const TextStyle(color: _labelColor, fontSize: 10);

    for (var line = 0; line <= 3; line++) {
      final y = plot.bottom - plot.height * line / 3;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
      final text = TextPainter(
        text: TextSpan(text: _duration(maxValue * line / 3), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(
        canvas,
        Offset(plot.left - text.width - 8, y - text.height / 2),
      );
    }

    final slot = plot.width / points.length;
    final barWidth = math
        .min(24.0, math.max(2.0, slot * (points.length > 20 ? 0.58 : 0.48)))
        .toDouble();
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      final apps = _value(point, 'applications').toDouble();
      final web = _value(point, 'websites').toDouble();
      final x = plot.left + slot * i + (slot - barWidth) / 2;
      final appHeight = plot.height * apps / maxValue;
      final webHeight = plot.height * web / maxValue;
      if (appHeight > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, plot.bottom - appHeight, barWidth, appHeight),
            const Radius.circular(3),
          ),
          appPaint,
        );
      }
      if (webHeight > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              x,
              plot.bottom - appHeight - webHeight,
              barWidth,
              webHeight,
            ),
            const Radius.circular(3),
          ),
          webPaint,
        );
      }
      final showLabel = hourly
          ? i % 6 == 0
          : (points.length <= 10 || i % 5 == 0 || i == points.length - 1);
      if (showLabel) {
        final text = TextPainter(
          text: TextSpan(text: _label(point, i), style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        text.paint(
          canvas,
          Offset(x + barWidth / 2 - text.width / 2, plot.bottom + 8),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ActivityChartPainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.hourly != hourly;
}
