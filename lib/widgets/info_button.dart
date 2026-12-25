import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/app_tokens.dart';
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
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadius.circularDialog,
          ),
          icon: Icon(Icons.info_rounded,
              size: 30, color: Theme.of(ctx).colorScheme.primary),
          title: title == null ? null : Text(title),
          content: Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(ctx).textTheme.bodyLarge?.copyWith(height: 1.45),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: AppSizes.minButtonSize,
              ),
              onPressed: () => Navigator.pop(ctx),
              child: Text(T.get('tourDone')),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: T.get('moreInfo'),
      constraints: const BoxConstraints(
        minWidth: AppSizes.minTap,
        minHeight: AppSizes.minTap,
      ),
      onPressed: () {
        HapticFeedback.selectionClick();
        show(context, text, title: title);
      },
      icon: Icon(Icons.info_outline_rounded, size: size, color: scheme.primary),
    );
  }
}
