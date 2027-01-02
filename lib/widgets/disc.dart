import 'package:flutter/material.dart';

import '../utils/app_tokens.dart';
import '../utils/readable.dart';

/// The mark of a category or an account: its colour, its picture in white.
/// The same everywhere, so it is known again in the list, in a picker and in
/// the settings.
class IconDisc extends StatelessWidget {
  const IconDisc(this.icon, this.color, {super.key, this.size = 40});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Readable.underWhite(color, ratio: 3),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: size * .55, color: Colors.white),
      );
}

/// A short fact beside others. Only its picture wears the colour.
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.icon, this.color});

  final String text;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final quiet = theme.colorScheme.onSurfaceVariant;
    final tint = color == null
        ? quiet
        : Readable.on(
            theme.inputDecorationTheme.fillColor ?? theme.cardColor, color!,
            lighten: dark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: theme.inputDecorationTheme.fillColor,
        borderRadius: AppRadius.circularSm,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: tint),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface)),
        ),
      ]),
    );
  }
}
