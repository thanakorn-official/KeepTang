import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_logo.dart';

/// The mascot jotting on a notepad, round and round, with a progress bar.
/// [progress] is 0..1 (null = indeterminate bar).
class PenWritingLoader extends StatefulWidget {
  const PenWritingLoader({super.key, this.progress, this.label, this.detail});

  final double? progress;
  final String? label;
  final String? detail;

  @override
  State<PenWritingLoader> createState() => _PenWritingLoaderState();
}

class _PenWritingLoaderState extends State<PenWritingLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (reduce) _c.stop();
    return Semantics(
      liveRegion: true,
      label: widget.label,
      value: widget.progress == null
          ? null
          : '${(widget.progress! * 100).round()}%',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 260,
            height: 250,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                const Positioned(top: 0, child: BareLogo(size: 112)),
                Positioned.fill(
                  top: 96,
                  child: AnimatedBuilder(
                    animation: _c,
                    builder: (_, __) => CustomPaint(
                      painter: _NotepadPainter(
                        t: reduce ? .6 : _c.value,
                        ink: scheme.primary,
                        paper: scheme.surfaceContainerHighest,
                        line: scheme.outlineVariant,
                        arm: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (widget.label != null)
            Text(widget.label!,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          SizedBox(
            width: 260,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: widget.progress,
                minHeight: 10,
              ),
            ),
          ),
          if (widget.detail != null) ...[
            const SizedBox(height: 8),
            Text(widget.detail!,
                style: TextStyle(color: scheme.onSurfaceVariant)),
          ],
        ],
      ),
    );
  }
}

class _NotepadPainter extends CustomPainter {
  _NotepadPainter({
    required this.t,
    required this.ink,
    required this.paper,
    required this.line,
    required this.arm,
  });

  final double t;
  final Color ink;
  final Color paper;
  final Color line;
  final Color arm;

  static const _lines = 4;

  /// A cursive-looking scribble along one ruled line.
  Path _scribble(double x0, double x1, double y) {
    final p = Path()..moveTo(x0, y);
    const step = 11.0;
    var x = x0;
    var up = true;
    while (x < x1) {
      final nx = math.min(x + step, x1);
      p.quadraticBezierTo(
          (x + nx) / 2, y + (up ? -9 : 7), nx, y + (up ? -1 : 1));
      up = !up;
      x = nx;
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final pad = Rect.fromLTWH(20, 38, size.width - 40, size.height - 46);
    final rr = RRect.fromRectAndRadius(pad, const Radius.circular(14));
    canvas.drawShadow(Path()..addRRect(rr), Colors.black, 4, true);
    canvas.drawRRect(rr, Paint()..color = paper);

    final x0 = pad.left + 16;
    final x1 = pad.right - 16;
    final ys = [
      for (var i = 0; i < _lines; i++)
        pad.top + 26 + i * (pad.height - 40) / (_lines - 1)
    ];
    for (final y in ys) {
      canvas.drawLine(
          Offset(x0 - 4, y + 5),
          Offset(x1 + 4, y + 5),
          Paint()
            ..color = line
            ..strokeWidth = 1);
    }

    // Time slices: write along a line, then hop to the next one.
    const slice = 1 / _lines;
    final inkPaint = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.6;
    var tip = Offset(x0, ys.first);
    for (var i = 0; i < _lines; i++) {
      final start = i * slice;
      final local = ((t - start) / slice).clamp(0.0, 1.0);
      final path = _scribble(x0, x1, ys[i]);
      final metric = path.computeMetrics().first;
      final writing = (local / .8).clamp(0.0, 1.0);
      if (t >= start) {
        canvas.drawPath(
            metric.extractPath(0, metric.length * writing), inkPaint);
      }
      if (t >= start && t < start + slice) {
        if (local <= .8) {
          tip = metric.getTangentForOffset(metric.length * writing)!.position;
        } else {
          final hop = (local - .8) / .2;
          final nextY = ys[(i + 1) % _lines];
          tip = Offset.lerp(Offset(x1, ys[i]), Offset(x0, nextY), hop)!;
        }
      }
    }

    // Arm from the mascot down to the pen it is holding.
    const penAngle = -math.pi * 0.28;
    final dir = Offset(math.cos(penAngle), math.sin(penAngle));
    final grip = tip + dir * 34;
    final shoulder = Offset(size.width / 2 + 24, 8);
    canvas.drawPath(
      Path()
        ..moveTo(shoulder.dx, shoulder.dy)
        ..quadraticBezierTo(
            shoulder.dx + 40, (shoulder.dy + grip.dy) / 2, grip.dx, grip.dy),
      Paint()
        ..color = arm
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 9,
    );

    // The pen.
    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate(penAngle);
    final body = RRect.fromRectAndRadius(
        const Rect.fromLTWH(8, -4.5, 46, 9), const Radius.circular(4));
    canvas.drawRRect(body, Paint()..color = const Color(0xFFFFB300));
    canvas.drawRect(const Rect.fromLTWH(46, -4.5, 8, 9),
        Paint()..color = const Color(0xFF6D4C41));
    canvas.drawPath(
      Path()
        ..moveTo(8, -4.5)
        ..lineTo(0, 0)
        ..lineTo(8, 4.5)
        ..close(),
      Paint()..color = const Color(0xFF37474F),
    );
    canvas.restore();
    // Grip hand.
    canvas.drawCircle(grip, 7, Paint()..color = arm);
  }

  @override
  bool shouldRepaint(_NotepadPainter old) => old.t != t || old.ink != ink;
}
