import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/practiqo_theme.dart';

/// Lightweight line chart (no third-party deps).
class PractiqoCartesianLineChart extends StatelessWidget {
  const PractiqoCartesianLineChart({
    super.key,
    required this.yValues,
    required this.minY,
    required this.maxY,
    required this.bottomLabels,
    this.yTickInterval,
    this.lineColor = PractiqoColors.primary,
    this.yAxisSuffix = '',
  });

  final List<double> yValues;
  final double minY;
  final double maxY;
  final List<String> bottomLabels;
  final double? yTickInterval;
  final Color lineColor;
  final String yAxisSuffix;

  static List<double> _ticks(double minY, double maxY, double step) {
    final out = <double>[];
    for (var v = minY; v <= maxY + step * 0.001; v += step) {
      out.add(v);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final step = yTickInterval ?? (maxY > 60 ? 25 : 20);
    final ticks = _ticks(minY, maxY, step);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        const leftPad = 36.0;
        const bottomPad = 22.0;
        const topPad = 6.0;
        final chartW = math.max(1.0, w - leftPad);
        final chartH = math.max(1.0, h - bottomPad - topPad);

        return CustomPaint(
          painter: _LineChartPainter(
            yValues: yValues,
            minY: minY,
            maxY: maxY,
            lineColor: lineColor,
            leftPad: leftPad,
            topPad: topPad,
            chartW: chartW,
            chartH: chartH,
            ticks: ticks,
            bottomLabels: bottomLabels,
            yAxisSuffix: yAxisSuffix,
          ),
          child: const SizedBox.expand(),
        );
      },
    );
  }
}

class _LineChartPainter extends CustomPainter {
  _LineChartPainter({
    required this.yValues,
    required this.minY,
    required this.maxY,
    required this.lineColor,
    required this.leftPad,
    required this.topPad,
    required this.chartW,
    required this.chartH,
    required this.ticks,
    required this.bottomLabels,
    required this.yAxisSuffix,
  });

  final List<double> yValues;
  final double minY;
  final double maxY;
  final Color lineColor;
  final double leftPad;
  final double topPad;
  final double chartW;
  final double chartH;
  final List<double> ticks;
  final List<String> bottomLabels;
  final String yAxisSuffix;

  double _yToPx(double y) {
    final t = (y - minY) / (maxY - minY).clamp(0.001, double.infinity);
    return topPad + chartH * (1 - t);
  }

  double _xToPx(int i, int n) {
    if (n <= 1) return leftPad + chartW / 2;
    return leftPad + (chartW * i / (n - 1));
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final ty in ticks) {
      final py = _yToPx(ty);
      final p = Paint()
        ..color = PractiqoColors.textMuted.withValues(alpha: 0.12)
        ..strokeWidth = 1;
      canvas.drawLine(Offset(leftPad, py), Offset(leftPad + chartW, py), p);

      final tp = TextPainter(
        text: TextSpan(
          text: '${ty.round()}$yAxisSuffix',
          style: const TextStyle(fontSize: 10, color: PractiqoColors.textMuted),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftPad - 4);
      tp.paint(canvas, Offset(leftPad - 4 - tp.width, py - tp.height / 2));
    }

    if (yValues.isEmpty) return;
    final n = yValues.length;

    final fillPath = Path();
    for (var i = 0; i < n; i++) {
      final x = _xToPx(i, n);
      final y = _yToPx(yValues[i].clamp(minY, maxY));
      if (i == 0) {
        fillPath.moveTo(x, topPad + chartH);
        fillPath.lineTo(x, y);
      } else {
        fillPath.lineTo(x, y);
      }
    }
    fillPath.lineTo(_xToPx(n - 1, n), topPad + chartH);
    fillPath.close();
    final fillPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          lineColor.withValues(alpha: 0.22),
          lineColor.withValues(alpha: 0.0),
        ],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(leftPad, topPad, chartW, chartH));
    canvas.drawPath(fillPath, fillPaint);

    final linePath = Path();
    for (var i = 0; i < n; i++) {
      final x = _xToPx(i, n);
      final y = _yToPx(yValues[i].clamp(minY, maxY));
      if (i == 0) {
        linePath.moveTo(x, y);
      } else {
        linePath.lineTo(x, y);
      }
    }
    canvas.drawPath(
      linePath,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final dotFill = Paint()..color = lineColor;
    final dotBorder = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (var i = 0; i < n; i++) {
      final x = _xToPx(i, n);
      final y = _yToPx(yValues[i].clamp(minY, maxY));
      canvas.drawCircle(Offset(x, y), 4, dotFill);
      canvas.drawCircle(Offset(x, y), 4, dotBorder);
    }

    final bottomY = topPad + chartH + 4;
    for (var i = 0; i < n; i++) {
      final label = i < bottomLabels.length ? bottomLabels[i] : '$i';
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(fontSize: 10, color: PractiqoColors.textMuted),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      );
      tp.layout();
      final x = _xToPx(i, n) - tp.width / 2;
      tp.paint(canvas, Offset(x, bottomY));
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter oldDelegate) {
    return oldDelegate.yValues != yValues ||
        oldDelegate.minY != minY ||
        oldDelegate.maxY != maxY ||
        oldDelegate.bottomLabels != bottomLabels;
  }
}

/// Donut / ring for 0–100 score.
class PractiqoScoreRing extends StatelessWidget {
  const PractiqoScoreRing({
    super.key,
    required this.percent,
    this.size = 100,
    this.stroke = 12,
    this.trackColor,
    this.progressColor = PractiqoColors.primary,
  });

  final double percent;
  final double size;
  final double stroke;
  final Color? trackColor;
  final Color progressColor;

  @override
  Widget build(BuildContext context) {
    final track = trackColor ?? PractiqoColors.textMuted.withValues(alpha: 0.2);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _DonutPainter(
          percent: percent.clamp(0, 100) / 100.0,
          stroke: stroke,
          trackColor: track,
          progressColor: progressColor,
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.percent,
    required this.stroke,
    required this.trackColor,
    required this.progressColor,
  });

  final double percent;
  final double stroke;
  final Color trackColor;
  final Color progressColor;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) / 2 - stroke / 2;
    final bg = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, math.pi * 2, false, bg);

    final sweep = math.pi * 2 * percent;
    final fg = Paint()
      ..color = progressColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, sweep, false, fg);
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.percent != percent || oldDelegate.stroke != stroke;
}
