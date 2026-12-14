import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

/// Runs [change] so that the new theme opens out in a circle from where the
/// finger was, with a soft edge and a faint ring of light.
///
/// One picture of the old look is taken just before the change and drawn over
/// the app with a growing hole in it, so the page underneath is built once.
class ThemeTransition {
  ThemeTransition._();

  static bool _running = false;
  static final _boundary = GlobalKey();
  static Offset? _lastTap;

  /// For `MaterialApp.builder`: lets [run] take the picture and know where
  /// the last tap was.
  static Widget wrap(Widget? child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) => _lastTap = event.position,
        child: RepaintBoundary(
          key: _boundary,
          child: child ?? const SizedBox.shrink(),
        ),
      );

  static Future<void> run(BuildContext origin, VoidCallback change) async {
    final overlay = Overlay.maybeOf(origin, rootOverlay: true);
    final boundary = _boundary.currentContext?.findRenderObject();
    if (_running ||
        overlay == null ||
        boundary is! RenderRepaintBoundary ||
        MediaQuery.maybeDisableAnimationsOf(origin) == true) {
      change();
      return;
    }
    final ui.Image before;
    try {
      before =
          boundary.toImageSync(pixelRatio: View.of(origin).devicePixelRatio);
    } catch (_) {
      change();
      return;
    }
    _running = true;
    final tap = _lastTap;
    final from = tap == null
        ? boundary.size.center(Offset.zero)
        : boundary.globalToLocal(tap);
    final glow = Theme.of(origin).colorScheme.primary;
    final controller = AnimationController(
      vsync: _Vsync(),
      duration: const Duration(milliseconds: 720),
    );
    final curve =
        CurvedAnimation(parent: controller, curve: Curves.easeInOutCubic);
    final entry = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: CustomPaint(
          size: Size.infinite,
          painter: _RevealPainter(before, from, glow, curve),
        ),
      ),
    );
    try {
      overlay.insert(entry);
      change();
      await controller.forward().timeout(const Duration(seconds: 2));
    } catch (_) {
      // Whatever happens to the animation, the theme has been changed.
    } finally {
      entry.remove();
      entry.dispose();
      curve.dispose();
      controller.dispose();
      // After the frame that drops the overlay, which may still draw it.
      SchedulerBinding.instance.addPostFrameCallback((_) => before.dispose());
      SchedulerBinding.instance.scheduleFrame();
      _running = false;
    }
  }
}

class _Vsync extends TickerProvider {
  @override
  Ticker createTicker(TickerCallback onTick) => Ticker(onTick);
}

class _RevealPainter extends CustomPainter {
  _RevealPainter(this.before, this.from, this.glow, this.t) : super(repaint: t);
  final ui.Image before;
  final Offset from;
  final Color glow;
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || !size.width.isFinite || !size.height.isFinite) return;
    final rect = Offset.zero & size;
    // Far enough to clear the corner furthest from the finger, edge and all.
    final far = math.max(
      math.max((rect.topLeft - from).distance, (rect.topRight - from).distance),
      math.max((rect.bottomLeft - from).distance,
          (rect.bottomRight - from).distance),
    );
    const feather = 56.0;
    final radius = t.value * (far + feather);

    // The old look, with a soft-edged hole where the new one shows.
    canvas.saveLayer(rect, Paint());
    canvas.drawImageRect(
      before,
      Offset.zero & Size(before.width.toDouble(), before.height.toDouble()),
      rect,
      Paint()..filterQuality = FilterQuality.low,
    );
    if (radius > 0) {
      canvas.drawCircle(
        from,
        radius,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..shader = ui.Gradient.radial(
            from,
            radius,
            const [Colors.black, Colors.black, Colors.transparent],
            [0, math.max(0, 1 - feather / radius), 1],
          ),
      );
    }
    canvas.restore();

    // A ring of light on the edge, fading as it travels.
    final strength = math.sin(math.pi * t.value);
    if (radius > 0 && strength > 0) {
      canvas.drawCircle(
        from,
        math.max(0, radius - feather / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14
          ..color = glow.withValues(alpha: .45 * strength)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
    }
  }

  @override
  bool shouldRepaint(_RevealPainter old) => old.before != before;
}
