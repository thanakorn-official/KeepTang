import 'package:flutter/material.dart';

/// The app logo: assets/LogoStone.png (the stone head on its own stone-grey
/// plate), the same picture as the launcher icon, with rounded corners.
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .24),
      child: Image.asset(
        assetName,
        width: size,
        height: size,
        fit: BoxFit.cover,
        semanticLabel: semanticLabel,
        excludeFromSemantics: semanticLabel == null,
      ),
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
