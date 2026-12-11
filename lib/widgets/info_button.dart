import 'package:flutter/material.dart';

import '../utils/l10n.dart';

/// A small round "i": the explanation a screen does not need to show
/// up front, one tap away. Tapping opens it in a short card.
class InfoButton extends StatelessWidget {
  const InfoButton(this.text, {super.key, this.title, this.size = 22});

  final String text;
  final String? title;
  final double size;

  static Future<void> show(BuildContext context, String text,
          {String? title}) =>
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: Icon(Icons.info_rounded,
              size: 30, color: Theme.of(ctx).colorScheme.primary),
          title: title == null ? null : Text(title),
          content: Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, height: 1.4)),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(T.get('tourDone'))),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: T.get('moreInfo'),
      visualDensity: VisualDensity.compact,
      onPressed: () => show(context, text, title: title),
      icon: Icon(Icons.info_outline_rounded, size: size, color: scheme.primary),
    );
  }
}
