import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../utils/app_tokens.dart';
import '../utils/l10n.dart';
import '../utils/readable.dart';

/// One piece of the ring: an account on the main page, a category inside one.
@immutable
class RingSlice {
  const RingSlice({
    required this.id,
    required this.name,
    required this.size,
    required this.figure,
    required this.color,
    required this.icon,
    this.hidden = false,
  });

  final String id;
  final String name;

  /// How large it is against the others. Only the proportions count.
  final double size;

  /// What is written beside it: a balance, or a percentage.
  final String figure;
  final Color color;
  final IconData icon;

  /// Kept off the dashboard by the user: drawn faded and a little outside the
  /// ring, and in none of the figures.
  final bool hidden;

  /// The colours are the user's (and the banks'): a dark one is made lighter
  /// on a dark page, until it can be seen there.
  RingSlice seenOn(Color page, Brightness brightness) => RingSlice(
        id: id,
        name: name,
        size: size,
        figure: figure,
        color: Readable.on(page, color, lighten: brightness == Brightness.dark),
        icon: icon,
        hidden: hidden,
      );
}

/// The ring and, beside it, what its colours mean. Under each other where
/// there is no room for both.
class RingPanel extends StatelessWidget {
  const RingPanel({
    super.key,
    required this.slices,
    required this.center,
    required this.draw,
    required this.spoken,
    this.selected,
    this.onSelect,
    this.emptyColor,
    this.ringKey,
  });

  final List<RingSlice> slices;
  final Widget center;

  /// How much of the ring is drawn, 0 to 1.
  final Animation<double> draw;

  /// The ring in words, for screen readers.
  final String spoken;
  final String? selected;
  final ValueChanged<String?>? onSelect;

  /// The ring's colour while there is nothing in it.
  final Color? emptyColor;
  final Key? ringKey;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final theme = Theme.of(context);
          final slices = [
            for (final s in this.slices)
              s.seenOn(theme.scaffoldBackgroundColor, theme.brightness)
          ];
          final stacked = box.maxWidth < 320 || Readable.largeText(context);
          final ring = BalanceRing(
            key: ringKey,
            size: stacked ? 208 : (box.maxWidth * .47).clamp(160.0, 236.0),
            slices: slices,
            center: center,
            draw: draw,
            spoken: spoken,
            selected: selected,
            onSelect: onSelect,
            emptyColor: emptyColor,
          );
          final legend = RingLegend(
              slices: slices, selected: selected, onSelect: onSelect);
          return stacked
              ? Column(children: [
                  ring,
                  const SizedBox(height: AppSpacing.md),
                  legend,
                ])
              : Row(children: [
                  ring,
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 340),
                        child: legend,
                      ),
                    ),
                  ),
                ]);
        },
      );
}

class BalanceRing extends StatelessWidget {
  const BalanceRing({
    super.key,
    required this.slices,
    required this.center,
    required this.draw,
    required this.spoken,
    this.selected,
    this.onSelect,
    this.emptyColor,
    this.size = 200,
  });

  final List<RingSlice> slices;
  final Widget center;
  final Animation<double> draw;
  final String spoken;
  final String? selected;
  final ValueChanged<String?>? onSelect;
  final Color? emptyColor;
  final double size;

  static const _band = 25.0;
  static const _bandSelected = 32.0;
  static const _morph = Duration(milliseconds: 360);

  static double holeOf(double size) => size / 2 - _bandSelected - 1;
  double get _hole => holeOf(size);
  bool get _empty => !slices.any((s) => !s.hidden && s.size > 0);

  /// What is drawn of a slice: never less than can be seen and told apart.
  Map<String, double> get _drawn {
    final total = slices.fold(0.0, (t, s) => t + s.size);
    return {
      for (final s in slices)
        s.id: s.size <= 0 ? 0 : math.max(s.size, total * .014)
    };
  }

