import 'package:flutter/material.dart';

import '../utils/app_tokens.dart';
import '../utils/l10n.dart';
import '../utils/readable.dart';

/// What came in and what went out. A tap on one of the two narrows the page
/// to that side; a second tap shows both again.
class TotalsStrip extends StatelessWidget {
  const TotalsStrip({
    super.key,
    required this.income,
    required this.expense,
    required this.caption,
    required this.onSide,
    this.side,
  });

  final String income;
  final String expense;

  /// The time the two figures cover.
  final String caption;

  /// The side that is picked: true for expenses, false for income.
  final bool? side;
  final ValueChanged<bool> onSide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.colorScheme.onSurfaceVariant;
    Widget half(bool expense, String label, String figure, IconData icon) {
      final color = expense
          ? Readable.expense(theme.brightness)
          : Readable.income(theme.brightness);
      final picked = side == expense;
      return Expanded(
        child: Semantics(
          button: true,
          selected: picked,
          child: InkWell(
            borderRadius: AppRadius.circularLg,
            onTap: () => onSide(expense),
            child: AnimatedOpacity(
              duration: AppMotion.duration(context, AppMotion.medium),
              opacity: side == null || picked ? 1 : .45,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(picked ? Icons.check_circle_rounded : icon,
                          size: 16, color: color),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 14.5,
                                fontWeight:
                                    picked ? FontWeight.w700 : FontWeight.w400,
                                color: quiet)),
                      ),
                    ]),
                    const SizedBox(height: 1),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(figure,
                          style: TextStyle(
                              fontFamily: AppTypography.display,
                              fontSize: 19,
                              height: 1.35,
                              fontWeight: FontWeight.w700,
                              color: color)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (caption.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 6),
            child: Text(caption,
                style: TextStyle(
                    fontSize: 14.5, fontWeight: FontWeight.w600, color: quiet)),
          ),
        Material(
          color: theme.cardColor,
          borderRadius: AppRadius.circularLg,
          child: IntrinsicHeight(
            child: Row(children: [
              half(false, T.get('totalIncome'), income,
                  Icons.south_west_rounded),
              VerticalDivider(
                  width: 1,
                  indent: 12,
                  endIndent: 12,
                  color: DividerTheme.of(context).color),
              half(true, T.get('totalExpense'), expense,
                  Icons.north_east_rounded),
            ]),
          ),
        ),
      ],
    );
  }
}
