import 'package:flutter/material.dart';

import '../utils/app_tokens.dart';

/// A single pulse drives every placeholder in a loading section.
class SkeletonPulse extends StatefulWidget {
  const SkeletonPulse({super.key, required this.child});

  final Widget child;

  @override
  State<SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<SkeletonPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.long * 2,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // "Remove animations" in system settings: a still placeholder.
    if (AppMotion.reduced(context)) {
      _controller
        ..stop()
        ..value = 1;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) {
      return ExcludeSemantics(child: widget.child);
    }
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) => Opacity(
          opacity: 0.55 +
              0.45 * AppMotion.emphasized.transform(_controller.value),
          child: child,
        ),
      ),
    );
  }
}

class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({
    super.key,
    this.width,
    required this.height,
    this.radius = AppRadius.sm,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(radius),
        ),
      );
}

class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.itemCount = 5});

  final int itemCount;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          const SkeletonBlock(width: 150, height: 20),
          const SizedBox(height: AppSpacing.lg),
          for (var index = 0; index < itemCount; index++)
            const Card(
              margin: EdgeInsets.only(bottom: AppSpacing.md),
              shape: RoundedRectangleBorder(borderRadius: AppRadius.circularLg),
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    SkeletonBlock(width: 42, height: 42, radius: AppRadius.lg),
                    SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkeletonBlock(width: 150, height: 15),
                          SizedBox(height: AppSpacing.sm),
                          SkeletonBlock(width: 95, height: 11),
                        ],
                      ),
                    ),
                    SizedBox(width: AppSpacing.md),
                    SkeletonBlock(width: 40, height: 14),
                  ],
                ),
              ),
            ),
        ],
      );
}
