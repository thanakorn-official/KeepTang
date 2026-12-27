import 'dart:math' as math;

import 'pattern_background.dart';
import 'package:flutter/material.dart';

import '../utils/app_tokens.dart';
import '../utils/l10n.dart';
import '../utils/readable.dart';
import 'scramble_text.dart';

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
    duration: AppMotion.long * 3,
  );
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: AppMotion.long * 4,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _enter
        ..stop()
        ..value = 1;
      _loop
        ..stop()
        ..value = 0;
    } else {
      if (!_enter.isAnimating && _enter.value < 1) {
        _enter.forward();
      }
      if (!_loop.isAnimating) {
        _loop.repeat();
      }
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    _loop.dispose();
    super.dispose();
  }

  /// Section [i] fades in after the one before it. Only the opacity
  /// changes: every placeholder sits exactly where the real page puts it,
  /// so nothing moves when the data arrives.
  Widget _section(int i, Widget child, {int n = 5}) {
    if (AppMotion.reduced(context)) return child;
    final start = i / (n + 2);
    return FadeTransition(
      opacity: CurvedAnimation(
        parent: _enter,
        curve:
            Interval(start, math.min(1, start + .4), curve: AppMotion.standard),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduced = AppMotion.reduced(context);
    final sheen = Theme.of(context).brightness == Brightness.dark
        ? Colors.white.withValues(alpha: .16)
        : Colors.white.withValues(alpha: .75);
    final body = SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _section(0, _profile(scheme)),
          _section(1, _overview(scheme, reduced)),
          _section(2, _historyHeader(scheme)),
          _section(3, _list(scheme)),
        ],
      ),
    );
    return Semantics(
      label: T.get('loading'),
      child: ExcludeSemantics(
        child: reduced
            ? body
            : AnimatedBuilder(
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
                child: body,
              ),
      ),
    );
  }

  /// [text] laid out but invisible, with a placeholder bar over it: the bar
  /// takes exactly the room the real text will.
  Widget _ghost(Widget text, {Color? color, double radius = AppSpacing.sm}) =>
      Stack(
        children: [
          Opacity(opacity: 0, child: text),
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: color ??
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(radius),
              ),
            ),
          ),
        ],
      );

  /// The balance card exactly as the main page draws it (all accounts,
  /// the app's accent); only the amount is a placeholder.
  Widget _profile(ColorScheme scheme) => Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.sm),
        child: Container(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg, AppSpacing.lg, AppSpacing.md, AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: AppRadius.circularXl,
            gradient: LinearGradient(
              colors: [scheme.primary, scheme.secondary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                  color: scheme.primary.withValues(alpha: .30),
                  blurRadius: 22,
                  offset: const Offset(0, 10)),
            ],
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: Colors.white.withValues(alpha: .22),
                foregroundColor: Colors.white,
                child:
                    const Icon(Icons.account_balance_wallet_rounded, size: 24),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(T.get('allAccounts'),
                        maxLines: 1,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: AppSpacing.xs),
                    Text(T.get('currentBalance'),
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: .8),
                            fontSize: 11)),
                    _ghost(
                      const Text('฿00,000.00',
                          maxLines: 1,
                          style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              height: 1.15)),
                      color: Colors.white.withValues(alpha: .25),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Material(
                color: scheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.circularMd,
                  side: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: .8)),
                ),
                child: SizedBox(
                  width: 58,
                  height: 40,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.account_balance_wallet_rounded,
                          size: 20, color: scheme.primary),
                      Icon(Icons.keyboard_arrow_down_rounded,
                          size: 18, color: scheme.onSurfaceVariant),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _summaryTile(
          ColorScheme scheme, String title, Color color, IconData icon) =>
      Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.md),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .10),
            borderRadius: AppRadius.circularLg,
            border: Border.all(color: color.withValues(alpha: .22)),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .18),
                  borderRadius: AppRadius.circularSm,
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12, color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 2),
                    _ghost(
                        const Text('0,000.00',
                            style: TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w800)),
                        color: color.withValues(alpha: .18)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  /// Chart (220 + 16), the totals caption and the two total tiles, then
  /// the divider: the real page's overview, measure for measure.
  Widget _overview(ColorScheme scheme, bool reduced) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppSpacing.xl),
          Center(
            child: SizedBox.square(
              dimension: 220,
              child: widget.chart ??
                  (reduced
                      ? CustomPaint(
                          size: const Size.square(220),
                          painter:
                              _RingPainter(0.0, scheme.surfaceContainerHighest),
                        )
                      : AnimatedBuilder(
                          animation: _loop,
                          builder: (context, _) => CustomPaint(
                            size: const Size.square(220),
                            painter: _RingPainter(
                                _loop.value, scheme.surfaceContainerHighest),
                          ),
                        )),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: _ghost(const Text('00000000000',
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600))),
                ),
                Row(
                  children: [
                    _summaryTile(
                        scheme,
                        T.get('totalIncome'),
                        Readable.income(scheme.brightness),
                        Icons.south_west_rounded),
                    const SizedBox(width: AppSpacing.md),
                    _summaryTile(
                        scheme,
                        T.get('totalExpense'),
                        Readable.expense(scheme.brightness),
                        Icons.north_east_rounded),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: AppSpacing.xl),
        ],
      );

  /// "History", the filter chips and the search box, at the real sizes.
  Widget _historyHeader(ColorScheme scheme) {
    final chipColor = scheme.surfaceContainerHighest.withValues(alpha: 0.5);
    Widget dropdown(IconData icon, String label) => Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: chipColor,
            borderRadius: AppRadius.circularLg,
            border: Border.all(color: Colors.transparent),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: scheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Text(label,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            Icon(Icons.keyboard_arrow_down_rounded,
                size: 20, color: scheme.onSurfaceVariant),
          ]),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Text(T.get('history'),
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ),
        const SizedBox(height: AppSpacing.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            dropdown(Icons.date_range_rounded, T.get('monthly')),
            dropdown(Icons.sort_rounded, T.get('newest')),
            Container(
              height: 50,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: chipColor,
                borderRadius: AppRadius.circularLg,
                border: Border.all(color: Colors.transparent),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.tune_rounded, size: 16),
                const SizedBox(width: AppSpacing.xs),
                Text(T.get('filters'),
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.bold)),
                const SizedBox(width: 6),
                const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: AppSpacing.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Container(
            height: AppSizes.minTap,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: AppRadius.circularMd,
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(children: [
              Icon(Icons.search_rounded, color: scheme.onSurfaceVariant),
              const SizedBox(width: AppSpacing.md),
              Text(T.get('search'),
                  style: TextStyle(color: scheme.onSurfaceVariant)),
            ]),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
    );
  }

  /// A month header and transaction cards built like the real ones
  /// (same card, same list tile), with bars in place of the text.
  Widget _list(ColorScheme scheme) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(
                left: 22, right: AppSpacing.lg, top: 18, bottom: 6),
            child: Row(children: [
              Container(
                width: AppSpacing.xs,
                height: AppSpacing.lg,
                decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(width: AppSpacing.sm),
              _ghost(const Text('00000000000',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
            ]),
          ),
          for (var i = 0; i < 6; i++)
            Card(
              margin: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg, vertical: 5),
              shape: const RoundedRectangleBorder(
                  borderRadius: AppRadius.circularLg),
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(14, 6, 16, 6),
                leading: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    borderRadius: AppRadius.circularMd,
                    color: scheme.surfaceContainerHighest,
                  ),
                ),
                title: Align(
                  alignment: Alignment.centerLeft,
                  child: _ghost(Text('0' * (10 + (i % 3) * 3),
                      style: const TextStyle(fontWeight: FontWeight.bold))),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ghost(const Text('00/00/0000 00:00')),
                    const SizedBox(height: 2),
                    _ghost(Text('0' * (14 + (i % 2) * 6),
                        style: const TextStyle(fontSize: 12))),
                  ],
                ),
                trailing: _ghost(const Text('-฿0,000.00',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
              ),
            ),
        ],
      );
}

