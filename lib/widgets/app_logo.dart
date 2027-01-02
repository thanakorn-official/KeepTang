import 'package:flutter/material.dart';

/// The app logo, without anything behind it: the same picture as the launcher icon.
class AppLogo extends StatelessWidget {
  static const assetName = 'assets/LogoStone.png';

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
