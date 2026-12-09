import 'package:flutter/material.dart';

/// The app logo (assets/Logo.png, a white head) on an accent-coloured
/// rounded tile, so it shows on light and dark pages alike. No grey.
class AppLogo extends StatelessWidget {
  static const assetName = 'assets/Logo.png';

  const AppLogo({
    super.key,
    required this.size,
    this.semanticLabel,
  });

  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.1),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [scheme.primary, scheme.secondary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.26),
        boxShadow: [
          BoxShadow(
              color: scheme.primary.withValues(alpha: .30),
              blurRadius: size * .22,
              offset: Offset(0, size * .08)),
        ],
      ),
      child: Image.asset(
        assetName,
        fit: BoxFit.contain,
        semanticLabel: semanticLabel,
        excludeFromSemantics: semanticLabel == null,
      ),
    );
  }
}

/// Same logo, used where a tile-less call site existed before: it now draws
/// the single approved logo (Logo.png) in the same accent tile.
class BareLogo extends StatelessWidget {
  const BareLogo({super.key, required this.size, this.semanticLabel});

  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) =>
      AppLogo(size: size, semanticLabel: semanticLabel);
}
