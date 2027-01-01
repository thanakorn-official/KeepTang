import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Tells in [hidden] whether the bars around [child] should make room:
/// while it is scrolled down they are gone, the moment it rests they are
/// back, and while it moves up they are always there.
///
/// Rest is what the page itself says: no finger on it and nothing rolling
/// on. A finger that holds still in the middle of a drag is not rest.
class HideOnScroll extends StatelessWidget {
  const HideOnScroll({
    super.key,
    required this.hidden,
    required this.child,
    this.stay = false,
  });

  final ValueNotifier<bool> hidden;
  final Widget child;

  /// Keeps the bars in place whatever the page does.
  final bool stay;

  @override
  Widget build(BuildContext context) =>
      NotificationListener<UserScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.axis != Axis.vertical) return false;
          hidden.value = !stay &&
              notification.direction == ScrollDirection.reverse &&
              notification.metrics.extentAfter > 0;
          return false;
        },
        child: child,
      );
}
