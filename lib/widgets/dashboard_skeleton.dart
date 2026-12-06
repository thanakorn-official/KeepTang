import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/l10n.dart';
import 'scramble_text.dart';
import 'skeleton_loader.dart';

/// Colours the category ring fills with while loading (the same palette the
/// real chart starts from).
const _ringColors = <Color>[
  Colors.orange,
  Colors.blue,
  Colors.purple,
  Colors.redAccent,
  Colors.green,
  Colors.pink,
  Colors.cyan,
  Colors.teal,
];

/// The dashboard's own layout drawn as placeholders: profile header, account
/// selector, category chart with its income / expense / balance tiles,
/// history filters and a transaction list. Each section fades in one after
/// another, a light sweeps over every placeholder and the category ring fills
/// slice by slice, so the page looks like the real dashboard before the data
/// arrives and nothing jumps when it does.
class DashboardSkeletonBody extends StatefulWidget {
  const DashboardSkeletonBody({super.key, this.chart});

  /// Replaces the placeholder ring (the splash screen puts the live balance
  /// chart here so it can fly into the dashboard).
  final Widget? chart;

  @override
  State<DashboardSkeletonBody> createState() => _DashboardSkeletonBodyState();
}

class _DashboardSkeletonBodyState extends State<DashboardSkeletonBody>
    with TickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..forward();
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) == true) {
      _enter.value = 1;
      _loop
        ..stop()
        ..value = 0;
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    _loop.dispose();
    super.dispose();
  }

  /// Section [i] of [n] fades and rises into place after the one before it.
  Widget _section(int i, Widget child, {int n = 6}) {
    final start = i / (n + 2);
    final curve = CurvedAnimation(
      parent: _enter,
      curve:
          Interval(start, math.min(1, start + .4), curve: Curves.easeOutCubic),
    );
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, .06), end: Offset.zero)
            .animate(curve),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sheen = Theme.of(context).brightness == Brightness.dark
        ? Colors.white.withValues(alpha: .16)
        : Colors.white.withValues(alpha: .75);
    return Semantics(
      label: T.get('loading'),
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _loop,
          builder: (context, child) => ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (rect) {
              final t = _loop.value * 2.4 - .7;
              return LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Colors.transparent, sheen, Colors.transparent],
                stops: [
                  (t - .18).clamp(0.0, 1.0),
                  t.clamp(0.0, 1.0),
                  (t + .18).clamp(0.0, 1.0),
                ],
              ).createShader(rect);
            },
            child: child,
          ),
          child: SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            child: Column(
              children: [
                _section(0, _profile()),
                _section(1, _selector(scheme)),
                _section(2, _overview(scheme)),
                _section(3, _historyHeader()),
                _section(4, _filters()),
                _section(5, _list(scheme)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _profile() => const Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Row(
          children: [
            _Circle(52),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBlock(width: 120, height: 16),
                  SizedBox(height: 6),
                  SkeletonBlock(width: 80, height: 10),
                  SizedBox(height: 6),
                  SkeletonBlock(width: 150, height: 22),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _selector(ColorScheme scheme) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: scheme.surface,
            border:
                Border.all(color: scheme.outlineVariant.withValues(alpha: .8)),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Row(
            children: [
              _Circle(24),
              SizedBox(width: 12),
              SkeletonBlock(width: 130, height: 14),
              Spacer(),
              SkeletonBlock(width: 18, height: 18, radius: 9),
            ],
          ),
        ),
      );

  Widget _overview(ColorScheme scheme) => Column(
        children: [
          const SizedBox(height: 24),
          SizedBox(
            height: 220,
            child: widget.chart ??
                AnimatedBuilder(
                  animation: _loop,
                  builder: (context, _) => CustomPaint(
                    size: const Size.square(220),
                    painter: _RingPainter(
                        _loop.value, scheme.surfaceContainerHighest),
                  ),
                ),
          ),
          const SizedBox(height: 12),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(child: _SummaryTile()),
                SizedBox(width: 10),
                Expanded(child: _SummaryTile()),
                SizedBox(width: 10),
                Expanded(child: _SummaryTile()),
              ],
            ),
          ),
          const Divider(height: 24),
        ],
      );

  Widget _historyHeader() => const Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: SkeletonBlock(width: 96, height: 18),
        ),
      );

  Widget _filters() => const Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Column(
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SkeletonBlock(width: 70, height: 34, radius: 17),
                SkeletonBlock(width: 84, height: 34, radius: 17),
                SkeletonBlock(width: 64, height: 34, radius: 17),
                SkeletonBlock(width: 76, height: 34, radius: 17),
              ],
            ),
            SizedBox(height: 8),
            SkeletonBlock(height: 48, radius: 14),
          ],
        ),
      );

  Widget _list(ColorScheme scheme) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            const SkeletonBlock(width: 90, height: 12),
            const SizedBox(height: 10),
            for (var i = 0; i < 6; i++) ...[
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const _Circle(40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBlock(
                                width: 110.0 + (i % 3) * 24, height: 14),
                            const SizedBox(height: 7),
                            SkeletonBlock(
                                width: 70.0 + (i % 2) * 20, height: 10),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      const SkeletonBlock(width: 64, height: 16),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
}

class _Circle extends StatelessWidget {
  const _Circle(this.size);
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          shape: BoxShape.circle,
        ),
      );
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile();

  @override
  Widget build(BuildContext context) => Container(
        height: 64,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SkeletonBlock(width: 44, height: 10),
            SizedBox(height: 8),
            SkeletonBlock(width: 62, height: 14),
          ],
        ),
      );
}

/// A donut whose slices fill in one category colour after another, then
/// start over: the placeholder for the category chart.
class _RingPainter extends CustomPainter {
  _RingPainter(this.t, this.track);
  final double t;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const inner = 54.0, thickness = 54.0;
    final rect = Rect.fromCircle(center: c, radius: inner + thickness / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..color = track.withValues(alpha: .6);
    canvas.drawArc(rect, 0, math.pi * 2, false, base);

    // Slices share the circle unevenly, like a real month would.
    const shares = [.26, .18, .15, .13, .11, .09, .05, .03];
    final fill = Curves.easeInOutCubic.transform((t * 1.25).clamp(0.0, 1.0));
    final fade = t > .8 ? 1 - (t - .8) / .2 : 1.0;
    var start = -math.pi / 2;
    var used = 0.0;
    for (var i = 0; i < shares.length; i++) {
      final full = shares[i] * math.pi * 2;
      final remaining = fill * math.pi * 2 - used * math.pi * 2;
      final sweep = remaining.clamp(0.0, full);
      if (sweep > 0) {
        canvas.drawArc(
          rect,
          start,
          math.max(0, sweep - .035),
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = thickness
            ..color = _ringColors[i].withValues(alpha: .55 * fade),
        );
      }
      start += full;
      used += shares[i];
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.t != t || old.track != track;
}

/// Full-page version for screens that have no dashboard chrome of their own.
class DashboardSkeleton extends StatelessWidget {
  const DashboardSkeleton({super.key, this.chart});

  final Widget? chart;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: ScrambleText(T.get('appTitle')),
          actions: const [
            IconButton(onPressed: null, icon: Icon(Icons.swap_horiz)),
            IconButton(onPressed: null, icon: Icon(Icons.settings)),
          ],
        ),
        body: SafeArea(child: DashboardSkeletonBody(chart: chart)),
      );
}
