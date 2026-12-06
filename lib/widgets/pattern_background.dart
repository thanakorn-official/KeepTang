import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Decorative, low-contrast patterns that sit behind a page.
enum BgPattern { dots, rings, waves, diamonds, coins, grid, stripes, scallops }

class PatternBackground extends StatelessWidget {
  const PatternBackground({
    super.key,
    required this.pattern,
    required this.child,
  });

  final BgPattern pattern;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: scheme.surface)),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _PatternPainter(
                  pattern,
                  scheme.primary.withValues(alpha: dark ? .10 : .075),
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _PatternPainter extends CustomPainter {
  _PatternPainter(this.pattern, this.color);
  final BgPattern pattern;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final fill = Paint()..color = color;
    switch (pattern) {
      case BgPattern.dots:
        const gap = 26.0;
        var row = 0;
        for (var y = 8.0; y < size.height; y += gap, row++) {
          for (var x = (row.isOdd ? gap / 2 : 0.0) + 6;
              x < size.width;
              x += gap) {
            canvas.drawCircle(Offset(x, y), 2.2, fill);
          }
        }
      case BgPattern.rings:
        for (final c in [
          Offset(size.width * .95, size.height * .08),
          Offset(size.width * .05, size.height * .92),
        ]) {
          for (var r = 30.0; r < size.longestSide * .8; r += 30) {
            canvas.drawCircle(c, r, line);
          }
        }
      case BgPattern.waves:
        for (var y = 20.0; y < size.height + 30; y += 34) {
          final p = Path()..moveTo(0, y);
          for (var x = 0.0; x <= size.width; x += 8) {
            p.lineTo(x, y + math.sin(x / 38 + y / 60) * 9);
          }
          canvas.drawPath(p, line);
        }
      case BgPattern.diamonds:
        const s = 34.0;
        for (var y = 0.0; y < size.height + s; y += s) {
          for (var x = 0.0; x < size.width + s; x += s) {
            canvas.drawPath(
              Path()
                ..moveTo(x, y - s / 2)
                ..lineTo(x + s / 2, y)
                ..lineTo(x, y + s / 2)
                ..lineTo(x - s / 2, y)
                ..close(),
              line,
            );
          }
        }
      case BgPattern.coins:
        final rng = math.Random(11);
        for (var i = 0; i < 38; i++) {
          final c = Offset(
              rng.nextDouble() * size.width, rng.nextDouble() * size.height);
          final r = 10 + rng.nextDouble() * 22;
          canvas.drawCircle(c, r, line);
          canvas.drawCircle(c, r * .62, line);
        }
      case BgPattern.grid:
        const g = 40.0;
        for (var x = 0.0; x < size.width; x += g) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
        }
        for (var y = 0.0; y < size.height; y += g) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
        }
      case BgPattern.stripes:
        for (var d = -size.height; d < size.width; d += 24) {
          canvas.drawLine(
              Offset(d, size.height), Offset(d + size.height, 0), line);
        }
      case BgPattern.scallops:
        const r = 22.0;
        var row = 0;
        for (var y = 0.0; y < size.height + r; y += r, row++) {
          for (var x = (row.isOdd ? r : 0.0);
              x < size.width + r * 2;
              x += r * 2) {
            canvas.drawArc(Rect.fromCircle(center: Offset(x, y), radius: r),
                math.pi, math.pi, false, line);
          }
        }
    }
  }

  @override
  bool shouldRepaint(_PatternPainter old) =>
      old.pattern != pattern || old.color != color;
}
