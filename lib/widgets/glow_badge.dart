import 'package:flutter/material.dart';

import '../utils/app_tokens.dart';

/// A round soft glow in the accent colour behind [child]; the hero of the
/// start-up pages.
class GlowBadge extends StatelessWidget {
  const GlowBadge({super.key, required this.size, required this.child});

  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return SizedBox.square(
      dimension: size * 1.7,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  primary.withValues(alpha: .30),
                  primary.withValues(alpha: .10),
                  primary.withValues(alpha: 0),
                ], stops: const [
                  0,
                  .55,
                  1
                ]),
              ),
            ),
          ),
          Container(
            width: size * 1.18,
            height: size * 1.18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: primary.withValues(alpha: .25)),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Fades and lifts its child in once, when first shown. With "reduce
/// motion" on, the child is simply there.
class RiseIn extends StatelessWidget {
  const RiseIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = 22,
  });

  final Widget child;
  final Duration delay;
  final double offset;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return child;
    final total = AppMotion.long + delay;
    final start = total == Duration.zero
        ? 0.0
        : delay.inMilliseconds / total.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      curve: Interval(start, 1, curve: AppMotion.standard),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
            offset: Offset(0, (1 - t) * offset), child: child),
      ),
      child: child,
    );
  }
}
