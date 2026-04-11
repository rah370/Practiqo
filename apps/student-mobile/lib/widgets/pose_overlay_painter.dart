import 'package:flutter/material.dart';

/// Draws a light skeleton from normalized landmark positions (0–1 in image space).
class PoseOverlayPainter extends CustomPainter {
  PoseOverlayPainter(this.normByType);

  final Map<String, Offset> normByType;

  static const List<(String, String)> _edges = [
    ('leftShoulder', 'rightShoulder'),
    ('leftShoulder', 'leftElbow'),
    ('leftElbow', 'leftWrist'),
    ('rightShoulder', 'rightElbow'),
    ('rightElbow', 'rightWrist'),
    ('leftShoulder', 'leftHip'),
    ('rightShoulder', 'rightHip'),
    ('leftHip', 'rightHip'),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (normByType.isEmpty) return;
    final paint = Paint()
      ..color = Colors.tealAccent.withValues(alpha: 0.85)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    Offset? p(String k) {
      final o = normByType[k];
      if (o == null) return null;
      return Offset(o.dx * size.width, o.dy * size.height);
    }

    for (final (a, b) in _edges) {
      final pa = p(a);
      final pb = p(b);
      if (pa != null && pb != null) {
        canvas.drawLine(pa, pb, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant PoseOverlayPainter oldDelegate) {
    return oldDelegate.normByType != normByType;
  }
}