  /// The slice under [at], or null for the hole and the corners. They start
  /// at the top and run clockwise.
  String? sliceAt(Offset at) {
    if (_empty) return null;
    final from = at - Offset(size / 2, size / 2);
    if (from.distance < _hole - 6 || from.distance > size / 2 + 6) return null;
    final turn = (math.atan2(from.dx, -from.dy) / (2 * math.pi)) % 1;
    final drawn = _drawn;
    final total = drawn.values.fold(0.0, (a, b) => a + b);
    var end = 0.0;
    for (final s in slices) {
      end += drawn[s.id]! / total;
      if (turn < end) return s.hidden ? null : s.id;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final drawn = _drawn;
    PieChartSectionData gap(RingSlice s) => PieChartSectionData(
        color: Colors.transparent,
        value: drawn[s.id],
        title: '',
        radius: _band);
    final ring = [
      if (_empty)
        PieChartSectionData(
            color: emptyColor ?? colors.surfaceContainerHighest,
            value: 1,
            title: '',
            radius: _band)
      else
        for (final s in slices)
          if (s.size > 0)
            s.hidden
                ? gap(s)
                : PieChartSectionData(
                    color: s.color.withValues(
                        alpha: selected == null || selected == s.id ? 1 : .22),
                    value: drawn[s.id],
                    title: '',
                    radius: selected == s.id ? _bandSelected : _band,
                    cornerRadius: 3,
                  ),
    ];
    final anyHidden = !_empty && slices.any((s) => s.hidden && s.size > 0);
    var away = Offset.zero;
    if (anyHidden) {
      // The hidden pieces lie together at the end and move out along the
      // middle of their arc, so they read as split off.
      final total = drawn.values.fold(0.0, (a, b) => a + b);
      final hidden = slices
          .where((s) => s.hidden)
          .fold(0.0, (t, s) => t + (drawn[s.id] ?? 0));
      final middle = (1 - hidden / total / 2) * 2 * math.pi;
      away = Offset(math.sin(middle), -math.cos(middle)) * 7;
    }
    Widget chart(List<PieChartSectionData> sections) => PieChart(
          PieChartData(
            startDegreeOffset: -90,
            sectionsSpace: sections.length > 1 ? 2 : 0,
            centerSpaceRadius: _hole,
            sections: sections,
            // fl_chart's own touch handling claims every drag that starts on
            // the ring, which would stop the page from scrolling.
            pieTouchData: PieTouchData(enabled: false),
          ),
          duration: _morph,
          curve: Curves.easeInOutCubic,
        );
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: Semantics(
                image: true, label: spoken, child: const SizedBox.expand()),
          ),
          // What the ring runs over while it draws itself.
          Positioned.fill(
            child: FadeTransition(
              opacity: ReverseAnimation(draw),
              child: CustomPaint(
                  painter: RingTrack(
                      hole: _hole,
                      band: _band,
                      color: colors.surfaceContainerHighest)),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            onTapUp: onSelect == null
                ? null
                : (tap) {
                    final at = sliceAt(tap.localPosition);
                    if (at != null) onSelect!(at == selected ? null : at);
                  },
            child: _Drawn(draw: draw, child: chart(ring)),
          ),
          if (anyHidden)
            IgnorePointer(
              child: _Drawn(
                draw: draw,
                child: Transform.translate(
                  offset: away,
                  child: chart([
                    for (final s in slices)
                      if (s.size > 0)
                        s.hidden
                            ? PieChartSectionData(
                                color: s.color.withValues(alpha: .3),
                                value: drawn[s.id],
                                title: '',
                                radius: _band,
                                cornerRadius: 3,
                                borderSide:
                                    BorderSide(color: s.color, width: 1))
                            : gap(s),
                  ]),
                ),
              ),
            ),
          SizedBox(width: _hole * 1.72, child: center),
        ],
      ),
    );
  }
}

/// The ring with nothing in it yet.
class RingTrack extends CustomPainter {
  const RingTrack(
      {required this.hole, required this.band, required this.color});

  /// The track of a [BalanceRing] of [size].
  RingTrack.of(double size, this.color)
      : hole = BalanceRing.holeOf(size),
        band = BalanceRing._band;
  final double hole;
  final double band;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawCircle(
      size.center(Offset.zero),
      hole + band / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = band
        ..color = color);

