import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../utils/l10n.dart';
import '../utils/money.dart';
import 'onboarding_state.dart';
import 'onboarding_widgets.dart';
import '../widgets/scramble_text.dart';

/// Donut of balances per account created during setup, with a legend.
/// Same look as the dashboard chart: coloured slices, total in the centre.
class AccountDonut extends StatelessWidget {
  const AccountDonut({super.key, required this.accounts});
  final List<PaymentDraft> accounts;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = accounts.fold<int>(0, (s, a) => s + a.balanceSatang);
    final sections = total <= 0
        ? [
            PieChartSectionData(
              color: scheme.surfaceContainerHighest,
              value: 1,
              title: '',
              radius: 38,
            ),
          ]
        : [
            for (final a in accounts)
              if (a.balanceSatang > 0)
                PieChartSectionData(
                  color: accountColor(a.type, a.bankName),
                  value: a.balanceSatang.toDouble(),
                  title: '',
                  radius: 38,
                  badgeWidget: a.balanceSatang / total >= .08
                      ? Icon(iconForAccountType(a.type),
                          size: 16, color: Colors.white)
                      : null,
                  badgePositionPercentageOffset: .5,
                ),
          ];
    return Column(
      children: [
        SizedBox(
          height: 200,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 62,
                  sections: sections,
                ),
                duration: const Duration(milliseconds: 360),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ScrambleText(T.get('obTotal'),
                      style: TextStyle(
                          fontSize: 13.5, color: scheme.onSurfaceVariant)),
                  SizedBox(
                    width: 110,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(Money.format(total, withSymbol: true),
                          style: const TextStyle(
                              fontSize: 19, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        for (final a in accounts)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: accountColor(a.type, a.bankName),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(a.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
              Text(
                total <= 0
                    ? ''
                    : '${(a.balanceSatang * 100 / total).toStringAsFixed(0)}%  ',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              Text(Money.format(a.balanceSatang, withSymbol: true),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          ),
      ],
    );
  }
}
