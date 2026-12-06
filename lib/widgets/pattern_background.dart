import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Page background patterns, ported from Uiverse.io.
///
/// [cubes] and [zebra] are the same isometric cube pattern (the two source
/// snippets differ only in how they write their gradient stops); [bars] is
/// the diagonal band pattern.
enum BgPattern { cubes, zebra, bars }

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
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(painter: _PatternPainter(pattern)),
            ),
          ),
        ),
        // The artwork is dark and busy: a surface-coloured veil keeps text
        // and controls legible in both themes.
        Positioned.fill(
          child: IgnorePointer(
            child: ColoredBox(
              color: scheme.surface.withValues(alpha: dark ? .5 : .86),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _PatternPainter extends CustomPainter {
  _PatternPainter(this.pattern);
  final BgPattern pattern;

  @override
  void paint(Canvas canvas, Size size) {
    switch (pattern) {
      case BgPattern.cubes:
      case BgPattern.zebra:
        _cubes(canvas, size);
      case BgPattern.bars:
        _bars(canvas, size);
    }
  }

  // From Uiverse.io by om_6153 - https://uiverse.io/om_6153/afraid-shrimp-27
  // MIT License, Copyright (c) csemszepp, om_6153 (omi_054)
  //
  // From Uiverse.io by csemszepp - https://uiverse.io/csemszepp/modern-zebra-66
  // MIT License, Copyright (c) Afif13 - https://github.com/Afif13
  //
  // Two repeating conic gradients on a 200 x 115.4 tile. CSS conic angles run
  // clockwise from "up"; each 60 degree wedge is painted as a triangle.
  static const _s = 200.0;
  static const _c1 = Color(0xFF1D1D1D);
  static const _c2 = Color(0xFF4E4F51);
  static const _c3 = Color(0xFF3C3C3C);

  static void _wedge(
      Canvas canvas, Offset c, double fromDeg, double toDeg, Paint paint) {
    const far = _s * 2;
    Offset at(double deg) {
      final a = deg * math.pi / 180;
      return c + Offset(math.sin(a), -math.cos(a)) * far;
    }

    canvas.drawPath(
      Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(at(fromDeg).dx, at(fromDeg).dy)
        ..lineTo(at((fromDeg + toDeg) / 2).dx, at((fromDeg + toDeg) / 2).dy)
        ..lineTo(at(toDeg).dx, at(toDeg).dy)
        ..close(),
      paint,
    );
  }

  void _cubes(Canvas canvas, Size size) {
    const w = _s;
    const h = _s * 0.577;
    final p1 = Paint()..color = _c1;
    final p2 = Paint()..color = _c2;
    final p3 = Paint()..color = _c3;
    final cols = (size.width / w).ceil() + 1;
    final rows = (size.height / h).ceil() + 1;

    // Base layer: c1 / c2 / c3 wedges around every tile centre.
    for (var j = 0; j < rows; j++) {
      for (var i = 0; i < cols; i++) {
        final o = Offset(i * w, j * h);
        canvas.save();
        canvas.clipRect(o & const Size(w, h));
        final c = o + const Offset(w / 2, h / 2);
        for (var k = 0; k < 6; k++) {
          final from = 30.0 + k * 60;
          _wedge(canvas, c, from, from + 60, [p1, p2, p3][k % 3]);
        }
        canvas.restore();
      }
    }

    // Top layer: the same tiling shifted half a tile, only the c3 bow-tie.
    for (var j = -1; j < rows; j++) {
      for (var i = -1; i < cols; i++) {
        final o = Offset(i * w + w / 2, j * h + h / 2);
        canvas.save();
        canvas.clipRect(o & const Size(w, h));
        final c = o + const Offset(w / 2, h / 2);
        _wedge(canvas, c, 150, 210, p3);
        _wedge(canvas, c, 330, 390, p3);
        canvas.restore();
      }
    }
  }

  // From Uiverse.io by chase2k25 - https://uiverse.io/chase2k25/rare-bear-68
  // MIT License, Copyright (c) chase2k25 (chandu.exe)
  //
  // A 135 degree repeating linear gradient over #181c21. (The source's
  // animated SVG layer contains only gradient definitions and draws nothing,
  // so there is nothing to animate.)
  void _bars(Canvas canvas, Size size) {
    canvas.drawRect(
        Offset.zero & size, Paint()..color = const Color(0xFF181C21));
    const period = 130.0;
    final dir =
        Offset(math.sin(135 * math.pi / 180), -math.cos(135 * math.pi / 180));
    final len = size.width * dir.dx.abs() + size.height * dir.dy.abs();
    final start = size.center(Offset.zero) - dir * (len / 2);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF232526),
            Color(0xFF232526),
            Color(0x99232526),
            Color(0xFF414345),
          ],
          stops: [0, 60 / period, 70 / period, 1],
          tileMode: TileMode.repeated,
        ).createShader(Rect.fromPoints(start, start + dir * period)),
    );
  }

  @override
  bool shouldRepaint(_PatternPainter old) => old.pattern != pattern;
}
