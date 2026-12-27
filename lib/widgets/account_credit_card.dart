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

  /// The darker, hue-shifted second colour of the card's gradient.
  static Color shade(Color from) {
    final hsl = HSLColor.fromColor(from);
    return hsl
        .withLightness((hsl.lightness - .18).clamp(0.0, 1.0))
        .withHue((hsl.hue + 20) % 360)
        .toColor();
  }

  @override
  Widget build(BuildContext context) {
    // Any colour can be picked for an account; the card takes it dark enough
    // for its white text.
    final color = Readable.underWhite(this.color);
    final to = shade(color);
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
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: selected ? scheme.onSurface : Colors.transparent,
          width: 2.5,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: selected ? .45 : .25),
            blurRadius: selected ? 22 : 14,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [color, to],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: InkWell(
              onTap: onTap,
              child: Stack(
                children: [
                  // Soft rings, like the print on a real card.
                  Positioned(
                    right: -50,
                    top: -60,
                    child: _ring(180, .10),
                  ),
                  Positioned(
                    right: 40,
                    bottom: -90,
                    child: _ring(170, .07),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .22),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(icon, color: Colors.white, size: 20),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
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
                          const SizedBox(width: 10),
                          Icon(Icons.wifi_rounded,
                              size: 18,
                              color: Colors.white.withValues(alpha: .7)),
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
                                      fontSize: 11,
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
                                    fontSize: 12,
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

  Widget _ring(double size, double alpha) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: alpha),
            width: 26,
          ),
        ),
      );

  Widget _chip() => Container(
        width: 38,
        height: 28,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          gradient: const LinearGradient(
            colors: [Color(0xFFF6E7A8), Color(0xFFD9B95B)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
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