  @override
  bool shouldRepaint(RingTrack old) =>
      old.hole != hole || old.band != band || old.color != color;
}

/// [child] as far as it is drawn: a sector from the top, clockwise.
class _Drawn extends AnimatedWidget {
  const _Drawn({required Animation<double> draw, required this.child})
      : super(listenable: draw);
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipPath(
        clipper: _Sector(Curves.easeInOutCubic
            .transform((listenable as Animation<double>).value)),
        child: child,
      );
}

class _Sector extends CustomClipper<Path> {
  const _Sector(this.part);
  final double part;

  @override
  Path getClip(Size size) {
    final whole = Offset.zero & size;
    if (part >= 1) return Path()..addRect(whole.inflate(size.width));
    final center = whole.center;
    return Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(Rect.fromCircle(center: center, radius: size.width), -math.pi / 2,
          part * 2 * math.pi, false)
      ..close();
  }

  @override
  bool shouldReclip(_Sector old) => old.part != part;
}

/// The slices by name: what each colour is and how much.
class RingLegend extends StatefulWidget {
  const RingLegend({
    super.key,
    required this.slices,
    this.selected,
    this.onSelect,
    this.most = 5,
  });

  final List<RingSlice> slices;
  final String? selected;
  final ValueChanged<String?>? onSelect;

  /// How many lines it takes before the rest folds away.
  final int most;

  @override
  State<RingLegend> createState() => _RingLegendState();
}

class _RingLegendState extends State<RingLegend> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final slices = widget.slices;
    final folds = slices.length > widget.most;
    final shown = folds && !_all ? slices.take(widget.most - 1) : slices;
    final quiet = colors.onSurfaceVariant;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in shown)
          Semantics(
            button: widget.onSelect != null && !s.hidden,
            selected: widget.selected == s.id,
            child: InkWell(
              borderRadius: AppRadius.circularSm,
              onTap: widget.onSelect == null || s.hidden
                  ? null
                  : () =>
                      widget.onSelect!(widget.selected == s.id ? null : s.id),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Row(children: [
                    Icon(s.hidden ? Icons.visibility_off_rounded : s.icon,
                        size: 18, color: s.hidden ? quiet : s.color),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(s.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: widget.selected == s.id
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: s.hidden ? quiet : colors.onSurface)),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(s.figure,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: s.hidden ? quiet : colors.onSurface)),
                  ]),
                ),
              ),
            ),
          ),
        if (folds)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(48, 36),
                  tapTargetSize: MaterialTapTargetSize.padded),
              onPressed: () => setState(() => _all = !_all),
              child: Text(_all
                  ? T.get('showLess')
                  : T
                      .get('andMore')
                      .replaceAll('{n}', '${slices.length - shown.length}')),
            ),
          ),
      ],
    );
  }
}

/// Inside the ring: whose money it is and how much. The name opens the
/// accounts, where there is something to choose.
class RingCenter extends StatelessWidget {
  const RingCenter({
    super.key,
    required this.name,
    required this.amount,
    this.color,
    this.icon,
    this.onTap,
    this.hint,
  });

  final String name;
  final String amount;

  /// The amount's colour, where it is money in or out.
  final Color? color;
  final IconData? icon;
  final VoidCallback? onTap;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final inner = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: color ?? colors.onSurfaceVariant),
              const SizedBox(width: AppSpacing.xs),
            ],
            Flexible(
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant)),
            ),
            if (onTap != null)
              Icon(Icons.keyboard_arrow_down_rounded,
                  size: 18, color: colors.onSurfaceVariant),
          ],
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(amount,
              maxLines: 1,
              style: TextStyle(
                  fontFamily: AppTypography.display,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                  color: color ?? colors.onSurface)),
        ),
      ],
    );
    if (onTap == null) return inner;
    return Semantics(
      button: true,
      hint: hint,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
            child: inner),
      ),
    );
  }
}
