import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Runs [change] and plays a soft diagonal sweep: a veil in the old theme's
/// background colour lifts away corner to corner along a feathered, softly
/// lit edge, uncovering the new theme underneath.
///
/// It paints two gradient rectangles per frame and takes no screenshot of the
/// app, so it stays cheap on slow devices and emulators.
class ThemeTransition {
  ThemeTransition._();

  static bool _running = false;

  /// Kept so existing call sites (`MaterialApp.builder`) need no change.
  static Widget wrap(Widget? child) => child ?? const SizedBox.shrink();

  static Future<void> run(BuildContext origin, VoidCallback change) async {
    final overlay = Overlay.maybeOf(origin, rootOverlay: true);
    if (_running ||
        overlay == null ||
        MediaQuery.maybeDisableAnimationsOf(origin) == true) {
      change();
      return;
    }
    _running = true;
    final veil = Theme.of(origin).scaffoldBackgroundColor;
    final controller = AnimationController(
      vsync: _Vsync(),
      duration: const Duration(milliseconds: 600),
    );
    final curve = CurvedAnimation(parent: controller, curve: Curves.easeInOut);
    final entry = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: AnimatedBuilder(
          animation: curve,
          builder: (_, __) => CustomPaint(
            size: Size.infinite,
            painter: _SweepPainter(veil, curve.value),
          ),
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
      curve.dispose();
      controller.dispose();
      _running = false;
    }
  }
}

class _Vsync extends TickerProvider {
  @override
  Ticker createTicker(TickerCallback onTick) => Ticker(onTick);
}

class _SweepPainter extends CustomPainter {
  _SweepPainter(this.veil, this.t);
  final Color veil;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || !size.width.isFinite || !size.height.isFinite) return;
    const feather = .25;
    final rect = Offset.zero & size;
    // Front position runs from before the first corner to past the last.
    final p = -feather + t * (1 + feather * 2);
    double s(double v) => v.clamp(0.0, 1.0);

    // The old look, lifted away behind the front.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            veil.withValues(alpha: 0),
            veil.withValues(alpha: 0),
            veil.withValues(alpha: .96),
            veil.withValues(alpha: .96),
          ],
          stops: [0, s(p - feather), s(p), 1],
        ).createShader(rect),
    );

    // Soft sheen riding the front.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: const [
            Color(0x00FFFFFF),
            Color(0x38FFFFFF),
            Color(0x00FFFFFF),
          ],
          stops: [s(p - feather * 1.3), s(p - feather * .45), s(p + .02)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.t != t || old.veil != veil;
}