/// The placeholder for the category chart: the ring's slices breathe gently
/// while a soft highlight circles the ring. Every motion is periodic in [t]
/// (t = 0 and t = 1 look identical), so the loop never jumps or restarts.
class _RingPainter extends CustomPainter {
  _RingPainter(this.t, this.track);
  final double t;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const inner = 54.0, thickness = 54.0;
    final rect = Rect.fromCircle(center: c, radius: inner + thickness / 2);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness
        ..color = track.withValues(alpha: .6),
    );

    // Slices share the circle unevenly, like a real month would.
    const shares = [.26, .18, .15, .13, .11, .09, .05, .03];
    final breathe = .5 + .5 * math.sin(2 * math.pi * t - math.pi / 2);
    final alpha = .22 + .16 * breathe;
    var start = -math.pi / 2;
    for (var i = 0; i < shares.length; i++) {
      final full = shares[i] * math.pi * 2;
      canvas.drawArc(
        rect,
        start,
        math.max(0, full - .035),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = thickness
          ..color = _ringColors[i].withValues(alpha: alpha),
      );
      start += full;
    }

    // A soft highlight that circles the ring at a constant speed.
    final highlight = SweepGradient(
      colors: [
        Colors.white.withValues(alpha: 0),
        Colors.white.withValues(alpha: .28),
        Colors.white.withValues(alpha: 0),
      ],
      stops: const [0, .08, .16],
      transform: GradientRotation(2 * math.pi * t - math.pi / 2),
    ).createShader(rect);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness
        ..shader = highlight,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.t != t || old.track != track;
}

/// Full-page version for screens that have no dashboard chrome of their own.
class DashboardSkeleton extends StatelessWidget {
  const DashboardSkeleton({super.key, this.chart});

  final Widget? chart;

  @override
  Widget build(BuildContext context) => PatternBackground(
      pattern: BgPattern.circuit,
      // The dashboard's own chrome: the bar floats over the page and the
      // body starts right under it, so the hand-over does not shift.
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          title: ScrambleText(T.get('appTitle')),
          actions: const [
            IconButton(onPressed: null, icon: Icon(Icons.settings_rounded)),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Builder(
            builder: (context) => Padding(
              padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
              child: DashboardSkeletonBody(chart: chart),
            ),
          ),
        ),
      ));
}
