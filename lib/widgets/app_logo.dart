import 'package:flutter/material.dart';

class AppLogo extends StatelessWidget {
  static const backgroundColor = Color(0xFF585C61);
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
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.1),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(size * 0.24),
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

/// The mascot as smooth grey stone, without any tile behind it.
class BareLogo extends StatelessWidget {
  const BareLogo({super.key, required this.size, this.semanticLabel});

  final double size;
  final String? semanticLabel;

  static const assetName = 'assets/LogoStone.png';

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
