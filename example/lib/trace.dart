import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Where something stood, frame by frame: time across, height up.
class TracePainter extends CustomPainter {
  TracePainter(this.points, {required this.color, required this.span});

  /// Milliseconds since the start, and how far it had moved.
  final List<(int, double)> points;
  final Color color;

  /// The milliseconds the full width stands for.
  final int span;

  /// The move that fills the full height.
  static const _reach = 60.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    Offset at((int, double) p) => Offset(
      math.min(1, p.$1 / span) * size.width,
      4 + (size.height - 8) * (p.$2 / _reach),
    );
    final path = Path()..moveTo(at(points.first).dx, at(points.first).dy);
    for (final p in points.skip(1)) {
      path.lineTo(at(p).dx, at(p).dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(TracePainter old) => true;
}
