import 'package:flutter/material.dart';

import '../utils/readable.dart';

/// A payment account drawn like a bank card: the account's colour as a
/// gradient, a chip, the name and icon on top and the balance at the bottom.
class AccountCreditCard extends StatelessWidget {
  const AccountCreditCard({
    super.key,
    required this.name,
    required this.icon,
    required this.color,
    required this.balanceLabel,
    required this.caption,
    this.footnote,
    this.selected = false,
    this.onTap,
    this.trailing,
    this.height = 168,
  });

  final String name;
  final IconData icon;
  final Color color;

  /// The formatted balance, e.g. "฿2,353.68".
  final String balanceLabel;

  /// The small label above the balance ("Current balance").
  final String caption;

  /// Bottom-right text, e.g. "12 entries".
  final String? footnote;
  final bool selected;
  final VoidCallback? onTap;

  /// Top-right widget (e.g. a drag handle).
  final Widget? trailing;
  final double height;

  @override
  Widget build(BuildContext context) {
    // Any colour can be picked for an account; the card takes it dark enough
    // for its white text.
    final color = Readable.underWhite(this.color);
    // Larger system text needs a taller card, or the balance is cut off.
    final scaler = MediaQuery.textScalerOf(context);
    final grown = [
      17.0,
      11.0,
      24.0
    ].fold<double>(0, (sum, size) => sum + (scaler.scale(size) - size) * 1.5);
    final large = Readable.largeText(context);
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      height: height + (grown > 0 ? grown : 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? scheme.onSurface : Colors.transparent,
          width: 2.5,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(color: color),
            child: InkWell(
              onTap: onTap,
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Icon(icon, color: Colors.white, size: 24),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (selected)
                            const Padding(
                              padding: EdgeInsets.only(left: 6),
                              child: Icon(Icons.check_circle_rounded,
                                  color: Colors.white, size: 22),
                            ),
                          if (trailing != null) trailing!,
                        ]),
                        const SizedBox(height: 10),
                        Row(children: [
                          _chip(),
                        ]),
                        const Spacer(),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    large && footnote != null
                                        ? '$caption · $footnote'
                                        : caption,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: .95),
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      balanceLabel,
                                      maxLines: 1,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 24,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: .3,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (footnote != null && !large)
                              Padding(
                                padding:
                                    const EdgeInsets.only(left: 8, right: 6),
                                child: Text(
                                  footnote!,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: .95),
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _chip() => Container(
        width: 38,
        height: 28,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          color: const Color(0xFFE6CB7F),
        ),
        child: Center(
          child: Container(
            width: 22,
            height: 14,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              border: Border.all(
                  color: const Color(0xFFB8963E).withValues(alpha: .7)),
            ),
          ),
        ),
      );
}
