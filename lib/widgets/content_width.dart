import 'package:flutter/material.dart';

/// Keeps a page's content at a readable width on tablets, desktops and
/// landscape phones: centred, at most [maxWidth] wide. On a phone it
/// changes nothing. The page's background still fills the screen.
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth = 720});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          // Narrow enough already: exactly as before.
          if (box.maxWidth <= maxWidth) return child;
          return Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: maxWidth,
              height: box.hasBoundedHeight ? box.maxHeight : null,
              child: child,
            ),
          );
        },
      );
}
