import 'package:flutter/material.dart';

/// The app logo: assets/Logo.png (a white head with grey shading) drawn
/// directly, with no tile, plate or glow behind it. It is multiplied with the
/// theme's accent colour so it stays visible on light and dark pages while
/// keeping its shading.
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
    return Image.asset(
      assetName,
      width: size,
      height: size,
      fit: BoxFit.contain,
      color: Theme.of(context).colorScheme.primary,
      colorBlendMode: BlendMode.modulate,
      semanticLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
    );
  }
}

/// Same logo; kept as a separate name for the call sites that used it.
class BareLogo extends StatelessWidget {
  const BareLogo({super.key, required this.size, this.semanticLabel});

  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) =>
      AppLogo(size: size, semanticLabel: semanticLabel);
}
