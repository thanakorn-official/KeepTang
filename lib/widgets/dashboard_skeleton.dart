import 'package:flutter/material.dart';

import '../utils/app_tokens.dart';
import '../utils/l10n.dart';
import 'balance_ring.dart';
import 'entry_row.dart';

/// The main page before its data is there: the same things in the same
/// places, as quiet shapes. It shows no figure, because none is known yet.
class DashboardSkeletonBody extends StatefulWidget {
  const DashboardSkeletonBody({super.key});

  @override
  State<DashboardSkeletonBody> createState() => _DashboardSkeletonBodyState();
}

class _DashboardSkeletonBodyState extends State<DashboardSkeletonBody>
    with SingleTickerProviderStateMixin {
  /// Breathes slowly, so the page is seen to be working.
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
    value: 1,
  );
  late final Animation<double> _shade =
      CurvedAnimation(parent: _breath, curve: Curves.easeInOut)
          .drive(Tween(begin: .55, end: 1));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _breath
        ..stop()
        ..value = 1;
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shape = theme.colorScheme.surfaceContainerHighest;
    Widget bar(double width, double height) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
              color: shape, borderRadius: BorderRadius.circular(4)),
        );
    Widget block(double width, double height) => Container(
          width: width,
          height: height,
          decoration:
              BoxDecoration(color: shape, borderRadius: AppRadius.circularSm),
        );
    Widget entry(int i, int count) => Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
              color: theme.cardColor,
              borderRadius:
                  EntryRow.shape(first: i == 0, last: i == count - 1)),
          child: Row(children: [
            Container(
                width: 38,
                height: 38,
                decoration:
                    BoxDecoration(color: shape, shape: BoxShape.circle)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  bar(const [112.0, 76.0, 138.0][i % 3], 13),
                  const SizedBox(height: 8),
                  bar(const [84.0, 108.0][i % 2], 10),
                ],
              ),
            ),
            bar(const [58.0, 74.0, 66.0][i % 3], 13),
          ]),
        );
    return Semantics(
      label: T.get('loading'),
      child: ExcludeSemantics(
        child: FadeTransition(
          opacity: _shade,
          child: SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpacing.xs),
                LayoutBuilder(builder: (context, box) {
                  final size = box.maxWidth < 320
                      ? 208.0
                      : (box.maxWidth * .5).clamp(168.0, 236.0);
                  final ring = CustomPaint(
                    size: Size.square(size),
                    painter: RingTrack.of(size, shape),
                  );
                  return box.maxWidth < 320
                      ? Center(child: ring)
                      : Row(children: [
                          ring,
                          const SizedBox(width: AppSpacing.lg + 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final w in const [130.0, 96.0, 118.0]) ...[
                                  bar(w, 13),
                                  const SizedBox(height: 23),
                                ],
                              ],
                            ),
                          ),
                        ]);
                }),
                const SizedBox(height: AppSpacing.lg),
                Align(alignment: Alignment.centerLeft, child: bar(92, 13)),
                const SizedBox(height: 11),
                Container(
                    height: 69,
                    decoration: BoxDecoration(
                        color: theme.cardColor,
                        borderRadius: AppRadius.circularLg)),
                const SizedBox(height: 14),
                Row(children: [
                  block(96, 40),
                  const SizedBox(width: 8),
                  block(104, 40),
                  const SizedBox(width: 8),
                  block(42, 40),
                ]),
                const SizedBox(height: 22),
                Align(alignment: Alignment.centerLeft, child: bar(104, 14)),
                const SizedBox(height: 12),
                for (var i = 0; i < 6; i++) entry(i, 6),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The main page's frame around [DashboardSkeletonBody], for the moment the
/// app opens.
class DashboardSkeleton extends StatelessWidget {
  const DashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          titleSpacing: 16,
          title: Text(T.get('appTitle')),
          actions: const [
            IconButton(onPressed: null, icon: Icon(Icons.settings_rounded)),
          ],
        ),
        body: const DashboardSkeletonBody(),
      );
}
